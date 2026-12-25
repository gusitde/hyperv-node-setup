# Step 5: what the flows share at their start and at their end: the gates of a flow, the live
# question, the result of each VM, when the list ends, the end table, the exit code, and the small
# flow that puts a VM back under the cluster's care (flow F, and R.1 after a move that did not
# happen).

# The words of the question that flows I and O ask when the path is not proven.
$script:MoveUnprovenLine = 'The move of a test VM is a rehearsal, not a condition: VMs can be moved without it.'
$script:MoveUnprovenWords = @('Without the proof, the first VM you move is the test of the path.',
    'Each VM is still checked, shown and asked on its own before anything is changed.',
    'A move by copy takes a VM off its source only after its files are copied and compared and it is registered at the destination.',
    "A no changes nothing; 'Prove the path' stays on the page.")

# What the proof of the path does not show for this run, or '': no test VM was moved from this
# cluster to this server (a proof for another cluster does not count), or, with -Care (flow I, which takes
# cluster roles away), its trip found the cluster's care failing. Flow O takes no role away: a failed
# care asks nothing there, and only leaves out task O.3 on a server older than the cluster.
function Get-MoveUnprovenWhy {
    param($Run, [bool]$Care = $false)
    if (-not (Test-MoveProof -Record $Run.Record -Cluster $Run.Cluster)) {
        return "The path is not proven for $($Run.Cluster): no test VM was moved from it to this server"
    }
    if (-not $Care -or "$($Run.Record.Proof.care)" -ne 'failed') { return '' }
    return "The proof of the path found the cluster's care failing ($($Run.Record.Proof.careWhy))"
}

# The gate of the flows that move VMs (I and O). The move of a test VM is a rehearsal, not a
# condition: a path that is not proven does not stop a flow. The page says what was not shown and
# asks once; a yes is kept in the run with its time (Run.Unproven). Returns 0 to go on, 2 after a
# no, 1 in a session that cannot ask.
function Get-MoveFlowGate {
    param($Run, [bool]$Care = $false)
    $why = Get-MoveUnprovenWhy -Run $Run -Care $Care
    if (-not $why) { return 0 }
    Write-Line 'WARN' "$why. $($script:MoveUnprovenLine)"
    if (-not (Test-CanAsk)) {
        Write-Line 'FAIL' 'This session cannot ask, so nothing is moved over a path that is not proven: run the wizard at the console.'
        return 1
    }
    if (-not (Read-YesNo -Question 'Move VMs although the path is not proven?' -Why $script:MoveUnprovenWords)) {
        Write-Line 'INFO' 'You said no: nothing is moved over a path that is not proven.'
        return 2
    }
    $Run.Unproven = Get-TimeStamp
    Write-Line 'INFO' "You said yes ($($Run.Unproven)): this run moves VMs without the proof of the path."
    return 0
}

# The start of a flow that moves VMs, before anything else is asked. $In: flow I, where a node acts
# for the signed-in account: an account that Active Directory never lets a server act for ends it.
# Then the rights of the move are read for the signed-in account, whoever made the proof of the path:
# one OK line when all are there; a right that the scan did not find is named with its place and how
# it is given, and one question follows (Confirm-RightsScope): a check ends no move on its own
# reading. Then the gate of the proof (Get-MoveFlowGate). Returns 0 to go on, else the exit code.
function Get-MoveFlowStart {
    param($Run, [bool]$In = $false)
    if ($In -and $Run.Account.Why) { Write-MoveAccountFail -Run $Run; return 1 }
    $rows = @(Get-RightsMoveRows -Link $Run.Link -NoActing:(-not $In))
    $go = Confirm-RightsScope -Rows $rows -For 'a move of VMs' -Brief
    if ($go -ne 0) { return $go }
    return (Get-MoveFlowGate -Run $Run -Care $In)
}

# The FAIL line for a flow that needs a node to act for the signed-in account, when Active Directory
# never lets it.
function Write-MoveAccountFail {
    param($Run)
    Write-Line 'FAIL' ("Your account $(Get-CurrentAccount) $($Run.Account.Why). A move that this server starts for a VM on a node needs the node to " +
        'act for your account, and Active Directory never lets it. Sign in with another administrator account, or take this one out of Protected ' +
        "Users or clear 'Account is sensitive and cannot be delegated' (an administrator of the domain does that). Nothing was moved.")
}

# The entries of the record that are still open (Get-MoveLeft), by the id of their VM: what an
# earlier run left half done and the page could not settle.
function Get-MoveOpenById {
    param($Record)
    $byId = @{}
    foreach ($entry in @(Get-MoveLeft -Record $Record)) { $byId["$($entry.id)"] = $entry }
    return $byId
}

# Why flow I or flow O does not offer a VM for marking: an earlier run left it half done and its
# entry is still open ($Open: Get-MoveOpenById). The page names such a VM in a WARN line that says
# what to do. '' when the record holds no open entry for its id.
function Get-MoveOpenBlocker {
    param([hashtable]$Open, $Row)
    $entry = $Open["$(ConvertTo-MoveId -Id "$($Row.id)")"]
    if (-not $entry) { return '' }
    return "an earlier run left it half done ('$($entry.result)'): its WARN line on the page says what to do"
}

# The live question of a run, asked once after the marking (and the place) when a marked VM runs.
# The answer is kept in the run, a yes with its time. A run that moves by copy is then asked once
# whether the old disk files stay at the source (Confirm-KeepOldFiles). The method is the proof's;
# a run without a proof for this cluster reads it from the editions (Test-MoveRunCopy). An account whose sign-in ends
# after four hours is asked about first (Get-MoveSignInStop); a no ends the list before its first VM. The small test VM is not asked for.
function Set-MoveRunLive {
    param($Run, [object[]]$Rows)
    if (-not $Run.Method -and (Test-MoveProof -Record $Run.Record -Cluster $Run.Cluster)) { $Run.Method = "$($Run.Record.Proof.method)" }
    if (-not $Run.Method -and (Test-MoveRunCopy -Run $Run -Rows $Rows)) { $Run.Method = 'copy' }
    if ($Run.Method -eq 'copy' -and -not $Run.Proving) { $Run.Ended = Get-MoveSignInStop }
    if ($Run.Ended) { return }
    $Run.Live = Confirm-LiveMoves -Rows $Rows -Copy:($Run.Method -eq 'copy')
    if ($Run.Live -eq 'yes') { $Run.LiveAt = Get-TimeStamp }
    $Run.Keep = Confirm-KeepOldFiles -Run $Run -Rows $Rows
}

# True when a result of this kind ends the list: the VMs after it are not started. A task failed
# for the VM, or it is left on a node without the cluster's care.
function Test-MoveListEnds {
    param([string]$Kind)
    return (@('failed', 'left') -contains $Kind)
}

# Notes the result of one VM in the end table of the run. Kind: moved, no (the operator said no),
# blocked (something stopped it), failed (a task failed), left (it is on a node without the cluster's
# care), notstarted. $Took: the words of its time (Get-MoveTookWords). A result that ends the list says
# so in Run.Ended.
function Add-MoveResult {
    param($Run, [string]$Name, [string]$Result, [string]$On, [int]$Seconds = -1, [string]$Kind, [string]$Took = 'time')
    $row = [pscustomobject]@{ VM = $Name; Result = $Result; Time = (Format-StepTime $Seconds); 'Now on' = $On; Kind = $Kind; Took = $Took }
    $Run.Results = @($Run.Results) + @($row)
    if ($Run.Ended -or -not (Test-MoveListEnds -Kind $Kind)) { return }
    $Run.Ended = "$Name failed first"
    if ($Kind -eq 'left') { $Run.Ended = "$Name was left without the cluster's care" }
}

# The words of the time of a VM in its end line, by how it moved: how long a VM that ran was off for
# its move by copy, how long the copy of a VM that was off took until it was registered, or how long
# Hyper-V's own move of the VM (Move-VM) took.
function Get-MoveTookWords {
    param($Ctx)
    if ("$($Ctx.Plan.Method)" -ne 'copy') { return 'moved in' }
    if ("$($Ctx.StateBefore)" -eq 'Running') { return 'off for' }
    return 'copied and registered in'
}

# What each of those words means, for the Time line.
$script:MoveTookMeans = [ordered]@{
    'off for'                  = '"off for" is how long a VM that ran was off for its move by copy, from its shut-down until it ran again'
    'copied and registered in' = '"copied and registered in" is how long the copy of a VM that was off took, until Hyper-V had registered it'
    'moved in'                 = "`"moved in`" is how long Hyper-V's move of the VM (Move-VM) took"
    'time'                     = '"time" is how long the move of the VM itself took' }

# The Time line under the end lines, in plain words: what the time of each VM of this run means (only the
# words its lines use), and that the time of a task in the results table of a VM leaves out the waits for
# an answer (Invoke-FlowStepRun).
function Get-MoveEndTimeText {
    param($Run)
    $used = @($Run.Results | Where-Object { $_ -and "$($_.Time)" -ne '-' } | ForEach-Object { "$($_.Took)" })
    $means = @($script:MoveTookMeans.Keys | Where-Object { $used -contains $_ } | ForEach-Object { $script:MoveTookMeans[$_] })
    return ("Time: $($means -join '; '). The time of a task in the results table of each VM is the time the task worked: it holds the reads " +
        'and checks of the task, and leaves out the time that its questions waited for your answer.')
}

# The end of a run: every marked VM with its result, its time and where it is now, one line for each
# VM in every flow (a table would be broken in the middle of its columns by the window when a result is
# long: seen on a real server). Then what the time measures (when a VM has one), and a line for each
# card of a VM that arrived whose switch name the destination lacked (Get-MoveCardFates).
function Write-MoveEndTable {
    param($Run)
    Write-Section 'THE VMS OF THIS RUN'
    $rows = @($Run.Results | Where-Object { $_ })
    foreach ($r in $rows) {
        $time = ''
        if ("$($r.Time)" -ne '-') { $time = ", $($r.Took) $($r.Time)" }
        Write-Line 'INFO' "$($r.VM) (now on $($r.'Now on')$time): $($r.Result)"
    }
    if (@($rows | Where-Object { "$($_.Time)" -ne '-' }).Count -gt 0) { Write-Line 'INFO' (Get-MoveEndTimeText -Run $Run) }
    foreach ($note in @($Run.CardNotes | Where-Object { $_ })) { Write-Line 'INFO' $note }
}

# After flow O: when every VM of the run is moved, and the ones on a node without the cluster's care
# are there by a plain no at task O.3 or because this server makes no role (Run.NoCare: their entries
# are closed), the first page says "done" with their number (Set-PhaseNoCare). The exit code stays 1.
function Set-MoveRunNote {
    param($Run)
    $left = @($Run.Results | Where-Object { "$($_.Kind)" -eq 'left' })
    if ($left.Count -eq 0 -or @($Run.Results | Where-Object { "$($_.Kind)" -notin 'moved', 'left' }).Count -gt 0) { return }
    if (@($left | Where-Object { @($Run.NoCare) -notcontains "$($_.VM)" }).Count -gt 0) { return }
    Set-PhaseNoCare -Count $left.Count
}

# The exit code of a flow over its VMs: 3 when a task failed for any VM; else 1 when a VM was not
# moved because something stopped it, or is left on a node without the cluster's care; else 2 when
# the operator said no to a VM, or to the question before the first one; else 0.
function Get-MoveRunExit {
    param($Run)
    $kinds = @($Run.Results | ForEach-Object { "$($_.Kind)" })
    if ($kinds -contains 'failed') { return 3 }
    if ($kinds -contains 'blocked' -or $kinds -contains 'left') { return 1 }
    if ($kinds -contains 'no' -or $kinds -contains 'notstarted') { return 2 }
    return 0
}

# The tasks of step 5 that change something. A task that only reads and fails before anything was
# changed for its VM does not end the list: the VM was stopped, nothing was harmed.
$script:MoveChangeSteps = @('I.2', 'I.4', 'O.2', 'O.3', 'R.1')

# What the tasks of one VM came to, from the rows of its flow: @{ Kind; Text }. A failed task, the
# reasons of the check, a no, a task left out, or all done (Kind moved).
function Get-MoveFlowOutcome {
    param($Ctx)
    $rows = @($Ctx.Rows | Where-Object { $_ })
    $fail = @($rows | Where-Object { $_.Result -eq 'FAIL' }) | Select-Object -First 1
    $changed = ($Ctx.Touched -or $Ctx.Started -or $script:MoveChangeSteps -contains "$($fail.Id)")
    if ($fail -and -not $changed) { return @{ Kind = 'blocked'; Text = "not moved: task $($fail.Id) failed before anything was changed: $($fail.Detail)" } }
    if ($fail) { return @{ Kind = 'failed'; Text = "failed at $($fail.Id): $($fail.Detail)" } }
    $why = @($Ctx.Blocked | Where-Object { $_ })
    if ($why.Count -gt 0) {
        $more = ''
        if ($why.Count -gt 1) { $more = " (and $($why.Count - 1) more)" }
        return @{ Kind = 'blocked'; Text = "not moved: $($why[0])$more" }
    }
    if (@($rows | Where-Object { $_.Result -eq 'STOP' }).Count -gt 0) { return @{ Kind = 'no'; Text = 'stopped by you' } }
    $out = @($rows | Where-Object { $_.Result -eq 'SKIP' -and $_.Detail }) | Select-Object -First 1
    if ($out) { return @{ Kind = 'blocked'; Text = "not moved: $($out.Detail)" } }
    return @{ Kind = 'moved'; Text = 'moved' }
}

# The context of task R.1 for an entry of the record: the VM, its role facts, the way it went.
function New-MoveFinishCtx {
    param($Run, $Entry)
    return @{ Exit = $null; Run = $Run; Entry = $Entry; Id = "$($Entry.id)"; Name = "$($Entry.vm)"; Way = "$($Entry.way)"; Node = $null; Vm = $null
        StateBefore = ''; Halt = ''; Blocked = @(); Group = $Entry.group }
}

# Task R.1 as a flow of its own: puts the VM of an entry back under the cluster's care, on the node
# where it is found now (flow F, and after a move from the cluster that did not happen). The entry
# gets 'role made again' (way 'to this server') or 'role made' (way 'to the cluster'); after a no, a
# failure or a task left out it keeps its result with a note. Once the role is back, the start of a VM
# whose copy was broken off, and then the removal of what is left of the copy, are offered in the same
# pass (Request-MoveBrokenStartAfterRole). Returns the exit code: 0 done, 1 left out (the VM or its
# node cannot be used now), 2 no, 3 failed.
function Invoke-MoveFinish {
    param($Run, $Entry, [string]$Title = '')
    if (-not $Title) { $Title = "Finish what was left: $($Entry.vm)" }
    $ctx = New-MoveFinishCtx -Run $Run -Entry $Entry
    $flow = Invoke-FlowSteps -Title $Title -Steps @(New-MoveCareOnStep -Id 'R.1' -Ctx $ctx) -Ctx $ctx
    $row = @($flow.Rows)[0]
    $code = @{ OK = 0; SKIP = 1; STOP = 2; FAIL = 3 }["$($row.Result)"]
    if ($null -eq $code) { $code = 1 }
    if ($code -eq 0) {
        $Entry.result = 'role made again'
        if ("$($Entry.way)" -eq 'to the cluster') { $Entry.result = 'role made' }
    }
    else {
        $what = "$($row.Detail)"
        if (-not $what) { $what = 'declined' }
        $Entry.note = "R.1 was not done: $what"
    }
    $null = Save-MoveRecord -Record $Run.Record
    if ($code -eq 0) { Request-MoveBrokenStartAfterRole -Run $Run -Id "$($Entry.id)" }
    return $code
}
