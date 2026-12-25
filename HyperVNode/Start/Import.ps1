# Helper I of the first page: what the folder of an earlier install of the wizard saved is brought
# into this folder: the answers, the notes of the steps, the scan, the reports, the records and the
# logs. The operator names that folder (a folder window where the server has a desktop, else a typed
# path). The folder is read first: it must hold what a wizard saved, it must lie on this server's
# own disk, and only administrators may be able to change it, because what is saved there steers the
# next run. A file that this folder holds already is never replaced, and an import that would mix
# the saved files of two installs is refused. The folder the files come from is not changed. Each
# file taken is compared by SHA-256. Then the wizard ends: the saved answers are read at its start.

# The files that a run of the wizard saves next to the script, as patterns of their names. Two
# names of that form are not saved files and are never taken: the example settings file, which is
# a file of the wizard itself, and HyperV-Node.json, the usual name of the operator's own settings
# file (way 2), which the wizard only reads. A zip for support is not taken: helper L makes a new one.
$script:ImportPatterns = @('HyperV-Node.*', 'HyperV-Node_*')
$script:ImportOwnSettings = 'HyperV-Node.json'
$script:ImportNever = @('HyperV-Node.example.json', $script:ImportOwnSettings)

# The notes on the helpers of this folder (Start/HelperState.ps1). They steer no run, and a fresh folder has them as soon as one of its
# helpers was used, so they are no sign of a second install: the ones of this folder stay.
$script:ImportOwnNotes = 'HyperV-Node.helpers.json'

# The folder of the earlier install: chosen in a folder window, or typed. '' when none was named.
function Read-ImportFolderPath {
    Write-Line 'ASK' 'Where is the folder of the earlier install? A folder window opens if this server has a desktop.'
    $text = 'Choose the folder of the earlier install of the wizard: the one that holds its saved files'
    $path = Show-FolderDialog -Description $text -Start (Split-Path -Parent "$(Get-ScriptFolder)")
    if (-not $path) { $path = Read-Answer '  The path of that folder (Enter = none)' }
    return "$path".Trim().Trim('"').Trim("'").TrimEnd('\')
}

# The names of the files that a wizard saved at the top of a folder, in name order.
function Get-ImportNames {
    param([string]$Folder)
    $names = @([System.IO.Directory]::GetFiles($Folder) | ForEach-Object { [System.IO.Path]::GetFileName($_) })
    return @($names | Where-Object {
            $name = $_
            $script:ImportNever -notcontains $name -and @($script:ImportPatterns | Where-Object { $name -like $_ }).Count -gt 0
        } | Sort-Object)
}

# The saved files of that folder that this folder holds too, with another content: logs and the notes on
# the helpers apart, an import would then mix the saved files of two installs.
function Get-ImportClash {
    param([string]$Folder, [string]$Root)
    return @(Get-ImportNames -Folder $Folder | Where-Object {
            $mine = Join-Path $Root $_
            $_ -notlike 'HyperV-Node_*' -and $_ -ne $script:ImportOwnNotes -and [System.IO.File]::Exists($mine) -and
            (Get-FileHash -LiteralPath $mine -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath (Join-Path $Folder $_) -Algorithm SHA256).Hash
        })
}

# Why nothing is taken from the folder, or ''. Each check only reads.
function Get-ImportStop {
    param([string]$Folder, [string]$Root)
    if (-not $Folder -or -not [System.IO.Directory]::Exists($Folder)) { return "there is no folder $Folder" }
    $there = [System.IO.Path]::GetFullPath($Folder).TrimEnd('\')
    $here = [System.IO.Path]::GetFullPath($Root).TrimEnd('\')
    if ([string]::Equals($there, $here, [System.StringComparison]::OrdinalIgnoreCase)) { return 'that is the folder this wizard runs from' }
    if (@(Get-ImportNames -Folder $Folder).Count -eq 0) { return "$Folder holds nothing that a wizard saved (no answers, no notes of the steps, no records)" }
    $own = 'what is saved there is not taken. Read those files and copy them yourself if you trust them'
    $place = Get-FolderPlaceProblem -Path $Folder
    if ($place) { return "$Folder ${place}: $own" }
    $open = @(Get-OpenFolderWriters -Path $Folder)
    if ($open.Count -gt 0) { return "accounts other than the administrators can change $Folder ($($open[0])): $own" }
    $clash = @(Get-ImportClash -Folder $Folder -Root $Root)
    if ($clash.Count -gt 0) {
        return "this folder has saved files of its own with another content ($($clash -join ', ')): an import would mix two installs. " +
            'Start the wizard from a folder unzipped fresh from the zip, or use the update (helper U)'
    }
    return ''
}

# Takes the files. A file that this folder holds already is never replaced. Returns @{ Taken; Here }:
# the names taken (each compared by SHA-256 after its copy) and the names this folder held already.
# Throws when a copy is not the same as its file.
function Copy-ImportFiles {
    param([string]$Folder, [string]$Root)
    $out = @{ Taken = @(); Here = @() }
    foreach ($name in @(Get-ImportNames -Folder $Folder)) {
        $from = Join-Path $Folder $name
        $to = Join-Path $Root $name
        if ([System.IO.File]::Exists($to)) { $out.Here += $name; continue }
        [System.IO.File]::Copy($from, $to, $false)
        if ((Get-FileHash -LiteralPath $to -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $from -Algorithm SHA256).Hash) {
            throw "the copy of $name is not the same as the file in $Folder"
        }
        $out.Taken += $name
    }
    return $out
}

# The lines before the question, and the question. Returns $true after a yes.
function Confirm-ImportEntry {
    param([string]$Folder, [string]$Root)
    $names = @(Get-ImportNames -Folder $Folder)
    $main = @($names | Where-Object { $_ -notlike 'HyperV-Node_*' })
    Write-Line 'INFO' "$Folder holds $($names.Count) file(s) that a wizard saved: $($main -join ', '), and $($names.Count - $main.Count) log file(s)."
    $ownFile = $script:ImportOwnSettings
    if ([System.IO.File]::Exists((Join-Path $Folder $ownFile))) {
        Write-Line 'INFO' "It also holds $ownFile, a settings file of your own: that one is not taken. Copy it yourself if you start with -ConfigFile."
    }
    $why = @('What is saved there steers the next run: the saved answers name the cluster of step 2, and the record of step 2 is the source of its undo.',
        'Take it only from the folder of your own earlier install on this server.',
        "The files are copied into this folder ($Root), each compared by SHA-256. The folder they come from is not changed.",
        'A file that this folder holds already is never replaced. A zip for support and a settings file of your own are not taken.',
        'The wizard ends after the import: start it again, and the first page shows the steps you have done. A no changes nothing.')
    return (Read-YesNo -Question "Take what the wizard saved in $Folder into this folder?" -Why $why)
}

# Helper I. Returns 11 when the files are in this folder (the wizard ends: its answers are read at
# the start), 1 after a FAIL, 2 after a no or when no folder was named.
function Invoke-ImportEntry {
    param($Cfg)
    $null = $Cfg
    Set-HelperIdle
    Write-Title 'Import: bring what an earlier install of the wizard saved into this folder'
    $root = "$(Get-ScriptFolder)".TrimEnd('\')
    Write-Line 'INFO' 'It copies saved files into this folder only. The folder of the earlier install is not changed, and it asks first.'
    $folder = Read-ImportFolderPath
    if (-not $folder) { Write-Line 'INFO' 'No folder was named: nothing was changed.'; return 2 }
    $stop = Get-ImportStop -Folder $folder -Root $root
    if ($stop) { Write-Line 'FAIL' "Nothing was changed: $stop."; return 1 }
    if (-not (Confirm-ImportEntry -Folder $folder -Root $root)) { Write-Line 'INFO' 'You said no: nothing was changed.'; return 2 }
    try { $done = Copy-ImportFiles -Folder $folder -Root $root }
    catch { Write-Line 'FAIL' "The import did not end: $("$($_.Exception.Message)".Trim()). The files taken until then stay in this folder."; return 1 }
    Write-Line 'OK' "$(@($done.Taken).Count) file(s) are in this folder now, each the same as in $folder (SHA-256)."
    if (@($done.Here).Count -gt 0) { Write-Line 'INFO' "Not taken, because this folder holds them already: $(@($done.Here) -join ', ')" }
    Write-Line 'INFO' 'The wizard ends now. Start it again: it reads the saved answers, and the first page shows the steps you have done.'
    return $script:UpdatedCode
}
