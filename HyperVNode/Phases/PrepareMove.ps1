# Prepare the test VM for a move, an entry of the first page for the time after the operating system
# is installed in the VM: the ISO leaves the VM (an attached ISO stops a move with error
# 0xC03A0014) and, when the VM is off, its disk becomes the first boot device. Each change is a
# step: explained, asked, made, and checked by reading the VM again.

# Step M.1: takes the ISO out of every DVD drive that holds one.
function Remove-PrepareMoveIso {
    param($Ctx)
    foreach ($d in @($Ctx.Dvds)) {
        Set-VMDvdDrive -VMName $Ctx.Cfg.VMName -ControllerNumber $d.ControllerNumber -ControllerLocation $d.ControllerLocation -Path $null
    }
    Write-Line 'OK' 'M.1 done: the ISO was taken out'
}

# The ISOs still in a DVD drive of the test VM, by path.
function Get-PrepareMoveIsoLeft {
    param($Cfg)
    return @(Get-VMDvdDrive -VMName $Cfg.VMName | Where-Object { $_.Path } | ForEach-Object { "$($_.Path)" })
}

# The DVD drives are read back until they are empty, for at most the seconds of the setting
# SettleSeconds: on a running VM Set-VMDvdDrive returns before Hyper-V has let go of the media
# (seen on a real server: the path is still shown right after the command and is gone seconds later).
function Test-PrepareMoveIso {
    param($Ctx)
    $cfg = $Ctx.Cfg
    $wait = @{ Read = { Get-PrepareMoveIsoLeft -Cfg $cfg }; Done = { param($l) $l.Count -eq 0 }
        Seconds = [int]$cfg.SettleSeconds; PollSeconds = [int]$cfg.PollSeconds }
    $left = @(Wait-ForValue @wait)
    return (New-StepCheck -Ok ($left.Count -eq 0) -Good "the DVD drive of $($cfg.VMName) is empty" -Bad "still attached: $($left -join '; ')")
}

# Step M.2: the disk of the VM becomes its first boot device.
function Set-PrepareMoveBoot {
    param($Ctx)
    $disk = Get-VMHardDiskDrive -VMName $Ctx.Cfg.VMName | Select-Object -First 1
    if (-not $disk) { throw "the VM $($Ctx.Cfg.VMName) has no disk" }
    Set-VMFirmware -VMName $Ctx.Cfg.VMName -FirstBootDevice $disk
    Write-Line 'OK' 'M.2 done: the VM starts from its disk'
}

# The first boot device of the VM, where this host shows it. Returns @{ State; Path }: State is
# disk (the VM starts from its disk: the first entry is the disk itself, or the boot manager that
# an installed system put on a disk, such as "Windows Boot Manager"), other, or unknown (the boot
# order cannot be read here).
function Get-PrepareMoveBoot {
    param($Cfg)
    $first = $null
    if (Get-Command -Name Get-VMFirmware -ErrorAction SilentlyContinue) {
        $first = @((Get-VMFirmware -VMName $Cfg.VMName -ErrorAction SilentlyContinue).BootOrder)[0]
    }
    if (-not $first) { return @{ State = 'unknown'; Path = '' } }
    # An entry of the type File has no device: its firmware path names the disk partition (\HD(...)) and the boot file on it.
    if ("$($first.BootType)" -eq 'File' -and "$($first.FirmwarePath)" -like '\HD(*') { return @{ State = 'disk'; Path = "$($first.Description)" } }
    if (-not $first.Device) { return @{ State = 'unknown'; Path = '' } }
    $disk = Get-VMHardDiskDrive -VMName $Cfg.VMName | Select-Object -First 1
    $state = 'other'
    if ($disk -and "$($disk.Path)" -and "$($first.Device.Path)" -eq "$($disk.Path)") { $state = 'disk' }
    return @{ State = $state; Path = "$($first.Device.Path)" }
}

# The first boot device is read back; where it cannot be read, the check says so and does not
# fail the step.
function Test-PrepareMoveBoot {
    param($Ctx)
    $boot = Get-PrepareMoveBoot -Cfg $Ctx.Cfg
    if ($boot.State -eq 'unknown') { return (New-StepCheck -Ok $true -Good 'the boot order was set; it could not be read back here') }
    return (New-StepCheck -Ok ($boot.State -eq 'disk') -Good "the first boot device is the disk $($boot.Path)" -Bad "the first boot device is $($boot.Path)")
}

# The steps: the ISO, the boot order (made for a VM that is off and does not start from its disk
# already; for a running VM the step is left out with $BootKept as its reason, so that its row says
# SKIP, not DONE), and the readiness list. Each change is asked on its own; there is no dry run before.
function Get-PrepareMoveSteps {
    param($Cfg, [object[]]$Dvds, [bool]$BootDue, [string]$BootKept = '')
    $isos = @($Dvds | ForEach-Object { "  $($_.Path)" })
    $one = @{ Id = 'M.1'; Name = 'ISO out of the VM'; Needed = ($isos.Count -gt 0); Changes = 'vm'; Command = 'Set-VMDvdDrive -Path $null'
        What = @("takes the ISO out of the DVD drive of $($Cfg.VMName). The drive stays, and the file stays on the data volume:") + $isos
        Why = 'a VM with an ISO attached cannot move: Hyper-V stops the move with error 0xC03A0014.' }
    $two = @{ Id = 'M.2'; Name = 'Boot from the disk'; Needed = ($BootDue -or [bool]$BootKept); Changes = 'vm'; OnNo = 'skip'
        Command = 'Set-VMFirmware -FirstBootDevice'; Ready = { param($c) "$($c.BootKept)" }
        What = "makes the disk of $($Cfg.VMName) its first boot device."
        Why = 'the VM then starts from its installed system at once, and does not try the empty DVD drive first.' }
    $three = @{ Id = 'M.3'; Name = 'Verify'; What = 'reads the readiness checks of the test VM and of this host (the list READY TO MOVE?).'
        Why = 'the list says what still stops a move of this VM, if anything.' }
    $read = { param($c) $c.Ready = @(Get-ReadinessReport $c.Cfg); $null = Write-Readiness $c.Ready }
    return @(
        (New-FlowStep @one -Action { param($c) Remove-PrepareMoveIso -Ctx $c } -Check { param($c) Test-PrepareMoveIso -Ctx $c }),
        (New-FlowStep @two -Action { param($c) Set-PrepareMoveBoot -Ctx $c } -Check { param($c) Test-PrepareMoveBoot -Ctx $c }),
        (New-FlowStep @three -Action $read -Check { param($c) Test-SetupReady -State $c }))
}

# The entry. Returns the exit code: 0 no FAIL is left in the readiness list, 1 it cannot go on or a
# FAIL is left, 2 stopped by the operator, 3 a step failed.
function Invoke-PrepareMove {
    param($Cfg)
    Write-Title 'Prepare the test VM for a move'
    Write-Explain 'For the time after the operating system is installed in the test VM. It changes that VM only.'
    if (Test-ThisIsClusterNode) { return 1 }
    if (Stop-AtOpenFolder -What 'The preparation of the test VM') { return 1 }
    if (Test-HyperVMissing) { return 1 }
    $vm = Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $vm) { Write-Line 'FAIL' "There is no VM named $($Cfg.VMName): phase 1 builds it."; return 1 }
    $dvds = @(Get-VMDvdDrive -VMName $Cfg.VMName | Where-Object { $_.Path })
    $isOff = ("$($vm.State)" -eq 'Off')
    $kept = ''
    if (-not $isOff) { $kept = 'the VM is running: its boot order stays (an empty DVD drive is skipped at start-up)' }
    $bootDue = ($isOff -and (Get-PrepareMoveBoot -Cfg $Cfg).State -ne 'disk')
    $ctx = @{ Exit = $null; Cfg = $Cfg; Dvds = $dvds; Ready = @(); BootKept = $kept }
    $steps = Get-PrepareMoveSteps -Cfg $Cfg -Dvds $dvds -BootDue $bootDue -BootKept $kept
    $run = Invoke-FlowSteps -Title 'Prepare the test VM for a move' -Steps $steps -Ctx $ctx
    if ($run.Exit -ne 0) { return $run.Exit }
    return [int](@($ctx.Ready | Where-Object { $_.Result -eq 'FAIL' }).Count -gt 0)
}
