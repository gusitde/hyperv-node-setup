# Phase 5: what the flows share at their start and at their end: the gates of a flow, the live
# question, the result of each VM, when the list ends, the end table, the exit code, and the small
# flow that puts a VM back under the cluster's care (flow F, and R.1 after a move that did not
# happen).

# The flows that need the path proven for this cluster. Says so and returns $false when it is not.
function Test-MoveFlowProof {
    param($Run)
    if (Test-MoveProof -Record $Run.Record -Cluster $Run.Cluster) { return $true }
    Write-Line 'FAIL' "The path is not proven yet: choose 'Prove the path' first."
    return $false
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
# whether the old disk files stay at the source (Confirm-KeepOldFiles).
function Set-MoveRunLive {
    param($Run, [object[]]$Rows)
    if (-not $Run.Method -and $Run.Record -and $Run.Record.Proof) { $Run.Method = "$($Run.Record.Proof.method)" }
    $Run.Live = Confirm-LiveMoves -Rows $Rows -Copy:($Run.Method -eq 'copy')
    if ($Run.Live -eq 'yes') { $Run.LiveAt = Get-TimeStamp }
    $Run.Keep = Confirm-KeepOldFiles -Run $Run -Rows $Rows
}

# True when a result of this kind ends the list: the VMs after it are not started. A step failed
# for the VM, or it is left on a node without the cluster's care.
function Test-MoveListEnds {
    param([string]$Kind)
    return (@('failed', 'left') -contains $Kind)
}

# Notes the result of one VM in the end table of the run. Kind: moved, no (the operator said no),
# blocked (something stopped it), failed (a step failed), left (it is on a node without the cluster's
# care), notstarted. A result that ends the list says so in Run.Ended.
function Add-MoveResult {
    param($Run, [string]$Name, [string]$Result, [string]$On, [int]$Seconds = -1, [string]$Kind)
    $Run.Results = @($Run.Results) + @([pscustomobject]@{ VM = $Name; Result = $Result; Time = (Format-StepTime $Seconds); 'Now on' = $On; Kind = $Kind })
    if ($Run.Ended -or -not (Test-MoveListEnds -Kind $Kind)) { return }
    $Run.Ended = "$Name failed first"
    if ($Kind -eq 'left') { $Run.Ended = "$Name was left without the cluster's care" }
}

# The longest result that still stands in a table: a longer one (a failure with its reason) is
# broken in the middle of the columns by the window (seen on a real server).
$script:MoveEndTextMax = 60

# What the time of a VM in the end table measures, by how the run moved (Run.Method): how long the VM
# was off for its move by copy, or how long Hyper-V's live move took. A move step's own time is longer.
function Get-MoveEndTimeText {
    param($Run)
    $what = 'how long the move of the VM itself took'
    if ("$($Run.Method)" -eq 'copy') {
        $what = 'how long the VM was off for its move by copy, from its shut-down until it was started again (registered, for a VM that was off)'
    }
    elseif ("$($Run.Method)" -eq 'live') { $what = "how long Hyper-V's move of the running VM (Move-VM) took" }
    return "Time: $what. The time of the move step (I.4, O.2) in the table of each VM is longer: it holds the reads and checks of the step too."
}

# The end of a run: every marked VM with its result, its time and where it is now. A table while
# every result is short; else one line for each VM. Then what the time measures (when a VM has one),
# and a line for each card of a VM that arrived whose switch name the destination lacked (Get-MoveCardFates).
function Write-MoveEndTable {
    param($Run)
    Write-Section 'THE VMS OF THIS RUN'
    $rows = @($Run.Results | Where-Object { $_ })
    if (@($rows | Where-Object { "$($_.Result)".Length -gt $script:MoveEndTextMax }).Count -eq 0) {
        Write-Table ($rows | ForEach-Object { [pscustomobject]@{ VM = $_.VM; Result = $_.Result; Time = $_.Time; 'Now on' = $_.'Now on' } })
    }
    else { foreach ($r in $rows) { Write-Line 'INFO' "$($r.VM) (now on $($r.'Now on'), time $($r.Time)): $($r.Result)" } }
    if (@($rows | Where-Object { "$($_.Time)" -ne '-' }).Count -gt 0) { Write-Line 'INFO' (Get-MoveEndTimeText -Run $Run) }
    foreach ($note in @($Run.CardNotes | Where-Object { $_ })) { Write-Line 'INFO' $note }
}

# After flow O: when every VM of the run is moved, and the ones on a node without the cluster's care
# are there by a plain no at step O.3 or because this server makes no role (Run.NoCare: their entries
# are closed), the first page says "done" with their number (Set-PhaseNoCare). The exit code stays 1.
function Set-MoveRunNote {
    param($Run)
    $left = @($Run.Results | Where-Object { "$($_.Kind)" -eq 'left' })
    if ($left.Count -eq 0 -or @($Run.Results | Where-Object { "$($_.Kind)" -notin 'moved', 'left' }).Count -gt 0) { return }
    if (@($left | Where-Object { @($Run.NoCare) -notcontains "$($_.VM)" }).Count -gt 0) { return }
    Set-PhaseNoCare -Count $left.Count
}

# The exit code of a flow over its VMs: 3 when a step failed for any VM; else 1 when a VM was not
# moved because something stopped it, or is left on a node without the cluster's care; else 2 when
# the operator said no to a VM; else 0.
function Get-MoveRunExit {
    param($Run)
    $kinds = @($Run.Results | ForEach-Object { "$($_.Kind)" })
    if ($kinds -contains 'failed') { return 3 }
    if ($kinds -contains 'blocked' -or $kinds -contains 'left') { return 1 }
    if ($kinds -contains 'no') { return 2 }
    return 0
}

# The steps of phase 5 that change something. A step that only reads and fails before anything was
# changed for its VM does not end the list: the VM was stopped, nothing was harmed.
$script:MoveChangeSteps = @('I.2', 'I.4', 'O.2', 'O.3', 'R.1')

# What the steps of one VM came to, from the rows of its flow: @{ Kind; Text }. A failed step, the
# reasons of the check, a no, a step left out, or all done (Kind moved).
function Get-MoveFlowOutcome {
    param($Ctx)
    $rows = @($Ctx.Rows | Where-Object { $_ })
    $fail = @($rows | Where-Object { $_.Result -eq 'FAIL' }) | Select-Object -First 1
    $changed = ($Ctx.Touched -or $Ctx.Started -or $script:MoveChangeSteps -contains "$($fail.Id)")
    if ($fail -and -not $changed) { return @{ Kind = 'blocked'; Text = "not moved: step $($fail.Id) failed before anything was changed: $($fail.Detail)" } }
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

# The context of step R.1 for an entry of the record: the VM, its role facts, the way it went.
function New-MoveFinishCtx {
    param($Run, $Entry)
    return @{ Exit = $null; Run = $Run; Entry = $Entry; Id = "$($Entry.id)"; Name = "$($Entry.vm)"; Way = "$($Entry.way)"; Node = $null; Vm = $null
        StateBefore = ''; Halt = ''; Blocked = @(); Group = $Entry.group }
}

# Step R.1 as a flow of its own: puts the VM of an entry back under the cluster's care, on the node
# where it is found now (flow F, and after a move from the cluster that did not happen). The entry
# gets 'role made again' (way 'to this server') or 'role made' (way 'to the cluster'); after a no, a
# failure or a step left out it keeps its result with a note. Once the role is back, the start of a VM
# whose copy was broken off is offered in the same pass (Request-MoveBrokenStartAfterRole). Returns the
# exit code: 0 done, 1 left out (the VM or its node cannot be used now), 2 no, 3 failed.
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
