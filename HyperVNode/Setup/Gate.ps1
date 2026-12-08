# Phase 1, between the dry run and the steps: what ends the phase there.

# Prints the reasons that stop the phase. A session that cannot ask ends here, after the dry run:
# exit code 0, or 1 with a reason to stop.
function Close-SetupPlan {
    param($State)
    foreach ($reason in $State.Blocked) { Write-Line 'FAIL' $reason }
    if (Test-CanAsk) { return }
    Write-Host ''
    $State.Exit = 0
    if ($State.Blocked.Count -gt 0 -or $State.Missing.Count -gt 0) { $State.Exit = 1 }
    if ($State.Todo -eq 0 -and $State.Exit -eq 0) { Write-Line 'INFO' 'DRY RUN: nothing was changed, and phase 1 has nothing left to do.'; return }
    Write-Line 'INFO' ('DRY RUN: nothing was changed. This session cannot ask: to make the changes, start Setup-HyperVNode.ps1 ' +
        'at the console of the server and choose phase 1.')
}

# Before any step: ends the phase on a reason to stop or a missing setting (exit code 1), when
# only the restart for Hyper-V is left (10), and on a port that the switch cannot use (1).
function Test-SetupChanges {
    param($Cfg, $State)
    if ($State.Blocked.Count -gt 0) { $State.Exit = 1; return }
    if ($State.Missing.Count -gt 0) {
        Write-Line 'FAIL' ("Missing setting(s): $($State.Missing -join ', '). Put them in the JSON file, " +
            'or start the wizard without -ConfigFile to be asked.')
        $State.Exit = 1
        return
    }
    if ($State.Todo -eq 0 -and $State.Role -eq 'RestartPending') {
        Request-SetupRestart -Cfg $Cfg
        $State.Exit = 10
        return
    }
    if ($State.Running -and $State.SwitchState -eq 'absent') {
        $why = Get-AdapterProblem -Names $Cfg.NetAdapterName -Plan $State.Ports -SwitchName $Cfg.SwitchName
        if ($why) { Write-Line 'FAIL' "1.6 Switch: $why"; $State.Exit = 1 }
    }
}

# Only the restart for Hyper-V is left: says so and, with RestartIfNeeded, restarts Windows after
# a typed yes.
function Request-SetupRestart {
    param($Cfg)
    Write-Section 'RESTART'
    Write-Line 'WARN' 'Nothing else is left to do before Windows restarts for Hyper-V. After the restart choose phase 1 again: it goes on at step 1.5.'
    if (-not $Cfg.RestartIfNeeded) { return }
    if (Read-TypedYes -Question 'Restart Windows now?' -Why 'Anything else than the typed yes: you restart it later yourself.') { Restart-ForHyperV }
}
