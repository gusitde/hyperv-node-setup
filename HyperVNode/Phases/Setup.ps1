# Phase 1: set up this node. The server is read, the settings that are still missing are asked,
# the dry run shows what would change, and then every change is a step of its own: explained,
# asked, made, and checked by reading the server again.

# The nine steps of phase 1, each with what it has to do on this server.
function Get-SetupSteps {
    param($Cfg, $State)
    return @(
        (New-SetupStepPorts -State $State),
        (New-SetupStepStorage -Cfg $Cfg -State $State),
        (New-SetupStepFirewall -State $State),
        (New-SetupStepRole -Cfg $Cfg -State $State),
        (New-SetupStepHost -Cfg $Cfg -State $State),
        (New-SetupStepSwitch -Cfg $Cfg -State $State),
        (New-SetupStepIso -Cfg $Cfg -State $State),
        (New-SetupStepVM -Cfg $Cfg -State $State),
        (New-SetupStepVerify))
}

# Reads the server, asks what is missing and shows the dry run. Each part can end the phase: it
# then leaves the exit code in State.Exit, and the parts after it are not run.
function Read-PhaseSetup {
    param($Cfg, $State)
    Read-SetupServer -Cfg $Cfg -State $State
    if ($null -eq $State.Exit) { Read-SetupAnswers -Cfg $Cfg -State $State }
    if ($null -eq $State.Exit) { Resolve-SetupPorts -Cfg $Cfg -State $State }
    if ($null -eq $State.Exit) { Read-SetupStorage -Cfg $Cfg -State $State }
    if ($null -eq $State.Exit) { Read-SetupHost -Cfg $Cfg -State $State }
    if ($null -eq $State.Exit) { Write-SetupPlan -Cfg $Cfg -State $State }
    if ($null -eq $State.Exit) { Close-SetupPlan -State $State }
    if ($null -eq $State.Exit) { Test-SetupChanges -Cfg $Cfg -State $State }
}

# Closes a pass: the restart that Hyper-V needs, a pass that goes on at once, or the end of the phase.
# Windows restarts by itself (RestartIfNeeded) only when this very pass installed the role: the yes
# to step 1.4 covered that restart, and its text said so. A role that was installed earlier and
# still waits for its restart is restarted only after the typed yes of Request-SetupRestart.
function Complete-PhaseSetup {
    param($Cfg, $State, [int]$Code)
    if ($Code -eq 10 -and -not $State.Installed) { Request-SetupRestart -Cfg $Cfg; return 10 }
    if ($Code -eq 10) {
        Write-Section 'RESTART'
        Write-Line 'WARN' 'Windows must restart for Hyper-V. After the restart start the wizard and choose phase 1 again: it goes on at step 1.5.'
        if ($Cfg.RestartIfNeeded) { Restart-ForHyperV }
        return 10
    }
    if ($Code -ne 0 -or $State.Again) { return $Code }
    Write-Line 'OK' "Phase 1 is complete: this server is a Hyper-V node, and the test VM $($Cfg.VMName) is built."
    Write-NextSteps $Cfg
    return 0
}

# One pass of phase 1. Returns the exit code: 0 complete, 1 it cannot go on, 2 stopped by the
# operator, 3 a step failed, 10 Windows must restart first.
function Invoke-SetupPass {
    param($Cfg, $State)
    $State.Cfg = $Cfg
    Read-PhaseSetup -Cfg $Cfg -State $State
    if ($null -ne $State.Exit) { return $State.Exit }
    if ($State.Todo -gt 0) {
        $stop = Confirm-PhaseSteps -Phase 1
        if ($null -ne $stop) { return $stop }
    }
    $run = Invoke-FlowSteps -Title 'Phase 1 - Set up this node' -Steps (Get-SetupSteps -Cfg $Cfg -State $State) -Ctx $State
    return (Complete-PhaseSetup -Cfg $Cfg -State $State -Code $run.Exit)
}

# Phase 1. Returns the exit code of its last pass. A second pass follows at once when Hyper-V
# started to run without a restart (only its PowerShell commands were missing).
function Invoke-PhaseSetup {
    param($Cfg)
    Write-Title 'Phase 1 - Set up this node'
    Write-Explain 'Turns this server into a Hyper-V node with one test VM: the ports, the place for the VMs, the firewall,',
        'the Hyper-V role, the host settings, the virtual switch, the ISO and the VM. It changes this server only.'
    if (Test-ThisIsClusterNode) { return 1 }
    if (Stop-AtOpenFolder -What 'Phase 1') { return 1 }
    $state = New-SetupState
    $code = Invoke-SetupPass -Cfg $Cfg -State $state
    if (-not $state.Again -or $code -ne 0) { return $code }
    Write-Line 'INFO' 'Hyper-V runs now, without a restart: the phase goes on with the steps 1.5 to 1.9.'
    $state = New-SetupState
    $code = Invoke-SetupPass -Cfg $Cfg -State $state
    if ($state.Again) { Write-Line 'WARN' 'Phase 1 is not complete: choose it again.'; return 1 }
    return $code
}

# What comes after phase 1, in three lines, and where the move is: phase 5.
function Write-NextSteps {
    param($Cfg)
    Write-Section 'NEXT'
    Write-Line 'INFO' "1. Start the VM and install its operating system:  Start-VM $($Cfg.VMName); vmconnect.exe localhost $($Cfg.VMName)"
    Write-Line 'INFO' '2. Then choose "Prepare the test VM for a move" on the first page: the ISO leaves the VM.'
    Write-Line 'INFO' '3. Phase 2 links this host with the Azure Local cluster, phase 3 scans both sides, phase 4 writes the sizing report.'
    Write-Line 'INFO' 'Phase 5 moves VMs between the cluster and this server; its number is typed on the first page.'
}
