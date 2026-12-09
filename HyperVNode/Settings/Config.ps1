# The settings object, the JSON settings file and the saved answers.

function Update-Derived {
    param($Cfg)
    $Cfg.Root = '{0}:\Hyper-V' -f $Cfg.DriveLetter
    $Cfg.IsoDir = '{0}:\ISO' -f $Cfg.DriveLetter
    $Cfg.MinBytes = [int64]$Cfg.MinDiskTB * 1000000000000
}

# Values: the settings from the JSON file and the command line (command line last, so it wins).
function New-NodeConfig {
    param([System.Collections.IDictionary]$Values)
    $c = [ordered]@{}
    foreach ($k in $script:Defaults.Keys) { $c[$k] = $script:Defaults[$k] }
    $given = @()
    if ($Values) {
        foreach ($k in $Values.Keys) {
            $v = $Values[$k]
            if ($v -is [System.Management.Automation.SwitchParameter]) { $v = $v.IsPresent }
            $c[$k] = $v
            if ($script:ModeKeys -notcontains $k) { $given += $k }
        }
    }
    $c.DriveLetter = "$($c.DriveLetter)".ToUpperInvariant()
    $c.NetAdapterName = @(@($c.NetAdapterName) | ForEach-Object { "$_" -split '[,;]' } | Where-Object { "$_".Trim() } | ForEach-Object { "$_".Trim() })
    if ("$($c.DataTarget)".Trim()) {
        $t = Test-SettingValue -Spec (Get-SettingSpec 'DataTarget') -Value $c.DataTarget
        if ($t.Ok) { $c.DataTarget = $t.Value }
    }
    $c['Given'] = $given
    $c['Source'] = 'command line and defaults'
    $c['Root'] = ''; $c['IsoDir'] = ''; $c['MinBytes'] = [int64]0
    $cfg = [pscustomobject]$c
    Update-Derived $cfg
    return $cfg
}

# Returns @{ Error; Values } from a JSON settings file. Keys starting with _ are notes. With -Saved the
# file is the wizard's own saved answers: a key that is no setting of this version (an older or newer
# version of the wizard wrote it) is said and left out, where a settings file given by hand is refused.
function Read-ConfigFile {
    param([string]$Path, [switch]$Saved)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return @{ Error = "The settings file $Path was not found."; Values = $null } }
    try { $obj = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
    catch { return @{ Error = "$Path is not valid JSON: $($_.Exception.Message) (in JSON every \ of a path is written \\)"; Values = $null } }
    $values = [ordered]@{}
    $errors = @()
    foreach ($p in @($obj.PSObject.Properties)) {
        if ($p.Name.StartsWith('_')) { continue }
        $spec = Get-SettingSpec $p.Name
        if (-not $spec -and $Saved) { Write-Line 'INFO' "The saved answers hold '$($p.Name)', which is no setting of this version: it is not used."; continue }
        if (-not $spec) { $errors += "unknown setting '$($p.Name)'"; continue }
        # an empty MigrationNetwork or ClusterName is kept as a given value: any network; no link
        if ($p.Name -in @('MigrationNetwork', 'ClusterName') -and $p.Value -is [string] -and -not $p.Value.Trim()) { $values[$p.Name] = ''; continue }
        if ($null -eq $p.Value -or (@($p.Value).Count -eq 0) -or ($p.Value -is [string] -and -not $p.Value.Trim())) { continue }
        if ($spec.Type -eq 'iso') { $values[$p.Name] = ConvertTo-CleanPath "$($p.Value)"; continue }   # checked when the VM is built
        $t = Test-SettingValue -Spec $spec -Value $p.Value
        if ($t.Ok) { $values[$p.Name] = $t.Value } else { $errors += $t.Reason }
    }
    if ($errors.Count -gt 0) { return @{ Error = "$Path`: " + ($errors -join '; '); Values = $null } }
    return @{ Error = ''; Values = $values }
}

# The Service Tag, or '' when the board carries a placeholder serial shared by many machines.
function Get-ServiceTag {
    $tag = "$((Get-CimInstance -ClassName Win32_BIOS -ErrorAction SilentlyContinue).SerialNumber)".Trim()
    $placeholder = '^(|0+|none|n/a|default string|system serial number|to be filled by o\.e\.m\.|not specified|not applicable|123456789|serial number)$'
    if ($tag -match $placeholder) { return '' }
    return $tag
}

function Get-AnswersPath {
    return (Get-OutputPath -Name 'HyperV-Node.answers.json')
}

# True when the settings of this run are the wizard's own answers (way 1), which it saves. A
# settings file (way 2) is never written by the wizard.
function Test-AnswersRun {
    param($Cfg)
    return ($Cfg.Source -eq 'questions' -or "$($Cfg.Source)".StartsWith('saved answers'))
}

# The notes at the head of the saved answers: when, what the file is, which server it belongs to.
function New-AnswersHead {
    return [ordered]@{
        _saved = (Get-TimeStamp 'yyyy-MM-dd HH:mm:ss')
        _note  = 'Answers of the Setup-HyperVNode questions. Use them again with -ConfigFile, or edit them.'
        _computer = "$env:COMPUTERNAME"
        _serviceTag = "$(Get-ServiceTag)"
    }
}

# Writes the answers file.
function Write-AnswersFile {
    param([System.Collections.IDictionary]$Table)
    $path = Get-AnswersPath
    try {
        $Table | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $path -Encoding UTF8 -ErrorAction Stop
        Write-Line 'INFO' "Answers saved in $path"
    }
    catch { Write-Line 'WARN' "The answers could not be saved in $path ($($_.Exception.Message))." }
}

# The settings that count as answered: every one that holds a value, and the migration network
# also when it is empty (any network). The cluster counts once phase 2 has found it.
function Get-AnswerKeys {
    param($Cfg)
    $answered = { $_.Key -eq 'MigrationNetwork' -or "$(@($Cfg.($_.Key)) -join ',')".Trim() }
    return @($script:Settings | Where-Object $answered | ForEach-Object { $_.Key })
}

# What was answered counts as given from now on, as it will when the saved answers are read in a
# later run: it is not asked again. A setting fixed on the command line stays fixed.
function Set-AnswersGiven {
    param($Cfg)
    $fixed = @($Cfg.Given | Where-Object { @($Cfg.FromSaved) -notcontains $_ })
    $saved = @(Get-AnswerKeys -Cfg $Cfg | Where-Object { $fixed -notcontains $_ })
    $Cfg.FromSaved = $saved
    $Cfg.Given = @($fixed) + @($saved)
}

# The answers are asked again: what only the saved answers gave is not given any more. Their
# values stay, and each question shows its value in [brackets].
function Reset-AnswersGiven {
    param($Cfg)
    $Cfg.Given = @($Cfg.Given | Where-Object { @($Cfg.FromSaved) -notcontains $_ })
    $Cfg.FromSaved = @()
}

# Saves the answers of phase 1: every setting. The cluster is saved once phase 2 has found it.
function Save-Answers {
    param($Cfg)
    $o = New-AnswersHead
    foreach ($key in @(Get-AnswerKeys -Cfg $Cfg)) { $o[$key] = $Cfg.$key }
    Write-AnswersFile -Table $o
    Set-AnswersGiven -Cfg $Cfg
}

# Saves one answer and leaves the others in the file as they are: phase 2 saves the cluster so,
# also when the questions of phase 1 were never asked.
function Save-Answer {
    param($Cfg, [string]$Key)
    $o = New-AnswersHead
    $saved = Find-SavedAnswersFile
    if ($saved) {
        $read = Read-ConfigFile -Path $saved -Saved
        if (-not $read.Error) { foreach ($k in $read.Values.Keys) { $o[$k] = $read.Values[$k] } }
    }
    $o[$Key] = $Cfg.$Key
    Write-AnswersFile -Table $o
    if ($Cfg.Given -notcontains $Key) { $Cfg.Given = @($Cfg.Given) + @($Key); $Cfg.FromSaved = @($Cfg.FromSaved) + @($Key) }
}
