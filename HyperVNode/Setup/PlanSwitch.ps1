# Phase 1, the dry run of the steps 1.5 to 1.8: the host settings, the switch, the ISO and the VM.

# The steps 1.5 to 1.8 of the dry run while Hyper-V does not run yet: they come after the restart;
# their settings are checked now. A switch or a VM made earlier is kept.
function Write-SetupPlanBeforeRole {
    param($Cfg, $State)
    Write-Line 'INFO' '1.5 to 1.8 Host settings, switch, ISO and VM: after Hyper-V runs (phase 1 is chosen again then). Their settings are checked now:'
    # A switch or VM made before (Hyper-V installed earlier, hypervisor not started now) is kept.
    $swNow = 'unknown'
    if ($Cfg.SwitchName -and (Get-Command -Name Get-VMSwitch -ErrorAction SilentlyContinue)) { $swNow = Get-SwitchState $Cfg }
    $vmNow = [bool]((Get-Command -Name Get-VM -ErrorAction SilentlyContinue) -and (Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue))
    $State.SwitchState = $swNow; $State.VmExists = $vmNow
    if (-not $Cfg.SwitchName) { $State.Missing += 'SwitchName'; Write-Line 'ASK' '1.6 Switch: its name (must equal the destination)' }
    if ($swNow -eq 'ready') { Write-Line 'OK' "1.6 Switch: '$($Cfg.SwitchName)' (External) exists" }
    elseif (@($Cfg.NetAdapterName).Count -eq 0) { $State.Missing += 'NetAdapterName'; Write-Line 'ASK' '1.6 Switch: its port(s)' }
    else { Write-SetupPlanSwitchLater -Cfg $Cfg -State $State }
    if ($vmNow) { Write-Line 'OK' "1.7 and 1.8 VM: $($Cfg.VMName) exists and is kept as it is" }
    else {
        $vmIn = Test-VMInputs $Cfg
        $State.Missing += $vmIn.Missing; $State.Blocked += $vmIn.Blocked
    }
}

# Step 1.6 of the dry run before Hyper-V runs: the switch that will be made on the chosen ports.
function Write-SetupPlanSwitchLater {
    param($Cfg, $State)
    # Only a WARN before Hyper-V runs: the switch is made after the restart, where the
    # same check refuses it. Refusing now would also stop the Hyper-V install.
    $why = Get-AdapterProblem -Names $Cfg.NetAdapterName -Plan $State.Ports -SwitchName $Cfg.SwitchName
    if ($why) { Write-Line 'WARN' "1.6 Switch (after the restart this stops the run): $why" }
    elseif ($Cfg.SwitchName) {
        Write-Line 'INFO' ("1.6 Switch: '{0}' on {1}{2}" -f $Cfg.SwitchName, $State.PortText, $State.VlanNote)
        if ($State.TeamWarn) { Write-Line 'WARN' "1.6 Switch: $($State.TeamWarn)" }
    }
    if ($State.HostOnPorts -and (Test-RemoteSession)) { Write-Line 'WARN' "1.6 Switch (after the restart): $($State.RemoteWhy)" }
}

# The steps 1.5 to 1.8 of the dry run when Hyper-V runs: the host settings, the switch, the ISO and
# the VM. Ends the phase on a switch that exists but is not External.
function Write-SetupPlanAfterRole {
    param($Cfg, $State)
    $hostChanges = $State.HostChanges
    if ($hostChanges.Count -eq 0) { Write-Line 'OK' "1.5 Host: Hyper-V's default folders in $($Cfg.Root), live migration, Kerberos, SMB, networks" }
    else { $State.Todo += 1; foreach ($c in $hostChanges) { Write-Line 'TODO' "1.5 Host: $c" } }
    Read-SetupVlanFinish -Cfg $Cfg -State $State
    switch ($State.SwitchState) {
        'ready' { Write-SetupPlanSwitchReady -Cfg $Cfg -State $State }
        'wrongtype' { Write-Line 'FAIL' "1.6 Switch: '$($Cfg.SwitchName)' exists but is not External"; $State.Exit = 1; return }
        'absent' { Write-SetupPlanSwitchNew -Cfg $Cfg -State $State }
        default { $State.Todo += 1; $State.Missing += 'SwitchName'; Write-Line 'ASK' '1.6 Switch: its name (must equal the destination) and its port(s)' }
    }
    if ($State.VmExists -and @($State.VmOutside).Count -gt 0) {
        $State.Todo += 1
        Write-Line 'TODO' "1.8 VM: $($Cfg.VMName) exists; its files move to the data volume, into $(Get-NodeVMHome -Cfg $Cfg)"
    }
    elseif ($State.VmExists) { Write-Line 'OK' "1.7 and 1.8 VM: $($Cfg.VMName) exists and is kept as it is" }
    else {
        $State.Todo += 1
        $vmIn = Test-VMInputs $Cfg
        $State.Missing += $vmIn.Missing; $State.Blocked += $vmIn.Blocked
    }
}

# A VLAN move that an earlier run left half done on the switch: the ports whose driver still
# carries the VLAN (State.FinishRows) and whether the host has a card on the switch
# (State.FinishCard).
function Read-SetupVlanFinish {
    param($Cfg, $State)
    $State.FinishCard = $false
    if ($State.SwitchState -eq 'ready') {
        $State.FinishRows = @($State.Ports | Where-Object { $_.Bound -eq $Cfg.SwitchName -and [int]$_.Vlan -gt 0 })
        $State.FinishCard = [bool](Get-VMNetworkAdapter -ManagementOS -SwitchName $Cfg.SwitchName -ErrorAction SilentlyContinue)
        if ($State.FinishRows.Count -gt 0 -and $State.FinishCard) {
            # A host card that already carries a VLAN was set on purpose: nothing to finish.
            if ((Get-HostCardVlanId -Cfg $Cfg) -gt 0) { $State.FinishRows = @() }
        }
    }
}

# Step 1.6 of the dry run for a switch that exists: nothing to do, or the VLAN move to finish.
function Write-SetupPlanSwitchReady {
    param($Cfg, $State)
    $finishRows = $State.FinishRows
    if ($finishRows.Count -gt 0) {
        $State.Todo += 1
        Write-Line 'TODO' ("1.6 Switch: finish the VLAN move: VLAN {0} still set in the drivers of {1}" -f $finishRows[0].Vlan,
            (($finishRows | ForEach-Object { $_.Current }) -join ', '))
        if ($State.FinishCard -and (Test-RemoteSession)) { Add-SetupRemoteNote -State $State }
    }
    else { Write-Line 'OK' "1.6 Switch: '$($Cfg.SwitchName)' (External)" }
}

# Step 1.6 of the dry run for a switch that this phase makes.
function Write-SetupPlanSwitchNew {
    param($Cfg, $State)
    $State.Todo += 1
    if (@($Cfg.NetAdapterName).Count -eq 0) {
        $State.Missing += 'NetAdapterName'
        Write-Line 'ASK' "1.6 Switch: create '$($Cfg.SwitchName)' on the port(s) still to be chosen"
    }
    else {
        Write-Line 'TODO' ("1.6 Switch: create '{0}' on {1}{2}" -f $Cfg.SwitchName, $State.PortText, $State.VlanNote)
        if ($State.TeamWarn) { Write-Line 'WARN' "1.6 Switch: $($State.TeamWarn)" }
        if ($State.HostOnPorts -and (Test-RemoteSession)) { Add-SetupRemoteNote -State $State }
    }
}

# The switch step would cut the remote session this run is in: that stops the phase before its
# first step (the reason is printed with the FAIL lines after the dry run). A session that cannot
# ask only shows the dry run: there it is a warning.
function Add-SetupRemoteNote {
    param($State)
    if (Test-CanAsk) { $State.Blocked += "1.6 Switch: $($State.RemoteWhy)" } else { Write-Line 'WARN' "1.6 Switch: $($State.RemoteWhy)" }
}
