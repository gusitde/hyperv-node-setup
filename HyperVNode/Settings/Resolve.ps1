# Puts the settings of one run together: command line, file, saved answers, defaults.

# Reads who saved an answers file. Returns @{ Owner; Tag }: the computer name and the Service Tag
# written in it, each '' when the file does not say or cannot be read.
function Get-SavedAnswersOwner {
    param($Path)
    $owner = ''
    $tag = ''
    try {
        $head = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        $owner = "$($head._computer)"; $tag = "$($head._serviceTag)"
    }
    catch { $owner = '' }
    return @{ Owner = $owner; Tag = $tag }
}

# True when saved answers belong to this server: the Service Tag decides when the file and this
# server both have one, otherwise the computer name. Answers that name no owner count as its own.
function Test-SavedAnswersMine {
    param([string]$Owner, [string]$Tag)
    $myTag = Get-ServiceTag
    $mine = $true
    if ($Tag -and $myTag) { $mine = ($Tag -eq $myTag) }
    elseif ($Owner) { $mine = ($Owner -eq "$env:COMPUTERNAME") }
    return $mine
}

# The answers file of an earlier run when it is there and belongs to this server, otherwise ''.
# A file of another server gets an INFO line and is not used.
function Find-SavedAnswersFile {
    $saved = Get-AnswersPath
    if (Test-Path -LiteralPath $saved -PathType Leaf) {
        $who = Get-SavedAnswersOwner -Path $saved
        $owner = $who.Owner; $tag = $who.Tag
        if (-not (Test-SavedAnswersMine -Owner $owner -Tag $tag)) {
            Write-Line 'INFO' "Saved answers in $saved belong to another server ($owner $tag): not used."
            $saved = ''
        }
    }
    if ($saved -and (Test-Path -LiteralPath $saved -PathType Leaf)) { return $saved }
    return ''
}

# Chooses the file a run reads its settings from: the one named with -ConfigFile, or else the
# answers this server saved in an earlier run (the first page offers to have them asked again).
# Returns @{ File; Source }; File is '' when no file is read.
function Select-ConfigSource {
    param($First)
    if ($First.ConfigFile) { return @{ File = $First.ConfigFile; Source = "file $($First.ConfigFile)" } }
    $saved = Find-SavedAnswersFile
    if ($saved) { return @{ File = $saved; Source = "saved answers $saved" } }
    return @{ File = ''; Source = 'questions' }
}

# The command line, checked against the settings table: the same check as for a settings file, so
# the two ways cannot differ in what they take. A value is handed on the way the table writes it
# (V: becomes V, d becomes D:). What is no setting of the table (the phase, the settings file, the
# safety limit MinDiskTB) is handed on as it is; the migration network and the ISO are checked later,
# for every source at once. Returns @{ Error; Values }.
function Read-CommandLine {
    param([System.Collections.IDictionary]$Bound)
    $values = [ordered]@{}
    $errors = @()
    foreach ($k in @($Bound.Keys)) {
        $v = $Bound[$k]
        $spec = Get-SettingSpec $k
        $asIs = (-not $spec -or $spec.Type -in @('iso', 'bool', 'cidr') -or ($k -eq 'ClusterName' -and -not "$v".Trim()))
        if ($asIs) { $values[$k] = $v; continue }
        $t = Test-SettingValue -Spec $spec -Value $v
        if ($t.Ok) { $values[$k] = $t.Value } else { $errors += $t.Reason }
    }
    $why = ''
    if ($errors.Count -gt 0) { $why = 'The command line: ' + ($errors -join '; ') + '. Nothing was changed.' }
    return @{ Error = $why; Values = $values }
}

# Puts the command line ($Bound) on top of the settings read from a file ($Merged).
function Merge-CommandLine {
    param($Merged, $Bound)
    foreach ($k in $Bound.Keys) { $Merged[$k] = $Bound[$k] }
    if (@($Bound.Keys) -contains 'DiskNumber' -and @($Bound.Keys) -notcontains 'DiskUniqueId') { $Merged['DiskUniqueId'] = '' }
    # A place named on the command line is found by its key, not by an identity saved for another one;
    # a disk number on the command line wins over a place from the file.
    if (@($Bound.Keys) -contains 'DataTarget') { $Merged['DataTargetId'] = '' }
    elseif (@($Bound.Keys) -contains 'DiskNumber') { $Merged['DataTarget'] = ''; $Merged['DataTargetId'] = '' }
}

# The last step of the settings of a run: the migration network written as its subnet and the ISO
# path without quotes. Returns @{ Cfg; Code }: Code 1 when the migration network is not a subnet.
function Complete-NodeConfig {
    param($Cfg)
    if ($Cfg.MigrationNetwork) {
        $net = ConvertTo-SubnetCidr $Cfg.MigrationNetwork
        if (-not $net) {
            Write-Line 'FAIL' "MigrationNetwork '$($Cfg.MigrationNetwork)' is not an IPv4 subnet like 10.10.50.0/24."
            return @{ Cfg = $Cfg; Code = 1 }
        }
        $Cfg.MigrationNetwork = $net
    }
    $Cfg.IsoPath = ConvertTo-CleanPath $Cfg.IsoPath
    return @{ Cfg = $Cfg; Code = 0 }
}

# Builds the settings: the JSON file (or the saved answers), then the command line on top.
# Returns @{ Cfg; Code } where Code is 0 to go on, or the exit code.
function Resolve-Config {
    param([System.Collections.IDictionary]$Bound)
    $line = Read-CommandLine -Bound $Bound
    $first = New-NodeConfig -Values $line.Values
    if ($line.Error) { Write-Line 'FAIL' $line.Error; return @{ Cfg = $first; Code = 1 } }
    $Bound = $line.Values
    $from = Select-ConfigSource -First $first
    $file = $from.File
    $source = $from.Source
    $merged = [ordered]@{}
    if ($file) {
        $read = Read-ConfigFile -Path $file -Saved:("$source".StartsWith('saved answers'))
        if ($read.Error) { Write-Line 'FAIL' $read.Error; return @{ Cfg = $first; Code = 1 } }
        foreach ($k in $read.Values.Keys) { $merged[$k] = $read.Values[$k] }
    }
    Merge-CommandLine -Merged $merged -Bound $Bound
    $cfg = New-NodeConfig -Values $merged
    # Keys that only the saved answers gave: a value of them that this host refuses is asked again.
    $fromSaved = @()
    if ($file -and "$source".StartsWith('saved answers') -and $read) { $fromSaved = @(@($read.Values.Keys) | Where-Object { @($Bound.Keys) -notcontains $_ }) }
    $cfg | Add-Member -NotePropertyName FromSaved -NotePropertyValue $fromSaved -Force
    if (-not (Test-CanAsk) -and -not $file) { $source = 'defaults and command line (this session cannot ask)' }
    $cfg.Source = $source
    return (Complete-NodeConfig -Cfg $cfg)
}
