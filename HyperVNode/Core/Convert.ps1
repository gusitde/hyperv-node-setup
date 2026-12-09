# Small conversions: paths and IPv4 subnets.

function ConvertTo-CleanPath {
    param([string]$Text)
    if ($null -eq $Text) { return '' }
    return $Text.Trim().Trim('"', "'").Trim()
}

# IPv4 "a.b.c.d/n" -> "network/n", or '' when it is not a valid subnet.
function ConvertTo-SubnetCidr {
    param([string]$Text)
    if ("$Text".Trim() -notmatch '^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})/(\d{1,2})$') { return '' }
    $octets = @([int]$Matches[1], [int]$Matches[2], [int]$Matches[3], [int]$Matches[4])
    $prefix = [int]$Matches[5]
    foreach ($o in $octets) { if ($o -gt 255) { return '' } }
    if ($prefix -lt 1 -or $prefix -gt 32) { return '' }
    $ip = [uint64]$octets[0] * 16777216 + [uint64]$octets[1] * 65536 + [uint64]$octets[2] * 256 + [uint64]$octets[3]
    $block = [uint64][math]::Pow(2, 32 - $prefix)
    $net = $ip - ($ip % $block)
    $parts = @(
        ([math]::Floor($net / 16777216) % 256), ([math]::Floor($net / 65536) % 256),
        ([math]::Floor($net / 256) % 256), ($net % 256))
    return ('{0}.{1}.{2}.{3}/{4}' -f $parts[0], $parts[1], $parts[2], $parts[3], $prefix)
}

function Test-IpInSubnet {
    param([string]$Ip, [string]$Cidr)
    $net = ConvertTo-SubnetCidr $Cidr
    if (-not $net -or "$Ip" -notmatch '^\d{1,3}(\.\d{1,3}){3}$') { return $false }
    $prefix = $net.Split('/')[1]
    return ((ConvertTo-SubnetCidr ('{0}/{1}' -f $Ip, $prefix)) -eq $net)
}

function Get-ObjProp {
    param($Obj, [string[]]$Names)
    foreach ($n in $Names) {
        if ($Obj -and $Obj.PSObject.Properties[$n] -and "$($Obj.$n)" -ne '') { return $Obj.$n }
    }
    return $null
}

# The number of an enumerated property $Name of a CIM instance (HealthStatus, Usage, JobState ...).
# With Windows' Storage module loaded, its type data shows such properties of MSFT_* classes by name
# ('Healthy', 'Auto-Select', 'Completed'; seen on a real server); the number is then read from the
# instance itself. $Names maps a name to its number for an object that holds only the name.
# Returns $null when neither gives a number.
function Get-CimNumber {
    param($Object, [string]$Name, [hashtable]$Names = @{})
    $value = $null
    try { $value = $Object.CimInstanceProperties[$Name].Value } catch { $value = $null }
    if ($null -eq $value) { $value = $Object.$Name }
    $text = "$value"
    if ($text -match '^\d+$') { return [int]$text }
    if ($Names.ContainsKey($text)) { return [int]$Names[$text] }
    return $null
}
