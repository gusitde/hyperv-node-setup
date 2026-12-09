# Phase 1, reading: the server as it is (disks, role, ports, answers, the place, the host).

# Reads the disks, the Hyper-V role and the ports and prints PORTS. Ends the phase on a Windows
# without Server Manager.
function Read-SetupServer {
    param($Cfg, $State)
    $disks = @(Get-Disk)
    $protected = Get-ProtectedDisks -Disks $disks
    $rows = @($disks | Sort-Object Number | ForEach-Object { Get-DiskRow -Disk $_ -Protected $protected -MinBytes $Cfg.MinBytes })
    $State.Disks = $disks; $State.Protected = $protected; $State.DiskRows = $rows
    $role = Get-HyperVRoleState
    $State.Role = $role
    if ($role -eq 'NoServerManager') { Write-Line 'FAIL' 'Get-WindowsFeature is missing: this needs Windows Server.'; $State.Exit = 1; return }
    $State.Running = ($role -eq 'Running')
    $ports = @(Get-PortPlan)
    # Names held by another adapter are settled first, so the table, the window and the saved
    # answers use the name each port will really have.
    $State.PortWarn = @(Set-PortRenameHolds -Plan $ports)
    $State.Ports = $ports
    Write-Section 'PORTS'
    Show-Ports $ports
}

# Way 1, the questions: asks what the settings do not hold yet, in a session that can ask. Ends the
# phase when the answers are cancelled or not valid. Settings from a JSON file are never asked.
function Read-SetupAnswers {
    param($Cfg, $State)
    # Saved answers of an earlier run count as given: only what they do not hold is asked
    # (for example the place for the VMs, after an update of the script).
    $asked = ((Test-CanAsk) -and ($Cfg.Source -eq 'questions' -or "$($Cfg.Source)".StartsWith('saved answers')))
    $State.Asked = $asked
    if (-not $asked) { return }
    $code = Invoke-Wizard -Cfg $Cfg -Protected $State.Protected -Running $State.Running -Ports $State.Ports
    if ($code -ne 0 -and -not (Test-CanAsk)) {
        # Nobody stopped anything: the questions ran out of answers. That is "cannot go on" (1), not "stopped by you" (2).
        Write-Line 'FAIL' ('The questions were not answered to the end: this session cannot ask. Nothing was changed. ' +
            'Start the wizard at the console of the server, or give the settings in a file (-ConfigFile).')
        $State.Exit = 1
        return
    }
    if ($code -eq 2) { Write-Line 'INFO' 'Cancelled. Nothing was changed.'; $State.Exit = 2; return }
    if ($code -ne 0) { Write-Line 'FAIL' 'No valid answer. Nothing was changed.'; $State.Exit = 1; return }
}

# The ports given for the switch (numbers or names) become port names, and the VLAN ID of the VM's
# card, when it was not given, comes from the host's card on a switch that exists or from the
# drivers of the ports. Ends the run on a port that this server does not have.
function Resolve-SetupPorts {
    param($Cfg, $State)
    $asked = $State.Asked
    $ports = $State.Ports
    $swExists = $false
    if ($Cfg.SwitchName -and (Get-Command -Name Get-VMSwitch -ErrorAction SilentlyContinue)) { $swExists = ((Get-SwitchState $Cfg) -eq 'ready') }
    if ($swExists -and -not $asked -and $Cfg.Given -notcontains 'VMVlanId' -and [int]$Cfg.VMVlanId -eq 0 -and
        (Get-Command -Name Get-VMNetworkAdapterVlan -ErrorAction SilentlyContinue)) {
        $cardVlan = Get-HostCardVlanId -Cfg $Cfg
        if ($cardVlan -gt 0) {
            $Cfg.VMVlanId = $cardVlan
            Write-Line 'INFO' "VMVlanId: VLAN $($Cfg.VMVlanId) of the host's card on '$($Cfg.SwitchName)'; set VMVlanId to change it."
        }
    }
    if (@($Cfg.NetAdapterName).Count -gt 0 -and -not $swExists) {
        $sel = Resolve-PortSelection -Tokens $Cfg.NetAdapterName -Plan $ports -Map @(Read-PortNameMap)
        if ($sel.Error) { Write-Line 'FAIL' "NetAdapterName: $($sel.Error)"; $State.Exit = 1; return }
        $Cfg.NetAdapterName = $sel.Targets
        $hv = Get-HostVlan -Cfg $Cfg -Plan $ports
        if ($hv -gt 0 -and -not $asked -and $Cfg.Given -notcontains 'VMVlanId' -and [int]$Cfg.VMVlanId -eq 0) {
            $Cfg.VMVlanId = $hv
            Write-Line 'INFO' "VMVlanId: VLAN $hv of the ports (their driver tagged the VMs' traffic too); set VMVlanId to change it."
        }
    }
    $State.Renames = @($ports | Where-Object { $_.Current -ne $_.Target })
}

# Reads the place for the VMs: the data volume when it exists; otherwise prints STORAGE and takes
# the place named by DataTarget, or the disk that qualifies by itself. Ends the run when the drive
# letter is taken or the place cannot be used.
function Read-SetupStorage {
    param($Cfg, $State)
    $volume = Get-DataVolumeState -Cfg $Cfg
    $State.Volume = $volume
    if ($volume.State -eq 'conflict') { Write-Line 'FAIL' $volume.Detail; $State.Exit = 1; return }
    if ($volume.State -eq 'ready' -and $Cfg.DataTarget) {
        Write-Line 'INFO' "DataTarget '$($Cfg.DataTarget)' is not used: $($Cfg.DriveLetter): exists and is the place for the VMs."
    }
    if ($volume.State -eq 'absent') {
        $cands = @(Get-StorageCandidates -Disks $State.Disks -Protected $State.Protected)
        Write-Section 'STORAGE'
        if ($cands.Count -gt 0) { Show-Storage $cands } else { Write-Line 'INFO' 'No volume, free space or empty disk of 100 GB or more qualifies.' }
        Write-StorageWhyNot -Empty ($cands.Count -eq 0)
        if ($Cfg.DataTarget -or $Cfg.DataTargetId) { Resolve-SetupTarget -Cfg $Cfg -State $State -Cands $cands }
        else { Select-SetupDisk -Cfg $Cfg -State $State -Cands $cands }
    }
}

# The place named by DataTarget (or by its saved identity), found in the STORAGE list. Ends the run
# when it is not in the list, or in use so that it keeps its letter.
function Resolve-SetupTarget {
    param($Cfg, $State, $Cands)
    $found = Resolve-DataTarget -Cfg $Cfg -Rows $Cands
    $target = $found.Row
    $State.Target = $target
    if (-not $target) {
        Write-Line 'FAIL' "$($found.Why). $($found.Fix)"
        $State.Exit = 1
        return
    }
    if ($target.Kind -eq 'asis') {
        $text = "{0} is in use ({1}) and keeps its letter. To put the VMs on it as it is, set DriveLetter to {2} and DataTarget to empty."
        Write-Line 'FAIL' ($text -f $target.Key, $target.Users, $target.Letter)
        $State.Exit = 1
        return
    }
    if ($found.Note) { Write-Line 'INFO' $found.Note }
    $Cfg.DataTarget = $target.Key
    $Cfg.DataTargetId = Get-PlaceId $target
}

# The DISKS table of the older way to name the place (no DataTarget): every disk and what is done
# with it. USE: an empty PERC virtual disk, taken by itself when it is the only one. CHOOSE: an
# empty disk on another bus, taken only when DiskNumber names it. SKIP: never used; Reason says why.
function Show-SetupDisks {
    param($State)
    Write-Section 'DISKS'
    Write-Line 'INFO' ('The settings name no place (DataTarget): the empty disk marked USE is taken by itself. ' +
        'CHOOSE: only when DiskNumber names it. SKIP: never used.')
    Write-Table ($State.DiskRows | Select-Object Number, Do, Size, Bus, Style, Name, Reason)
}

# No place was named: the one empty PERC virtual disk, or the disk of DiskNumber. Ends the run when
# that disk cannot be used, or when the server has no place at all.
function Select-SetupDisk {
    param($Cfg, $State, $Cands)
    Show-SetupDisks -State $State
    $pick = Select-DataDisk -Cfg $Cfg -Rows $State.DiskRows
    if (-not $pick.Row) {
        if ($Cfg.DiskNumber -ge 0) { Write-Line 'FAIL' "DiskNumber: $($pick.Reason)"; $State.Exit = 1; return }
        if ($Cands.Count -eq 0) { Write-Line 'FAIL' $script:NoPlaceText; $State.Exit = 1; return }
        $pick = $null   # nothing chosen yet: the dry run says that a place is still to name
    }
    elseif ($Cfg.DiskNumber -ge 0 -and -not $Cfg.DiskUniqueId) {
        $Cfg.DiskUniqueId = $pick.Row.UniqueId
        if ($State.Asked) { Save-Answers $Cfg }
    }
    $State.Pick = $pick
}

# Reads what the steps 1.3 to 1.8 start from: the firewall rules, the host settings, the switch and
# the VM. Ends the run when this host cannot make VMs of the configuration version that is wanted.
function Read-SetupHost {
    param($Cfg, $State)
    $running = $State.Running
    $State.FwMissing = @(Get-MissingFirewallRules)
    $State.GuestDue = Test-GuestInstallDue -Cfg $Cfg -VmExists $false
    if ($running) {
        $State.HostChanges = @(Get-HostChanges -Cfg $Cfg -VMHost (Get-VMHost) -Networks @(Get-VMMigrationNetwork))
        $State.SwitchState = Get-SwitchState $Cfg
        $vmExists = [bool](Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue)
        $State.VmExists = $vmExists
        $State.GuestDue = Test-GuestInstallDue -Cfg $Cfg -VmExists $vmExists
        if ($vmExists) { $State.VmOutside = @(Get-NodeVMOutside -Cfg $Cfg -VM (Get-VM -Name $Cfg.VMName | Select-Object -First 1)) }
        if (-not $vmExists -and -not (Test-VersionSupported $Cfg)) {
            Write-Line 'FAIL' "This host cannot create VMs of configuration version $($Cfg.TargetVersion) (Get-VMHostSupportedVersion)."
            $State.Exit = 1
            return
        }
    }
}
