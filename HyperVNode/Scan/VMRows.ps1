# The VMs of one computer, one row each, with what the sizing needs. Read only.

# One row. Its properties keep this order: the report page and the VM list for Excel show them so.
function New-VMRow {
    param($Vm, [string]$Side, [string]$Label, $Net, $Disks, $Compat, $Guard)
    $gb = { param($bytes) [math]::Round([double]$bytes / 1GB, 1) }
    return [pscustomobject][ordered]@{
        side = $Side; computer = $Label; name = "$($Vm.Name)"; id = "$($Vm.VMId)"
        state = "$($Vm.State)"; running = ("$($Vm.State)" -eq 'Running')
        version = "$($Vm.Version)"; generation = [int]$Vm.Generation; cpu = [int]$Vm.ProcessorCount; cpuUsage = [int]$Vm.CPUUsage
        memoryGB = (& $gb $Vm.MemoryStartup); memAssignedGB = (& $gb $Vm.MemoryAssigned); memDemandGB = (& $gb $Vm.MemoryDemand)
        dynamic = [bool]$Vm.DynamicMemoryEnabled; memMinGB = (& $gb $Vm.MemoryMinimum); memMaxGB = (& $gb $Vm.MemoryMaximum)
        memNeedGB = 0
        disks = $Disks.Count; diskGB = $Disks.DiskGB; usedGB = $Disks.UsedGB; passThrough = $Disks.PassThrough; sharedDisk = $Disks.Shared
        switches = ($Net.Switches -join '; '); vlans = ($Net.Vlans -join ', ')
        checkpoints = $Guard.Checkpoints; clustered = [bool]$Vm.IsClustered
        compat = $Compat.On; compatMode = $Compat.Mode; tpm = $Guard.Tpm; devices = $Guard.Devices; iso = $Guard.Iso
        replication = $Guard.Replication; platform = (Test-PlatformVMName "$($Vm.Name)")
        flags = ''; blockers = ''; movable = $true; counted = $true; otherSide = ''; tpmWhy = "$($Guard.TpmWhy)"
    }
}

# The VMs of one computer ('' = this host), sorted by name. Throws when the computer's VMs cannot
# be read at all; what cannot be read of one VM is left empty in its row.
function Get-VMRows {
    param([string]$ComputerName, [string]$Side, [string]$Label)
    $remote = @{}
    if ($ComputerName) { $remote['ComputerName'] = $ComputerName }
    $has = Get-VMCmdletSet
    $rows = @()
    $vms = @(Get-VM @remote -ErrorAction Stop | Sort-Object Name)
    foreach ($vm in $vms) {
        $parts = [ordered]@{ Vm = $vm; Side = $Side; Label = $Label }
        $parts.Net = Get-VMNetworkFacts -Vm $vm
        $parts.Disks = Get-VMDiskFacts -Vm $vm -Remote $remote
        $parts.Compat = Get-VMCompatFacts -Vm $vm
        $parts.Guard = Get-VMGuardFacts -Vm $vm -Has $has
        $rows += New-VMRow @parts
        # A computer with many VMs takes minutes: a line every 25 VMs says that the reading goes on.
        if ($rows.Count % 25 -eq 0 -and $rows.Count -lt $vms.Count) { Write-Line 'INFO' "${Label}: $($rows.Count) of $($vms.Count) VMs read ..." }
    }
    foreach ($row in $rows) { $row.memNeedGB = Get-VMMemoryNeedGB $row }
    return $rows
}
