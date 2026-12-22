# Tasks 11.1 and 11.2 for real: the check before a node of the old cluster is paused, and the record. Task 11.1
# asks which cluster is meant and which of its nodes is paused, reads the cluster and every node, and judges five
# lines (Drain/Lines.ps1): a line that is MISSING stops the step, and nothing is changed. A node that this wizard
# paused before, and that is still paused, is found by the record: the task then asks whether it stays paused or
# is resumed. Task 11.2 writes the record of this cluster (Drain/Record.ps1). Both change no server.

# Task 11.1, from its texts in the data file. Its questions are its own: it asks no yes before them.
function New-ChapterTwoRealStep11x1 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @(); Drain = $null }; Again = $true }
    $step.Ready = { param($c, $s) Get-ClusterStepLeftOut }
    $step.Action = { param($c, $s) Invoke-DrainCheckStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-DrainCheckStep -Step $s }
    return (New-FlowStep @step)
}

# The node that this wizard paused and that is still paused in this cluster, by the record of this cluster; '' when
# there is none. A record that names the node without the time of its pause counts too, while the node is paused:
# task 11.2 wrote it, and the pause that followed was not noted (the window was closed, or the call did not come
# back). It is the wizard's own record of what was on the node, and is never read as a node found paused, which
# would write a new, empty record over it.
# A node of the record that is down now serves the new cluster: nothing is paused or resumed for it any more.
function Get-DrainStanding {
    param($Cluster, $Record)
    if (-not $Record -or "$($Record.Cluster)" -ne "$($Cluster.Name)" -or "$($Record.ResumedAt)") { return '' }
    $node = @($Cluster.Nodes | Where-Object { "$($_.Name)" -eq "$($Record.Node)" })[0]
    if ($node -and "$($node.State)" -eq 'Paused') { return "$($node.Name)" }
    if (-not "$($Record.PausedAt)") { return '' }
    $gone = "$($Record.Node) was paused by this wizard on $($Record.PausedAt) and is $("$($node.State)".ToLower()) now: nothing is paused or resumed here"
    if ($node -and "$($node.State)" -eq 'Down') { throw $gone }
    return ''
}

# The record of a node that is paused, completed when it does not say when the node was paused: the time the record
# was written is noted, as the pause follows the record at once, and a line says so. Returns the record.
function Complete-DrainStandingRecord {
    param($Record)
    if ("$($Record.PausedAt)") { return $Record }
    $said = "The record of step 11 names $($Record.Node), written on $($Record.RecordedAt), and does not say when it was paused. " +
        'It is paused now: it is read as paused by this wizard, and the record is completed with that time.'
    Write-ChapterTwoWrapped -Status 'INFO' -Text $said
    $Record.PausedAt = "$($Record.RecordedAt)"
    Save-ChapterTwoDrainRecord -Record $Record
    return (Read-ChapterTwoDrainRecord -Cluster "$($Record.Cluster)")
}

# How the node of a record came to be paused, as the lines and rows say it: by this wizard, or found paused by task
# 11.1, paused by somebody else before.
function Get-DrainSinceText {
    param($Record)
    if ($Record.Found) { return "$($Record.Node) is paused since $($Record.PausedAt), when step 11 found it paused (not by this wizard)" }
    return "$($Record.Node) is paused by this wizard since $($Record.PausedAt)"
}

# How the node that was chosen is taken: 'pause' when it is not paused; 'found' when it is paused already, by somebody
# else (a node that this wizard paused is found by its record before this). A node found paused is not paused again:
# task 11.1 reads that it is empty, and task 11.2 notes it in the record as found paused.
function Get-DrainChosenMode {
    param($Cluster, [string]$Node)
    $state = "$(@($Cluster.Nodes | Where-Object { "$($_.Name)" -eq $Node })[0].State)"
    if ($state -ne 'Paused') { return 'pause' }
    Write-ChapterTwoWrapped -Status 'INFO' -Text "$Node is paused already, not by this wizard: it is not paused again. Task 11.1 reads that it is empty."
    return 'found'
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

# Which node is paused: chosen from the nodes of the cluster, each with its state. $Question: the question over the
# list; it is that of task 11.1 unless a task gives its own.
function Read-DrainNodeChoice {
    param($Cluster, [string]$Question = '')
    $nodes = @($Cluster.Nodes)
    $options = @($nodes | ForEach-Object { "$($_.Name): $("$($_.State)".ToLower())" })
    if (-not $Question) { $Question = "Which node of $($Cluster.Name) is paused, and its workloads moved to the other nodes?" }
    $pick = Read-Choice -Question $Question -Options $options
    if ($pick -lt 0) { throw 'no node was chosen' }
    return "$($nodes[$pick].Name)"
}

# The cluster of the step: chosen, one of its nodes found, and read through it. The node must name the cluster
# that was meant. $Question and $Ask: the question over the list, and the words before a typed name; they are those
# of task 11.1 unless a task gives its own.
function Get-DrainClusterOfChoice {
    param([string]$Question = 'Which cluster has the node that is paused?', [string]$Ask = 'The name of the cluster that has the node')
    $choice = Read-ClusterChoice -Question $Question -Ask $Ask
    $via = Read-ClusterNode -Choice $choice
    try { $cluster = Get-ChapterTwoDrainCluster -Node $via }
    catch {
        $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
        throw "$via could not be read as a node of a cluster ($why). It must answer by that name, and your account must be an administrator of it"
    }
    $meant = ("$($choice.Name)" -split '\.')[0]
    if ("$($cluster.Name)" -ne $meant) { throw "$via is a node of the cluster $($cluster.Name), not of $($choice.Name): nothing more was read" }
    return @{ Cluster = $cluster; Via = $via }
}

# Reads every node that is up, and the VM placement, into the facts of the step. A read that fails is kept with
# its reason: the lines that need it then read NOT CHECKED.
function Complete-DrainFacts {
    param($Drain)
    foreach ($node in @($Drain.Cluster.Nodes | Where-Object { "$($_.State)" -ne 'Down' })) {
        try { $Drain.Nodes["$($node.Name)"] = Get-ChapterTwoDrainNode -Node "$($node.Name)" }
        catch { $Drain.Problems["$($node.Name)"] = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim() }
    }
    try { $Drain.Placement = Get-ChapterTwoDrainPlacement -Node "$($Drain.Via)" }
    catch { $Drain.Problems['placement'] = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim() }
}

# The work of task 11.1: the cluster, the node, what every node answers, and the lines. What was read is kept for
# the tasks after it in this run.
function Invoke-DrainCheckStep {
    param($Ctx, $Step)
    $found = Get-DrainClusterOfChoice
    $record = Read-ChapterTwoDrainRecord -Cluster "$($found.Cluster.Name)"
    $drain = @{ Cluster = $found.Cluster; Via = $found.Via; Node = ''; Mode = 'pause'; Record = $record; Nodes = @{}; Problems = @{}
        Placement = @{ Known = $false; Nodes = @() }; Paused = $false }
    $standing = Get-DrainStanding -Cluster $found.Cluster -Record $record
    if ($standing) {
        $drain.Record = Complete-DrainStandingRecord -Record $record
        $drain.Node = $standing; $drain.Mode = Read-DrainStandingChoice -Node $standing -Record $drain.Record
    }
    else { $drain.Node = Read-DrainNodeChoice -Cluster $found.Cluster; $drain.Mode = Get-DrainChosenMode -Cluster $found.Cluster -Node $drain.Node }
    $other = @($found.Cluster.Nodes | Where-Object { "$($_.Name)" -ne $drain.Node -and "$($_.State)" -eq 'Up' })[0]
    if ($other) { $drain.Via = "$($other.Name)" }
    Write-Line 'INFO' "$($found.Cluster.Name) and its nodes are read. Nothing is changed."
    Complete-DrainFacts -Drain $drain
    $Step.Data.Drain = $drain
    $Ctx.Drain = $drain
    Write-Table @(Get-DrainRows -Drain $drain)
    if ($drain.Mode -notin 'pause', 'found') { return }
    $Step.Data.Lines = @(Get-DrainLines -Drain $drain)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
}

# Reads task 11.1 back. A line that is MISSING stops the step; a line that was not checked makes the row read
# GAPS, and the pause is then not offered. A node that is paused already says so.
function Test-DrainCheckStep {
    param($Step)
    $drain = $Step.Data.Drain
    if (-not $drain) { return (New-StepCheck -Ok $false -Bad 'the cluster was not read') }
    if ($drain.Mode -eq 'keep') { return (New-StepCheck -Ok $true -Good "$(Get-DrainSinceText -Record $drain.Record): it stays paused") }
    if ($drain.Mode -eq 'resume') { return (New-StepCheck -Ok $true -Good "$(Get-DrainSinceText -Record $drain.Record): task 11.6 resumes it") }
    $lines = @($Step.Data.Lines)
    $text = Get-ChapterTwoLinesText -Lines $lines
    $found = ($drain.Mode -eq 'found')
    $missing = @($lines | Where-Object { $_.Result -eq 'MISSING' }).Count
    $not = "$($drain.Node) is not paused: $text"
    if ($found) { $not = "$($drain.Node) is paused already, and is not taken: $text" }
    if ($missing -gt 0) { return (New-StepCheck -Ok $true -Good $not -Stops) }
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    $good = "nothing stops the drain of $($drain.Node): $text"
    if ($found) { $good = "$($drain.Node) is paused already and empty: it is taken as it is ($text)" }
    if ($found -and $open -gt 0) { $good = "$($drain.Node) is paused already; not every line was read, so it is not taken yet: $text" }
    return (New-StepCheck -Ok $true -Good $good -Gaps:($open -gt 0))
}

# Why a task of the step that pauses is left out, or '': task 11.1 did not read the cluster in this run, the node
# is paused already by the record, or task 11.1 could not read everything: a drain is never started on a guess. A
# node that task 11.1 found paused is recorded (task 11.2) and is not paused again (task 11.3).
function Get-DrainStepLeftOut {
    param($Ctx)
    if (-not $Ctx -or -not $Ctx.Drain) { return 'task 11.1 has not read the cluster in this run' }
    $drain = $Ctx.Drain
    if ($drain.Mode -notin 'pause', 'found') { return "$(Get-DrainSinceText -Record $drain.Record) (the record of step 11)" }
    $lines = @(Get-DrainLines -Drain $drain)
    $open = @($lines | Where-Object { $_.Result -ne 'OK' } | ForEach-Object { "$($_.Id) $($_.Result)" })
    if ($open.Count -gt 0) { return "task 11.1 did not read everything as it must be ($($open -join ', ')): a drain is not started on a guess" }
    return ''
}

# Task 11.2, from its texts in the data file.
function New-ChapterTwoRealStep11x2 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)" }; Again = $true }
    $step.Ready = { param($c, $s) Get-DrainStepLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-DrainRecordStep -Ctx $c }
    $step.Check = { param($c, $s) Test-DrainRecordStep -Ctx $c }
    return (New-FlowStep @step)
}

# The work of task 11.2: the record of what is on the node now, written before anything is changed.
function Invoke-DrainRecordStep {
    param($Ctx)
    $drain = $Ctx.Drain
    $mine = Get-DrainNodeFacts -Drain $drain -Name "$($drain.Node)"
    $record = @{ Cluster = "$($drain.Cluster.Name)"; Node = "$($drain.Node)"; RecordedAt = (Get-ChapterTwoDrainNow); PausedAt = ''; ResumedAt = ''
        InPlacement = (@($drain.Placement.Nodes) -contains "$($drain.Node)"); Vms = @($mine.Vms)
        Roles = @(Get-DrainServicesOf -Cluster $drain.Cluster -Node "$($drain.Node)"); Found = ($drain.Mode -eq 'found') }
    if ($record.Found) { $record.PausedAt = $record.RecordedAt }
    Save-ChapterTwoDrainRecord -Record $record
    $drain.Record = Read-ChapterTwoDrainRecord -Cluster "$($drain.Cluster.Name)"
    if ($record.Found) { $drain.Paused = $true }
}

# Reads task 11.2 back: the file is there and names the node of this run.
function Test-DrainRecordStep {
    param($Ctx)
    $drain = $Ctx.Drain
    $record = Read-ChapterTwoDrainRecord -Cluster "$($drain.Cluster.Name)"
    if (-not $record -or "$($record.Node)" -ne "$($drain.Node)") { return (New-StepCheck -Ok $false -Bad 'the record is not there, or names another node') }
    $good = "the record is there: $($record.Node) of $($record.Cluster), $(@($record.Vms).Count) VM(s), $(@($record.Roles).Count) role(s)"
    if ($record.Found) { $good += '; found paused' }
    return (New-StepCheck -Ok $true -Good $good)
}
