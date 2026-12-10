# The check of one setting value, one function per setting type. Test-SettingValue picks the function.
# Each takes the row of the setting ($Spec), the value as given ($Value) or as trimmed text ($Text),
# and returns @{ Ok; Value (normalized); Reason }.

# The answer for a value that is refused: the reason names the setting, then says why.
function Get-SettingRefusal {
    param($Spec, $Why)
    return @{ Ok = $false; Value = $null; Reason = "$($Spec.Key): $Why" }
}

# Type int: a whole number from Min to Max of the setting; 4.0 is taken as 4.
function Test-IntSetting {
    param($Spec, $Value, [string]$Text)
    $n = 0
    if ($Value -is [double] -and $Value -ne [math]::Floor($Value)) { return (Get-SettingRefusal -Spec $Spec -Why 'a whole number is needed') }
    if (-not [int]::TryParse(($Text -replace '\.0+$', ''), [ref]$n)) { return (Get-SettingRefusal -Spec $Spec -Why 'a whole number is needed') }
    if ($n -lt $Spec.Min -or $n -gt $Spec.Max) { return (Get-SettingRefusal -Spec $Spec -Why "between $($Spec.Min) and $($Spec.Max)") }
    return @{ Ok = $true; Value = $n; Reason = '' }
}

# Type letter: one drive letter from D to Z; V: and V:\ are taken as V.
function Test-LetterSetting {
    param($Spec, [string]$Text)
    $l = $Text.TrimEnd(':', '\')
    if ($l -notmatch '^[D-Zd-z]$') { return (Get-SettingRefusal -Spec $Spec -Why 'one letter from D to Z') }
    return @{ Ok = $true; Value = $l.ToUpperInvariant(); Reason = '' }
}

# Type target: a key of the STORAGE list (D:, Disk2, Disk0Free, Disk1Part3), returned the way the list writes it.
function Test-TargetSetting {
    param($Spec, [string]$Text)
    if ($Text -match '^([D-Zd-z]):?$') { return @{ Ok = $true; Value = ($Matches[1].ToUpperInvariant() + ':'); Reason = '' } }
    if ($Text -match '^[Dd]isk(\d+)$') { return @{ Ok = $true; Value = "Disk$([int]$Matches[1])"; Reason = '' } }
    if ($Text -match '^[Dd]isk(\d+)[Ff]ree$') { return @{ Ok = $true; Value = "Disk$([int]$Matches[1])Free"; Reason = '' } }
    if ($Text -match '^[Dd]isk(\d+)[Pp]art(\d+)$') { return @{ Ok = $true; Value = "Disk$([int]$Matches[1])Part$([int]$Matches[2])"; Reason = '' } }
    $why = "a key of the STORAGE list, like D:, Disk0Free, Disk2 or Disk1Part3; " +
        "for a 'keep X:' line leave DataTarget empty and set DriveLetter to X"
    return (Get-SettingRefusal -Spec $Spec -Why $why)
}

# Type cluster: a computer name, short or with its domain (the cluster, or one of its nodes).
function Test-ClusterSetting {
    param($Spec, [string]$Text)
    $why = 'a computer name like AZL-CL01 or azl-cl01.corp.example (letters, digits, hyphens and dots)'
    if ($Text -match '^[\d.]+$') { return (Get-SettingRefusal -Spec $Spec -Why "$why, not an address: Windows signs in to the cluster by name only") }
    if ($Text -notmatch '^[A-Za-z0-9]([A-Za-z0-9-]{0,62})(\.[A-Za-z0-9-]{1,63})*$') { return (Get-SettingRefusal -Spec $Spec -Why $why) }
    return @{ Ok = $true; Value = $Text; Reason = '' }
}

# Type text: any text of at most 300 characters.
function Test-TextSetting {
    param($Spec, [string]$Text)
    if ($Text.Length -gt 300) { return (Get-SettingRefusal -Spec $Spec -Why 'at most 300 characters') }
    return @{ Ok = $true; Value = $Text; Reason = '' }
}

# Type label: the label of a volume.
function Test-LabelSetting {
    param($Spec, [string]$Text)
    if ($Text -notmatch '^[A-Za-z0-9 _-]{1,32}$') { return (Get-SettingRefusal -Spec $Spec -Why 'letters, digits, space, _ or -, at most 32') }
    return @{ Ok = $true; Value = $Text; Reason = '' }
}

# Type cidr: an IPv4 subnet, returned as network/prefix. An empty value is allowed (any network).
function Test-CidrSetting {
    param($Spec, [string]$Text)
    if (-not $Text) { return @{ Ok = $true; Value = ''; Reason = '' } }
    $net = ConvertTo-SubnetCidr $Text
    if (-not $net) { return (Get-SettingRefusal -Spec $Spec -Why "'$Text' is not an IPv4 subnet like 10.10.50.0/24") }
    return @{ Ok = $true; Value = $net; Reason = '' }
}

# Type switchname: the name of a virtual switch.
function Test-SwitchNameSetting {
    param($Spec, [string]$Text)
    $why = 'a name of 1 to 100 characters, without \ / : * ? " < > | [ ]'
    if (-not $Text -or $Text.Length -gt 100 -or $Text -match '[\\/:*?"<>|\[\]]') { return (Get-SettingRefusal -Spec $Spec -Why $why) }
    return @{ Ok = $true; Value = $Text; Reason = '' }
}

# Type adapters: the ports of the switch, as a list or as one text (numbers split on spaces, commas
# and semicolons; names on commas). Returns the list.
function Test-AdaptersSetting {
    param($Spec, $Value)
    $list = @(@($Value) | ForEach-Object {
            $one = "$_"
            if ($one -match '^[\d\s,;]+$') { $one -split '[\s,;]+' } else { $one.Split(',') }
        } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($list.Count -eq 0) { return (Get-SettingRefusal -Spec $Spec -Why 'at least one port number or name') }
    if ($list.Count -gt $script:MaxSwitchPorts) { return (Get-SettingRefusal -Spec $Spec -Why "at most $($script:MaxSwitchPorts) ports (a team of two)") }
    return @{ Ok = $true; Value = $list; Reason = '' }
}

# Type vmname: the name of a VM.
function Test-VMNameSetting {
    param($Spec, [string]$Text)
    $why = 'letters, digits, . _ -, starting with a letter or digit, at most 63'
    if ($Text -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,62}$') { return (Get-SettingRefusal -Spec $Spec -Why $why) }
    return @{ Ok = $true; Value = $Text; Reason = '' }
}

# Type choice: one of the Choices of the setting, returned the way the table writes it. A number
# (10 from a JSON file) is read as 10.0.
function Test-ChoiceSetting {
    param($Spec, $Value, [string]$Text)
    if ($Value -is [double] -or $Value -is [decimal] -or $Value -is [int] -or $Value -is [long]) {
        $Text = [string]::Format([System.Globalization.CultureInfo]::InvariantCulture, '{0:0.0}', [double]$Value)
    }
    $Text = $Text -replace ',', '.'
    $hit = @($Spec.Choices | Where-Object { $_ -eq $Text }) | Select-Object -First 1
    if (-not $hit) { return (Get-SettingRefusal -Spec $Spec -Why ('one of ' + ($Spec.Choices -join ', '))) }
    return @{ Ok = $true; Value = $hit; Reason = '' }
}

# Type iso: the path of an installation ISO that is there (quotes around the path are taken off).
function Test-IsoSetting {
    param($Spec, [string]$Text)
    $p = ConvertTo-CleanPath $Text
    $why = Test-IsoFile $p
    if ($why) { return (Get-SettingRefusal -Spec $Spec -Why "'$p': $why") }
    return @{ Ok = $true; Value = $p; Reason = '' }
}

# Type bool: true or false, or a word for yes or no.
function Test-BoolSetting {
    param($Spec, $Value, [string]$Text)
    if ($Value -is [bool]) { return @{ Ok = $true; Value = $Value; Reason = '' } }
    if ($Text -match '^(y|yes|j|ja|true|1)$') { return @{ Ok = $true; Value = $true; Reason = '' } }
    if ($Text -match '^(n|no|nein|false|0)$') { return @{ Ok = $true; Value = $false; Reason = '' } }
    return (Get-SettingRefusal -Spec $Spec -Why 'y or n')
}

# Type computer: the name of a computer inside Windows (at most 15 letters, digits or hyphens, not
# only digits). An empty value is allowed: the name of the VM is taken then.
function Test-ComputerSetting {
    param($Spec, [string]$Text)
    if (-not $Text) { return @{ Ok = $true; Value = ''; Reason = '' } }
    $ok = ($Text -match '\A[A-Za-z0-9]([A-Za-z0-9-]{0,13}[A-Za-z0-9])?\z' -and $Text -notmatch '\A\d+\z')
    if (-not $ok) { return (Get-SettingRefusal -Spec $Spec -Why 'at most 15 letters, digits or hyphens, not only digits, no hyphen at an end') }
    return @{ Ok = $true; Value = $Text.ToUpperInvariant(); Reason = '' }
}

# Type address: dhcp, or an IPv4 address with its prefix (10.10.30.50/24), returned so.
function Test-AddressSetting {
    param($Spec, [string]$Text)
    if ($Text -match '\A(dhcp)?\z') { return @{ Ok = $true; Value = 'dhcp'; Reason = '' } }
    $why = "'$Text' is neither dhcp nor an IPv4 address with its prefix like 10.10.30.50/24"
    if ($Text -notmatch '\A(\d{1,3}(\.\d{1,3}){3})/(\d{1,2})\z') { return (Get-SettingRefusal -Spec $Spec -Why $why) }
    $ip = $Matches[1]; $prefix = [int]$Matches[3]
    if (-not (Test-Ipv4Text $ip) -or $prefix -lt 1 -or $prefix -gt 30) { return (Get-SettingRefusal -Spec $Spec -Why $why) }
    return @{ Ok = $true; Value = "$ip/$prefix"; Reason = '' }
}

# Type names: a list of names, as a list or as one text with commas (the names of Windows event logs).
# Each name has 1 to 200 characters and no control character; at most Max of the setting. Returns the list.
function Test-NamesSetting {
    param($Spec, $Value)
    $list = @(@($Value) | ForEach-Object { "$_".Split(',') } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $bad = @($list | Where-Object { $_.Length -gt 200 -or $_ -match '[\p{Cc}]' })
    if ($bad.Count -gt 0) { return (Get-SettingRefusal -Spec $Spec -Why 'a name of 1 to 200 characters without a control character') }
    if ($list.Count -gt [int]$Spec.Max) { return (Get-SettingRefusal -Spec $Spec -Why "at most $($Spec.Max) names") }
    return @{ Ok = $true; Value = $list; Reason = '' }
}

# Type iplist: IPv4 addresses with commas, at most Max of the setting, returned as one text with
# commas. An empty value is allowed.
function Test-IpListSetting {
    param($Spec, $Value)
    $list = @(@($Value) | ForEach-Object { "$_" -split '[\s,;]+' } | Where-Object { $_ })
    $bad = @($list | Where-Object { -not (Test-Ipv4Text $_) })
    if ($bad.Count -gt 0) { return (Get-SettingRefusal -Spec $Spec -Why "'$($bad[0])' is not an IPv4 address like 10.10.30.1") }
    if ($list.Count -gt [int]$Spec.Max) { return (Get-SettingRefusal -Spec $Spec -Why "at most $($Spec.Max)") }
    return @{ Ok = $true; Value = ($list -join ','); Reason = '' }
}
