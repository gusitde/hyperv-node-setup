# Task 10.1 for real: read both sides. It asks which cluster is the old one and which of its nodes is freed first,
# and reads, as things are now: the cluster, every node that is up (memory, processors, every VM with its memory,
# its processors and what its disks hold), this server with its data volume, and the server that starts the new
# cluster with its drives (Plan/Read.ps1). What it read is kept for the tasks after it in this run: every sum is
# made from it. It changes nothing, on no server. A node that could not be read, or that is down, is said, and
# the row of the task then reads GAPS.

# The task, from its texts in the data file. Its questions are its own: it asks no yes before them.
function New-ChapterTwoRealStep10x1 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Plan = $null }; Again = $true }
    $step.Ready = { param($c, $s) Get-ClusterStepLeftOut }
    $step.Action = { param($c, $s) Invoke-PlanReadStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-PlanReadStep -Step $s }
    return (New-FlowStep @step)
}

# The first line of what stopped a read.
function Get-PlanWhy {
    param($Problem)
    return (("$($Problem.Exception.Message)" -split "`r?`n")[0]).Trim()
}

# The node that is freed first: the node of the record of the cluster that is still paused, whoever paused it; else it
# is asked. A node of the record that is down now serves the new cluster already: it is that node, and $Plan.Gone
# says so.
function Set-PlanNode {
    param($Plan)
    $record = Read-ChapterTwoDrainRecord -Cluster "$($Plan.Cluster.Name)"
    $since = Get-DrainPausedBy -Record $record
    try { $Plan.Node = Get-DrainStanding -Cluster $Plan.Cluster -Record $record }
    catch {
        $Plan.Node = "$($record.Node)"
        $Plan.Gone = "$($record.Node) is down in $($Plan.Cluster.Name) ($since): no VM of the old cluster runs on it"
    }
    if ($Plan.Node) { Write-ChapterTwoWrapped -Status 'INFO' -Text "$($Plan.Node) is the node that is freed first: $since."; return }
    $Plan.Node = Read-DrainNodeChoice -Cluster $Plan.Cluster -Question "Which node of $($Plan.Cluster.Name) is freed first, for the new cluster?"
}

# The server that starts the new cluster, for the sums: server 1 of the parameters, which starts it alone. It is
# the node that is freed first when that node carries the service tag of server 1; else server 1 under the name
# that task 13.1 keeps for it. Returns @{ Name; Index; Plan; Via }, or @{ Name = ''; Why; Do } when it is not known,
# or when the parameters start the new cluster with more than one server (the sums of this version are made for
# a start with one).
function Get-PlanFirstChoice {
    param($Plan, $File)
    $again = 'then run task 10.1 again.'
    $servers = @($File.servers | Where-Object { $_ })
    if ($servers.Count -eq 0) { return @{ Name = ''; Why = 'the parameters name no server yet'; Do = "Name the servers in the parameters (task 9.2); $again" } }
    $start = [int]$File.cluster.serversAtStart
    $many = "the parameters start the new cluster with $start servers, and the sums of this version are made for a start with one"
    if ($start -gt 1) { return @{ Name = ''; Why = $many; Do = "Make these sums by hand, or let the new cluster start with one server (task 9.2); $again" } }
    $facts = Get-DrainNodeFacts -Drain $Plan -Name "$($Plan.Node)"
    $node = @{ Name = "$($Plan.Node)"; Index = 1; Plan = $servers[0]; Via = 'node' }
    if ("$($facts.Tag)" -and "$($servers[0].serviceTag)" -eq "$($facts.Tag)") { return $node }
    $today = "$($File.prepare.namesToday.'1')"
    if ($today) { return @{ Name = $today; Index = 1; Plan = $servers[0]; Via = 'today' } }
    $who = "$($Plan.Node) does not carry the service tag of server 1 of the parameters"
    if (-not $facts) { $who = "$($Plan.Node) was not read" }
    $why = "$who, and task 13.1 has not asked under which name "
    $do = "Let task 13.1 ask under which name $($servers[0].name) is reached today, or name the server in the parameters (task 9.2); $again"
    return @{ Name = ''; Why = "$why$($servers[0].name) is reached today"; Do = $do }
}

# Reads the server that starts the new cluster into the plan: the server itself, proven by its service tag (the
# node that is freed first is read already), and its data drives. What fails is kept with its reason and with
# what to do.
function Complete-PlanFirst {
    param($Plan, $File)
    $first = Get-PlanFirstChoice -Plan $Plan -File $File
    $first.Facts = $null; $first.Drives = @(); $first.DrivesWhy = ''
    $Plan.First = $first
    if (-not "$($first.Name)") { return }
    try {
        $facts = Get-DrainNodeFacts -Drain $Plan -Name "$($first.Name)"
        if ($first.Via -ne 'node') { $facts = Get-ChapterTwoPlanNode -Node "$($first.Name)" -Bare }
        $other = "the session reached a server with the service tag $($facts.Tag); the parameters name $($first.Plan.serviceTag) for $($first.Plan.name)"
        if ("$($facts.Tag)" -ne "$($first.Plan.serviceTag)") { throw $other }
        $first.Facts = $facts
    }
    catch {
        $first.Why = Get-PlanWhy -Problem $_
        $first.Do = "Check that $($first.Name) is $($first.Plan.name) of the parameters and answers an administrator by that name; then run task 10.1 again."
        return
    }
    try { $first.Drives = @(Get-ChapterTwoPlanDrives -Server "$($first.Name)") }
    catch { $first.DrivesWhy = Get-PlanWhy -Problem $_ }
}

# Reads every node of the old cluster into the plan. A node that is down is not read: the node that this wizard
# paused serves the new cluster then and has no VM of the old cluster; any other node that is down is kept as a
# problem, so that no sum that would miss its VMs reads OK.
function Read-PlanNodes {
    param($Plan)
    foreach ($node in @($Plan.Cluster.Nodes)) {
        $name = "$($node.Name)"
        $down = ("$($node.State)" -eq 'Down')
        if ($down -and "$($Plan.Gone)" -and $name -eq "$($Plan.Node)") { continue }
        if ($down) { $Plan.Problems[$name] = 'it is down'; continue }
        try { $Plan.Nodes[$name] = Get-ChapterTwoPlanNode -Node $name }
        catch { $Plan.Problems[$name] = Get-PlanWhy -Problem $_ }
    }
}

# The work of task 10.1: the cluster, the node that is freed first, every node, this server and the first server.
function Invoke-PlanReadStep {
    param($Ctx, $Step)
    $ask = @{ Question = 'Which cluster is the old cluster, whose workloads move?'; Ask = 'The name of the old cluster' }
    $found = Get-DrainClusterOfChoice @ask
    $plan = @{ Cluster = $found.Cluster; Via = $found.Via; Node = ''; Gone = ''; Nodes = @{}; Problems = @{}; Here = $null; First = $null
        Lines = @(); Placed = $null }
    Set-PlanNode -Plan $plan
    Write-Line 'INFO' "$($found.Cluster.Name), its nodes and this server are read. Nothing is changed."
    Read-PlanNodes -Plan $plan
    $plan.Here = Get-ChapterTwoPlanHere
    Complete-PlanFirst -Plan $plan -File (Read-ChapterTwoParameters)
    $Step.Data.Plan = $plan
    $Ctx.Plan = $plan
    Write-Table @(Get-PlanRows -Plan $plan)
}

# Reads task 10.1 back: what was read, in figures, and which VMs of Azure Local itself are left out of the sums
# (told by their name only: the person reads them, as in the report of chapter 1).
# A node, the first server, its drives or the data volume that could not be read makes the row read GAPS.
function Test-PlanReadStep {
    param($Step)
    $plan = $Step.Data.Plan
    if (-not $plan) { return (New-StepCheck -Ok $false -Bad 'the cluster was not read') }
    $vms = @(Get-PlanVmRows -Plan $plan)
    $running = @($vms | Where-Object { $_.running }).Count
    $text = "read: $(@($plan.Cluster.Nodes).Count) node(s), $($vms.Count) VM(s) ($running running), this server with $($plan.Here.Vms) VM(s)"
    $platform = @(Get-PlanPlatformNames -Plan $plan)
    if ($platform.Count -gt 0) { $text += "; left out as VMs of Azure Local itself: $(Get-FirewallFew -Items $platform -Show 3)" }
    $unread = @($plan.Problems.Keys | Sort-Object) + @(Get-PlanUnreadParts -Plan $plan)
    if ($unread.Count -gt 0) { $text += "; not read: $($unread -join ', ')" }
    return (New-StepCheck -Ok $true -Good $text -Gaps:($unread.Count -gt 0))
}

# What task 10.1 could not read besides the nodes: the server that starts the new cluster, its drives, and the
# data volume of this server.
function Get-PlanUnreadParts {
    param($Plan)
    $parts = @()
    if (-not $Plan.First -or -not $Plan.First.Facts) { $parts += 'the first server' }
    elseif ("$($Plan.First.DrivesWhy)") { $parts += "the drives of $($Plan.First.Name)" }
    if ($null -eq $Plan.Here.Volume.FreeGB) { $parts += 'the data volume of this server' }
    return $parts
}

# Why a task of the step that makes a sum is left out, or '': task 10.1 has not read both sides in this run.
function Get-PlanStepLeftOut {
    param($Ctx)
    if ($Ctx -and $Ctx.Plan) { return '' }
    return 'task 10.1 has not read both sides in this run: every sum is made from what it reads'
}
