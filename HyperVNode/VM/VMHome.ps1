# The files of the test VM and the data volume. A VM that was built before the place for the VMs
# changed has its files on the old place: a move needs them on the data volume (check 3 of the
# readiness list). Step 1.8 of phase 1 moves them there, and the VM keeps running meanwhile.

# The paths of the VM's files: its configuration, its checkpoints, its paging file and its disks.
function Get-NodeVMPaths {
    param($Cfg, $VM)
    $paths = @("$($VM.ConfigurationLocation)", "$($VM.SnapshotFileLocation)", "$($VM.SmartPagingFilePath)")
    $paths += @(Get-VMHardDiskDrive -VMName $Cfg.VMName | ForEach-Object { "$($_.Path)" })
    return @($paths | Where-Object { $_ })
}

# Those of them that are not on the data volume.
function Get-NodeVMOutside {
    param($Cfg, $VM)
    $letter = "$($Cfg.DriveLetter):\"
    return @(Get-NodeVMPaths -Cfg $Cfg -VM $VM | Where-Object { -not $_.StartsWith($letter, [System.StringComparison]::OrdinalIgnoreCase) })
}

# The folder of the test VM on the data volume: <Root>\<VM>, where step 1.8 builds a new VM too.
function Get-NodeVMHome {
    param($Cfg)
    return (Join-Path $Cfg.Root $Cfg.VMName)
}

# Step 1.8 for a VM that is there with its files elsewhere: all its files move to its folder on the
# data volume. A folder that is there already with an owner that is not a trusted account is not
# used: the step fails before anything is put there.
function Move-NodeVMHome {
    param($Cfg)
    $target = Get-NodeVMHome -Cfg $Cfg
    Assert-FolderOwner -Path $target
    Write-Line 'INFO' "Moving the files of $($Cfg.VMName) to $target (the VM keeps its state meanwhile) ..."
    Move-VMStorage -VMName $Cfg.VMName -DestinationStoragePath $target -ErrorAction Stop
    Write-Line 'OK' '1.8 Test VM done: its files are on the data volume'
}

# The VM is read again: none of its files is outside the data volume.
function Test-SetupVMHome {
    param($State)
    $cfg = $State.Cfg
    $vm = Get-VM -Name $cfg.VMName -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $vm) { return (New-StepCheck -Ok $false -Bad "there is no VM named $($cfg.VMName)") }
    $outside = @(Get-NodeVMOutside -Cfg $cfg -VM $vm)
    $good = "every file of $($cfg.VMName) is on $($cfg.DriveLetter): ($(Get-NodeVMHome -Cfg $cfg)); state $($vm.State)"
    return (New-StepCheck -Ok ($outside.Count -eq 0) -Good $good -Bad "still outside the data volume: $($outside -join '; ')")
}

# Step 1.8 for a VM that is there with its files elsewhere.
function New-SetupStepVMHome {
    param($Cfg, $State)
    $step = @{ Id = '1.8'; Name = 'Test VM'; Needed = $true; Changes = 'vm'; Command = 'Move-VMStorage -DestinationStoragePath'
        What = @("moves the files of $($Cfg.VMName) to the data volume, into $(Get-NodeVMHome -Cfg $Cfg). They are now in:") +
        @($State.VmOutside | Select-Object -Unique | ForEach-Object { "  $_" }) + @('The VM keeps its state (running or off) meanwhile.')
        Why = 'the place for the VMs changed after this VM was built. A VM moves with all its files on the data volume',
        '(check 3 of the readiness list).' }
    $step.Action = { param($c) Move-NodeVMHome -Cfg $c.Cfg }
    $step.Check = { param($c) Test-SetupVMHome -State $c }
    return (New-FlowStep @step)
}
