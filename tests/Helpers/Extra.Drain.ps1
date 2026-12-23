# The stand-in for step 11 of chapter 2: a cluster whose node is paused and resumed. It is a small world: nodes
# with a state and memory, VMs that are on a node, roles with an owner, a witness, volumes, storage jobs, and the VM
# placement of Azure Local. The reads answer from it, and the four changes (pause, resume, placement out and in)
# change it and are noted in HVDrain.Calls: a test counts there what was changed. The cluster is the AZL-RUN of
# Helpers/Extra.AddNode.ps1, which stands in for the directory. No test reaches a real cluster. Fictional names
# only. ASCII only.

# The wizard's own functions of steps 11 and 12 whose verb is one that S-C2DRY-8 looks for: each is read there too.
$global:HVDrainOwn = @('Invoke-DrainCheckStep', 'Invoke-DrainRecordStep', 'Invoke-DrainPauseStep', 'Invoke-DrainVerifyStep', 'Invoke-DrainResumeStep',
    'Invoke-DrainResumeOnly', 'Set-DrainPausePlan', 'Set-DrainRecordPaused', 'Set-DrainPlacementPlan', 'Set-DrainResumePlan', 'Set-DrainResumeFound',
    'Set-DrainPlacementBack', 'Set-DrainRecordMarks', 'Set-DrainNodeAndMode', 'Resolve-DrainStanding', 'Invoke-DrainPlacementStep',
    'Invoke-DrainPlacementOut', 'Invoke-DrainPlacementIn', 'Invoke-PlacementTask',
    'Invoke-ChapterTwoDrainPause', 'Invoke-ChapterTwoDrainResume', 'Invoke-ChapterTwoPlacementOut', 'Invoke-ChapterTwoPlacementIn',
    'Invoke-HandCheckStep', 'Invoke-HandServerStep', 'Invoke-HandStaysStep')

# What Drain/Placement.ps1 may call of Windows and of Microsoft's module: the two changes of the placement, in one task.
$global:HVPlacementMay = @('Invoke-Command', 'New-MocPhysicalNode', 'Remove-Item',
    'Remove-MocPhysicalNode', 'Stop-ScheduledTask', 'Unregister-ScheduledTask')
# What Server/Read.ps1 may call: the one call that runs something on another server, and how long it waits for it.
$global:HVServerMay = @('Invoke-Command', 'New-PSSessionOption')

# One VM of the world.
function global:New-HVDrainVm {
    param([string]$Name, [string]$On, [double]$MemoryGB = 8, [string]$State = 'Running')
    return @{ Name = $Name; Id = "id-$Name"; On = $On; Home = $On; State = $State; MemoryGB = $MemoryGB; Clustered = $true
        Heartbeat = 'OkApplicationsHealthy'; Ties = @() }
}

# Sets the world up afresh: AZL-RUN with two nodes that are up, RUN-N1 with two VMs (8 and 4 GB) and one service
# role, RUN-N2 with one VM and 80 GB free; a cloud witness; two volumes, healthy; no storage job; both nodes in the
# VM placement. Stuck: the VMs that a drain does not move. PauseFails: what the pause says when it fails with the
# node paused; PauseRefused: what it says when it fails and the node stays up.
# ResumeBreaksOnce: what the call of the next resume says when it breaks after the node was resumed; ResumeRefused: what
# every resume says when the cluster refuses it and the node stays paused.
# JobsAfter: the numbers of storage jobs that the reads after a resume see, one after the other. StateFailsOnce and
# PlacementInFailsOnce: what the next read of a node's state, or the next return into the VM placement, throws once.
# NoAccount: nobody types an account for the placement. PlacementOutFails: what the command that takes a node out says when
# it ends with an error after the node is out; with PlacementOutStays the node is still in. Accounts: who ran each change.
function global:Set-HVDrain {
    $global:HVDrain = @{
        Cluster = 'AZL-RUN'
        Nodes = [ordered]@{ 'RUN-N1' = @{ State = 'Up'; Drain = 'NotInitiated'; TotalGB = 160; FreeGB = 110.0 }
            'RUN-N2' = @{ State = 'Up'; Drain = 'NotInitiated'; TotalGB = 160; FreeGB = 80.0 } }
        Vms = @((New-HVDrainVm -Name 'vm-a' -On 'RUN-N1' -MemoryGB 8), (New-HVDrainVm -Name 'vm-b' -On 'RUN-N1' -MemoryGB 4),
            (New-HVDrainVm -Name 'vm-c' -On 'RUN-N2' -MemoryGB 16))
        Services = @(@{ Name = 'Cluster Group'; Kind = 'Cluster'; Owner = 'RUN-N2'; Home = 'RUN-N2' },
            @{ Name = 'Cloud Management'; Kind = 'Unknown'; Owner = 'RUN-N1'; Home = 'RUN-N1' },
            @{ Name = 'Available Storage'; Kind = 'AvailableStorage'; Owner = 'RUN-N1'; Home = 'RUN-N1' })
        Witness = @{ Kind = 'Cloud Witness'; State = 'Online' }
        Volumes = @(@{ Name = 'Infrastructure_1'; State = 'Online' }, @{ Name = 'UserStorage_1'; State = 'Online' })
        Disks = @(@{ Name = 'Infrastructure_1'; Health = 'Healthy' }, @{ Name = 'UserStorage_1'; Health = 'Healthy' })
        Jobs = 0; JobsAfter = [System.Collections.Generic.Queue[int]]::new()
        Placement = @{ Known = $true; Nodes = @('RUN-N1', 'RUN-N2') }
        Calls = [System.Collections.Generic.List[string]]::new(); Reads = [System.Collections.Generic.List[string]]::new()
        Stuck = @(); PauseFails = ''; PauseRefused = ''; Unread = @{}; PlacementFails = ''; StateFailsOnce = ''; PlacementInFailsOnce = ''
        ResumeBreaksOnce = ''; ResumeRefused = ''; NoAccount = $false; PlacementOutFails = ''; PlacementOutStays = $false; Accounts = @()
    }
}

# The cluster as a node of the world sees it.
function global:Get-HVDrainCluster {
    $w = $global:HVDrain
    $nodes = @($w.Nodes.Keys | ForEach-Object { @{ Name = "$_"; State = "$($w.Nodes[$_].State)"; Drain = "$($w.Nodes[$_].Drain)" } })
    $roles = @($w.Vms | Where-Object { $_.Clustered } | ForEach-Object { @{ Name = $_.Name; Kind = 'VirtualMachine'; Owner = $_.On; State = 'Online' } })
    $roles += @($w.Services | ForEach-Object { @{ Name = $_.Name; Kind = $_.Kind; Owner = $_.Owner; State = 'Online' } })
    $jobs = [int]$w.Jobs
    if ($w.JobsAfter.Count -gt 0) { $jobs = $w.JobsAfter.Dequeue() }
    return @{ Name = "$($w.Cluster)"; Nodes = $nodes; Roles = $roles; Witness = $w.Witness; Volumes = @($w.Volumes); Disks = @($w.Disks); Jobs = $jobs }
}

# What the cluster of the world says of one node.
function global:Get-HVDrainState {
    param([string]$Node)
    $w = $global:HVDrain
    $owns = @($w.Vms | Where-Object { $_.Clustered -and $_.On -eq $Node } | ForEach-Object { $_.Name })
    $owns += @($w.Services | Where-Object { $_.Owner -eq $Node -and $_.Kind -ne 'AvailableStorage' } | ForEach-Object { $_.Name })
    return @{ State = "$($w.Nodes[$Node].State)"; Drain = "$($w.Nodes[$Node].Drain)"; Owns = $owns }
}

# The pause of the world: the node is paused, and what is on it moves to the first other node that is up, but for
# the VMs that are stuck. With PauseFails the pause throws after it, with PauseRefused before it.
function global:Invoke-HVDrainPause {
    param([string]$Node)
    $w = $global:HVDrain
    if ($w.PauseRefused) { throw "$($w.PauseRefused)" }
    $to = @($w.Nodes.Keys | Where-Object { $_ -ne $Node -and $w.Nodes[$_].State -eq 'Up' })[0]
    $w.Nodes[$Node].State = 'Paused'
    $w.Nodes[$Node].Drain = 'Completed'
    foreach ($vm in @($w.Vms | Where-Object { $_.On -eq $Node -and $_.Clustered -and $w.Stuck -notcontains $_.Name })) { $vm.On = $to }
    foreach ($role in @($w.Services | Where-Object { $_.Owner -eq $Node -and $_.Kind -ne 'AvailableStorage' })) { $role.Owner = $to }
    if ($w.PauseFails) { $w.Nodes[$Node].Drain = 'Failed'; throw "$($w.PauseFails)" }
}

# The resume of the world: the node is up, and what the drain moved comes home; without failback nothing moves.
function global:Invoke-HVDrainResume {
    param([string]$Node, [switch]$NoFailback)
    $w = $global:HVDrain
    $w.Nodes[$Node].State = 'Up'
    $w.Nodes[$Node].Drain = 'NotInitiated'
    if ($NoFailback) { return }
    foreach ($vm in @($w.Vms | Where-Object { $_.Home -eq $Node })) { $vm.On = $Node }
    foreach ($role in @($w.Services | Where-Object { $_.Home -eq $Node })) { $role.Owner = $Node }
}

# The resume, noted as a call ("without failback" when it was asked so) and made in the world. A node that is not paused is
# not resumed: the call then fails with the words of the cluster.
function global:Add-HVDrainResume {
    param([string]$Node, [string]$Via, [switch]$NoFailback)
    $how = ''
    if ($NoFailback) { $how = ' without failback' }
    $global:HVDrain.Calls.Add("resume $Node on $Via$how")
    if ($global:HVDrain.ResumeRefused) { throw "$($global:HVDrain.ResumeRefused)" }
    if ("$($global:HVDrain.Nodes[$Node].State)" -ne 'Paused') { throw 'The cluster node is not paused.' }
    Invoke-HVDrainResume -Node $Node -NoFailback:$NoFailback
    Assert-HVDrainOnce -Key 'ResumeBreaksOnce'
}

# Throws what a test set under a key of the world (StateFailsOnce, PlacementInFailsOnce, ResumeBreaksOnce), once.
function global:Assert-HVDrainOnce {
    param([string]$Key)
    $fails = "$($global:HVDrain[$Key])"
    $global:HVDrain[$Key] = ''
    if ($fails) { throw $fails }
}

# The mocks: the reads answer from the world, the changes change it and are noted.
function global:Install-HVDrainMocks {
    Mock Get-ChapterTwoDrainCluster { $global:HVDrain.Reads.Add("cluster $Node"); return (Get-HVDrainCluster) }
    Mock Get-ChapterTwoDrainNode {
        $w = $global:HVDrain
        $w.Reads.Add("node $Node")
        if ($w.Unread[$Node]) { throw "$($w.Unread[$Node])" }
        $facts = $w.Nodes[$Node]
        return @{ Name = $Node; TotalGB = $facts.TotalGB; FreeGB = $facts.FreeGB; Vms = @($w.Vms | Where-Object { $_.On -eq $Node }) }
    }
    Mock Get-ChapterTwoDrainPlacement {
        if ($global:HVDrain.PlacementFails) { throw "$($global:HVDrain.PlacementFails)" }
        return @{ Known = [bool]$global:HVDrain.Placement.Known; Nodes = @($global:HVDrain.Placement.Nodes) }
    }
    Mock Get-ChapterTwoDrainState { Assert-HVDrainOnce -Key 'StateFailsOnce'; return (Get-HVDrainState -Node $Node) }
    Mock Invoke-ChapterTwoDrainPause { $global:HVDrain.Calls.Add("pause $Node on $Via"); Invoke-HVDrainPause -Node $Node }
    Mock Invoke-ChapterTwoDrainResume { Add-HVDrainResume -Node $Node -Via $Via -NoFailback:$NoFailback }
    Install-HVDrainPlacementMocks
}

# The mocks of the VM placement: the account that is typed, and the two changes.
function global:Install-HVDrainPlacementMocks {
    Mock Read-PlacementAccount {
        if ($global:HVDrain.NoAccount) { return $null }
        $secret = ConvertTo-SecureString -String 'Pass-word-of-the-test-1' -AsPlainText -Force
        return (New-Object System.Management.Automation.PSCredential('CORP\cluster-admin', $secret))
    }
    Mock Invoke-ChapterTwoPlacementOut {
        $w = $global:HVDrain
        $w.Accounts += "$($Account.UserName)"
        $w.Calls.Add("placement out $Node on $Via")
        if (-not $w.PlacementOutStays) { $w.Placement.Nodes = @($w.Placement.Nodes | Where-Object { $_ -ne $Node }) }
        if ($w.PlacementOutFails) { throw "$($w.PlacementOutFails)" }
        return @($global:HVDrain.Placement.Nodes)
    }
    Mock Invoke-ChapterTwoPlacementIn {
        Assert-HVDrainOnce -Key 'PlacementInFailsOnce'
        $global:HVDrain.Accounts += "$($Account.UserName)"
        $global:HVDrain.Calls.Add("placement in $Node on $Via")
        $global:HVDrain.Placement.Nodes = @($global:HVDrain.Placement.Nodes) + @($Node)
        return @($global:HVDrain.Placement.Nodes)
    }
}
