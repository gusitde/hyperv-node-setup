# Mocks of the network: the firewall, the cards, the addresses, the routes, the VLANs. The commands that
# change something change the world (a rule is there after New-NetFirewallRule, a name is new after
# Rename-NetAdapter, an address is there after New-NetIPAddress). ASCII only.

# Whether the gateway answers: GwUp, and not while the host's card is tied to the port named in GwDownOnPort.
function global:Test-HVGatewayUp {
    $W = $global:HVWorld
    if ($W.GwDownOnPort -and "$($W.TeamMapped)" -eq "$($W.GwDownOnPort)") { return $false }
    return [bool]$W.GwUp
}

function global:Install-HVMocksFirewall {
    Mock Get-NetFirewallRule {
        Add-HVCall 'Get-NetFirewallRule'
        if ($null -ne $InputObject) { $InputObject.Rule }
        elseif ($global:HVWorld.FwRules.ContainsKey($Name)) { $global:HVWorld.FwRules[$Name] }
    }
    Mock Enable-NetFirewallRule { Add-HVCall 'Enable-NetFirewallRule'; $global:HVWorld.FwRules[$Name] = [pscustomobject]@{ Enabled = 'True' } }
    Mock New-NetFirewallRule { Add-HVCall 'New-NetFirewallRule'; $global:HVWorld.FwRules[$Name] = [pscustomobject]@{ Enabled = 'True' } }
    Mock Get-NetFirewallPortFilter { Add-HVCall 'Get-NetFirewallPortFilter'; foreach ($x in @($global:HVWorld.PortFilters)) { $x } }
    Mock Get-NetFirewallProfile { Add-HVCall 'Get-NetFirewallProfile'; foreach ($x in @($global:HVWorld.FwProfiles)) { $x } }
    Mock Get-NetConnectionProfile { Add-HVCall 'Get-NetConnectionProfile'; foreach ($x in @($global:HVWorld.Profiles)) { $x } }
    Mock Test-NetConnection { Add-HVCall 'Test-NetConnection'; $global:HVWorld.Reach }
    Mock Test-Connection { Add-HVCall 'Test-Connection'; Test-HVGatewayUp }
}

function global:Install-HVMocksCards {
    Mock Get-NetAdapterAdvancedProperty {
        Add-HVCall 'Get-NetAdapterAdvancedProperty'
        $W = $global:HVWorld
        if ($W.AdvProps.ContainsKey("$Name")) { foreach ($x in @($W.AdvProps["$Name"])) { $x } }
        elseif ($W.Vlan.ContainsKey("$Name")) {
            [pscustomobject]@{ RegistryKeyword = $W.VlanKeyword; DisplayName = 'VLAN ID'; RegistryValue = @($W.Vlan["$Name"]) }
        }
    }
    Mock Get-NetAdapter {
        Add-HVCall 'Get-NetAdapter'
        $a = @($global:HVWorld.Adapters)
        if (-not $Physical) { $a = $a + @($global:HVWorld.VirtAdapters) }
        if ($null -ne $Name) { $a = @($a | Where-Object { $_.Name -eq $Name }) }
        foreach ($x in $a) { $x }
    }
    Mock Get-NetAdapterHardwareInfo { Add-HVCall 'Get-NetAdapterHardwareInfo'; foreach ($x in @($global:HVWorld.HwInfo)) { $x } }
    Mock Get-NetLbfoTeamMember { Add-HVCall 'Get-NetLbfoTeamMember'; foreach ($x in @($global:HVWorld.Team)) { $x } }
    Mock Rename-NetAdapter {
        Add-HVCall 'Rename-NetAdapter'
        $W = $global:HVWorld
        $W.Renames = @($W.Renames) + "$Name->$NewName"
        if ($W.RenameFail -contains $NewName) { throw "rename to $NewName refused" }
        foreach ($x in @($W.Adapters)) { if ($x.Name -eq $Name) { $x.Name = $NewName } }
    }
    Mock Set-NetAdapterAdvancedProperty { Add-HVCall 'Set-NetAdapterAdvancedProperty'; $global:HVWorld.Vlan["$Name"] = "$RegistryValue" }
}

function global:Install-HVMocksAddresses {
    Mock Get-NetIPAddress {
        Add-HVCall 'Get-NetIPAddress'
        $a = @($global:HVWorld.IPs)
        if ($null -ne $InterfaceAlias) { $a = @($a | Where-Object { $_.PSObject.Properties['Alias'] -and $_.Alias -eq $InterfaceAlias }) }
        elseif ($null -ne $InterfaceIndex) { $a = @($a | Where-Object { [int]$_.InterfaceIndex -eq [int]$InterfaceIndex }) }
        foreach ($x in $a) { $x }
    }
    Mock Get-NetIPInterface { Add-HVCall 'Get-NetIPInterface'; [pscustomobject]@{ Dhcp = $global:HVWorld.Dhcp } }
    Mock Set-NetIPInterface { Add-HVCall 'Set-NetIPInterface'; $global:HVWorld.Dhcp = 'Enabled' }
    Mock New-NetIPAddress { Add-HVCall 'New-NetIPAddress'; Add-HVIpAddress -Address $IPAddress -Index ([int]$InterfaceIndex) }
    Mock New-NetRoute {
        Add-HVCall 'New-NetRoute'
        $global:HVWorld.Routes = @($global:HVWorld.Routes) + [pscustomobject]@{ InterfaceIndex = [int]$InterfaceIndex; NextHop = $NextHop; RouteMetric = 10 }
    }
    Mock Get-DnsClientServerAddress { Add-HVCall 'Get-DnsClientServerAddress'; [pscustomobject]@{ ServerAddresses = @('10.10.50.2') } }
    Mock Set-DnsClientServerAddress { Add-HVCall 'Set-DnsClientServerAddress' }
    Mock Get-NetRoute { Add-HVCall 'Get-NetRoute'; foreach ($x in @($global:HVWorld.Routes)) { $x } }
}

# New-NetIPAddress: the address is there afterwards (world flag NewIpFails = n: the next n calls do nothing).
function global:Add-HVIpAddress {
    param([string]$Address, [int]$Index)
    $W = $global:HVWorld
    if ($W.NewIpFails -gt 0) { $W.NewIpFails--; return }
    $W.IPs = @($W.IPs) + [pscustomobject]@{ IPAddress = $Address; InterfaceIndex = $Index }
}

function global:Install-HVMocksVlan {
    Mock Set-VMNetworkAdapterVlan {
        Add-HVCall 'Set-VMNetworkAdapterVlan'
        Set-HVVlan -VMName $VMName -ManagementOS $ManagementOS -Untagged $Untagged -VlanId $VlanId
    }
    Mock Get-VMNetworkAdapterVlan {
        Add-HVCall 'Get-VMNetworkAdapterVlan'
        if ($ManagementOS) { foreach ($x in @($global:HVWorld.HostVlan)) { $x } } else { foreach ($x in @($global:HVWorld.VMVlan)) { $x } }
    }
}

# Set-VMNetworkAdapterVlan: the VLAN of the test VM's card, or of the host's card (world flag GwBreaksOnVlan:
# the gateway stops answering when the host's card gets a VLAN).
function global:Set-HVVlan {
    param($VMName, $ManagementOS, $Untagged, $VlanId)
    $W = $global:HVWorld
    $access = [pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = [int]$VlanId }
    $none = [pscustomobject]@{ OperationMode = 'Untagged'; AccessVlanId = 0 }
    if ($VMName) { $W.VMVlan = @($access) }
    elseif ($ManagementOS -and $Untagged) { $W.HostVlan = @($none) }
    elseif ($ManagementOS) { $W.HostVlan = @($access); if ($W.GwBreaksOnVlan) { $W.GwUp = $false } }
}

function global:Install-HVMocksNetwork {
    Install-HVMocksFirewall
    Install-HVMocksCards
    Install-HVMocksAddresses
    Install-HVMocksVlan
    Install-HVMocksNoReach
}

# No test reaches the network from this computer: task 7.7 tries ports, the proxy and the time servers of the plan
# from the server it runs on. A test that means those reads gives its own answers after this (Helpers/Extra.Other.ps1,
# and Extra.Firewall.ps1 for task 13.4); in any other test a try is refused, and the task reads it as NOT CHECKED.
# A test that does not load chapter 2 has none of these reads, and nothing to guard.
function global:Install-HVMocksNoReach {
    if (-not (Get-Command -Name Get-ChapterTwoReachable -CommandType Function -ErrorAction SilentlyContinue)) { return }
    Mock Get-ChapterTwoReachable { throw 'test guard: no test reaches the network' }
    Mock Get-ChapterTwoProxyState { throw 'test guard: no test reaches the network' }
    Mock Get-ChapterTwoClockOffset { $null }
}
