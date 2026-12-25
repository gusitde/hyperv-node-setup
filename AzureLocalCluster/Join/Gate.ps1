# What stops a task of step 18 that changes something. A join is for good: nothing is begun for it before runs on real servers have
# shown what the task rests on (Lab/Proofs.ps1), and nothing while a line of task 18.1 or 18.2 is open in this run.

# The ids of the lines that are not OK, as 'N-3, N-5', or ''. $Except: those that the asking task, or one after it, mends itself.
function Get-JoinOpenIds {
    param([object[]]$Lines, [string[]]$Except = @())
    $open = @($Lines | Where-Object { $_ -and "$($_.Result)" -ne 'OK' -and $Except -notcontains "$($_.Id)" })
    return (@($open | ForEach-Object { "$($_.Id)" }) -join ', ')
}

# True when the cluster is one node without a storage network: task 18.4 makes that network, so its line C-6 stops neither that task nor
# the one before it.
function Test-JoinNoStorageNetwork {
    param($Cluster)
    if ($Cluster.Problems.Network -or @($Cluster.Base.Nodes).Count -ne 1) { return $false }
    return (@($Cluster.Network.Intents | Where-Object { $_.Storage }).Count -eq 0)
}

# Why a task that changes something for the join is left out this time, or ''. $Network: the task goes on without a storage network.
function Get-JoinGate {
    param($Ctx, [string]$Id, [switch]$Network)
    $lab = Get-LabLeftOut -Id $Id
    if ($lab) { return $lab }
    if (@($Ctx.Cluster.Lines | Where-Object { $_ }).Count -eq 0) { return 'task 18.1 has judged no cluster in this run' }
    if (@($Ctx.Join.Lines | Where-Object { $_ }).Count -eq 0) { return 'task 18.2 has compared no server in this run' }
    $except = @()
    if ($Network -and (Test-JoinNoStorageNetwork -Cluster $Ctx.Cluster)) { $except = @('C-6') }
    $open = Get-JoinOpenIds -Lines (@($Ctx.Cluster.Lines) + @($Ctx.Join.Lines)) -Except $except
    if ($open) { return "nothing is begun for the join while a line of tasks 18.1 and 18.2 is open: $open" }
    return ''
}
