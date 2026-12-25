# Task 18.4 for real: the storage network of a cluster that was formed from one server without one. Only Microsoft's own command makes
# it, and only at the console of the node: the task reads which ports are free, asks which two carry storage, saves how the networks
# are now, and shows the command as one block (Join/Block.ps1). A person types it. From then on the task only watches, until the
# network reads Success and Completed (Join/NetWait.ps1). A network that is there already and not ready yet is watched alone: the
# command is not shown a second time while the first one may still run.

# The task, from its texts in the data file. Its ports are asked after its head, before its question.
function New-ChapterTwoRealStep18x4 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'new cluster'; Ask = 'Show the command that gives the cluster its storage network?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Net = $null; File = ''; Said = ''; Gaps = $false }; Again = $true }
    $step.Ready = { param($c, $s) Set-JoinNetPlan -Ctx $c -Step $s }
    $step.Choose = { param($c, $s) Read-JoinNetPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-JoinNetStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) New-StepCheck -Ok $true -Good "$($s.Data.Said)" -Gaps:$s.Data.Gaps }
    return (New-FlowStep @step)
}

# Prepares the task: a cluster that has a storage network needs none. That of a cluster of one node may be there and not ready yet:
# then the task asks nothing and only watches. Returns why the task is left out, or ''.
function Set-JoinNetPlan {
    param($Ctx, $Step)
    $cluster = $Ctx.Cluster
    $where = ''
    if ($cluster) { $where = Get-ClusterStorageWhere -Cluster $cluster }
    if (-not $where) { return (Get-JoinGate -Ctx $Ctx -Id '18.4' -Network) }
    $there = "$($cluster.Name) has its storage network: $where"
    if (@($cluster.Base.Nodes).Count -gt 1) { return $there }
    $state = Get-JoinNetState -Node "$($cluster.Node)"
    if (@(Get-JoinNetOpen -State $state -Names @($state.Storage)).Count -eq 0) { return $there }
    $Step.Changes = ''
    $Step.Marks = @()
    $Step.Risk = @()
    $Step.Command = 'Get-NetIntentStatus (reads only: the storage network is there, and not ready yet)'
    return ''
}

# The two VLANs of storage, from the parameters file. This task makes a storage network through switches alone.
function Get-JoinNetVlans {
    $plan = Get-FormDeployPlan
    if ($null -ne (Read-ChapterTwoParameters).network.storageThroughSwitches -and -not $plan.Switches) {
        throw ('the parameters file says that the storage ports are cabled from server to server, and this task makes a storage network ' +
            'through switches. Answer that question of task 9.2 again, or follow Microsoft''s page on adding a node')
    }
    $vlans = @($plan.Vlans | Where-Object { [int]$_ -gt 0 } | Select-Object -Unique)
    if ($vlans.Count -ne 2) { throw 'the parameters file does not name two VLANs for storage: task 9.2 asks them' }
    return $vlans
}

# The ports of the node as a table, each with what uses it.
function Write-JoinNetPorts {
    param([object[]]$Ports)
    Write-Table @($Ports | ForEach-Object {
            $used = @($_.Use) -join ', '
            if (-not $used) { $used = 'nothing: it is free' }
            if (-not $_.Up -and @($_.Use).Count -eq 0) { $used = 'nothing, and it has no link' }
            [pscustomobject][ordered]@{ Port = "$($_.Name)"; Kind = "$($_.Kind)"; Speed = (Get-FormPortSpeed -Port $_); 'Used by' = $used } })
}

# The ports that nothing uses, with a link. With fewer than two there is no way for this task: said with what can be done, and no command.
function Get-JoinNetFree {
    param([string]$Node, [object[]]$Ports)
    $free = @($Ports | Where-Object { $_.Up -and @($_.Use).Count -eq 0 })
    if ($free.Count -ge 2) { return $free }
    $text = "Storage takes two free ports with a link, and $Node has $($free.Count). A port that is in use is never proposed: what uses it would " +
        'lose its network. Cable two more ports to the switches for storage, or put a card in. To take a port from the network that carries ' +
        'management and the VMs, that network is removed and made again, which can cut the cluster off: that is work for a maintenance ' +
        'window with Microsoft Support, and this wizard does not do it.'
    Write-ChapterTwoWrapped -Status 'WARN' -Text $text
    throw "$Node has no two free ports for storage"
}

# The ports of the server that joins, as the check of the names takes them: a VLAN or the default route on a port is a use of it.
function Get-JoinNetServerPorts {
    param($Join)
    foreach ($port in @($Join.Seen.Ports)) {
        $one = $port.Clone()
        $one.Use = @()
        if ([int]$one.Vlan -gt 0) { $one.Use += "the VLAN $($one.Vlan)" }
        if ($one.Route) { $one.Use += 'the default route' }
        $one
    }
}

# What the task asks after its head: the ports of the node are read and shown, and a person names the two for storage. The server that
# joins must have both of them free as well, of the same kind and speed. Then the question names all of it.
function Read-JoinNetPlan {
    param($Ctx, $Step)
    if (-not $Step.Changes) { return '' }
    $cluster = $Ctx.Cluster
    $name = Get-JoinNodeName -Cluster $cluster
    $vlans = @(Get-JoinNetVlans)
    Write-Line 'INFO' "The ports and the networks of $name are read. Nothing is changed."
    $state = Get-JoinNetState -Node "$($cluster.Node)"
    $open = @(Get-JoinNetOpen -State $state -Names @($state.Names))
    if ($open.Count -gt 0) { throw "a network of $($cluster.Name) is not ready, and Microsoft makes no other one before it is: $($open -join '; ')" }
    $ports = @(Get-JoinNetPorts -Node "$($cluster.Node)")
    Write-JoinNetPorts -Ports $ports
    $free = @(Get-JoinNetFree -Node $name -Ports $ports)
    $taken = @($ports | Where-Object { @($free | ForEach-Object { $_.Name }) -notcontains $_.Name } | ForEach-Object { "$($_.Name)" })
    $found = @(@{ Name = $name; Address = ''; Ports = $ports },
        @{ Name = "$($Ctx.Join.Plan.name)"; Address = ''; Ports = @(Get-JoinNetServerPorts -Join $Ctx.Join) })
    $proposal = @(Get-FormStorageProposal -Found $found -Taken $taken)
    $ask = "Ports for storage, two (the first on VLAN $($vlans[0]), the second on $($vlans[1]))"
    $names = @(Read-FormPortList -Found $found -Text $ask -For 'storage' -Proposal $proposal)
    $Step.Data.Net = @{ Ports = $names; Vlans = $vlans }
    $Step.Ask = "Show the command that gives $($cluster.Name) its storage network on $($names -join ' and '), VLANs $($vlans -join ' and ')?"
    $Step.Word = "$($cluster.Name)"
    $Step.Hint = "the name of the cluster ($($cluster.Name))"
    return ''
}

# Saves how the networks are now, once in a run, and shows the command. The file is there before the first line of the command.
function Show-JoinNetCommand {
    param($Cluster, $Step)
    if (-not $Step.Data.File) { $Step.Data.File = Save-JoinNetBefore -Cluster $Cluster }
    Write-ChapterTwoWrapped -Status 'OK' -Text "How the networks are now is in $(Split-Path -Leaf $Step.Data.File), next to the script."
    $net = $Step.Data.Net
    $ports = ConvertTo-QuotedLiteral ($net.Ports -join ', ')
    Write-JoinBlock -Cluster $Cluster -Lines @("`$ports = $ports; `$vlans = '$($net.Vlans -join ', ')'",
        'Set-StorageNetworkIntent -StorageIntentAdapters $ports -Switchless $false -VlanId $vlans')
    $then = 'It works for some minutes and says what it does. The wizard types nothing there: from here on it only reads.'
    Write-ChapterTwoWrapped -Status 'INFO' -Text $then
}

# The work of the task. The networks are read once more first: somebody may have typed the command since the question.
function Invoke-JoinNetStep {
    param($Ctx, $Step)
    $cluster = $Ctx.Cluster
    $name = Get-JoinNodeName -Cluster $cluster
    if (@((Get-JoinNetState -Node "$($cluster.Node)").Storage).Count -eq 0) {
        if (-not $Step.Data.Net) { throw "$($cluster.Name) has no storage network any more: choose the step again" }
        Show-JoinNetCommand -Cluster $cluster -Step $Step
        $why = 'Answer n when it ended at once, with an error or with WRONG CLUSTER: nothing is waited for then.'
        $typed = Read-YesNo -Question "Was it typed on $name, and does it work there?" -Why $why
        $there = @((Get-JoinNetState -Node "$($cluster.Node)").Storage).Count -gt 0
        if (-not $typed -and -not $there) { throw "nobody typed the command: $($cluster.Name) has no storage network yet, and no server joins without it" }
    }
    Wait-JoinNet -Cluster $cluster
    Set-JoinNetSeen -Ctx $Ctx -Step $Step
}
