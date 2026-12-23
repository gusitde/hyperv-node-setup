# The stand-in for task 18.4 of chapter 2: a cluster of one node without a storage network, whose node says which ports it has, what uses
# them, and how far its networks are. It stands on the world of task 18.3 (Extra.JoinAzure.ps1), in which AZN-02 fits the cluster
# AZL-NEW in every line. The network comes when the command is on the screen: a person of the test typed it then. No test
# reaches a real server. Fictional names only. ASCII only.

# The world. Ports: what the node says of its ports. Before: how its networks are until the command is shown. After: how they are at each look
# after that, the last one stays. Fails: by the kind of a read (Ports, Text), the reason why it fails. SaysAt: at which question the
# system says that storage goes through switches (1: at once). Looks: every look, in the order in which they came.
# The words for a state: none; ready; fails; or what the node says of the storage network, with commas (Made, State, Error).
function global:Set-HVJoinNet {
    Set-HVJoinAzure
    $global:HVJoin.Network.Intents = @($global:HVJoin.Network.Intents[0])
    $port = { param($name, $gb, [string[]]$use)
        @{ Name = $name; Kind = "Card of $gb Gbit"; Up = ($gb -gt 0); Speed = [long]$gb * 1000000000; Addresses = @(); Use = @($use | Where-Object { $_ }) } }
    $busy = 'the virtual switch VMs', 'the network compute_management of the cluster'
    $ports = @((& $port 'Port1' 10 $busy), (& $port 'Port2' 10 $busy), (& $port 'Port3' 25 @()), (& $port 'Port4' 25 @()), (& $port 'Port5' 0 @()))
    $global:HVJoinNet = @{ Ports = $ports; Before = 'none'; After = @('none', 'ready'); Fails = @{}; SaysAt = 1; Asked = 0; Seen = 0
        Looks = [System.Collections.Generic.List[string]]::new() }
}

# How many blocks the console shows.
function global:Get-HVNetBlocks {
    return @($global:HVConsole | Where-Object { $_ -match 'Set-StorageNetworkIntent' }).Count
}

# The networks as the node says them now. A storage network that is there is one for the read of task 18.1 as well.
function global:Get-HVNetState {
    $w = $global:HVJoinNet
    $now = "$($w.Before)"
    if ((Get-HVNetBlocks) -gt 0) { $now = "$(@($w.After)[[math]::Min($w.Seen, @($w.After).Count - 1)])"; $w.Seen++ }
    $w.Looks.Add($now)
    if ($now -eq 'fails') { throw 'the node did not answer' }
    $rows = @(@{ Network = 'compute_management'; On = 'azn-01'; Made = 'Completed'; State = 'Success'; Error = '' })
    if ($w.Other) { $rows = @(@{ Network = 'compute_management'; On = 'azn-01'; Made = "$($w.Other)"; State = 'Validating'; Error = '' }) }
    if ($now -eq 'none') { return @{ Names = @('compute_management'); Storage = @(); Rows = $rows } }
    if (@($global:HVJoin.Network.Intents).Count -lt 2) {
        $global:HVJoin.Network.Intents += @{ Name = 'storage'; Kinds = @('storage'); Storage = $true; Ports = @('Port3', 'Port4'); Vlans = @('711', '712') }
    }
    $says = @('Completed', 'Success', '')
    if ($now -ne 'ready') { $says = @("$now,," -split ',' | ForEach-Object { $_.Trim() }) }
    if ($now -ne 'silent') { $rows += @{ Network = 'storage'; On = 'azn-01'; Made = $says[0]; State = $says[1]; Error = $says[2] } }
    return @{ Names = @('compute_management', 'storage'); Storage = @('storage'); Rows = $rows }
}

# What the node answers to a script of the task; any other script is refused.
function global:Get-HVNetAnswer {
    param([string]$Text)
    $w = $global:HVJoinNet
    if ($Text -eq "$script:JoinNetStateRead") { return (Get-HVNetState) }
    if ($Text -eq "$script:JoinNetPortsRead") {
        if ($w.Fails.Ports) { throw "$($w.Fails.Ports)" }
        return @($w.Ports)
    }
    if ($Text -eq "$script:JoinNetBeforeRead") {
        if ($w.Fails.Text) { return "$($w.Fails.Text)" }
        return '{ "Node": "AZN-01", "Networks": [ { "IntentName": "compute_management" } ] }'
    }
    throw 'test guard: a script that the stand-in does not know was sent to the node'
}

# The mocks of that world, after those of task 18.3.
function global:Install-HVJoinNetMocks {
    Install-HVJoinAzureMocks
    Mock Get-ChapterTwoFromNode { Get-HVNetAnswer -Text "$Script" }
    Mock Get-ChapterTwoClusterSystem {
        $w = $global:HVJoinNet
        $system = $global:HVJoin.System.Clone()
        if ((Get-HVNetBlocks) -gt 0) { $w.Asked++ }
        if ($w.SaysAt -ne 1 -and $w.Asked -lt $w.SaysAt) { $system.Switchless = '' }
        return $system
    }
}

# The files that say how the networks were, by their paths.
function global:Get-HVNetFiles {
    return @([System.IO.Directory]::GetFiles((Get-HVFolder), 'HyperV-Node.networks-before-*'))
}
