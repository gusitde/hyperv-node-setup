# The stand-in for step 10 of chapter 2: what the sums need on top of the cluster of step 11 (Helpers/Extra.Drain.ps1):
# the service tag and the logical processors of each node, the processors of each VM and what its disks hold, this
# server, other servers that a session reaches, and the data drives of a server. The three reads of step 10 answer
# from it. The runs of the tasks and their lines are here too, for both files of tests of step 10. No test reaches a
# real cluster. Fictional names only. ASCII only.

# One data drive of the world: its size as its maker writes it, in GB (1000 bytes for a kilobyte).
function global:New-HVPlanDrive {
    param([string]$Kind = 'SSD', [string]$Bus = 'SAS', [double]$GB = 1600)
    return @{ Name = "Example $Kind"; Kind = $Kind; Bus = $Bus; Bytes = [int64]($GB * 1e9) }
}

# Sets the world up afresh, on the cluster of Set-HVDrain: RUN-N1 carries the service tag of server 1 of the
# parameters (ABC1231) and has four SSD of 1.6 TB; both nodes have 64 logical processors; the VMs vm-a, vm-b and
# vm-c have 4, 2 and 8 virtual processors and disks that hold 100, 50 and 200 GB; this server (LOANER) has 100 GB
# of memory free, 32 logical processors, 6 virtual processors that run, 2 VMs and 900 GB free on D:.
function global:Set-HVPlan {
    $global:HVPlan = @{
        Tags = @{ 'RUN-N1' = 'ABC1231'; 'RUN-N2' = 'ABC1239' }
        Logical = @{ 'RUN-N1' = 64; 'RUN-N2' = 64 }
        Vms = @{ 'vm-a' = @{ Processors = 4; UsedGB = 100.0 }; 'vm-b' = @{ Processors = 2; UsedGB = 50.0 }; 'vm-c' = @{ Processors = 8; UsedGB = 200.0 } }
        Here = @{ Name = 'LOANER'; FreeMemoryGB = 100.0; CpuNow = 6; Vms = 2; Logical = 32; Volume = @{ Letter = 'D'; FreeGB = 900.0 } }
        Servers = @{}
        Drives = @{ 'RUN-N1' = @(1..4 | ForEach-Object { New-HVPlanDrive }) }
        Unread = @{}; DrivesFail = @{}
        Reads = [System.Collections.Generic.List[string]]::new()
    }
}

# One VM of the cluster as a node of the world names it for the sums.
function global:Get-HVPlanVm {
    param($Vm)
    $more = $global:HVPlan.Vms["$($Vm.Name)"]
    $held = [double]$Vm.MemoryGB
    if ("$($Vm.State)" -ne 'Running') { $held = 0.0 }
    return @{ Name = "$($Vm.Name)"; Id = "$($Vm.Id)"; State = "$($Vm.State)"; Clustered = [bool]$Vm.Clustered; MemoryGB = $held
        StartupGB = [double]$Vm.MemoryGB; Dynamic = $false; Processors = [int]$more.Processors; UsedGB = $more.UsedGB; DiskWhy = "$($more.DiskWhy)" }
}

# A node of the cluster, or another server of the world, as the read of step 10 names it.
function global:Get-HVPlanNode {
    param([string]$Node, [bool]$Bare = $false)
    $p = $global:HVPlan
    $w = $global:HVDrain
    $p.Reads.Add(("node $Node" + @('', ' bare')[[int]$Bare]))
    if ($p.Unread[$Node]) { throw "$($p.Unread[$Node])" }
    if ($p.Servers.ContainsKey($Node)) { return $p.Servers[$Node] }
    if (-not $w.Nodes.Contains($Node)) { throw "Connecting to remote server $Node failed: WinRM cannot complete the operation." }
    $vms = @($w.Vms | Where-Object { $_.On -eq $Node } | ForEach-Object { Get-HVPlanVm -Vm $_ })
    return @{ Name = $Node; Tag = "$($p.Tags[$Node])"; TotalGB = $w.Nodes[$Node].TotalGB; FreeGB = $w.Nodes[$Node].FreeGB
        Logical = [int]$p.Logical[$Node]; Vms = $vms }
}

# The mocks: the three reads of step 10 answer from the world.
function global:Install-HVPlanMocks {
    Mock Get-ChapterTwoPlanNode { return (Get-HVPlanNode -Node $Node -Bare ([bool]$Bare)) }
    Mock Get-ChapterTwoPlanHere { return $global:HVPlan.Here }
    Mock Get-ChapterTwoPlanDrives {
        $global:HVPlan.Reads.Add("drives $Server")
        if ($global:HVPlan.DrivesFail[$Server]) { throw "$($global:HVPlan.DrivesFail[$Server])" }
        return @($global:HVPlan.Drives[$Server])
    }
}

# Tasks 10.1 to 10.4 (or the tasks $Ids) with the answers of the person: by default the second cluster of the list,
# and its first node. The context of the run is kept in $global:HVPlanCtx.
function global:Invoke-HVPlanRun {
    param([string[]]$Answers = @('2', '1'), [string[]]$Ids = @('10.1', '10.2', '10.3', '10.4'))
    Set-HVAnswers $Answers
    $data = @((Get-ChapterTwoEntry -Key 10).Tasks | Where-Object { $Ids -contains "$($_.Id)" })
    $global:HVPlanCtx = @{ Exit = $null; Restart = $false }
    return (Invoke-ChapterTwoSteps -Steps @($data | ForEach-Object { New-ChapterTwoFlowStep -Data $_ }) -Ctx $global:HVPlanCtx)
}

# The lines of the last run, by their id.
function global:Get-HVPlanLines {
    $lines = @{}
    foreach ($line in @($global:HVPlanCtx.Plan.Lines)) { $lines["$($line.Id)"] = $line }
    return $lines
}

# One disk as the storage of a server names it, for the reader of the drives: its number, its serial number, its
# unique id, its bus, what it says it is, and its size in GB as its maker writes it.
function global:New-HVPlanPhysical {
    param([string]$Id, [string]$Serial, [string]$Unique, [string]$Bus, [string]$Media, [double]$GB)
    return [pscustomobject]@{ DeviceId = $Id; SerialNumber = $Serial; UniqueId = $Unique; BusType = $Bus; MediaType = $Media
        Size = [int64]($GB * 1e9); FriendlyName = "Drive $Id" }
}

# One VM as Hyper-V names it, for the reader of a node: its state, its memory in GB (assigned now and at its
# start), whether that memory is dynamic, and its virtual processors.
function global:New-HVPlanHyperVm {
    param([string]$Name, [string]$State, [double]$NowGB, [double]$StartGB, [bool]$Dynamic, [int]$Cpu)
    return [pscustomobject]@{ Name = $Name; VMId = "id-$Name"; State = $State; IsClustered = $true; MemoryAssigned = $NowGB * 1GB
        MemoryStartup = $StartGB * 1GB; DynamicMemoryEnabled = $Dynamic; ProcessorCount = $Cpu }
}

# A server that is no node of the old cluster, reached under the name OLD-N1, as server 1 of the parameters.
function global:Set-HVPlanOtherServer {
    param([string]$Tag = 'ABC1231', [object[]]$Drives = @(1..4 | ForEach-Object { New-HVPlanDrive }))
    $global:HVPlan.Tags['RUN-N1'] = 'ABC1238'
    $global:HVPlan.Servers['OLD-N1'] = @{ Name = 'OLD-N1'; Tag = $Tag; TotalGB = 256; FreeGB = 250.0; Logical = 72; Vms = @() }
    $global:HVPlan.Drives['OLD-N1'] = @($Drives)
    Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1' } } })
}
