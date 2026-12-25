# Helper U of the first page: a newer version of the wizard is put into this folder from its release
# zip. The operator chooses the zip (a file window where the server has a desktop, else a typed
# path). The zip is read first: the version it holds and its SHA-256 are shown. After one yes the
# zip is unpacked to a temporary folder and its own Update-HyperVNode.ps1 does the work: it copies
# this folder aside, replaces the files of the wizard and never changes a file that the wizard
# saved, so the steps that were done stay done. Then the wizard ends: its window still runs the
# version it was started with.

# The exit code of a run that put a new version into the folder (helper U), or the saved files of an
# earlier install (helper I): the wizard ends at once, and is started again.
$script:UpdatedCode = 11

# How the version file of the wizard (HyperVNode\Core\Version.ps1) names its version.
$script:UpdateVersionPattern = "ScriptVersion\s*=\s*'([0-9]+(\.[0-9]+){1,3})'"

# The zip of the new version: chosen in a file window, or typed. '' when none was named.
function Read-UpdateZipPath {
    Write-Line 'ASK' 'Where is the zip of the new version? A file window opens if this server has a desktop.'
    $path = Show-FileDialog -Title 'Choose the zip of the new version of the wizard' -Filter 'Zip files (*.zip)|*.zip'
    if (-not $path) { $path = Read-Answer '  The path of the zip (Enter = none)' }
    return "$path".Trim().Trim('"').Trim("'")
}

# The text of one entry of an open zip.
function Get-ZipEntryText {
    param($Entry)
    $reader = New-Object System.IO.StreamReader($Entry.Open())
    try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
}

# What an open zip holds, judged: @{ Ok; Why; Version; Top }. A release zip holds one folder; in it the
# launcher, the update script and the version file, and nothing outside it.
function Get-UpdateZipFacts {
    param($Zip)
    $names = @($Zip.Entries | ForEach-Object { $_.FullName.Replace('\', '/') })
    $at = @($names | Where-Object { $_ -match '\A[^/]+/HyperVNode/Core/Version\.ps1\z' })
    if ($at.Count -ne 1) { return @{ Ok = $false; Why = 'it is not a release zip of the wizard (it holds no HyperVNode\Core\Version.ps1 in one folder)' } }
    $top = ($at[0] -split '/')[0]
    if (@($names | Where-Object { -not $_.StartsWith("$top/") -or $_ -match '(\A|/)\.\.(/|\z)' }).Count -gt 0) {
        return @{ Ok = $false; Why = "it holds files outside its folder $top" }
    }
    $text = Get-ZipEntryText -Entry @($Zip.Entries | Where-Object { $_.FullName.Replace('\', '/') -eq $at[0] })[0]
    $found = [regex]::Match($text, $script:UpdateVersionPattern)
    if (-not $found.Success) { return @{ Ok = $false; Why = 'its version could not be read' } }
    $version = $found.Groups[1].Value
    foreach ($need in @('Setup-HyperVNode.ps1', 'Update-HyperVNode.ps1')) {
        if ($names -contains "$top/$need") { continue }
        return @{ Ok = $false; Why = "it holds version $version without $need (a zip of version 2.4.3 or newer has it)" }
    }
    return @{ Ok = $true; Why = ''; Version = $version; Top = $top }
}

# Reads the zip: @{ Ok; Why; Version; Top; Hash; Path }. It only reads.
function Read-UpdateZip {
    param([string]$Path)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return @{ Ok = $false; Why = "there is no file $Path" } }
    $zip = $null
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
        $full = (Resolve-Path -LiteralPath $Path).ProviderPath
        $zip = [System.IO.Compression.ZipFile]::OpenRead($full)
        $facts = Get-UpdateZipFacts -Zip $zip
        $facts.Path = $full
        if ($facts.Ok) { $facts.Hash = (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash }
        return $facts
    }
    catch { return @{ Ok = $false; Why = "it could not be read as a zip ($("$($_.Exception.Message)".Trim()))" } }
    finally { if ($zip) { $zip.Dispose() } }
}

# The lines before the question, and the question. Returns $true after a yes.
function Confirm-UpdateEntry {
    param($Zip, [string]$Root)
    Write-Line 'INFO' "The zip $($Zip.Path) holds version $($Zip.Version). This folder ($Root) holds version $($script:ScriptVersion)."
    Write-Line 'INFO' "SHA-256 of the zip: $($Zip.Hash)"
    if ([version]$Zip.Version -eq [version]$script:ScriptVersion) { Write-Line 'INFO' 'It is the version this folder has: its files are put again.' }
    $why = @('Compare the SHA-256 above with the one on the release page first: from the yes on, this server runs the files of that zip.',
        'This folder is copied, as it is, to a folder next to it. Then the files of the wizard are replaced, each compared by SHA-256.',
        'What the wizard saved is not changed: answers, notes of the steps, scan, reports, records and logs. The steps you have done stay done.',
        'The wizard ends after the update: start it again and it runs the new version. A no changes nothing.')
    return (Read-YesNo -Question "Put version $($Zip.Version) into this folder?" -Why $why)
}

# The PowerShell that runs the update script: the program of this window when it is a console
# PowerShell, which runs a script named with -File. The program of another host (the ISE, an editor)
# would open the script or refuse it: from there it is Windows PowerShell itself.
function Get-UpdateShell {
    param([string]$Own = "$((Get-Process -Id $PID).Path)")
    if (@('powershell.exe', 'pwsh.exe') -contains [System.IO.Path]::GetFileName($Own)) { return $Own }
    return (Join-Path $PSHOME 'powershell.exe')
}

# The version that a folder of the wizard holds, read from its version file; '' when it cannot be read.
function Get-UpdateFolderVersion {
    param([string]$Root)
    $file = Join-Path $Root 'HyperVNode\Core\Version.ps1'
    if (-not [System.IO.File]::Exists($file)) { return '' }
    $found = [regex]::Match([System.IO.File]::ReadAllText($file), $script:UpdateVersionPattern)
    if ($found.Success) { return $found.Groups[1].Value }
    return ''
}

# Runs the update script of the new version for this folder in a PowerShell of its own, and shows
# each of its lines as a line of the wizard. Returns its exit code.
function Invoke-UpdateScript {
    param([string]$Kit, [string]$Root)
    $exe = Get-UpdateShell
    $lines = @(& $exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Kit 'Update-HyperVNode.ps1') -Folder $Root -Yes 2>&1)
    $code = $LASTEXITCODE
    foreach ($line in $lines) {
        if ("$line" -match '\A\s*(OK|INFO|WARN|FAIL)\s+(.+)\z') { Write-Line $Matches[1] $Matches[2] }
        elseif ("$line".Trim()) { Write-Line 'INFO' "$line".Trim() }
    }
    return $code
}

# Unpacks the zip to a new temporary folder, runs its update script for this folder, and removes the
# temporary folder. Returns the exit code of the update script; throws when the zip cannot be unpacked.
function Invoke-UpdateFromZip {
    param($Zip, [string]$Root)
    $temp = Join-Path ([System.IO.Path]::GetTempPath()) ('HyperVNode-update-' + [guid]::NewGuid().ToString('N'))
    try {
        [System.IO.Compression.ZipFile]::ExtractToDirectory($Zip.Path, $temp)
        return (Invoke-UpdateScript -Kit (Join-Path $temp $Zip.Top) -Root $Root)
    }
    finally {
        try { if ([System.IO.Directory]::Exists($temp)) { [System.IO.Directory]::Delete($temp, $true) } }
        catch { Write-Line 'WARN' "The temporary folder $temp could not be removed: remove it by hand." }
    }
}

# Helper U. Returns 11 when this folder holds the new version (the wizard ends), 1 after a FAIL (nothing
# was changed, or the update script says how to put the folder back), 2 after a no or when no zip was named.
# The exit code of the update script is not taken on trust: the version of the folder is read after it.
function Invoke-UpdateEntry {
    param($Cfg)
    $null = $Cfg
    Set-HelperIdle
    Write-Title 'Update: put a newer version of the wizard into this folder'
    $root = "$(Get-ScriptFolder)".TrimEnd('\')
    Write-Line 'INFO' 'It needs the zip of the new version on this server. It changes this folder only, and it asks first.'
    $path = Read-UpdateZipPath
    if (-not $path) { Write-Line 'INFO' 'No zip was named: nothing was changed.'; return 2 }
    $zip = Read-UpdateZip -Path $path
    if (-not $zip.Ok) { Write-Line 'FAIL' "Nothing was changed: $($zip.Why)."; return 1 }
    if ([version]$zip.Version -lt [version]$script:ScriptVersion) {
        Write-Line 'FAIL' "Nothing was changed: the zip holds version $($zip.Version), which is older than this one ($($script:ScriptVersion))."
        return 1
    }
    if (-not (Confirm-UpdateEntry -Zip $zip -Root $root)) { Write-Line 'INFO' 'You said no: nothing was changed.'; return 2 }
    try { $code = Invoke-UpdateFromZip -Zip $zip -Root $root }
    catch { Write-Line 'FAIL' "The update did not start: $("$($_.Exception.Message)".Trim()). Nothing was changed."; return 1 }
    if ($code -ne 0) { Write-Line 'FAIL' "The update did not end (its exit code is $code): see its lines above."; return 1 }
    $now = Get-UpdateFolderVersion -Root $root
    if ($now -ne $zip.Version) {
        Write-Line 'FAIL' "The update script ended without an error, but this folder holds version '$now', not $($zip.Version): nothing more is done."
        return 1
    }
    Write-Line 'OK' "This folder holds version $($zip.Version) now. This window still runs version $($script:ScriptVersion)."
    Write-Line 'INFO' 'The wizard ends now. Start it again: it runs the new version, and the first page shows the steps you have done.'
    return $script:UpdatedCode
}
