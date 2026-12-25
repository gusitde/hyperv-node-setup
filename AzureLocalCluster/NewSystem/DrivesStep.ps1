# Task 14.7 for real: the data drives of the server are cleared, in its new system. A new Azure Local system takes
# only empty drives, and Microsoft's own page clears them after the install and before the registration. For a
# server that was a node of an old cluster, the drives hold its share of that cluster's storage: the task reads
# that cluster first, through another of its nodes, and clears nothing unless every volume of it is online there. For a
# server that step 17 released, the old volumes were given up: the guard (Guard/Guard.ps1) says whether it may be cleared.
# The question names the server, stands under the table of the drives, and is answered with the service tag. It can
# stand open for long: after the yes everything is read again. What is on the drives is gone for good.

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
# not safe on its other nodes throws: nothing is cleared. For a server that step 17 released ($Guard: what the guard said of
# it) the old cluster is not asked: its volumes were given up with the release.
function Get-NewDrivesOldLines {
    param($Ctx, $Guard)
    if ($Guard.Released) { return 'Step 17 released this server: what these drives hold of the old cluster is given up.' }
    # the number of the server and the names belong to one state of the file: no other window changes the list in between
    $known = Invoke-ChapterTwoAlone {
        $number = Get-IdracServerNumber -Ctx $Ctx
        @{ Name = "$((Read-ChapterTwoParameters).prepare.namesToday."$number")"; Pauses = @(Get-NewDrivesPauses -Index $number) }
    }
    $lines = @()
    foreach ($pause in @($known.Pauses)) {
        $old = Get-NewDrivesOldCluster -Pause $pause
        $held = "the node $($old.Node) of the cluster $($old.Name) ($(Get-DrainPausedBy -Record $pause))"
        $who = "this server was $held"
        $said = "These drives were the share of $($old.Node) in the storage of the cluster $($old.Name)."
        if (-not $known.Name) {
            $who = "nobody noted the name of this server, so it may be $held"
            $said = "Nobody noted the name of this server: its drives may be the share of $($old.Node) in the storage of the cluster $($old.Name)."
        }
        if ($old.Bad) { throw "$who, and $($old.Bad): its drives hold what may be the last good copy. Nothing is cleared" }
        $said = "$said Read now, through another of its nodes: its $($old.Volumes) volume(s) are online there."
        $lines += @(Split-ChapterTwoText -Text "$said From here on that cluster has no copy on this server." -Width 88)
    }
    return $lines
}

# Reads the new system, and throws when its drives may not be cleared: it is no fresh install, or the read does not add
# up. Returns the read with its targets: @{ Read; Targets }.
function Read-NewDrivesSafe {
    param($Server)
    $read = Invoke-ChapterTwoOnNewServer -Server $Server -Script $script:NewDrivesRead
    $refusals = @(Get-NewDrivesRefusals -Read $read)
    if ($refusals.Count -gt 0) { throw "$($Server.Name) is no system that was just installed: $($refusals -join '; '). Its drives are not cleared" }
    $targets = @(Get-NewDrivesTargets -Read $read)
    $doubt = Get-NewDrivesDoubt -Read $read -Targets $targets
    if ($doubt) { throw "$doubt. No drive of $($Server.Name) is cleared" }
    return @{ Read = $read; Targets = $targets }
}

# What the head says before the question, as lines: what a cluster left on the drives, the table of the drives that are
# cleared, and what lies on other disks and stays.
function Get-NewDrivesHeadLines {
    param($Read, [object[]]$Targets)
    $data = @($Targets | ForEach-Object { [int]$_.Number })
    $pools = @($Read.Pools | Where-Object { @($_.Numbers | Where-Object { $data -contains [int]$_ }).Count -gt 0 } | ForEach-Object { "$($_.Name)" })
    $spaces = "with $(@($Read.Spaces).Count) virtual disk(s)"
    if ("$($Read.SpacesUnread)") { $spaces = 'and its virtual disks, which could not be read' }
    $lines = @('They carry nothing of a storage pool.')
    if ($pools.Count -gt 0) { $lines = @("They carry what a cluster left: the pool $($pools -join ', ') $spaces.") }
    $table = (Get-NewDrivesRows -Targets $Targets | Format-Table -Property * -AutoSize | Out-String -Width 90) -split "`r?`n"
    $lines += @('These drives are cleared:') + @($table | Where-Object { "$_".Trim() })
    foreach ($pool in @($Read.Pools | Where-Object { $pools -notcontains "$($_.Name)" })) {
        $lines += "The pool $($pool.Name) lies on disk $(@($pool.Numbers) -join ', ') alone, which this task never clears: it stays."
    }
    $far = @($Read.Disks | Where-Object { -not $_.System -and "$($_.Bus)" -in 'iSCSI', 'Fibre Channel' } | ForEach-Object { "$($_.Number) ($($_.Bus))" })
    if ($far.Count -gt 0) { $lines += "Another system lends disk $($far -join ', ') to this server: it is not touched." }
    return $lines
}

# Prepares the task before its head is shown: the new system is read, and the head and the question name what is
# cleared. Returns why the task is left out, or '': no data drive shows, or all of them are empty. A server that the guard
# refuses, a system that is no fresh install, or a read that does not add up, throws: its drives are not cleared.
function Set-NewDrivesPlan {
    param($Ctx, $Step)
    $leftOut = Get-NewSystemLeftOut -Ctx $Ctx
    if ($leftOut) { return $leftOut }
    $guard = Assert-ServerGuard -Ctx $Ctx
    $server = Open-ChapterTwoNewServer -Ctx $Ctx
    $safe = Read-NewDrivesSafe -Server $server
    $read = $safe.Read
    $targets = @($safe.Targets)
    $buses = $script:NewDrivesBuses -join ', '
    if ($targets.Count -eq 0) { return "no data drive of $($server.Name) shows: this task clears drives on $buses alone" }
    if (@(Get-NewDrivesDirty -Disks $targets).Count -eq 0) {
        Save-GuardState -Ctx $Ctx -State 'cleared'
        return "the $($targets.Count) data drive(s) of $($server.Name) are empty already"
    }
    $Step.Data.Targets = $targets
    $Step.Data.System = Get-NewDrivesSystemText -Read $read
    $Step.Ask = "Clear the $($targets.Count) data drive(s) of $($server.Name) (service tag $($server.Tag))? What is on them is gone for good."
    $Step.Word = "$($server.Tag)"
    $Step.Hint = "the service tag of the server ($($server.Tag))"
    $Step.Command = "$($Step.Command)" -replace '\(on [^,]+,', "(on $($server.Name),"
    $Step.What = @($Step.What) + @(Get-NewDrivesOldLines -Ctx $Ctx -Guard $guard) + @(Get-NewDrivesHeadLines -Read $read -Targets $targets)
    return ''
}

# After the yes, before anything is cleared: the server and the old cluster of its drives are read again, and the guard is
# asked again, for the question can stand open for hours. A server that joined a cluster meanwhile, a volume of the old cluster that is not
# online any more, or a drive of the table that is no data drive now throws, and nothing is cleared.
function Assert-NewDrivesStill {
    param($Ctx, $Step)
    $name = "$($Ctx.NewServer.Name)"
    $ids = @((Read-NewDrivesSafe -Server $Ctx.NewServer).Targets | ForEach-Object { "$($_.Id)" })
    $lost = @($Step.Data.Targets | Where-Object { $ids -notcontains "$($_.Id)" } | ForEach-Object { $_.Number })
    if ($lost.Count -gt 0) { throw "disk $($lost -join ', ') of $name changed since the question: it is gone, or no data drive any more. Nothing is cleared" }
    $null = Get-NewDrivesOldLines -Ctx $Ctx -Guard (Assert-ServerGuard -Ctx $Ctx)
}

# The work of the task: the drives of the table are cleared by their unique ids. What Windows refused is kept for the
# read back.
function Invoke-NewDrivesStep {
    param($Ctx, $Step)
    $server = $Ctx.NewServer
    Assert-NewDrivesStill -Ctx $Ctx -Step $Step
    Write-Line 'INFO' "The $(@($Step.Data.Targets).Count) data drive(s) of $($server.Name) are cleared. The disk of its system is not touched."
    $ids = [string[]]@($Step.Data.Targets | ForEach-Object { "$($_.Id)" })
    $Step.Data.Said = @(Invoke-ChapterTwoOnNewServer -Server $server -Script $script:NewDrivesClear -Arguments @(, $ids) | ForEach-Object { "$_" })
}

# What is wrong with the drives after the clearing, or '': a drive that is not read any more, a pool that is still
# there, or a partition, on the drives of the table and on every other data drive that is read now. The numbers of the
# drives are named, and what Windows said when it refused.
function Get-NewDrivesLeftText {
    param([object[]]$Targets, $Read, [string]$Name, [string[]]$Said = @())
    $ids = @(@($Targets) + @(Get-NewDrivesTargets -Read $Read) | ForEach-Object { "$($_.Id)" })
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
    if (-not $left) { $left = Get-NewDrivesDoubt -Read $read -Targets @(Get-NewDrivesTargets -Read $read) }
    if ($left) { return (New-StepCheck -Ok $false -Bad $left) }
    $now = Get-NewDrivesSystemText -Read $read
    $was = "$($Step.Data.System)"
    if (-not $now -or $now -ne $was) {
        return (New-StepCheck -Ok $false -Bad "the disk of the system of $($server.Name) is not as it was before the clearing (before: $was; now: $now)")
    }
    Save-GuardState -Ctx $Ctx -State 'cleared'
    $good = "$(@($Step.Data.Targets).Count) data drive(s) of $($server.Name) are empty; $($read.CanPool) drive(s) can be pooled"
    return (New-StepCheck -Ok $true -Good "$good; the disk of its system is as before")
}
