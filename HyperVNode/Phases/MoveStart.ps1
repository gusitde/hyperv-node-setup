# The automatic start action of a VM that a move brings to this server, and of the test VM after the
# proof. A VM under the cluster's care has the start action Nothing: the cluster starts it, not its
# server. In flow I a VM that had a cluster role at I.1 is asked about after task I.5 (default no);
# a VM without one keeps what it has, and the line of I.5 says what that is. In flow T the test VM
# gets back, after its way back (T.6), the start action and the start delay that task T.1 read (the
# trip of the record keeps them); task T.7 says in one line what they are now. A put back that fails
# is a WARN line: the proof of the path does not depend on it.

# What a start action means, in words.
$script:MoveStartWords = @{ Nothing = 'it does not start by itself when this server restarts'
    StartIfRunning = 'it starts by itself when this server restarts, if it was running before'
    Start = 'it starts by itself whenever this server starts' }

# The start action in words: its name and what it means ('' when it is not known).
function Get-MoveStartWords {
    param([string]$Action)
    if (-not $Action) { return 'an automatic start action that could not be read' }
    $means = "$($script:MoveStartWords[$Action])"
    if (-not $means) { return "the automatic start action $Action" }
    return "the automatic start action $Action ($means)"
}

# Task I.5, a VM that came to this server: the line about its start action. A VM that had a cluster
# role at I.1 and has the start action Nothing is asked after the task (StartAsk): a WARN when it ran
# before the move (the cluster started it), an INFO when it was off (nobody started it then). The
# test VM of the proof is not asked: it is empty, and nobody starts it.
function Write-MoveStartLine {
    param($Ctx)
    $now = "$($Ctx.Row.startAction)"
    if ($Ctx.Group -and $now -eq 'Nothing' -and -not $Ctx.Run.Proving) {
        $Ctx.StartAsk = $true
        if ("$($Ctx.StateBefore)" -eq 'Running') {
            Write-Line 'WARN' "$($Ctx.Name) does not start by itself when this server restarts. The cluster started it before. You are asked after this task."
            return
        }
        Write-Line 'INFO' ("$($Ctx.Name) is off, and has the start action Nothing: once you start it, it does not start by itself when this " +
            'server restarts. You are asked after this task.')
        return
    }
    Write-Line 'INFO' "$($Ctx.Name) keeps $(Get-MoveStartWords $now)."
}

# After task I.5: whether the VM shall start by itself when this server restarts (default no). A yes
# sets its start action to StartIfRunning and reads it back.
function Request-MoveStartAction {
    param($Ctx)
    if (-not $Ctx.StartAsk) { return }
    $cmd = "Get-VM -Id $(ConvertTo-QuotedLiteral "$($Ctx.Id)") | Set-VM -AutomaticStartAction StartIfRunning"
    $was = 'the cluster started it before, and on this server nothing does'
    if ("$($Ctx.StateBefore)" -ne 'Running') { $was = 'on this server nothing starts it after a restart' }
    $why = @("Its automatic start action is Nothing: $was.",
        ("A yes sets its automatic start action to 'start if it was running' (StartIfRunning): after a restart of this server it starts again " +
            "when it was running before. Command: $cmd"))
    if (-not (Read-YesNo -Question "Shall $($Ctx.Name) start by itself when this server restarts?" -Why $why)) {
        Write-Line 'INFO' "$($Ctx.Name) keeps $(Get-MoveStartWords 'Nothing'). To change it later: $cmd"
        return
    }
    try {
        Set-VM -VM (Get-MoveVM -Id $Ctx.Id -Fqdn '') -AutomaticStartAction StartIfRunning -ErrorAction Stop
        $now = "$((Get-MoveVM -Id $Ctx.Id -Fqdn '').AutomaticStartAction)"
    }
    catch { Write-Line 'WARN' "The start action of $($Ctx.Name) could not be set ($(Get-MoveErrorLine $_)). Command: $cmd"; return }
    if ($now -eq 'StartIfRunning') { Write-Line 'OK' "checked: $($Ctx.Name) has $(Get-MoveStartWords $now)."; return }
    Write-Line 'WARN' "$($Ctx.Name) has $(Get-MoveStartWords $now) after the change, not StartIfRunning. Command: $cmd"
}

# The start action and the start delay as one text.
function Get-MoveStartText {
    param([string]$Action, [string]$Delay)
    $text = "the automatic start action $Action"
    if ($Delay -ne '') { $text += " with a start delay of $Delay s" }
    return $text
}

# Task T.7: puts back the start action and the start delay of the test VM ($Vm, read here now) that
# task T.1 read, and says in one line what they are now.
function Restore-MoveTestStart {
    param($Ctx, $Vm)
    $want = "$($Ctx.Trip.startAction)"; $delay = "$($Ctx.Trip.startDelay)"
    $now = Get-MoveStartText -Action "$($Vm.AutomaticStartAction)" -Delay "$($Vm.AutomaticStartDelay)"
    if (-not $want) { Write-Line 'INFO' "The test VM has $now; the record holds no start action of task T.1 to put back."; return }
    $same = ("$($Vm.AutomaticStartAction)" -eq $want -and ($delay -eq '' -or "$($Vm.AutomaticStartDelay)" -eq $delay))
    if ($same) { Write-Line 'INFO' "The test VM has $now, as task T.1 read it."; return }
    $set = @{ AutomaticStartAction = $want }
    if ($delay -ne '') { $set['AutomaticStartDelay'] = [int]$delay }
    $then = Get-MoveStartText -Action $want -Delay $delay
    try { Set-VM -VM $Vm @set -ErrorAction Stop; $back = Get-MoveVM -Id $Ctx.Id -Fqdn '' }
    catch { Write-Line 'WARN' "The test VM has $now; putting back $then of task T.1 failed: $(Get-MoveErrorLine $_)"; return }
    $read = Get-MoveStartText -Action "$($back.AutomaticStartAction)" -Delay "$($back.AutomaticStartDelay)"
    if ($read -eq $then -or ("$($back.AutomaticStartAction)" -eq $want -and $delay -eq '')) {
        Write-Line 'INFO' "The test VM has $read again, as task T.1 read it (after its way to the node and back it had $now)."
        return
    }
    Write-Line 'WARN' "The test VM has $read now; $then of task T.1 could not be put back."
}
