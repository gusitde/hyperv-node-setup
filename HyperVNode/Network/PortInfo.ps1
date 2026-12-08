# The physical ports as they are: switch state, driver VLAN, real addresses.

# absent | ready | wrongtype | unknown (no name yet)
function Get-SwitchState {
    param($Cfg)
    if (-not $Cfg.SwitchName) { return 'unknown' }
    $sw = @(Get-VMSwitch -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq $Cfg.SwitchName }) | Select-Object -First 1
    if (-not $sw) { return 'absent' }
    if ("$($sw.SwitchType)" -ne 'External') { return 'wrongtype' }
    return 'ready'
}

# The VLAN ID set in a port's driver, with the advanced property that holds it: @{ Vlan; Keyword }.
# Drivers call it VlanID, VLanID or *VlanID; some only show it by the display name "VLAN ID".
function Get-PortVlanInfo {
    param([string]$Name)
    $props = @(Get-NetAdapterAdvancedProperty -Name $Name -ErrorAction SilentlyContinue | Where-Object {
            "$($_.RegistryKeyword)" -match '^\*?VLanID$' -or "$($_.DisplayName)" -match '^VLAN ?ID$|^VLAN Identifier$' })
    foreach ($p in $props) {
        $v = @(@($p.RegistryValue) | Where-Object { "$_" -match '^\d+$' } | ForEach-Object { [int]"$_" })
        if ($v.Count -gt 0) { return @{ Vlan = $v[0]; Keyword = "$($p.RegistryKeyword)" } }
    }
    return @{ Vlan = 0; Keyword = 'VlanID' }
}

# A real address of the host: not the self-assigned 169.254.x.x a DHCP port gets when no DHCP server
# answers (common on ports meant for VM traffic only), and not a Duplicate or Invalid one. A fixed
# address that is still Tentative (just after boot) counts.
function Test-RealAddress {
    param($Address)
    if ("$($Address.IPAddress)" -like '169.254.*') { return $false }
    return ("$($Address.AddressState)" -notin @('Duplicate', 'Invalid'))
}
