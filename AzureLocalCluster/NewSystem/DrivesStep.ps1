# Task 14.7 for real: the data drives of the server are cleared, in its new system. A new Azure Local system takes
# only empty drives, and Microsoft's own page clears them after the install and before the registration. For a
# server that was a node of an old cluster, the drives hold its share of that cluster's storage: the task reads
# that cluster first, through another of its nodes, and clears nothing unless every volume of it is online there.
# The question names the server and is answered with its service tag. What is on the drives is gone for good.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep14x7 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'new server'; Ask = 'Clear the data drives of the server?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Targets = @(); System = ''; Said = @() }; Again = $true }
    $step.Ready = { param($c, $s) Set-NewDrivesPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-NewDrivesStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-NewDrivesStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# What the head says of the cluster that the server was a node of, as lines; none when it was a node of none. When
# nobody noted the name that the server had, the lines say that it may be the paused node. A cluster whose volumes are
# not safe on its other nodes throws: nothing is cleared.
function Get-NewDrivesOldLines {
    param($Ctx)
    $noted = "$((Read-ChapterTwoParameters).prepare.namesToday."$($Ctx.Idrac.Index)")"
    $lines = @()
    foreach ($pause in @(Get-NewDrivesPauses -Index "$($Ctx.Idrac.Index)")) {
        $old = Get-NewDrivesOldCluster -Pause $pause
        $who = "this server was the node $($old.Node) of the cluster $($old.Name), which this wizard paused"
        $said = "These drives were the share of $($old.Node) in the storage of the cluster $($old.Name)."
        if (-not $noted) {
            $who = "nobody noted the name of this server, so it may be the node $($old.Node) of the cluster $($old.Name), which this wizard paused"
            $said = "Nobody noted the name of this server: its drives may be the share of $($old.Node) in the storage of the cluster $($old.Name)."
        }
        if ($old.Bad) { throw "$who, and $($old.Bad): its drives hold what may be the last good copy. Nothing is cleared" }
        $said = "$said Read now, through another of its nodes: its $($old.Volumes) volume(s) are online there."
        $lines += @(Split-ChapterTwoText -Text "$said From here on that cluster has no copy on this server." -Width 88)
    }
    return $lines
}

# Prepares the task before its head is shown: the new system is read, and the question names what is cleared.
# Returns why the task is left out, or ''. A system that is no fresh install throws: its drives are never cleared.
function Set-NewDrivesPlan {
    param($Ctx, $Step)
    $leftOut = Get-NewSystemLeftOut -Ctx $Ctx
    if ($leftOut) { return $leftOut }
    $server = Open-ChapterTwoNewServer -Ctx $Ctx
    $read = Invoke-ChapterTwoOnNewServer -Server $server -Script $script:NewDrivesRead
    $refusals = @(Get-NewDrivesRefusals -Read $read)
    if ($refusals.Count -gt 0) { throw "$($server.Name) is no system that was just installed: $($refusals -join '; '). Its drives are not cleared" }
    $targets = @(Get-NewDrivesTargets -Read $read)
    if (@(Get-NewDrivesDirty -Disks $targets).Count -eq 0) { return "the $($targets.Count) data drive(s) of $($server.Name) are empty already" }
    $Step.Data.Targets = $targets
    $Step.Data.System = Get-NewDrivesSystemText -Read $read
    $Step.Ask = "Clear the $($targets.Count) data drive(s) of $($server.Name) (service tag $($server.Tag))? What is on them is gone for good."
    $Step.Word = "$($server.Tag)"
    $Step.Hint = "the service tag of the server ($($server.Tag))"
    $left = 'They carry nothing of a storage pool.'
    $spaces = @($read.Spaces).Count
    if (@($read.Pools).Count -gt 0) { $left = "They carry what a cluster left: the pool $($read.Pools -join ', ') with $spaces virtual disk(s)." }
    $Step.What = @($Step.What) + @($left) + @(Get-NewDrivesOldLines -Ctx $Ctx)
    $Step.Data.Rows = @(Get-NewDrivesRows -Targets $targets)
    return ''
}

# The work of the task: the drives are shown once more, and cleared by their unique ids. What Windows refused is
# kept for the read back.
function Invoke-NewDrivesStep {
    param($Ctx, $Step)
    $server = $Ctx.NewServer
    Write-Table $Step.Data.Rows
    Write-Line 'INFO' "The $(@($Step.Data.Targets).Count) data drive(s) of $($server.Name) are cleared. The disk of its system is not touched."
    $ids = [string[]]@($Step.Data.Targets | ForEach-Object { "$($_.Id)" })
    $Step.Data.Said = @(Invoke-ChapterTwoOnNewServer -Server $server -Script $script:NewDrivesClear -Arguments @(, $ids) | ForEach-Object { "$_" })
}

# What is wrong with the drives after the clearing, or '': a drive that is not read any more, a pool that is still
# there, or a partition. The numbers of the drives are named, and what Windows said when it refused.
function Get-NewDrivesLeftText {
    param([object[]]$Targets, $Read, [string]$Name, [string[]]$Said = @())
    $ids = @($Targets | ForEach-Object { "$($_.Id)" })
    $now = @($Read.Disks | Where-Object { $ids -contains "$($_.Id)" })
    $why = ''
    if (@($Said).Count -gt 0) { $why = ". Windows said: $(@($Said | Select-Object -First 2) -join '; ')" }
    $gone = @($Targets | Where-Object { @($now | ForEach-Object { "$($_.Id)" }) -notcontains "$($_.Id)" } | ForEach-Object { $_.Number })
    if ($gone.Count -gt 0) { return "$($gone.Count) data drive(s) of $Name are not read any more: disk $($gone -join ', ')$why" }
    $dirty = @(Get-NewDrivesDirty -Disks $now)
    if ($dirty.Count -eq 0) { return '' }
    $which = "disk $(@($dirty | ForEach-Object { $_.Number }) -join ', ')"
    $pools = @($dirty | ForEach-Object { "$($_.Pool)" } | Where-Object { $_ } | Select-Object -Unique)
    if ($pools.Count -gt 0) { return "the pool $($pools -join ', ') is still on the drives of $Name ($which)$why" }
    return "$($dirty.Count) data drive(s) of $Name still hold a partition: $which$why"
}

# Reads the task back: every drive of the targets is read and empty, in no pool and without a partition, and the disk
# that the system started from is as it was read before the clearing (its number, what it is, its partitions).
function Test-NewDrivesStep {
    param($Ctx, $Step)
    $server = $Ctx.NewServer
    $read = Invoke-ChapterTwoOnNewServer -Server $server -Script $script:NewDrivesRead
    $left = Get-NewDrivesLeftText -Targets $Step.Data.Targets -Read $read -Name "$($server.Name)" -Said $Step.Data.Said
    if ($left) { return (New-StepCheck -Ok $false -Bad $left) }
    $now = Get-NewDrivesSystemText -Read $read
    $was = "$($Step.Data.System)"
    if (-not $now -or $now -ne $was) {
        return (New-StepCheck -Ok $false -Bad "the disk of the system of $($server.Name) is not as it was before the clearing (before: $was; now: $now)")
    }
    $good = "$(@($Step.Data.Targets).Count) data drive(s) of $($server.Name) are empty; $($read.CanPool) drive(s) can be pooled"
    return (New-StepCheck -Ok $true -Good "$good; the disk of its system is as before")
}
