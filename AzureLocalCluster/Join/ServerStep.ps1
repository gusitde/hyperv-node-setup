# Task 18.2 for real: the server that joins. It asks which server of the parameters file joins the cluster that task 18.1 read in this
# run, opens its new system (it is proven by its service tag), reads it and a node of the cluster (Join/Read.ps1), and judges in ten
# lines whether the server fits (Join/Lines.ps1, Join/More.ps1). The task changes nothing, on no server. What it read is kept, with
# its lines, for the tasks after it in this run.

# The task, from its texts in the data file. Its questions are its own: it asks no yes before them.
function New-ChapterTwoRealStep18x2 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-JoinStepLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-JoinReadStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FirewallStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or ''. A server of the parameters joins the cluster that the parameters name, and no other: its
# name, its address and its place in Azure were planned for that one.
function Get-JoinStepLeftOut {
    param($Ctx)
    if (-not (Test-CanAsk)) { return 'this session cannot ask: the server is chosen at the console of the server' }
    $cluster = $Ctx.Cluster
    if (-not $cluster) { return 'task 18.1 has read no cluster in this run: the server is compared with that one' }
    $system = "$($cluster.System.Version)$($cluster.Problems.System)"
    if (-not $system) { return "$($cluster.Name) is no Azure Local system, and this step adds a server to such a system alone" }
    $planned = "$((Read-ChapterTwoParameters).cluster.name)"
    if (-not $planned) { return 'task 9.2 has not named the cluster and its servers yet' }
    if ($planned -ne $cluster.Name) { return "the parameters file is that of the cluster $planned, and task 18.1 read $($cluster.Name)" }
    if (@(Get-JoinServers -Cluster $cluster).Count -gt 0) { return '' }
    return "every server of the parameters is a node of $planned already: task 9.2 names a further one"
}

# The work of the task: the server that is meant, what it and the node answer, both next to each other, and the ten lines.
function Invoke-JoinReadStep {
    param($Ctx, $Step)
    $Ctx.Join = $null
    $cluster = $Ctx.Cluster
    $servers = @(Get-JoinServers -Cluster $cluster)
    $ask = @{ Question = 'Which server joins the cluster now?'; One = "One server of the parameters is no node of $($cluster.Name) yet" }
    $plan = $servers[(Read-ServerChoice -Servers $servers @ask) - 1]
    Write-Line 'INFO' "$($plan.name) is compared with $($cluster.Name), through its node $($cluster.Node). Nothing is changed."
    $join = Get-JoinFacts -Ctx $Ctx -Plan $plan
    Write-Table @(Get-JoinRows -Join $join)
    $join.Lines = @(Get-JoinLines -Join $join)
    $Step.Data.Lines = $join.Lines
    Write-ChapterTwoLines -Lines $join.Lines
    Write-JoinWarnings -Join $join
    $Ctx.Join = $join
}
