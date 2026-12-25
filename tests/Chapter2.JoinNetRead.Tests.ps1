# Step 18 of chapter 2, task 18.4: what its three reads give back from a node (S-ADD-43). The values have the shape that a real node gave on
# 23 December 2026: words for the states, no speed on a port without a link, and an address 169.254 there. No test reaches a server.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # What a command of the node answers. The one that is named in $script:Fails writes an error and goes on, as the real ones do: only a
    # read that asks for a stop ends there.
    function script:Get-ReadAnswer {
        param([string]$Name)
        if ($script:Fails -eq $Name) { Write-Error "$Name said no"; return }
        return $script:Node[$Name]
    }
    function script:Get-NetAdapter {
        [CmdletBinding()] param([switch]$Physical)
        Get-ReadAnswer 'Get-NetAdapter' | Where-Object { -not $Physical -or $_.InterfaceDescription -notlike 'Hyper-V*' }
    }
    function script:Get-VMNetworkAdapter { [CmdletBinding()] param([switch]$All) if ($All) { Get-ReadAnswer 'Get-VMNetworkAdapter' } }
    function script:Get-VMSwitch { [CmdletBinding()] param() Get-ReadAnswer 'Get-VMSwitch' }
    function script:Get-NetLbfoTeamMember { [CmdletBinding()] param() Get-ReadAnswer 'Get-NetLbfoTeamMember' }
    function script:Get-NetIntent { [CmdletBinding()] param() Get-ReadAnswer 'Get-NetIntent' }
    function script:Get-NetIntentStatus { [CmdletBinding()] param() Get-ReadAnswer 'Get-NetIntentStatus' }
    function script:Get-NetIPAddress { [CmdletBinding()] param() Get-ReadAnswer 'Get-NetIPAddress' }
    function script:Get-NetRoute { [CmdletBinding()] param() Get-ReadAnswer 'Get-NetRoute' }
    function script:Get-Cluster { [CmdletBinding()] param() Get-ReadAnswer 'Get-Cluster' }
    function script:Get-ClusterNetwork { [CmdletBinding()] param() Get-ReadAnswer 'Get-ClusterNetwork' }
    # The rows of a command, from texts with a bar between the values.
    function script:New-ReadRows {
        param([string[]]$Names, [string[]]$Rows)
        foreach ($row in $Rows) {
            $values = $row -split '\|'
            $one = [ordered]@{}
            for ($i = 0; $i -lt $Names.Count; $i++) { $one[$Names[$i]] = $values[$i] }
            [pscustomobject]$one
        }
    }
    # A node on which every port but two is in use, each in another way.
    function script:Set-ReadNode {
        $script:Fails = ''
        $cards = New-ReadRows 'Name', 'InterfaceDescription', 'Status', 'Speed', 'VlanID', 'LinkSpeed', 'MacAddress', 'MtuSize' @(
            'Port8|Card H|Disconnected|||0 bps|M8|1500', 'Port7|Card G|Up|25000000000|0|25 Gbps|M7|1500',
            'Port5|Card E|Up|1000000000||1 Gbps|M5|1500', 'Port4|Card D|Up|1000000000|0|1 Gbps|M4|1500', 'Port3|Card C|Up|25000000000|713|25 Gbps|M3|9014',
            'Port2|Card B|Up|10000000000|0|10 Gbps|M2|1500', 'Port1|Card A|Up|10000000000|0|10 Gbps|M1|1500',
            'Port6|Card F|Up|25000000000|20|25 Gbps|M6|1500', 'vEthernet (VMs)|Hyper-V Virtual Ethernet Adapter|Up|10000000000||10 Gbps|M9|1500')
        $networks = New-ReadRows 'IntentName', 'IsManagementIntentSet', 'IsComputeIntentSet', 'StorageVLANs' @(
            'compute_management|True|True|', 'storage|False|False|713')
        for ($i = 0; $i -lt 2; $i++) {
            $networks[$i] | Add-Member -NotePropertyName IsStorageIntentSet -NotePropertyValue ($i -eq 1)
            $networks[$i] | Add-Member -NotePropertyName NetAdapterNamesAsList -NotePropertyValue @(@('Port1', 'Port9'), @('Port3'))[$i]
        }
        $script:Node = @{ 'Get-NetAdapter' = $cards; 'Get-NetIntent' = $networks; 'Get-Cluster' = [pscustomobject]@{ Name = 'AZL-NEW' }
            'Get-VMSwitch' = [pscustomobject]@{ Name = 'VMs'; SwitchType = 'External'; EmbeddedTeamingEnabled = $true; AllowManagementOS = $true
                NetAdapterInterfaceDescriptions = @('Card Z', 'Card A') }
            'Get-NetLbfoTeamMember' = New-ReadRows 'Name', 'Team' 'Port2|Team1'
            'Get-NetIntentStatus' = New-ReadRows 'IntentName', 'Host', 'ProvisioningStatus', 'ConfigurationStatus', 'Error' @(
                'compute_management|azn-01|Completed|Success|', 'storage|azn-01|Completed|Failed|AdapterBindingConflict')
            'Get-NetIPAddress' = New-ReadRows 'InterfaceAlias', 'IPAddress', 'PrefixLength', 'PrefixOrigin' @('Port8|169.254.60.82|16|WellKnown',
                'Port7|fe80::31a2:4d9:2e1:8f47%11|64|WellKnown', 'Port4|10.10.50.12|24|Manual', 'Port3|10.71.1.188|24|Dhcp',
                'vEthernet (VMs)|10.10.50.11|24|Manual')
            'Get-NetRoute' = New-ReadRows 'DestinationPrefix', 'NextHop', 'InterfaceAlias', 'RouteMetric' @('ff00::/8|::|Port7|256',
                'fe80::/64|::|Port7|256', '224.0.0.0/4|0.0.0.0|Port7|256', '255.255.255.255/32|0.0.0.0|Port7|256', '169.254.0.0/16|0.0.0.0|Port8|256',
                '10.10.50.0/24|0.0.0.0|Port4|256', '10.10.90.0/24|10.10.50.1|Port5|1', '0.0.0.0/0|10.10.50.1|vEthernet (VMs)|256')
            'Get-ClusterNetwork' = New-ReadRows 'Name', 'Address', 'AddressMask', 'Role', 'State' @(
                'Cluster Network 1|10.10.50.0|255.255.255.0|ClusterAndClient|Up')
            'Get-VMNetworkAdapter' = New-ReadRows 'VMName', 'Name', 'SwitchName', 'MacAddress' '|vManagement|VMs|M9', 'APP-VM-01|Network Adapter|VMs|MA' }
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Step 18, task 18.4: what the reads give back from a node' {
    BeforeEach {
        Set-ReadNode
        $ErrorActionPreference = 'Continue'
    }

    # Given a node whose ports are in use in six ways, and two that hold only what Windows gives every port by itself; When the ports are read
    # there; Then each use is named, and those two have none; So that no port is offered for storage that something needs, also when it
    # holds no address, and a free one is not refused; As measured by the ports in their order, each with its link, speed and use.
    It 'S-ADD-43: every use of a port is named, and what Windows gives a port by itself is none' {
        $ports = @(& $script:JoinNetPortsRead)
        @($ports | ForEach-Object { "$($_.Name)|$($_.Up)|$($_.Use -join ', ')" }) | Should -Be @(
            'Port1|True|the virtual switch VMs, the network compute_management of the cluster', 'Port2|True|the team Team1',
            'Port3|True|the network storage of the cluster, the address 10.71.1.188, the VLAN 713', 'Port4|True|the address 10.10.50.12',
            'Port5|True|a route to 10.10.90.0/24', 'Port6|True|the VLAN 20', 'Port7|True|', 'Port8|False|')
        @($ports | ForEach-Object { "$($_.Kind) $($_.Speed) $($_.Addresses -join ' ')".Trim() }) | Should -Be @('Card A 10000000000', 'Card B 10000000000',
            'Card C 25000000000 10.71.1.188', 'Card D 1000000000 10.10.50.12', 'Card E 1000000000', 'Card F 25000000000', 'Card G 25000000000', 'Card H 0')
        Mock Get-Command { } -ParameterFilter { $Name -eq 'Get-NetLbfoTeamMember' }
        $script:Fails = 'Get-NetLbfoTeamMember'
        @(@(& $script:JoinNetPortsRead)[1].Use).Count | Should -Be 0 -Because 'a system without the command for teams has no team'
    }

    # Given a node with two networks, one of them for storage and in an error; When its networks are read; Then their names, the one for storage,
    # and a row for each with its two states and the words of the error come back; So that the wait ends at the right word and says what
    # is wrong; As measured by the answer.
    It 'S-ADD-43: the states of the networks come back as words, and the one for storage is told apart' {
        $state = & $script:JoinNetStateRead
        $state.Names | Should -Be @('compute_management', 'storage')
        $state.Storage | Should -Be @('storage')
        @($state.Rows | ForEach-Object { "$($_.Network) $($_.On) $($_.Made) $($_.State) $($_.Error)".Trim() }) |
            Should -Be @('compute_management azn-01 Completed Success', 'storage azn-01 Completed Failed AdapterBindingConflict')
        $script:Node['Get-NetIntent'] = @()
        $script:Node['Get-NetIntentStatus'] = @()
        $none = & $script:JoinNetStateRead
        "$(@($none.Names).Count) $(@($none.Storage).Count) $(@($none.Rows).Count)" | Should -Be '0 0 0'
    }

    # Given the same node; When the text for the file is made; Then it holds the networks with their states, the virtual switch, every port, address and
    # route, the networks of the cluster and the ports of the VMs, each value as a word; So that a person can set back by hand what the
    # command changed; As measured by the text, read as JSON.
    It 'S-ADD-43: the file holds everything that the command can change, as words' {
        $all = ConvertFrom-Json -InputObject (& $script:JoinNetBeforeRead)
        "$($all.Node) $($all.Cluster)" | Should -Be "$env:COMPUTERNAME AZL-NEW"
        "$($all.At)" | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d UTC$'
        "$($all.Networks[0].NetAdapterNamesAsList); $($all.Networks[1].IsStorageIntentSet) $($all.Networks[1].StorageVLANs)" |
            Should -Be 'Port1, Port9; True 713'
        "$($all.States[1].Host) $($all.States[1].ConfigurationStatus) $($all.States[1].Error)" | Should -Be 'azn-01 Failed AdapterBindingConflict'
        "$($all.VirtualSwitches[0].Name) $($all.VirtualSwitches[0].NetAdapterInterfaceDescriptions)" | Should -Be 'VMs Card Z, Card A'
        "$(@($all.Ports).Count) $($all.Ports[0].Name) $($all.Ports[4].VlanID) $($all.Ports[4].MtuSize)" | Should -Be '9 Port8 713 9014'
        "$(@($all.Addresses).Count) $($all.Addresses[2].InterfaceAlias) $($all.Addresses[2].IPAddress) $($all.Addresses[2].PrefixLength)" |
            Should -Be '5 Port4 10.10.50.12 24'
        "$(@($all.Routes).Count) $($all.Routes[7].DestinationPrefix) $($all.Routes[7].NextHop)" | Should -Be '8 0.0.0.0/0 10.10.50.1'
        "$($all.ClusterNetworks[0].Name) $($all.ClusterNetworks[0].Role)" | Should -Be 'Cluster Network 1 ClusterAndClient'
        "$(@($all.VmPorts).Count) $($all.VmPorts[1].VMName) $($all.VmPorts[1].SwitchName)" | Should -Be '2 APP-VM-01 VMs'
    }

    # Given a node on which one of the commands of a read fails; When that read runs; Then it ends with that error; So that a port whose use could not be
    # read is never offered as a free one, and a file with a gap is never taken for a whole one; As measured by the error, for every
    # command of the three reads.
    It 'S-ADD-43: a command that fails ends the read: <Read>, <Command>' -ForEach @(
        foreach ($name in 'Get-NetAdapter', 'Get-VMSwitch', 'Get-NetLbfoTeamMember', 'Get-NetIntent', 'Get-NetIPAddress', 'Get-NetRoute') {
            @{ Read = 'JoinNetPortsRead'; Command = $name }
        }
        foreach ($name in 'Get-NetIntent', 'Get-NetIntentStatus') { @{ Read = 'JoinNetStateRead'; Command = $name } }
        foreach ($name in 'Get-Cluster', 'Get-NetIntent', 'Get-NetIntentStatus', 'Get-VMSwitch', 'Get-NetAdapter', 'Get-NetIPAddress', 'Get-NetRoute',
            'Get-ClusterNetwork', 'Get-VMNetworkAdapter') { @{ Read = 'JoinNetBeforeRead'; Command = $name } }) {
        $script:Fails = $Command
        $script = Get-Variable -Name $Read -Scope Script -ValueOnly
        { & $script } | Should -Throw "*$Command said no*"
    }
}
