# Task 10.1 for real: read both sides. It asks which cluster is the old one and which of its nodes is freed first,
# and reads, as things are now: the cluster, every node that is up (memory, processors, every VM with its memory,
# its processors and what its disks hold), this server, and the server that starts the new cluster with its
# drives (Plan/Read.ps1). What it read is kept for the tasks after it in this run: every sum is made from it. It
# changes nothing, on no server. A node that could not be read is said, and the row of the task then reads GAPS.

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

# The node that is freed first: the node that this wizard paused and that is still paused, by the record of the
# cluster; else it is asked. A node of the record that is down now serves the new cluster already: it is that
# node, and $Plan.Gone says so.
function Set-PlanNode {
    param($Plan)
    $record = Read-ChapterTwoDrainRecord -Cluster "$($Plan.Cluster.Name)"
    $since = "this wizard paused it on $($record.PausedAt)"
    try { $Plan.Node = Get-DrainStanding -Cluster $Plan.Cluster -Record $record }
    catch {
        $Plan.Node = "$($record.Node)"
        $Plan.Gone = "$($record.Node) is down in $($Plan.Cluster.Name) ($since): no VM of the old cluster runs on it"
    }
    if ($Plan.Node) { Write-Line 'INFO' "$($Plan.Node) is the node that is freed first: $since."; return }
    $Plan.Node = Read-DrainNodeChoice -Cluster $Plan.Cluster -Question "Which node of $($Plan.Cluster.Name) is freed first, for the new cluster?"
}

# The server that starts the new cluster, for the sums: the node that is freed first when a server of the
# parameters carries its service tag; else server 1 of the parameters under the name that task 13.1 keeps for it.
# Returns @{ Name; Index; Plan; Via }, or @{ Name = ''; Why } when neither is known.
function Get-PlanFirstChoice {
    param($Plan, $File)
    $servers = @($File.servers | Where-Object { $_ })
    if ($servers.Count -eq 0) { return @{ Name = ''; Why = 'the parameters name no server yet (task 9.2)' } }
    $tag = "$((Get-DrainNodeFacts -Drain $Plan -Name "$($Plan.Node)").Tag)"
    for ($i = 0; $i -lt $servers.Count; $i++) {
        if ($tag -and "$($servers[$i].serviceTag)" -eq $tag) { return @{ Name = "$($Plan.Node)"; Index = $i + 1; Plan = $servers[$i]; Via = 'node' } }
    }
    $today = "$($File.prepare.namesToday.'1')"
    if ($today) { return @{ Name = $today; Index = 1; Plan = $servers[0]; Via = 'today' } }
    $why = "no server of the parameters carries the service tag of $($Plan.Node), and task 13.1 has not asked under which name "
    return @{ Name = ''; Why = "$why$($servers[0].name) is reached today" }
}

# Reads the server that starts the new cluster into the plan: the server itself, proven by its service tag (the
# node that is freed first is read already), and its data drives. What fails is kept with its reason.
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
    catch { $first.Why = Get-PlanWhy -Problem $_; return }
    try { $first.Drives = @(Get-ChapterTwoPlanDrives -Server "$($first.Name)") }
    catch { $first.DrivesWhy = Get-PlanWhy -Problem $_ }
}

# The work of task 10.1: the cluster, the node that is freed first, every node, this server and the first server.
function Invoke-PlanReadStep {
    param($Ctx, $Step)
    $ask = @{ Question = 'Which cluster is the old cluster, whose workloads move?'; Ask = 'The name of the old cluster' }
    $found = Get-DrainClusterOfChoice @ask
    $plan = @{ Cluster = $found.Cluster; Via = $found.Via; Node = ''; Gone = ''; Nodes = @{}; Problems = @{}; Here = $null; First = $null; Lines = @() }
    Set-PlanNode -Plan $plan
    Write-Line 'INFO' "$($found.Cluster.Name), its nodes and this server are read. Nothing is changed."
    foreach ($node in @($found.Cluster.Nodes | Where-Object { "$($_.State)" -ne 'Down' })) {
        try { $plan.Nodes["$($node.Name)"] = Get-ChapterTwoPlanNode -Node "$($node.Name)" }
        catch { $plan.Problems["$($node.Name)"] = Get-PlanWhy -Problem $_ }
    }
    $plan.Here = Get-ChapterTwoPlanHere
    Complete-PlanFirst -Plan $plan -File (Read-ChapterTwoParameters)
    $Step.Data.Plan = $plan
    $Ctx.Plan = $plan
    Write-Table @(Get-PlanRows -Plan $plan)
}

# Reads task 10.1 back: what was read, in figures. A node that could not be read makes the row read GAPS.
function Test-PlanReadStep {
    param($Step)
    $plan = $Step.Data.Plan
    if (-not $plan) { return (New-StepCheck -Ok $false -Bad 'the cluster was not read') }
    $vms = @(Get-PlanVmRows -Plan $plan)
    $running = @($vms | Where-Object { $_.running }).Count
    $text = "read: $(@($plan.Cluster.Nodes).Count) node(s), $($vms.Count) VM(s) ($running running), this server with $($plan.Here.Vms) VM(s)"
    $unread = @($plan.Problems.Keys | Sort-Object)
    if ($unread.Count -gt 0) { $text += "; not read: $($unread -join ', ')" }
    return (New-StepCheck -Ok $true -Good $text -Gaps:($unread.Count -gt 0))
}

# Why a task of the step that makes a sum is left out, or '': task 10.1 has not read both sides in this run.
function Get-PlanStepLeftOut {
    param($Ctx)
    if ($Ctx -and $Ctx.Plan) { return '' }
    return 'task 10.1 has not read both sides in this run: every sum is made from what it reads'
}
