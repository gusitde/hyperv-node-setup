# Tasks 10.2, 10.3 and 10.4 for real: the sums. Each is made from what task 10.1 read in this run and reads no
# server itself. Gate A places the VMs of the node that is freed first on the other nodes; gate B holds every VM
# of the old cluster against this server and the first server of the new cluster, and places each VM whole on one
# of the two; task 10.4 holds the drives of that server against Microsoft's rule for a system of one machine
# (Plan/Lines.ps1, Plan/Drives.ps1). A line that is MISSING or NOT CHECKED does not stop the step: the row of its
# task reads GAPS, and the step that depends on it judges it again before it changes anything (step 11 places
# the VMs again before it pauses; Microsoft's own checker reads the drives again in task 13.3).

# One of the three tasks, from its texts in the data file: $Lines makes its lines from the plan.
function New-PlanGateStep {
    param($Data, [scriptblock]$Lines)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @(); Make = $Lines }; Again = $true }
    $step.Ready = { param($c, $s) Get-PlanStepLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-PlanGateStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FirewallStep -Step $s }
    return (New-FlowStep @step)
}

# Task 10.2: gate A.
function New-ChapterTwoRealStep10x2 {
    param($Data)
    return (New-PlanGateStep -Data $Data -Lines { param($plan) Get-PlanGateALine -Plan $plan })
}

# Task 10.3: gate B.
function New-ChapterTwoRealStep10x3 {
    param($Data)
    return (New-PlanGateStep -Data $Data -Lines { param($plan) Get-PlanGateBLines -Plan $plan })
}

# Task 10.4: the first server alone.
function New-ChapterTwoRealStep10x4 {
    param($Data)
    return (New-PlanGateStep -Data $Data -Lines { param($plan) Get-PlanDriveLines -Plan $plan })
}

# The work of such a task: its lines, shown, and kept with the plan for the tasks after it.
function Invoke-PlanGateStep {
    param($Ctx, $Step)
    $Step.Data.Lines = @(& $Step.Data.Make $Ctx.Plan)
    $Ctx.Plan.Lines = @(@($Ctx.Plan.Lines | Where-Object { @($Step.Data.Lines | ForEach-Object { $_.Id }) -notcontains $_.Id }) + $Step.Data.Lines)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
}

# One row of the table of task 10.1.
function Get-PlanRow {
    param([string]$Read, [string]$Value)
    return [pscustomobject][ordered]@{ Read = $Read; Value = $Value }
}

# One node of the old cluster as two rows: the node (its state, its memory, its processors), and its VMs (how
# many, how many run, and what their disks hold). A node that was not read says so.
function Get-PlanNodeRows {
    param($Plan, $Node)
    $state = "$("$($Node.State)".ToLower())"
    if ("$($Node.Name)" -eq "$($Plan.Node)") { $state += ', freed first' }
    $facts = Get-DrainNodeFacts -Drain $Plan -Name "$($Node.Name)"
    if (-not $facts) { return (Get-PlanRow -Read "Node $($Node.Name)" -Value "$state; not read") }
    $running = @($facts.Vms | Where-Object { "$($_.State)" -eq 'Running' }).Count
    $held = [double]0
    foreach ($vm in @($facts.Vms | Where-Object { $null -ne $_.UsedGB })) { $held += [double]$vm.UsedGB }
    Get-PlanRow -Read "Node $($Node.Name)" -Value "$state; $($facts.FreeGB) of $($facts.TotalGB) GB of memory free; $($facts.Logical) logical processors"
    $value = "$(@($facts.Vms).Count), $running of them run; their disks hold $([math]::Round($held, 1)) GB"
    $own = @($facts.Vms | Where-Object { $_ -and (Test-PlatformVMName -Name "$($_.Name)") }).Count
    if ($own -gt 0) { $value += "; $own of Azure Local itself, left out" }
    Get-PlanRow -Read "VMs of $($Node.Name)" -Value $value
}

# This server as two rows: its memory, its processors and its VMs, and its data volume (the one that chapter 1
# moves VMs to).
function Get-PlanHereRows {
    param($Here)
    $value = "$($Here.Name): $($Here.FreeMemoryGB) GB of memory free; $($Here.Logical) logical processors, $($Here.CpuNow) virtual run; $($Here.Vms) VM(s)"
    Get-PlanRow -Read 'This server' -Value $value
    $disk = "not known: $($Here.Volume.Why)"
    if ($null -ne $Here.Volume.FreeGB) { $disk = "$($Here.Volume.Letter): with $($Here.Volume.FreeGB) GB free" }
    Get-PlanRow -Read 'Its data volume' -Value $disk
}

# What task 10.1 read, as the rows that it shows: every node, this server, and the server that starts the new
# cluster with its data drives.
function Get-PlanRows {
    param($Plan)
    $rows = @($Plan.Cluster.Nodes | ForEach-Object { Get-PlanNodeRows -Plan $Plan -Node $_ })
    $rows += @(Get-PlanHereRows -Here $Plan.Here)
    $first = $Plan.First
    if (-not "$($first.Name)") { return ($rows + @(Get-PlanRow -Read 'First server' -Value "not known: $($first.Why)")) }
    if (-not $first.Facts) { return ($rows + @(Get-PlanRow -Read 'First server' -Value "$($first.Name): not read: $($first.Why)")) }
    $value = "$($first.Name): $($first.Facts.TotalGB) GB of memory; $($first.Facts.Logical) logical processors"
    $own = @(Get-PlanNodeVmRows -Node "$($first.Name)" -Vms @($first.Facts.Vms)).Count
    if ($own -gt 0 -and -not (Test-PlanFirstIsNode -Plan $Plan)) { $value += "; $own VM(s) of its own, in the sums" }
    $rows += Get-PlanRow -Read 'First server' -Value $value
    $drives = Get-PlanDrivesText -Drives @($first.Drives)
    if ("$($first.DrivesWhy)") { $drives = "not read: $($first.DrivesWhy)" } elseif (-not $drives) { $drives = 'none' }
    $rows += Get-PlanRow -Read 'Its data drives' -Value $drives
    return $rows
}
