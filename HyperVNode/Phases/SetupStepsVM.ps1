# Phase 1, the steps 1.5 to 1.8 and 1.10: what is done when Hyper-V runs (1.9 is in SetupStepsGuest). While it does not run yet they
# are still to do, and the results table shows them as LEFT.

# Step 1.5: Hyper-V's folders and the live-migration settings of this host.
function New-SetupStepHost {
    param($Cfg, $State)
    $changes = @($State.HostChanges | ForEach-Object { "  $_" })
    if (-not $State.Running) { $changes = @("  Hyper-V's folders in $($Cfg.Root), live migration on, Kerberos sign-in, SMB transport") }
    $step = @{ Id = '1.5'; Name = 'Host settings'; Needed = ($changes.Count -gt 0); Changes = 'server'
        What = @('sets what Hyper-V on this host needs to keep, send and receive VMs:') + $changes
        Why = 'new VMs then land on the data volume, and a live migration signs in with Kerberos and copies over SMB.'
        Command = 'Set-VMHost, Enable-VMMigration, Add-VMMigrationNetwork' }
    $step.Action = { param($c) Set-HostMigration $c.Cfg; Write-Line 'OK' '1.5 Host settings done' }
    $step.Check = { param($c) Test-SetupHost -State $c }
    return (New-FlowStep @step)
}

# What step 1.6 does, in lines: a new switch on the marked ports, or the VLAN move to finish.
function Get-SetupSwitchWhat {
    param($Cfg, $State)
    if ($State.SwitchState -eq 'ready') {
        $ports = (@($State.FinishRows | ForEach-Object { $_.Current }) -join ', ')
        return @("finishes the VLAN move that an earlier run left half done on '$($Cfg.SwitchName)':",
            "  VLAN $($State.FinishRows[0].Vlan) leaves the driver of $ports; the host's card on the switch carries it then.")
    }
    $what = @("makes the external virtual switch '$($Cfg.SwitchName)' on $($State.PortText).")
    $what += @($State.SwitchBits | ForEach-Object { "  - $_" })
    if ($State.HostOnPorts) {
        $what += 'If the network of the host does not come back within 120 seconds, the switch is removed again and the ports get their'
        $what += 'VLAN and address back.'
    }
    if ($State.TeamWarn) { $what += "Note: $($State.TeamWarn)." }
    return $what
}

# Step 1.6: the external virtual switch.
function New-SetupStepSwitch {
    param($Cfg, $State)
    $todo = ($State.SwitchState -ne 'ready' -or @($State.FinishRows).Count -gt 0)
    $step = @{ Id = '1.6'; Name = 'Switch'; Needed = $todo; Changes = 'server'
        Why = 'the VMs reach the network through this switch. Its name must equal the switch name on the cluster nodes:',
        'a moved VM is connected again by that name.'
        Command = 'New-VMSwitch (-EnableEmbeddedTeaming for two ports); Set-VMNetworkAdapterVlan; Set-NetAdapterAdvancedProperty' }
    if ($todo) { $step.What = @(Get-SetupSwitchWhat -Cfg $Cfg -State $State) }
    if ($State.HostOnPorts) { $step.Marks = @('THE NETWORK DROPS FOR SOME SECONDS') }
    $step.Action = { param($c) Invoke-SetupStepSwitch -Cfg $c.Cfg -State $c }
    $step.Check = { param($c) Test-SetupSwitch -State $c }
    return (New-FlowStep @step)
}

# Step 1.7: the installation ISO is copied to the data volume.
function New-SetupStepIso {
    param($Cfg, $State)
    $source = Get-SetupIsoPath -Cfg $Cfg -Target $State.Target
    $step = @{ Id = '1.7'; Name = 'ISO'; Needed = (-not $State.VmExists); Changes = 'server'; Command = 'Copy-Item'
        What = "copies the installation ISO $source to $($Cfg.IsoDir). A copy that is there already is kept when it is the same file."
        Why = 'the VM starts from it to install its operating system. On the data volume it stays there for the VM,',
        'whatever happens to the place it came from.' }
    $step.Action = { param($c) Invoke-SetupStepIso -Cfg $c.Cfg -State $c }
    $step.Check = { param($c) Test-SetupIso -State $c }
    return (New-FlowStep @step)
}

# Step 1.8: the test VM.
function New-SetupStepVM {
    param($Cfg, $State)
    if ($State.VmExists -and @($State.VmOutside).Count -gt 0) { return (New-SetupStepVMHome -Cfg $Cfg -State $State) }
    $vlan = 'no VLAN'
    if ([int]$Cfg.VMVlanId -gt 0) { $vlan = "VLAN $($Cfg.VMVlanId)" }
    $step = @{ Id = '1.8'; Name = 'Test VM'; Needed = (-not $State.VmExists); Changes = 'server'
        What = "builds the VM $($Cfg.VMName): Generation 2, configuration version $($Cfg.TargetVersion), $($Cfg.CpuCount) virtual processors,",
        "$($Cfg.MemoryGB) GB memory, a $($Cfg.DiskGB) GB disk on $($Cfg.DriveLetter):, Secure Boot ($($Cfg.GuestOS)), the ISO in its DVD drive,",
        "its network card on '$($Cfg.SwitchName)' with $vlan. The VM is not started."
        Why = 'built like this it can move to the cluster as it is: the destination runs this version, and processor compatibility is on,',
        'so the VM does not depend on the processor model of this host. No virtual TPM: its keys would have to move too.'
        Command = 'New-VM -Generation 2 -Version; Set-VMProcessor -CompatibilityForMigrationEnabled; Set-VMFirmware; Add-VMDvdDrive' }
    $step.Action = { param($c) Invoke-SetupStepVM -Cfg $c.Cfg -State $c }
    $step.Check = { param($c) Test-SetupVM -State $c }
    return (New-FlowStep @step)
}

# Step 1.10: the readiness list of the test VM and of this host. It only reads.
function New-SetupStepVerify {
    $step = @{ Id = '1.10'; Name = 'Verify'
        What = 'reads the readiness checks of the test VM and of this host (the list READY TO MOVE?).'
        Why = 'the phase is done when the server shows it, not when the commands ran. A FAIL in the list is work for later:',
        'the ISO leaves the VM after its operating system is installed, and phase 2 links the cluster.' }
    $step.Action = { param($c) $c.Ready = @(Get-ReadinessReport $c.Cfg); $null = Write-Readiness $c.Ready }
    $step.Check = { param($c) Test-SetupReady -State $c }
    return (New-FlowStep @step)
}
