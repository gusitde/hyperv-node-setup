# Checks one setting value, whatever its source (question, file, command line).

function Get-SettingSpec {
    param([string]$Key)
    return ($script:Settings | Where-Object { $_.Key -eq $Key } | Select-Object -First 1)
}

function Test-IsoFile {
    param([string]$Path)
    if (-not $Path) { return 'no path was given' }
    if ($Path -match '[\p{Cc}"<>|]') { return 'the path holds a character that a Windows path cannot have (" < > | or a tab)' }
    if ([System.IO.Path]::GetExtension($Path) -ne '.iso') { return 'the file name does not end in .iso' }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return 'the file was not found, or this account cannot read it' }
    if ((Get-Item -LiteralPath $Path).Length -lt 1MB) { return 'the file is smaller than 1 MB: it is not an installation image' }
    return ''
}

# Returns @{ Ok; Value (normalized); Reason }.
function Test-SettingValue {
    param($Spec, $Value)
    $text = "$Value".Trim()
    switch ($Spec.Type) {
        'int' { return (Test-IntSetting -Spec $Spec -Value $Value -Text $text) }
        'letter' { return (Test-LetterSetting -Spec $Spec -Text $text) }
        'target' { return (Test-TargetSetting -Spec $Spec -Text $text) }
        'cluster' { return (Test-ClusterSetting -Spec $Spec -Text $text) }
        'text' { return (Test-TextSetting -Spec $Spec -Text $text) }
        'label' { return (Test-LabelSetting -Spec $Spec -Text $text) }
        'cidr' { return (Test-CidrSetting -Spec $Spec -Text $text) }
        'switchname' { return (Test-SwitchNameSetting -Spec $Spec -Text $text) }
        'adapters' { return (Test-AdaptersSetting -Spec $Spec -Value $Value) }
        'vmname' { return (Test-VMNameSetting -Spec $Spec -Text $text) }
        'choice' { return (Test-ChoiceSetting -Spec $Spec -Value $Value -Text $text) }
        'iso' { return (Test-IsoSetting -Spec $Spec -Text $text) }
        'bool' { return (Test-BoolSetting -Spec $Spec -Value $Value -Text $text) }
        'computer' { return (Test-ComputerSetting -Spec $Spec -Text $text) }
        'address' { return (Test-AddressSetting -Spec $Spec -Text $text) }
        'iplist' { return (Test-IpListSetting -Spec $Spec -Value $Value) }
        'names' { return (Test-NamesSetting -Spec $Spec -Value $Value) }
    }
    return (Get-SettingRefusal -Spec $Spec -Why "unknown type $($Spec.Type)")
}

function Format-SettingValue {
    param($Spec, $Value)
    if ($Spec.Type -eq 'bool') { if ($Value) { return 'y' } else { return 'n' } }
    if ($Spec.Key -eq 'DiskNumber' -and [int]$Value -lt 0) { return '' }
    return (@($Value) -join ', ')
}
