# Mocks of the virtual switch and the extra network cards. New-VMSwitch records the InterfaceDescriptions of the
# named adapters; with AllowManagementOS it makes the host's card on the switch. World flags (the host's network
# does not come back, as on a real server): NoIpBack, GwBreaks, MoveIp, MoveAllIp.
# A team of two ports is tested port by port: Set-VMNetworkAdapterTeamMapping ties the host's card to one port
# (world key TeamMapped); GwDownOnPort = 'Port2' makes the gateway not answer while the card is tied to Port2;
# TeamMapFails = $true makes the Set command throw. Both mapping commands are undone by the product: they are
# not in the list of changing commands. ASCII only.

# The addresses of a card come back on the host's new card (the card 99 on the switch), unless NoIpBack is set.
function global:Copy-HVIpsToHostCard {
    param([string[]]$Ports)
    $W = $global:HVWorld
    foreach ($n in $Ports) {
        $nic = @($W.Adapters | Where-Object { $_.Name -eq $n }) | Select-Object -First 1
        if (-not $nic) { continue }
        foreach ($ip in @($W.IPs | Where-Object { [int]$_.InterfaceIndex -eq [int]$nic.ifIndex })) {
            $W.IPs = @($W.IPs) + [pscustomobject]@{ IPAddress = $ip.IPAddress; InterfaceIndex = 99 }
        }
    }
}

# The addresses and routes of a port go away (they moved to the switch, or were lost).
function global:Remove-HVPortIps {
    param([string[]]$Ports)
    $W = $global:HVWorld
    foreach ($n in $Ports) {
        $nic = @($W.Adapters | Where-Object { $_.Name -eq $n }) | Select-Object -First 1
        if (-not $nic) { continue }
        $W.IPs = @($W.IPs | Where-Object { [int]$_.InterfaceIndex -ne [int]$nic.ifIndex })
        $W.Routes = @($W.Routes | Where-Object { [int]$_.InterfaceIndex -ne [int]$nic.ifIndex })
    }
}

# New-VMSwitch -AllowManagementOS: the host's card on the switch, and what happens to the network.
function global:Add-HVHostCard {
    param([string]$Name, [string[]]$Ports)
    $W = $global:HVWorld
    $card = New-HVNic -Name ('vEthernet (' + $Name + ')') -Index 99 -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-99' -Pnp 'ROOT\VMS_MP'
    $card.DeviceID = "HVDEV-HOST-$Name"
    $W.VirtAdapters = @($W.VirtAdapters) + $card
    $W.HostCards = @([pscustomobject]@{ Name = $Name })
    if (-not $W.NoIpBack) { Copy-HVIpsToHostCard -Ports $Ports }
    if ($W.GwBreaks) { $W.GwUp = $false }
    if ($W.MoveAllIp) { Remove-HVPortIps -Ports $Ports }
    if ($W.MoveIp) { Remove-HVPortIps -Ports @($Ports[0]) }
}

function global:Install-HVMocksSwitch {
    Mock Get-VMSwitch {
        Add-HVCall 'Get-VMSwitch'
        $W = $global:HVWorld; $cn = "$ComputerName".ToLower()
        $s = @($W.Switches)
        if ($cn -and $W.Nodes.ContainsKey($cn)) { $s = @(Get-HVNodeSwitches -Node $W.Nodes[$cn]) }
        if ($null -ne $Name) { $s = @($s | Where-Object { $_.Name -eq $Name }) }
        foreach ($x in $s) { $x }
    }
    Mock New-VMSwitch {
        Add-HVCall 'New-VMSwitch'
        $W = $global:HVWorld
        $cards = @($W.Adapters | Where-Object { @($NetAdapterName) -contains $_.Name } | ForEach-Object { $_.InterfaceDescription })
        $W.Switches = @($W.Switches) + [pscustomobject]@{ Name = $Name; SwitchType = 'External'; NetAdapterInterfaceDescriptions = $cards }
        if ($AllowManagementOS) { Add-HVHostCard -Name $Name -Ports @($NetAdapterName) }
    }
    Mock Remove-VMSwitch {
        Add-HVCall 'Remove-VMSwitch'
        $W = $global:HVWorld
        $W.Switches = @($W.Switches | Where-Object { $_.Name -ne $Name })
        $W.VirtAdapters = @($W.VirtAdapters | Where-Object { $_.Name -notlike "vEthernet ($Name)*" })
        $W.IPs = @($W.IPs | Where-Object { [int]$_.InterfaceIndex -ne 99 })
    }
}

function global:Install-HVMocksHostCards {
    Mock Add-VMNetworkAdapter { Add-HVCall 'Add-VMNetworkAdapter'; Add-HVExtraCard -Name $Name -SwitchName $SwitchName }
    Mock Set-VMNetworkAdapterTeamMapping {
        Add-HVCall 'Set-VMNetworkAdapterTeamMapping'
        if ($global:HVWorld.TeamMapFails) { throw 'The team mapping could not be set on this host card.' }
        $global:HVWorld.TeamMapped = "$PhysicalNetAdapterName"
    }
    Mock Remove-VMNetworkAdapterTeamMapping { Add-HVCall 'Remove-VMNetworkAdapterTeamMapping'; $global:HVWorld.TeamMapped = '' }
}

function global:Get-HVNodeSwitches {
    param($Node)
    return @($Node.Switches | ForEach-Object { [pscustomobject]@{ Name = $_; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @() } })
}

# Add-VMNetworkAdapter -ManagementOS: returns the new card with its DeviceId, and the world's virtual adapter
# "vEthernet (<name>)" gets the same value as its DeviceID (world flag NoExtraCard: the card does not appear).
function global:Add-HVExtraCard {
    param([string]$Name, [string]$SwitchName)
    $W = $global:HVWorld
    $W.ExtraCards = @($W.ExtraCards) + "$Name on $SwitchName"
    $id = "HVDEV-EXTRA-$Name"
    if (-not $W.NoExtraCard) {
        $index = 60 + @($W.ExtraCards).Count
        $card = New-HVNic -Name "vEthernet ($Name)" -Index $index -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-60' `
            -Pnp 'ROOT\VMS_MP' -DeviceId $id
        $W.VirtAdapters = @($W.VirtAdapters) + $card
    }
    return [pscustomobject]@{ Name = $Name; SwitchName = $SwitchName; DeviceId = $id }
}
