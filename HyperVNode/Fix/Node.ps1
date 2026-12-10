# Entry 12, "Fix issues": what is done to a VM on a cluster node. Each helper changes one VM with the
# Hyper-V commands of this server, pointed at the node that holds the VM (-ComputerName): the way
# phase 5 works. A remote session on the node is not used: there the cluster refuses the update of a
# VM that is a cluster role (seen on real machines on 9 Dec 2026: "Update-ClusterVirtualMachine-
# Configuration could not be completed"). Nothing here runs without a step that explained it, named
# its risk and was answered with yes. The wizard still changes no cluster node: only the VM chosen.

# Runs one of the blocks below for one node and returns what it returns. A function of its own so
# that the tests can stand in for the node. Throws when the node cannot be reached or the block fails.
function Invoke-FixOnNode {
    param([string]$Fqdn, [scriptblock]$Do, [object[]]$Arguments = @())
    return (& $Do $Fqdn @Arguments)
}

# The VMs of a node with what the helpers look at. One text line per VM, fields divided by a tab:
# name, id, state, version, processor compatibility (True, False), its mode, the number of attached
# ISO files, the number of checkpoints a person made, the number of other checkpoints (a backup's,
# Hyper-V Replica's).
$script:FixReadDo = {
    param([string]$Fqdn)
    $tab = [string][char]9
    foreach ($vm in @(Get-VM -ComputerName $Fqdn -ErrorAction Stop | Sort-Object Name)) {
        $cpu = Get-VMProcessor -VM $vm -ErrorAction SilentlyContinue
        $iso = @(Get-VMDvdDrive -VM $vm -ErrorAction SilentlyContinue | Where-Object { $_.Path }).Count
        $shots = @(Get-VMSnapshot -VM $vm -ErrorAction SilentlyContinue)
        $own = @($shots | Where-Object { "$($_.SnapshotType)" -eq 'Standard' }).Count
        @("$($vm.Name)", "$($vm.VMId)", "$($vm.State)", "$($vm.Version)", "$($cpu.CompatibilityForMigrationEnabled)",
            "$($cpu.CompatibilityForMigrationMode)", "$iso", "$own", "$($shots.Count - $own)") -join $tab
    }
}

# Turns processor compatibility on for one VM, in the mode for moves to other servers
# (MinimumFeatureSet) where the Hyper-V commands of this server have modes. The setting cannot change
# while the VM runs: a running VM is shut down by its own shut-down first and started again
# afterwards, also when the change fails. Returns "enabled|mode|state" as read back.
$script:FixCompatDo = {
    param([string]$Fqdn, [string]$Id)
    $vm = Get-VM -ComputerName $Fqdn -Id $Id -ErrorAction Stop
    $was = "$($vm.State)"
    if ($was -ne 'Running' -and $was -ne 'Off') { throw "the VM is $was`: it must be running or off for this change" }
    $set = @{ VM = $vm; CompatibilityForMigrationEnabled = $true }
    $modes = (Get-Command -Name Set-VMProcessor).Parameters.ContainsKey('CompatibilityForMigrationMode')
    if ($modes) { $set.CompatibilityForMigrationMode = 'MinimumFeatureSet' }
    if ($was -eq 'Running') { Stop-VM -VM $vm -Force -ErrorAction Stop }
    try { Set-VMProcessor @set -ErrorAction Stop }
    finally { if ($was -eq 'Running') { Start-VM -VM $vm -ErrorAction Stop } }
    $cpu = Get-VMProcessor -VM $vm
    "$($cpu.CompatibilityForMigrationEnabled)|$($cpu.CompatibilityForMigrationMode)|$((Get-VM -ComputerName $Fqdn -Id $Id).State)"
}

# Takes every attached ISO out of the drives of one VM. The drives stay, the ISO files are not
# touched, the VM keeps running. Returns the number of ISO files still attached.
$script:FixIsoDo = {
    param([string]$Fqdn, [string]$Id)
    $vm = Get-VM -ComputerName $Fqdn -Id $Id -ErrorAction Stop
    foreach ($drive in @(Get-VMDvdDrive -VM $vm | Where-Object { $_.Path })) { $drive | Set-VMDvdDrive -Path $null -ErrorAction Stop }
    "$(@(Get-VMDvdDrive -VM $vm | Where-Object { $_.Path }).Count)"
}

# The number of ISO files attached to one VM now.
$script:FixIsoLeftDo = {
    param([string]$Fqdn, [string]$Id)
    "$(@(Get-VMDvdDrive -VM (Get-VM -ComputerName $Fqdn -Id $Id -ErrorAction Stop) | Where-Object { $_.Path }).Count)"
}

# Deletes the checkpoints of one VM that a person made (type Standard). Hyper-V merges their files
# into the disks afterwards, by itself, while the VM keeps running. A checkpoint of a backup or of
# Hyper-V Replica is left alone: what made it removes it. Returns "left|other": the checkpoints of a
# person that are still there, and the others.
$script:FixCheckpointDo = {
    param([string]$Fqdn, [string]$Id)
    $vm = Get-VM -ComputerName $Fqdn -Id $Id -ErrorAction Stop
    foreach ($shot in @(Get-VMSnapshot -VM $vm -ErrorAction Stop | Where-Object { "$($_.SnapshotType)" -eq 'Standard' })) {
        Remove-VMSnapshot -VMSnapshot $shot -ErrorAction Stop
    }
    $left = @(Get-VMSnapshot -VM $vm -ErrorAction SilentlyContinue)
    $own = @($left | Where-Object { "$($_.SnapshotType)" -eq 'Standard' }).Count
    "$own|$($left.Count - $own)"
}
