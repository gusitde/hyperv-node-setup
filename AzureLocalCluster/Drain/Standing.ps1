# Step 11 chosen again: what the record of an earlier run says, read against the cluster as it is now. The record
# carries a stamp for each part of the way in and the way back, each written at the moment the part runs: the pause
# started (PauseStartedAt, written right before the pause is asked, and taken out again when the pause failed and the
# node is up), the node paused (PausedAt), the node resumed (ResumedAt, written right after the resume came back), its
# return into the VM placement (PlacementPending, then PlacementInAt) and the end of the wait for the storage
# (WaitEndedAt). A window that was closed halfway leaves the stamps of what ran, and nothing else: only what the stamps
# say is taken as done by this wizard.

# The node that this wizard paused and that is still paused in this cluster, by the record of this cluster; '' when
# there is none. A record without the time of its pause counts only when it holds the stamp of a pause that this
# wizard started: the window was closed while the cluster drained the node, or the read after the pause failed. A
# record without that stamp holds no pause of this wizard (task 11.3 was answered no, the pause failed, or a version
# before 2.6.0, which wrote no such stamp, ended in the middle): a line says what the record holds and that the node is
# read as paused by somebody else, the record stays as it is, nothing is written, and the node is chosen like any
# other, so that nothing is ever moved back to it.
# A node of the record that is down now serves the new cluster: nothing is paused or resumed for it any more.
function Get-DrainStanding {
    param($Cluster, $Record)
    if (-not $Record -or "$($Record.Cluster)" -ne "$($Cluster.Name)" -or "$($Record.ResumedAt)") { return '' }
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
    $gone = "$($Record.Node) was paused by this wizard on $($Record.PausedAt) and is $("$($node.State)".ToLower()) now: nothing is paused or resumed here"
    if ($node -and "$($node.State)" -eq 'Down') { throw $gone }
    return ''
}

# What is done with a node of the record that is still paused: the person is asked first. A record that does not say
# when the node was paused is then completed with the time at which this wizard started the pause, never with the
# time the record was written, and a line says so. Nothing is written before the answer. Returns
# @{ Record; Mode }.
function Resolve-DrainStanding {
    param([string]$Node, $Record)
    $open = (-not "$($Record.PausedAt)")
    if ($open) {
        $said = "The record of step 11 names $($Record.Node): this wizard started its pause on $($Record.PauseStartedAt), and the end of " +
            'that pause was not noted. It is paused now: it is read as paused by this wizard, and the record is completed with that time.'
        Write-ChapterTwoWrapped -Status 'INFO' -Text $said
        $Record.PausedAt = "$($Record.PauseStartedAt)"
    }
    $mode = Read-DrainStandingChoice -Node $Node -Record $Record
    if ($open) { $Record = Set-DrainRecordMarks -Cluster "$($Record.Cluster)" -Marks @{ PausedAt = "$($Record.PauseStartedAt)" } }
    return @{ Record = $Record; Mode = $mode }
}

# The records of this cluster whose node this wizard resumed and that is up, while its return into the VM placement of
# Azure Local is still open: the window was closed after the resume, the return failed, or the placement could not be
# read. The record of the cluster comes first, then the ones that were set aside.
function Get-DrainPlacementOpen {
    param($Cluster)
    $up = @($Cluster.Nodes | Where-Object { "$($_.State)" -eq 'Up' } | ForEach-Object { "$($_.Name)" })
    return @(Read-DrainRecordsOf -Cluster "$($Cluster.Name)" | Where-Object { "$($_.ResumedAt)" -and $_.PlacementPending -and $up -contains "$($_.Node)" })
}

# Asked for each of them: does the node go back now, or does that stay open while the step goes on with a node that the
# person chooses? So a return that keeps failing, or a placement that stays unreadable, never keeps the step from the
# other nodes. True: now.
function Read-DrainPlacementChoice {
    param($Record)
    $node = "$($Record.Node)"
    $said = "$node was resumed by this wizard on $($Record.ResumedAt), and its return into the VM placement of Azure Local is still open: " +
        'until then no new VM is placed on it.'
    Write-ChapterTwoWrapped -Status 'INFO' -Text $said
    $options = @("Put $node back into the VM placement now (task 11.6)", 'Leave that open and choose a node: this step asks again the next time')
    $pick = Read-Choice -Question "What is done with $node now?" -Options $options
    if ($pick -lt 0) { throw 'no answer was given' }
    return ($pick -eq 0)
}

# True when a node belongs to the VM placement of Azure Local: it is in it now, or a record of this node says that it
# was, and this wizard did not end its way back since (its return is still open, or somebody else resumed it). A node
# that is paused again while it is out of the placement so still goes back into it at the end.
function Test-DrainOfPlacement {
    param($Drain)
    $node = "$($Drain.Node)"
    if (@($Drain.Placement.Nodes) -contains $node) { return $true }
    $was = @(Read-DrainRecordsOf -Cluster "$($Drain.Cluster.Name)" | Where-Object { "$($_.Node)" -eq $node -and $_.InPlacement })
    return (@($was | Where-Object { $_.PlacementPending -or -not "$($_.ResumedAt)" }).Count -gt 0)
}

# Writes stamps into a record, at once, and gives the record back as it is now. $Cluster: the name under which the file
# holds it. $Marks: the fields of the record to set (PauseStartedAt, PausedAt, ResumedAt, PlacementPending,
# PlacementInAt, WaitEndedAt, InPlacement).
function Set-DrainRecordMarks {
    param([string]$Cluster, [hashtable]$Marks)
    $record = Read-ChapterTwoDrainRecord -Cluster $Cluster
    if (-not $record) { return $null }
    foreach ($key in @($Marks.Keys)) { $record[$key] = $Marks[$key] }
    Save-ChapterTwoDrainRecord -Record $record
    return (Read-ChapterTwoDrainRecord -Cluster $Cluster)
}

# How the node of a record came to be paused, as the lines and rows say it: by this wizard, or found paused by task
# 11.1, paused by somebody else before.
function Get-DrainSinceText {
    param($Record)
    if ($Record.Found) { return "$($Record.Node) is paused since $($Record.PausedAt), when step 11 found it paused (not by this wizard)" }
    return "$($Record.Node) is paused by this wizard since $($Record.PausedAt)"
}

# Asked when the node of the record is still paused: does it stay so, or is it resumed? Returns keep or resume.
function Read-DrainStandingChoice {
    param([string]$Node, $Record)
    $how = "was paused by this wizard on $($Record.PausedAt)"
    if ($Record.Found) { $how = "was found paused on $($Record.PausedAt) (not by this wizard)" }
    Write-Line 'INFO' "$Node $how, with $(@($Record.Vms).Count) VM(s) on it then. It is still paused."
    $back = 'its workloads go home'
    if ($Record.Found) { $back = 'no workload is moved back to it' }
    $options = @("Leave $Node paused: only read the cluster", "Resume ${Node}: $back (task 11.6)")
    $pick = Read-Choice -Question "What is done with $Node now?" -Options $options
    if ($pick -lt 0) { throw 'no answer was given' }
    return @('keep', 'resume')[$pick]
}
