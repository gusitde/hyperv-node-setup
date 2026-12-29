# Tasks 16.1 and 16.2 for real. Task 16.1 puts the cluster commands on this server when they are missing (the
# Windows feature RSAT-Clustering-PowerShell: the commands only, as task C.1 of step 5 installs them). Task 16.2 is
# the scan: it asks which cluster the VMs leave and which cluster takes them, reads both, lets the place be chosen
# on the one that takes them (a node and a workload volume), and judges every VM against that place. What it
# read is kept for the tasks after it in this run: the report and every move are made from it, and each VM is
# read again right before it moves. The scan changes nothing, on no server.

# Task 16.1, from its texts in the data file. What it changes is this server: the head of the task says so by
# itself, so the mark of the data file (which the dry run shows) is not added a second time.
function New-ChapterTwoRealStep16x1 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Changes = 'server'; Ask = "$($Data.Ask)"; Data = @{ Reads = "$($Data.Reads)" }; Again = $true }
    $step.Ready = { param($c, $s) Get-AcrossToolsLeftOut }
    $step.Action = { param($c, $s) foreach ($name in @(Get-AcrossToolsMissing)) { if (Install-ClusterTools -Feature $name) { $c.Restart = $true } } }
    $step.Check = { param($c, $s) Test-AcrossToolsStep -Ctx $c }
    return (New-FlowStep @step)
}

# The Windows features that this step lacks here, by their names: the commands of failover clustering, and those of Hyper-V, which a server
# without the Hyper-V role does not have.
function Get-AcrossToolsMissing {
    if (-not (Test-ClusterTools)) { 'RSAT-Clustering-PowerShell' }
    if (-not (Get-Command -Name Get-VM -ErrorAction SilentlyContinue)) { 'Hyper-V-PowerShell' }
}

# Why task 16.1 is left out, or '': the commands are there already, or this session cannot ask.
function Get-AcrossToolsLeftOut {
    if (@(Get-AcrossToolsMissing).Count -eq 0) { return 'the cluster commands are on this server already' }
    if (-not (Test-CanAsk)) { return 'this session cannot ask: nothing is installed in it' }
    return ''
}

# Reads task 16.1 back: Windows asked for no restart, and the commands load in this PowerShell window.
function Test-AcrossToolsStep {
    param($Ctx)
    $good = 'the cluster commands are on this server, and they load in this PowerShell window'
    $restart = 'Windows asks for a restart after the feature: restart this server, then choose step 16 again'
    if ($Ctx.Restart) { return (New-StepCheck -Ok $false -Good $good -Bad $restart) }
    if (-not (Test-ClusterTools)) { return (New-StepCheck -Ok $false -Good $good -Bad 'Get-ClusterGroup is still not found on this server') }
    if (@(Get-AcrossToolsMissing).Count -gt 0) { return (New-StepCheck -Ok $false -Good $good -Bad 'Get-VM is still not found on this server') }
    $load = Test-PrereqLoads -Module 'FailoverClusters' -Probe 'Get-ClusterGroup'
    return (New-StepCheck -Ok $load.Ok -Good $good -Bad "$($load.Why), then choose step 16 again")
}

# Task 16.2, from its texts in the data file. Its questions are its own: it asks no yes before them.
function New-ChapterTwoRealStep16x2 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Scan = $null; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-ClusterStepLeftOut }
    $step.Action = { param($c, $s) Invoke-AcrossScanStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-AcrossScanStep -Step $s }
    return (New-FlowStep @step)
}

# The place on the cluster that takes the VMs: the node, the volume, and the place as the move engine judges it.
function Set-AcrossPlace {
    param($Scan)
    $Scan.Node = Select-AcrossNode -Cluster $Scan.To
    $picked = Select-AcrossVolume -Cluster $Scan.To -Node $Scan.Node
    $Scan.Volume = $picked.Volume
    $Scan.Volumes = @($picked.All)
    $Scan.Target = Get-AcrossTarget -Scan $Scan
    $Scan.Side = Get-AcrossSide -Scan $Scan
}

# One node as a row of the table of the two clusters: its cluster and the part of that cluster in the move, its
# state, its Windows, and whether it takes part.
function Get-AcrossNodeRow {
    param($Cluster, [string]$Part, $Node)
    $takes = 'yes'
    if ("$($Node.Why)") { $takes = "no: $($Node.Why)" }
    return [pscustomobject][ordered]@{ Cluster = "$($Cluster.Name)"; 'Its part' = $Part; Node = (Get-AcrossOwn -Node $Node); State = "$($Node.State)"
        Windows = "$($Node.Facts.Os) $($Node.Facts.Build)".Trim(); 'Takes part' = $takes }
}

# The two clusters as a table: every node of the cluster that the VMs leave, then every node of the one that
# takes them.
function Get-AcrossNodeRows {
    param($Scan)
    $rows = @($Scan.From.Nodes | ForEach-Object { Get-AcrossNodeRow -Cluster $Scan.From -Part 'the VMs leave it' -Node $_ })
    return @($rows) + @($Scan.To.Nodes | ForEach-Object { Get-AcrossNodeRow -Cluster $Scan.To -Part 'it takes the VMs' -Node $_ })
}

# Throws when this server is a node of one of the two clusters. A move goes through it, and it counts as a place of its own when a VM is looked for: on
# a node each of its VMs would be found twice, so a VM that moved to it would end as failed and stay without its cluster role, and its own VMs would
# be refused as twins. A server that bears the name of a node and has no cluster service is none: it was installed anew, and the old cluster lists it still.
function Assert-AcrossNoNode {
    param($From, $To)
    $here = Get-LocalClusterState
    if ($here.State -eq 'none') { return }
    foreach ($cluster in @($From, $To)) {
        $named = @($cluster.Nodes | ForEach-Object { "$($_.Name)" }) -contains "$env:COMPUTERNAME"
        if (-not $named -and "$($here.Name)" -ne "$($cluster.Name)") { continue }
        throw ("this server is a node of $($cluster.Name), and a move goes through a server that is a node of neither cluster. Start the wizard on the " +
            'loaner, or on another server that reaches both. Nothing was changed')
    }
}

# The two clusters of a scan, asked and read. The cluster that takes the VMs must be another one than the cluster
# that they leave: inside one cluster a VM moves by the live migration of that cluster, not by this step.
function Read-AcrossSides {
    $from = Read-AcrossCluster -Question 'Which cluster do the VMs leave?' -Ask 'The name of the cluster that the VMs leave'
    $to = Read-AcrossCluster -Question 'Which cluster takes the VMs?' -Ask 'The name of the cluster that takes the VMs'
    if ("$($from.Name)" -eq "$($to.Name)") {
        throw "$($to.Name) was named twice: the cluster that takes the VMs must be another one than the cluster that they leave"
    }
    Assert-AcrossNoNode -From $from -To $to
    return @{ From = $from; To = $to; Rows = @(); Problems = @{}; Cloud = 'yes'; Node = $null; Volume = $null; Volumes = @(); Target = $null; Side = $null
        Controllers = @(); Left = @(); Doubt = ''; Hidden = @(); HiddenWhy = ''; Moved = @(); Standing = @(); RoomUnread = $false
        List = @{ Can = @(); Cannot = @(); Warn = @() }; ReadAt = (Get-Date) }
}

# The roles of the cluster that the VMs leave whose VM none of its nodes shows, kept in the scan for line X-9 (Get-ClusterHiddenVMs), or
# why they could not be read: that ends no scan.
function Read-AcrossHidden {
    param($Scan)
    $seen = @($Scan.Rows | Where-Object { $_ } | ForEach-Object { "$($_.id)" })
    try { $Scan.Hidden = @(Get-ClusterHiddenVMs -Cluster "$($Scan.From.Address)" -Seen $seen) }
    catch { $Scan.HiddenWhy = (Get-MoveErrorLine $_).TrimEnd('.') }
}

# The work of task 16.2: both clusters, the VMs of the one that they leave, the place on the one that takes them,
# and every VM judged against that place. What was read is kept for the tasks after this one.
function Invoke-AcrossScanStep {
    param($Ctx, $Step)
    $none = 'the cluster commands are not on this server, and no volume of a cluster can be read without them: task 16.1 installs them'
    if (-not (Test-ClusterTools)) { throw $none }
    $none = 'the commands of Hyper-V are not on this server, and no VM can be read without them: task 16.1 installs them'
    if (@(Get-AcrossToolsMissing).Count -gt 0) { throw $none }
    $scan = Read-AcrossSides
    Set-AcrossNames -Scan $scan
    Set-AcrossNow -Cluster $scan.From -Other $scan.To
    Set-AcrossNow -Cluster $scan.To -Other $scan.From
    Write-Line 'INFO' "$($scan.From.Name) and $($scan.To.Name) are read. Nothing is changed."
    $scan.Rows = @(Get-AcrossRows -Cluster $scan.From -Problems $scan.Problems)
    Read-AcrossHidden -Scan $scan
    $scan.Cloud = Get-AcrossCloud -Cluster $scan.From
    $scan.Controllers = @(Read-AcrossControllers)
    # what earlier runs left is said before anything else can end this task or leave the next ones out
    $scan.Left = @(Read-AcrossLeft -Scan $scan)
    Write-AcrossLeft -Scan $scan
    Confirm-AcrossLeftEnded -Scan $scan
    Set-AcrossPlace -Scan $scan
    $scan.List = Get-AcrossLists -Scan $scan -Open (Get-AcrossOpenById -Scan $scan)
    $Step.Data.Scan = $scan
    $Ctx.Across = $scan
    Write-Table @(Get-AcrossNodeRows -Scan $scan)
    $Step.Data.Lines = @(Get-AcrossLines -Scan $scan)
    Write-ChapterTwoLines -Lines $Step.Data.Lines -Warn $script:AcrossTogether
    Write-MoveLists -Can $scan.List.Can -Cannot $scan.List.Cannot -Warn $scan.List.Warn
    Write-AcrossPace -Scan $scan -Rows $scan.List.Can -Word 'can move'
}

# The lines that only say whether ALL the VMs that can move would fit there together, the room and the memory. Nobody has to move them
# all in one run: every VM is held against the room of its place on its own, in the list and again right before its move (task V.1).
$script:AcrossTogether = @('X-7', 'X-8')

# Reads task 16.2 back: what was read, in figures, and which of its lines are not OK. A line that is not OK makes
# the row read GAPS: the scan read everything it could, and the report and the move say what follows from it. So does a
# move of an earlier run that did not end, and a record of such moves that could not be read. That the VMs do not all
# fit there together is a warning, and no gap: a step whose marked VMs have all moved is done. That VMs are there and none of them
# can move as it is, is one: the step then ends without a move.
function Test-AcrossScanStep {
    param($Step)
    $scan = $Step.Data.Scan
    if (-not $scan -or -not $scan.Target) { return (New-StepCheck -Ok $false -Bad 'the two clusters and the place were not read') }
    $text = "read: $($scan.From.Name) with $(@($scan.From.Nodes).Count) node(s) and $(@($scan.Rows).Count) VM(s); $($scan.To.Name) with "
    $text += "$(@($scan.To.Nodes).Count) node(s); the place is $($scan.Node.Name), $($scan.Volume.Path); "
    $own = @($scan.List.Cannot | Where-Object { $_ -and (Test-AcrossOwnVm -Row $_.Row) }).Count
    $text += "$(@($scan.List.Can).Count) VM(s) can move, $(@($scan.List.Cannot).Count - $own) cannot as they are"
    if ($own -gt 0) { $text += ", $own stay(s) (Azure Local's own)" }
    $stuck = (@($scan.List.Can).Count -eq 0 -and @($scan.List.Cannot).Count -gt $own)
    $full = @($Step.Data.Lines | Where-Object { $_.Result -eq 'MISSING' -and $script:AcrossTogether -contains $_.Id } | ForEach-Object { "$($_.Id)" })
    if ($full.Count -gt 0) { $text += "; not all of them fit there together ($($full -join ', '))" }
    $open = @($Step.Data.Lines | Where-Object { $_.Result -ne 'OK' -and $full -notcontains $_.Id } | ForEach-Object { "$($_.Id) $($_.Result)" })
    if ($open.Count -gt 0) { $text += "; not OK: $($open -join ', ')" }
    $left = Get-AcrossLeftEnd -Scan $scan
    return (New-StepCheck -Ok $true -Good "$text$left" -Gaps:($open.Count -gt 0 -or [bool]$left -or $stuck))
}

# Why a task of the step that works from the scan is left out, or '': task 16.2 has not read both clusters in this
# run.
function Get-AcrossScanLeftOut {
    param($Ctx)
    if ($Ctx -and $Ctx.Across -and $Ctx.Across.Target) { return '' }
    return 'task 16.2 has not read both clusters in this run: the report and every move are made from what it reads'
}
