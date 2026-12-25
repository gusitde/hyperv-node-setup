# What one VM says about itself beyond its size: network, processor, security, devices, state.

# The network side of a VM: its switches and the VLAN IDs of its cards. A VLAN is read from the
# access VLAN of a card and from its isolation setting (Azure Local sets a logical network's VLAN
# there). Trunk VLANs are not read.
function Get-VMNetworkFacts {
    param($Vm)
    $nics = @(Get-VMNetworkAdapter -VM $Vm -ErrorAction SilentlyContinue)
    $vlans = @()
    foreach ($nic in $nics) {
        $access = $nic.VlanSetting
        if ($access -and "$($access.OperationMode)" -eq 'Access') { $vlans += [int]$access.AccessVlanId }
        $isolation = $nic.IsolationSetting
        if ($isolation -and "$($isolation.IsolationMode)" -eq 'Vlan') { $vlans += [int]$isolation.DefaultIsolationID }
    }
    return @{
        Switches = @($nics | ForEach-Object { "$($_.SwitchName)" } | Where-Object { $_ } | Sort-Object -Unique)
        Vlans = @($vlans | Where-Object { $_ -gt 0 } | Sort-Object -Unique)
    }
}

# Processor compatibility of a VM. Returns @{ On; Mode }: On is $null when it could not be read;
# Mode is the compatibility mode where the host has one (MinimumFeatureSet, CommonClusterFeatureSet).
function Get-VMCompatFacts {
    param($Vm)
    $facts = @{ On = $null; Mode = '' }
    try {
        $cpu = Get-VMProcessor -VM $Vm -ErrorAction Stop
        $facts.On = [bool]$cpu.CompatibilityForMigrationEnabled
        $facts.Mode = "$($cpu.CompatibilityForMigrationMode)"
    }
    catch { $facts.On = $null }
    return $facts
}

# The number of checkpoints of a VM (at least 1 when the VM stands on one).
function Get-VMCheckpointCount {
    param($Vm)
    if (-not ($Vm.ParentSnapshotId -or $Vm.ParentCheckpointId)) { return 0 }
    $count = @(Get-VMSnapshot -VM $Vm -ErrorAction SilentlyContinue).Count
    if ($count -eq 0) { return 1 }
    return $count
}

# What a move must take care of: virtual TPM, assigned devices and GPU partitions, an attached
# ISO, checkpoints, Hyper-V Replica. $Has: which of the optional cmdlets this host has. TpmWhy: why
# it is not known whether the VM has a virtual TPM, or ''.
function Get-VMGuardFacts {
    param($Vm, [hashtable]$Has)
    $facts = @{ Tpm = $false; TpmWhy = ''; Devices = 0; Iso = 0; Checkpoints = (Get-VMCheckpointCount -Vm $Vm); Replication = "$($Vm.ReplicationState)" }
    if ($facts.Replication -eq 'Disabled') { $facts.Replication = '' }
    if ($Has.Security -and [int]$Vm.Generation -eq 2) {
        try { $facts.Tpm = [bool](Get-VMSecurity -VM $Vm -ErrorAction Stop).TpmEnabled } catch { $facts.TpmWhy = (Get-MoveErrorLine $_).TrimEnd('.') }
    }
    if ($Has.Dda) { $facts.Devices += @(Get-VMAssignableDevice -VM $Vm -ErrorAction SilentlyContinue).Count }
    if ($Has.Gpu) { $facts.Devices += @(Get-VMGpuPartitionAdapter -VM $Vm -ErrorAction SilentlyContinue).Count }
    if ($Has.Dvd) { $facts.Iso = @(Get-VMDvdDrive -VM $Vm -ErrorAction SilentlyContinue | Where-Object { $_.Path }).Count }
    return $facts
}

# Which optional Hyper-V cmdlets this host has (older systems lack some).
function Get-VMCmdletSet {
    return @{
        Security = [bool](Get-Command -Name Get-VMSecurity -ErrorAction SilentlyContinue)
        Dda = [bool](Get-Command -Name Get-VMAssignableDevice -ErrorAction SilentlyContinue)
        Gpu = [bool](Get-Command -Name Get-VMGpuPartitionAdapter -ErrorAction SilentlyContinue)
        Dvd = [bool](Get-Command -Name Get-VMDvdDrive -ErrorAction SilentlyContinue)
    }
}

# True when the name looks like a VM of Azure Local itself: the Arc resource bridge, a control plane,
# node pool or load balancer VM of AKS, a name that starts with 20 or more hex digits and a hyphen
# (the names AKS gives), or a machine deployment name (-md- followed by two more parts). Only a
# guess from the name: the report lets its reader decide, and step 5 errs on the safe side (a
# customer VM named like srv-md-01-x is treated as such a VM too).
function Test-PlatformVMName {
    param([string]$Name)
    return ($Name -match '(?i)arcbridge|resource-bridge|control-plane|nodepool|load-balancer|akshci|\A[0-9a-f]{20,}-|-md-[a-z0-9]+-[a-z0-9]+')
}
