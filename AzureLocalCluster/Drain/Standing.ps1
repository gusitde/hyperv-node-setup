# Step 11 chosen again: what the record of an earlier run says, read against the cluster as it is now. The record
# carries a stamp for each part of the way in and the way back, each written at the moment the part runs: the pause
# started (PauseStartedAt, written right before the pause is asked, and taken out again when the pause failed and the
# node is up), the node paused (PausedAt), the resume started (ResumeStartedAt, written right before the resume is asked,
# and taken out again when the resume failed and the node is not up), the node resumed (ResumedAt), its return into the VM
# placement (PlacementPending, then PlacementInAt; ReturnOpen in a newer record of the same node) and the end of the wait
# for the storage (WaitEndedAt). A window that was closed halfway leaves the stamps of what ran, and nothing else: only
# what the stamps say is taken as done by this wizard. A record whose cluster was closed as taken down (TakenDownAt) says
# nothing here any more: a cluster of that name is another one now.

# The node of the record that is still paused in this cluster, by the record of this cluster; '' when there is none. A
# record without the time of its pause counts only when it holds the stamp of a pause that this wizard started: the
# window was closed while the cluster drained the node, or the read after the pause failed. Whose pause it is, is then
# asked (Read-DrainWhosePause). A record without that stamp holds no pause of this wizard (task 11.3 was answered no,
# the pause failed, or a version before 2.6.0, which wrote no such stamp, ended in the middle): a line says what the
# record holds and that the node is read as paused by somebody else, the record stays as it is, nothing is written, and
# the node is chosen like any other, so that nothing is ever moved back to it.
# A node of the record that is down now serves the new cluster: nothing is paused or resumed for it any more.
function Get-DrainStanding {
    param($Cluster, $Record)
    if (-not $Record -or "$($Record.Cluster)" -ne "$($Cluster.Name)" -or "$($Record.ResumedAt)$($Record.TakenDownAt)") { return '' }
    $node = @($Cluster.Nodes | Where-Object { "$($_.Name)" -eq "$($Record.Node)" })[0]
    $paused = ($node -and "$($node.State)" -eq 'Paused')
    if ($paused -and ("$($Record.PausedAt)" -or "$($Record.PauseStartedAt)")) { return "$($node.Name)" }
    if ($paused) {
        $said = "The record of step 11 names $($Record.Node), written on $($Record.RecordedAt), and holds no start of a pause by this wizard: " +
            "$($Record.Node) is read as paused by somebody else. The record stays as it is until a node is chosen."
        Write-ChapterTwoWrapped -Status 'INFO' -Text $said
        return ''
    }
    if (-not "$($Record.PausedAt)") { return '' }
    $how = 'was paused by this wizard on'
    if ($Record.Found) { $how = 'was found paused by step 11 on' }
    $gone = "$($Record.Node) $how $($Record.PausedAt) and is $("$($node.State)".ToLower()) now: nothing is paused or resumed here"
    if ($node -and "$($node.State)" -eq 'Down') { throw $gone }
    return ''
}

# Asked when the record holds only the start of a pause, or the start of a resume without its end, and the node is paused
# now. The window may have been closed while the cluster drained or resumed the node, or before the cluster got the order,
# and somebody else may have paused the node since: the record cannot tell which, and only a pause of this wizard may be
# resumed with failback. Returns the marks that settle the record: the pause of this wizard, with the time of that pause or
# of its start, or a node found paused.
function Read-DrainWhosePause {
    param([string]$Node, $Record)
    $since = "$(@($Record.PausedAt, $Record.PauseStartedAt | Where-Object { "$_" })[0])"
    $said = "this wizard started to pause it on ${since}, and how that ended was not noted. $Node is paused now, by that or by somebody else since."
    if ("$($Record.ResumeStartedAt)") {
        $said = "this wizard paused it on $since and started to resume it on $($Record.ResumeStartedAt), and how that ended was not noted. " +
            "$Node is paused now: it was not resumed, or somebody else has paused it since."
    }
    Write-ChapterTwoWrapped -Status 'INFO' -Text "The record of step 11 names ${Node}: $said"
    $options = @('This wizard: a resume brings its workloads home', 'Somebody else, or you do not know: a resume moves no workload back to it')
    $pick = Read-Choice -Question "Who paused ${Node}?" -Options $options
    if ($pick -lt 0) { throw 'no answer was given' }
    if ($pick -eq 0) { return @{ PausedAt = $since; ResumeStartedAt = '' } }
    return @{ PausedAt = (Get-ChapterTwoDrainNow); Found = $true; ResumeStartedAt = '' }
}

# What is done with a node of the record that is still paused: the person is asked. A record that holds only the start of
# a pause, or the start of a resume of a node that this wizard paused, is settled first, from the answer to whose pause it
# is. Nothing is written before that answer. Returns @{ Record; Mode }.
function Resolve-DrainStanding {
    param([string]$Node, $Record)
    if (-not "$($Record.PausedAt)" -or ("$($Record.ResumeStartedAt)" -and -not $Record.Found)) {
        $Record = Set-DrainRecordMarks -Cluster "$($Record.Cluster)" -Marks (Read-DrainWhosePause -Node $Node -Record $Record)
    }
    return @{ Record = $Record; Mode = (Read-DrainStandingChoice -Node $Node -Record $Record) }
}

# When this wizard resumed the node of a record whose return into the VM placement of Azure Local is still open, or '': the
# window was closed after the resume, the return failed, or the placement could not be read. When the end of the resume was
# not noted, it is the time at which it was started. A newer record of the same node carries that time (ReturnOpen) until the
# node is paused: from then on the way back of that pause makes the return. A cluster that is taken down waits for no return.
function Get-DrainReturnTime {
    param($Record)
    if ("$($Record.TakenDownAt)") { return '' }
    $resumed = "$(@($Record.ResumedAt, $Record.ResumeStartedAt | Where-Object { "$_" })[0])"
    if ($resumed) { if ($Record.PlacementPending) { return $resumed }; return '' }
    if ("$($Record.PausedAt)") { return '' }
    return "$($Record.ReturnOpen)"
}

# True when a record holds the start of a resume by this wizard, and not its end.
function Test-DrainResumeUnnoted {
    param($Record)
    return ("$($Record.ResumeStartedAt)" -and -not "$($Record.ResumedAt)")
}

# The time that a new record of a node carries: the one of the record that the cluster has of it, or of the one that was
# set aside for it; '' when no return is open, or the placement holds the node again.
function Get-DrainReturnToCarry {
    param($Drain)
    $node = "$($Drain.Node)"
    if (@($Drain.Placement.Nodes) -contains $node) { return '' }
    $mine = @(Read-DrainRecordsOf -Cluster "$($Drain.Cluster.Name)" | Where-Object { "$($_.Node)" -eq $node })
    return "$(@($mine | ForEach-Object { Get-DrainReturnTime -Record $_ } | Where-Object { $_ })[0])"
}

# The records of this cluster whose node is up while its return into the VM placement of Azure Local is still open. The
# record of the cluster comes first, then the ones that were set aside.
function Get-DrainPlacementOpen {
    param($Cluster)
    $up = @($Cluster.Nodes | Where-Object { "$($_.State)" -eq 'Up' } | ForEach-Object { "$($_.Name)" })
    return @(Read-DrainRecordsOf -Cluster "$($Cluster.Name)" | Where-Object { (Get-DrainReturnTime -Record $_) -and $up -contains "$($_.Node)" })
}

# Asked for each of them: does the node go back now, or does that stay open while the step goes on with a node that the
# person chooses? So a return that keeps failing, or a placement that stays unreadable, never keeps the step from the
# other nodes. True: now.
function Read-DrainPlacementChoice {
    param($Record)
    $node = "$($Record.Node)"
    $open = 'return into the VM placement of Azure Local is still open: until then no new VM is placed on it.'
    $said = "$node was resumed by this wizard on $(Get-DrainReturnTime -Record $Record), and its $open"
    if (Test-DrainResumeUnnoted -Record $Record) {
        $said = "$node is up; this wizard started to resume it on $($Record.ResumeStartedAt), and how that ended was not noted. Its $open"
    }
    Write-ChapterTwoWrapped -Status 'INFO' -Text $said
    $options = @("Put $node back into the VM placement now (task 11.6)", 'Leave that open and choose a node: this step asks again the next time')
    $pick = Read-Choice -Question "What is done with $node now?" -Options $options
    if ($pick -lt 0) { throw 'no answer was given' }
    return ($pick -eq 0)
}

# True when a node belongs to the VM placement of Azure Local: it is in it now, or a record of this node says that it
# was, and this wizard did not end its way back since (its return is still open, or somebody else resumed it). A node
# that is paused again while it is out of the placement so still goes back into it at the end. A record whose cluster was
# taken down says nothing of it.
function Test-DrainOfPlacement {
    param($Drain)
    $node = "$($Drain.Node)"
    if (@($Drain.Placement.Nodes) -contains $node) { return $true }
    $all = @(Read-DrainRecordsOf -Cluster "$($Drain.Cluster.Name)" | Where-Object { -not "$($_.TakenDownAt)" })
    $was = @($all | Where-Object { "$($_.Node)" -eq $node -and $_.InPlacement })
    return (@($was | Where-Object { $_.PlacementPending -or -not "$($_.ResumedAt)" }).Count -gt 0)
}

# Writes stamps into a record, at once, and gives the record back as it is now. $Cluster: the name under which the file
# holds it. $Marks: the fields of the record to set (PauseStartedAt, PausedAt, ResumeStartedAt, ResumedAt, PlacementPending,
# PlacementInAt, WaitEndedAt, ReturnOpen, InPlacement, Found).
function Set-DrainRecordMarks {
    param([string]$Cluster, [hashtable]$Marks)
    $record = Read-ChapterTwoDrainRecord -Cluster $Cluster
    if (-not $record) { return $null }
    foreach ($key in @($Marks.Keys)) { $record[$key] = $Marks[$key] }
    Save-ChapterTwoDrainRecord -Record $record
    return (Read-ChapterTwoDrainRecord -Cluster $Cluster)
}

# How the node of a record came to be paused, as the lines and rows of this step say it: by this wizard; found paused by
# task 11.1, paused by somebody else before; or not known yet, when the record holds only the start of a pause.
function Get-DrainSinceText {
    param($Record)
    if ($Record.Found) { return "$($Record.Node) is paused since $($Record.PausedAt), when step 11 found it paused (not by this wizard)" }
    if ("$($Record.PausedAt)") { return "$($Record.Node) is paused by this wizard since $($Record.PausedAt)" }
    return "$($Record.Node) is paused: $(Get-DrainPausedBy -Record $Record)"
}

# The same as a part of a sentence, for the steps after this one.
function Get-DrainPausedBy {
    param($Record)
    if ($Record.Found) { return "step 11 found it paused on $($Record.PausedAt), not by this wizard" }
    if ("$($Record.PausedAt)") { return "this wizard paused it on $($Record.PausedAt)" }
    return "this wizard started to pause it on $($Record.PauseStartedAt), and how that ended was not noted (step 11 asks)"
}

# Asked when the node of the record is still paused: does it stay so, or is it resumed? Returns keep or resume.
function Read-DrainStandingChoice {
    param([string]$Node, $Record)
    $how = "was paused by this wizard on $($Record.PausedAt)"
    if ($Record.Found) { $how = "was found paused on $($Record.PausedAt) (not by this wizard)" }
    Write-Line 'INFO' "$Node $how. Its record names $(@($Record.Vms).Count) VM(s). It is still paused."
    $back = 'its workloads go home'
    if ($Record.Found) { $back = 'no workload is moved back to it' }
    $options = @("Leave $Node paused: only read the cluster", "Resume ${Node}: $back (task 11.6)")
    $pick = Read-Choice -Question "What is done with $Node now?" -Options $options
    if ($pick -lt 0) { throw 'no answer was given' }
    return @('keep', 'resume')[$pick]
}
