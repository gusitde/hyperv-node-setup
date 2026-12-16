<#
.SYNOPSIS
    Puts this version of the wizard into the folder of the wizard you already use, and keeps what the wizard saved there.
.DESCRIPTION
    Run it from a folder that was unzipped fresh from the release zip. It copies the folder you use, as it is, to a folder
    next to it. Then it replaces the files of the wizard in the folder you use (Setup-HyperVNode.ps1,
    Setup-AzureLocalCluster.ps1, the pages, and the folders HyperVNode and AzureLocalCluster, each as a whole) with the
    files of this folder, and compares every one of them by SHA-256. A folder in use that has no chapter 2 yet (it holds
    no folder AzureLocalCluster) gets it with this update.
    It never changes a file that the wizard saved: the answers, the notes of the phases, the scan, the reports, the
    records and the logs stay as they are, so the phases you have done stay done. It reads each of them before and
    after, and says so. It changes nothing on the server but that folder, and it asks once before it changes it.
.PARAMETER Folder
    The folder of the wizard you use now: the one that holds your Setup-HyperVNode.ps1. It is asked when left out.
.PARAMETER Yes
    Answers the one question with yes, for a session that cannot ask.
.EXAMPLE
    .\Update-HyperVNode.ps1 -Folder 'C:\Program Files\HyperV-Node-Setup'
.NOTES
    Exit codes: 0 the folder holds this version now; 1 a check stopped it, or a step failed; 2 you said no.
#>
[CmdletBinding()]
param([string]$Folder = '', [switch]$Yes)

$ErrorActionPreference = 'Stop'

# One line of the update, in the words of the wizard: OK, INFO, WARN or FAIL, then the text.
function Write-UpdateLine {
    param([string]$Kind, [string]$Text)
    $colors = @{ OK = 'Green'; FAIL = 'Red'; WARN = 'Yellow'; INFO = 'Gray' }
    Write-Host ('  {0,-5} {1}' -f $Kind, $Text) -ForegroundColor $colors[$Kind]
}

# The version that a folder of the wizard holds, read from HyperVNode\Core\Version.ps1; '' when it holds none.
function Get-UpdateVersion {
    param([string]$Root)
    $file = Join-Path $Root 'HyperVNode\Core\Version.ps1'
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { return '' }
    $found = [regex]::Match([System.IO.File]::ReadAllText($file), "ScriptVersion\s*=\s*'([0-9]+(\.[0-9]+){1,3})'")
    if (-not $found.Success) { return '' }
    return $found.Groups[1].Value
}

# The files that a run of the wizard writes next to the script: its answers, notes, records, reports, logs and zips.
# The example settings file carries the same first letters and is a file of the wizard itself.
function Get-UpdateSaved {
    param([string]$Root)
    $mine = @('HyperV-Node.*', 'HyperV-Node_*', 'HyperV-Node-support_*')
    return @(Get-ChildItem -LiteralPath $Root -File -Force | Where-Object {
            $name = $_.Name
            $name -ne 'HyperV-Node.example.json' -and @($mine | Where-Object { $name -like $_ }).Count -gt 0
        })
}

# The folders of the wizard. HyperVNode is the wizard itself and the parts that both chapters share;
# AzureLocalCluster is chapter 2 (the new cluster). The update replaces each of them as a whole.
$script:UpdateFolders = @('HyperVNode', 'AzureLocalCluster')

# The files of the wizard in a fresh folder: every file at its top and every file of its two folders, each with
# its path from the top of the folder.
function Get-UpdateProgram {
    param([string]$Root)
    $files = @(Get-ChildItem -LiteralPath $Root -File -Force)
    foreach ($name in $script:UpdateFolders) { $files += @(Get-ChildItem -LiteralPath (Join-Path $Root $name) -Recurse -File -Force) }
    return @($files | ForEach-Object { @{ Path = $_.FullName; Name = $_.FullName.Substring($Root.Length).TrimStart('\') } })
}

# The folder to update, as a full path without a closing backslash: the parameter, or the answer to one question.
function Get-UpdateFolder {
    param([string]$Folder)
    if (-not $Folder) {
        try { $Folder = Read-Host '  The folder of the wizard you use now (the one that holds your Setup-HyperVNode.ps1)' }
        catch { $Folder = '' }
    }
    $Folder = "$Folder".Trim().Trim('"').Trim("'")
    if (-not $Folder -or -not (Test-Path -LiteralPath $Folder -PathType Container)) { return '' }
    return (Resolve-Path -LiteralPath $Folder).ProviderPath.TrimEnd('\')
}

# Why the update cannot be made, or '': each check reads only.
function Get-UpdateStop {
    param([string]$Source, [string]$Folder, [string]$New, [string]$Old)
    if (-not $New) { return 'this folder holds no wizard (HyperVNode\Core\Version.ps1 is missing): start the update from a folder unzipped from the zip' }
    if (-not (Test-Path -LiteralPath (Join-Path $Source 'AzureLocalCluster\Parts.psd1') -PathType Leaf)) {
        return 'this folder holds no chapter 2 (AzureLocalCluster\Parts.psd1 is missing): start the update from a folder unzipped fresh from the zip'
    }
    if (-not $Folder) { return 'no folder was named, or it is not there' }
    if ($Folder -ieq $Source) { return 'that is the folder this update was started from: name the folder of the wizard you use' }
    if (-not (Test-Path -LiteralPath (Join-Path $Folder 'Setup-HyperVNode.ps1') -PathType Leaf)) { return "$Folder holds no Setup-HyperVNode.ps1" }
    if (-not $Old) { return "$Folder holds no version this update knows (HyperVNode\Core\Version.ps1 is missing or unreadable)" }
    $used = @(Get-UpdateSaved -Root $Source | Select-Object -First 3 | ForEach-Object { $_.Name })
    if ($used.Count -gt 0) {
        return "this folder was used by the wizard itself (it holds $($used -join ', ')): start the update from a folder unzipped fresh from the zip"
    }
    if ([version]$Old -gt [version]$New) { return "$Folder holds version $Old, which is newer than this one ($New)" }
    return ''
}

# The files at the top of the folder that are not files of the wizard in this version: what the wizard saved
# there, and what is yours (a settings file of your own). The update never changes one of them.
function Get-UpdateOthers {
    param([string]$Source, [string]$Folder)
    $mine = @(Get-ChildItem -LiteralPath $Source -File -Force | ForEach-Object { $_.Name })
    return @(Get-ChildItem -LiteralPath $Folder -File -Force | Where-Object { $mine -notcontains $_.Name })
}

# The SHA-256 of one file, read while another program may have it open for writing: a wizard that is running
# from the folder (entry U of its first page starts this update) holds its own log open. '' when the file cannot
# be read at all.
function Get-UpdateHash {
    param([string]$Path)
    $stream = $null
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $share = [System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete
        $stream = New-Object System.IO.FileStream($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, $share)
        return ([System.BitConverter]::ToString($sha.ComputeHash($stream)) -replace '-', '')
    }
    catch { return '' }
    finally { if ($stream) { $stream.Dispose() }; $sha.Dispose() }
}

# The SHA-256 of each file of a list, by its name ('' for a file that cannot be read).
function Get-UpdateHashes {
    param([object[]]$Files)
    $all = @{}
    foreach ($f in @($Files)) { $all[$f.Name] = Get-UpdateHash -Path $f.FullName }
    return $all
}

# The two readings of the files that are not the wizard's, compared: @{ Kept; Busy }. Kept: the files that are as
# they were. Busy: a log that a wizard which is running wrote to meanwhile, and a file that could not be read. Any
# other file that is not as it was, or a file that came or went, stops the update: it throws with the names.
function Compare-UpdateOthers {
    param([hashtable]$Before, [hashtable]$After)
    $changed = @($Before.Keys | Where-Object { $After[$_] -ne $Before[$_] })
    $wrong = @($changed | Where-Object { $_ -notlike 'HyperV-Node_*' })
    if ($wrong.Count -gt 0 -or $After.Count -ne $Before.Count) { throw "files that are not the wizard's are not as they were: $($wrong -join ', ')" }
    $busy = @($Before.Keys | Where-Object { $changed -contains $_ -or -not $Before[$_] } | Sort-Object)
    return @{ Kept = @($Before.Keys | Where-Object { $busy -notcontains $_ } | Sort-Object); Busy = $busy }
}

# Copies the folder, as it is, to a new folder next to it, and counts both. Returns the number of files.
function Copy-UpdateBackup {
    param([string]$Folder, [string]$Backup)
    if (Test-Path -LiteralPath $Backup) { throw "$Backup is there already" }
    Copy-Item -LiteralPath $Folder -Destination $Backup -Recurse -Force
    $was = @(Get-ChildItem -LiteralPath $Folder -Recurse -File -Force).Count
    $is = @(Get-ChildItem -LiteralPath $Backup -Recurse -File -Force).Count
    if ($was -ne $is) { throw "the copy in $Backup holds $is file(s), the folder holds $was" }
    return $is
}

# Replaces the files of the wizard: each of its two folders as a whole (the wizard, and chapter 2, stop when a
# file of an older version stays in their folder), then each file at the top. A folder in use that has no
# chapter 2 yet gets its folder here. A file that came from a blocked zip is unblocked.
function Copy-UpdateProgram {
    param([string]$Source, [string]$Folder)
    foreach ($name in $script:UpdateFolders) {
        $module = Join-Path $Folder $name
        if (Test-Path -LiteralPath $module) { Remove-Item -LiteralPath $module -Recurse -Force }
        Copy-Item -LiteralPath (Join-Path $Source $name) -Destination $module -Recurse -Force
    }
    foreach ($f in @(Get-ChildItem -LiteralPath $Source -File -Force)) {
        Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $Folder $f.Name) -Force
    }
    foreach ($f in @(Get-UpdateProgram -Root $Source)) { try { Unblock-File -LiteralPath (Join-Path $Folder $f.Name) } catch { $null = $_ } }
}

# The files of the wizard in the folder that are not the same as in this folder, and the files of its two
# folders that this folder does not hold. An empty list: the folder holds exactly this version.
function Get-UpdateDifferent {
    param([string]$Source, [string]$Folder)
    $bad = @()
    $names = @()
    foreach ($f in @(Get-UpdateProgram -Root $Source)) {
        $names += $f.Name
        $there = Join-Path $Folder $f.Name
        $same = (Test-Path -LiteralPath $there -PathType Leaf)
        if ($same) { $same = ((Get-FileHash -LiteralPath $there -Algorithm SHA256).Hash -eq (Get-FileHash -LiteralPath $f.Path -Algorithm SHA256).Hash) }
        if (-not $same) { $bad += $f.Name }
    }
    $there = @($script:UpdateFolders | ForEach-Object { Get-ChildItem -LiteralPath (Join-Path $Folder $_) -Recurse -File -Force })
    foreach ($f in $there) {
        $name = $f.FullName.Substring($Folder.Length).TrimStart('\')
        if ($names -notcontains $name) { $bad += "$name (not in this version)" }
    }
    return $bad
}

# True from the moment the update changes a file of the folder in use: a failure before it leaves that folder as it was.
$script:UpdateChanged = $false

# The steps of the update: the first reading of the files that are not the wizard's, the copy aside, the files of
# the wizard, then the two readings back. Returns @{ Count; Kept; Busy }; throws with the reason when a step
# fails or a reading does not fit.
function Invoke-UpdateSteps {
    param([string]$Source, [string]$Folder, [string]$Backup)
    $before = Get-UpdateHashes -Files (Get-UpdateOthers -Source $Source -Folder $Folder)
    $count = Copy-UpdateBackup -Folder $Folder -Backup $Backup
    Write-UpdateLine 'OK' "The folder as it was is copied to $Backup ($count file(s))."
    $script:UpdateChanged = $true
    Copy-UpdateProgram -Source $Source -Folder $Folder
    $bad = @(Get-UpdateDifferent -Source $Source -Folder $Folder)
    if ($bad.Count -gt 0) { throw "$($bad.Count) file(s) of the wizard are not as in this folder: $(@($bad | Select-Object -First 5) -join ', ')" }
    $others = Compare-UpdateOthers -Before $before -After (Get-UpdateHashes -Files (Get-UpdateOthers -Source $Source -Folder $Folder))
    return @{ Count = @(Get-UpdateProgram -Root $Source).Count; Kept = $others.Kept; Busy = $others.Busy }
}

# What will be done, and the one question. Returns $true after a yes.
function Confirm-Update {
    param([string]$Folder, [string]$New, [string]$Old, [string]$Backup, [bool]$Yes)
    Write-UpdateLine 'INFO' "This folder holds version $New. $Folder holds version $Old."
    Write-UpdateLine 'INFO' "First the folder is copied, as it is, to $Backup."
    Write-UpdateLine 'INFO' 'Then the files of the wizard are replaced with the files of this folder: the two Setup scripts, the pages,'
    Write-UpdateLine 'INFO' 'and the folders HyperVNode and AzureLocalCluster (chapter 2), each as a whole.'
    Write-UpdateLine 'INFO' 'What the wizard saved stays as it is: answers, notes of the phases, scan, reports, records, logs.'
    Write-UpdateLine 'INFO' 'Close the wizard first when it is open from that folder.'
    if ($Yes) { return $true }
    Write-Host ''
    Write-Host "  Put version $New into ${Folder}?"
    try { $answer = Read-Host '  y = yes, Enter = no' }
    catch { Write-UpdateLine 'FAIL' 'This session cannot ask: start the update again with -Yes.'; return $false }
    if ("$answer".Trim() -match '\A(y|yes)\z') { return $true }
    Write-UpdateLine 'INFO' 'You said no: nothing was changed.'
    return $false
}

# The lines after a step that failed: the reason, and how to put the folder back when its copy was made.
function Write-UpdateFailed {
    param($Problem, [string]$Folder, [string]$Backup)
    Write-UpdateLine 'FAIL' "The update did not end: $($Problem.Exception.Message)"
    if (-not $script:UpdateChanged) {
        $copy = ''
        if (Test-Path -LiteralPath $Backup) { $copy = " Its copy $Backup can be removed." }
        Write-UpdateLine 'INFO' "The folder was not changed.$copy"
        return
    }
    Write-UpdateLine 'INFO' ("To put the folder back as it was: Remove-Item -LiteralPath '$Folder' -Recurse -Force; " +
        "Rename-Item -LiteralPath '$Backup' -NewName '$(Split-Path -Leaf $Folder)'")
}

# The update. Returns its exit code.
function Invoke-Update {
    param([string]$Folder, [bool]$Yes)
    $source = "$PSScriptRoot".TrimEnd('\')
    $new = Get-UpdateVersion -Root $source
    $Folder = Get-UpdateFolder -Folder $Folder
    $old = ''
    if ($Folder) { $old = Get-UpdateVersion -Root $Folder }
    $stop = Get-UpdateStop -Source $source -Folder $Folder -New $new -Old $old
    if ($stop) { Write-UpdateLine 'FAIL' "Nothing was changed: $stop."; return 1 }
    $backup = "$Folder.before-$new-$((Get-Date).ToString('yyyyMMdd-HHmmss'))"
    if (-not (Confirm-Update -Folder $Folder -New $new -Old $old -Backup $backup -Yes $Yes)) { return 2 }
    try { $done = Invoke-UpdateSteps -Source $source -Folder $Folder -Backup $backup }
    catch { Write-UpdateFailed -Problem $_ -Folder $Folder -Backup $backup; return 1 }
    Write-UpdateLine 'OK' "$Folder holds version $new now: $($done.Count) file(s) of the wizard, each the same as in this folder (SHA-256)."
    $names = @($done.Kept | Where-Object { $_ -notlike 'HyperV-Node_*' -and $_ -notlike 'HyperV-Node-support_*' })
    $logs = @($done.Kept).Count - $names.Count
    $kept = "$(@($done.Kept).Count) other file(s) are as they were (SHA-256 before and after)"
    Write-UpdateLine 'OK' "${kept}: $($names -join ', '), and $logs log and support file(s)."
    if (@($done.Busy).Count -gt 0) {
        Write-UpdateLine 'INFO' "Not compared, because a wizard that is running writes to it or holds it open: $(@($done.Busy) -join ', ')"
    }
    Write-UpdateLine 'INFO' 'Those are what the wizard saved (answers, notes of the phases, scan, reports, records, logs) and what is yours.'
    Write-UpdateLine 'INFO' "Start the wizard in $Folder as before: the first page shows the phases you have done."
    Write-UpdateLine 'INFO' "The folder as it was (version $old) stays in ${backup}: remove it once the new version has run."
    return 0
}

exit (Invoke-Update -Folder $Folder -Yes ([bool]$Yes))
