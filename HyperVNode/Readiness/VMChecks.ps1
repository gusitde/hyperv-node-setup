# READY TO MOVE? Checks 1 to 7: what the VM itself needs for a move.
# Each check adds its row with $Add, the row writer of the report. $NoVM is the detail of the FAIL
# row when this host has no VM of that name.

# Checks 1 to 7, in the order of the report.
function Add-ReadinessVMRows {
    param($Cfg, $VM, [scriptblock]$Add)
    $noVm = "no VM named $($Cfg.VMName) on this host"
    Add-ReadinessVersionRow -Cfg $Cfg -VM $VM -NoVM $noVm -Add $Add
    Add-ReadinessProcessorRow -Cfg $Cfg -VM $VM -NoVM $noVm -Add $Add
    Add-ReadinessFilesRow -Cfg $Cfg -VM $VM -NoVM $noVm -Add $Add
    Add-ReadinessIsoRow -Cfg $Cfg -VM $VM -NoVM $noVm -Add $Add
    Add-ReadinessCheckpointRow -Cfg $Cfg -VM $VM -NoVM $noVm -Add $Add
    Add-ReadinessPassThroughRow -Cfg $Cfg -VM $VM -NoVM $noVm -Add $Add
    Add-ReadinessSwitchRow -Cfg $Cfg -VM $VM -NoVM $noVm -Add $Add
}

# Check 1: the configuration version is one the destination can run.
function Add-ReadinessVersionRow {
    param($Cfg, $VM, [string]$NoVM, [scriptblock]$Add)
    $check = 'Configuration version'
    if (-not $VM) { & $Add $check 'FAIL' $NoVM }
    elseif ([version]"$($VM.Version)" -le [version]$Cfg.TargetVersion) {
        & $Add $check 'PASS' "$($VM.Version) (destination needs $($Cfg.TargetVersion) or lower)"
    }
    else {
        & $Add $check 'FAIL' "$($VM.Version) is newer than $($Cfg.TargetVersion): the destination cannot run it, and a VM cannot be downgraded"
    }
}

# Check 2: processor compatibility for migration is on.
function Add-ReadinessProcessorRow {
    param($Cfg, $VM, [string]$NoVM, [scriptblock]$Add)
    $check = 'Processor compatibility'
    if (-not $VM) { & $Add $check 'FAIL' $NoVM }
    elseif ((Get-VMProcessor -VMName $Cfg.VMName).CompatibilityForMigrationEnabled) { & $Add $check 'PASS' 'on' }
    else {
        & $Add $check 'FAIL' "off. With the VM shut down: Set-VMProcessor -VMName $($Cfg.VMName) -CompatibilityForMigrationEnabled `$true"
    }
}

# Check 3: every file of the VM is on the data volume.
function Add-ReadinessFilesRow {
    param($Cfg, $VM, [string]$NoVM, [scriptblock]$Add)
    $letter = "$($Cfg.DriveLetter):\"
    $check = "All files on $letter"
    if (-not $VM) { & $Add $check 'FAIL' $NoVM }
    else {
        $paths = @("$($VM.ConfigurationLocation)", "$($VM.SnapshotFileLocation)", "$($VM.SmartPagingFilePath)") +
        @(Get-VMHardDiskDrive -VMName $Cfg.VMName | ForEach-Object { "$($_.Path)" })
        $outside = @($paths | Where-Object { $_ -and -not $_.StartsWith($letter, [System.StringComparison]::OrdinalIgnoreCase) })
        if ($outside.Count -eq 0) { & $Add $check 'PASS' "$(@($paths | Where-Object { $_ }).Count) paths checked" }
        else { & $Add $check 'FAIL' ('outside: ' + ($outside -join '; ')) }
    }
}

# Check 4: no ISO is left in a DVD drive.
function Add-ReadinessIsoRow {
    param($Cfg, $VM, [string]$NoVM, [scriptblock]$Add)
    $check = 'No ISO attached'
    if (-not $VM) { & $Add $check 'FAIL' $NoVM }
    else {
        $isos = @(Get-VMDvdDrive -VMName $Cfg.VMName | Where-Object { $_.Path } | ForEach-Object { "$($_.Path)" })
        if ($isos.Count -eq 0) { & $Add $check 'PASS' 'DVD drive empty' }
        else { & $Add $check 'FAIL' ("$($isos -join '; ') (stops the move with 0xC03A0014): choose ""Prepare the test VM for a move"" on the first page") }
    }
}

# Check 5: the VM has no checkpoints.
function Add-ReadinessCheckpointRow {
    param($Cfg, $VM, [string]$NoVM, [scriptblock]$Add)
    $check = 'No checkpoints'
    if (-not $VM) { & $Add $check 'FAIL' $NoVM }
    else {
        $snaps = @(Get-VMSnapshot -VMName $Cfg.VMName -ErrorAction SilentlyContinue).Count
        if ($snaps -eq 0) { & $Add $check 'PASS' 'none' }
        else { & $Add $check 'WARN' "$snaps checkpoint(s): they move too, but make the move longer; delete or apply them first" }
    }
}

# Check 6: no pass-through disks, assigned devices (DDA) or GPU partitions.
function Add-ReadinessPassThroughRow {
    param($Cfg, $VM, [string]$NoVM, [scriptblock]$Add)
    $check = 'No pass-through devices'
    if (-not $VM) { & $Add $check 'FAIL' $NoVM }
    else {
        $found = @()
        $found += @(Get-VMHardDiskDrive -VMName $Cfg.VMName | Where-Object { $null -ne $_.DiskNumber } |
            ForEach-Object { "pass-through disk $($_.DiskNumber)" })
        if (Get-Command -Name Get-VMAssignableDevice -ErrorAction SilentlyContinue) {
            $found += @(Get-VMAssignableDevice -VMName $Cfg.VMName -ErrorAction SilentlyContinue | ForEach-Object { "assigned device $($_.InstanceID)" })
        }
        if (Get-Command -Name Get-VMGpuPartitionAdapter -ErrorAction SilentlyContinue) {
            $found += @(Get-VMGpuPartitionAdapter -VMName $Cfg.VMName -ErrorAction SilentlyContinue | ForEach-Object { 'GPU partition' })
        }
        if ($found.Count -eq 0) { & $Add $check 'PASS' 'none' }
        else { & $Add $check 'FAIL' ($found -join '; ') }
    }
}

# Check 7: every network card of the VM is on the expected switch and VLAN.
function Add-ReadinessSwitchRow {
    param($Cfg, $VM, [string]$NoVM, [scriptblock]$Add)
    $check = 'Switch name'
    if (-not $VM) { & $Add $check 'FAIL' $NoVM }
    else {
        $nics = @(Get-VMNetworkAdapter -VMName $Cfg.VMName)
        $names = @($nics | ForEach-Object { "$($_.SwitchName)" })
        $vlans = @(Get-VMNetworkAdapterVlan -VMName $Cfg.VMName -ErrorAction SilentlyContinue | ForEach-Object {
            if ("$($_.OperationMode)" -eq 'Access') { [int]$_.AccessVlanId } else { 0 } })
        $vlanText = 'untagged'
        if (@($vlans | Where-Object { $_ -gt 0 }).Count -gt 0) { $vlanText = 'VLAN ' + (($vlans | Sort-Object -Unique) -join ', ') }
        if ($nics.Count -eq 0) { & $Add $check 'WARN' 'the VM has no network adapter' }
        elseif (@($names | Where-Object { -not $_ }).Count -gt 0) { & $Add $check 'FAIL' 'a network adapter is not connected to a switch' }
        elseif ($Cfg.SwitchName -and @($names | Where-Object { $_ -ne $Cfg.SwitchName }).Count -gt 0) {
            & $Add $check 'FAIL' ("connected to '$($names -join "', '")', expected '$($Cfg.SwitchName)'")
        }
        elseif ([int]$Cfg.VMVlanId -gt 0 -and @($vlans | Where-Object { $_ -ne [int]$Cfg.VMVlanId }).Count -gt 0) {
            & $Add $check 'FAIL' ("$vlanText, expected VLAN $($Cfg.VMVlanId)")
        }
        else {
            $need = 'the destination nodes need a switch with exactly this name that carries this VLAN'
            & $Add $check 'PASS' ("'$(($names | Select-Object -Unique) -join "', '")', $($vlanText): $need")
        }
    }
}
