# The findings of the Checks tab about the VMs: what stops one as it is, and how they fill this host.

# The finding about configuration versions: the VMs this host cannot run, or that it runs them all.
# A VM of Azure Local itself is not listed here: it stays with the cluster anyway.
function Add-ReportVersionCheck {
    param($Checks, $Data)
    $own = @(Get-ReportFlagNames -Data $Data -Flag 'platform')
    $names = @(Get-ReportFlagNames -Data $Data -Flag 'version' | Where-Object { $own -notcontains $_ })
    $runs = "This host runs the versions $(@($Data.host.versions) -join ', ')."
    if ($names.Count -eq 0) {
        Add-ReportCheck -Checks $Checks -Level 'PASS' -Area 'Version' -Title 'Every VM has a configuration version this host runs' -Detail $runs -Vms @()
        return
    }
    $detail = "$runs A version is never lowered, and Azure Local carries versions that Windows Server 2022 does not run" +
        ' (such as 10.5, 11.0, 11.2 and 12.0). The usual way for such a VM: a new VM on this host around copies of its virtual disks.' +
        ' The guest system is kept; the VM gets a new ID and loses its virtual TPM, so have BitLocker recovery keys at hand.' +
        ' The other way: a host with a newer Windows Server. No helper of the wizard changes a version: the validation of the first day' +
        ' (entry R of the first page) finds this before anything is set up.'
    $title = "$($names.Count) VM(s) have a configuration version this host cannot run"
    Add-ReportCheck -Checks $Checks -Level 'FAIL' -Area 'Version' -Title $title -Detail $detail -Vms $names
}

# The finding about devices: a pass-through disk, an assigned device or a GPU partition.
function Add-ReportDeviceCheck {
    param($Checks, $Data)
    $names = @(@(Get-ReportFlagNames -Data $Data -Flag 'passthrough') + @(Get-ReportFlagNames -Data $Data -Flag 'device') | Sort-Object -Unique)
    if ($names.Count -eq 0) { return }
    $title = "$($names.Count) VM(s) use a pass-through disk, an assigned device or a GPU partition"
    $detail = 'Such a VM does not move live: the device is removed first, or the VM is rebuilt on this host with its own device.'
    Add-ReportCheck -Checks $Checks -Level 'FAIL' -Area 'Devices' -Title $title -Detail $detail -Vms $names
}

# The findings about what stops a VM as it is: its version, a device, a shared disk, its size; and
# the VMs of Azure Local itself, which are left out of the fit.
function Add-ReportBlockerChecks {
    param($Checks, $Data)
    if (@($Data.vms | Where-Object { $_.side -eq 'cluster' }).Count -gt 0) { Add-ReportVersionCheck -Checks $Checks -Data $Data }
    $flag = @{ Checks = $Checks; Data = $Data }
    $detail = 'They belong to the cluster and are left out of the fit. If one is a workload of yours, tick it in the Workloads tab.' +
        " Do not move the cluster's own VMs by hand. They are found by their names: an AKS worker VM of a node pool with another name" +
        ' is not recognised and counts as a workload: untick it in the Workloads tab.'
    $title = '{0} VM(s) look like VMs of Azure Local itself (Arc resource bridge, AKS)'
    Add-ReportFlagCheck @flag -Flag 'platform' -Level 'WARN' -Area 'Platform' -Title $title -Detail $detail
    Add-ReportDeviceCheck -Checks $Checks -Data $Data
    $detail = 'A shared virtual disk does not move with one VM: the guest cluster is planned as a whole.'
    Add-ReportFlagCheck @flag -Flag 'shared' -Level 'FAIL' -Area 'Devices' -Title '{0} VM(s) share a virtual disk (guest cluster)' -Detail $detail
    $detail = 'Such a VM cannot start here: it has more virtual processors than this host has logical processors,' +
        ' or it needs more memory than this host can give.'
    Add-ReportFlagCheck @flag -Flag 'toobig' -Level 'FAIL' -Area 'Fit' -Title '{0} VM(s) are larger than this host' -Detail $detail
}

# The finding about memory: what the VMs in the fit need of what this host can give.
function Add-ReportMemoryCheck {
    param($Checks, $Fit, $Policy)
    if ($Fit.memLevel -eq 'UNKNOWN') { return }
    $facts = @((Format-Number $Fit.memIncomingGB), (Format-Number $Fit.memPercent 1), (Format-Number $Fit.memUsableGB))
    $title = "Memory: the VMs in the fit need {0} GB; with this host's own VMs that is {1} % of its {2} GB" -f $facts
    $detail = "Comfortable up to $($Policy.comfortPercent) %. The host keeps $($Policy.hostReserveGB) GB for itself." +
        " If every VM with dynamic memory grows to its maximum: $(Format-Number $Fit.memWorstPercent 1) %."
    Add-ReportCheck -Checks $Checks -Level $Fit.memLevel -Area 'Memory' -Title $title -Detail $detail -Vms @()
}

# The finding about disk space: what the VMs in the fit hold, and how full the data volume would be.
function Add-ReportDiskCheck {
    param($Checks, $Fit, $Policy)
    if ($Fit.diskLevel -eq 'UNKNOWN') { return }
    $title = "Disk: the VMs in the fit hold $(Format-GB $Fit.diskIncomingGB) on disk; the data volume would be $(Format-Number $Fit.diskPercent 1) % full"
    $worst = Format-Number $Fit.diskWorstPercent 1
    $detail = "Comfortable up to $($Policy.comfortPercent) %. Their virtual disks can grow to $(Format-GB $Fit.diskIncomingMaxGB):" +
        " then the volume would be $worst % full."
    if ([double]$Fit.diskWorstPercent -gt 100) {
        $title += ", and $worst % if their disks grow to full size"
        $detail += ' That is more than the volume holds, and a full volume pauses every VM on it.'
    }
    Add-ReportCheck -Checks $Checks -Level $Fit.diskLevel -Area 'Disk' -Title $title -Detail $detail -Vms @()
}

# The finding about processors: the virtual processors assigned for each logical processor of this host.
function Add-ReportProcessorCheck {
    param($Checks, $Fit, $Policy)
    if ($Fit.cpuLevel -eq 'UNKNOWN') { return }
    $facts = @(($Fit.cpuHost + $Fit.cpuIncoming), $Fit.cpuLogical, (Format-Number $Fit.cpuRatio 2))
    $title = 'Processors: {0} virtual processors on {1} logical processors = {2} to 1' -f $facts
    $detail = "Comfortable up to $($Policy.cpuRatio) to 1. This counts what is assigned, not what is used."
    Add-ReportCheck -Checks $Checks -Level $Fit.cpuLevel -Area 'Processors' -Title $title -Detail $detail -Vms @()
}

# The findings about how the VMs in the fit fill this host: memory, disk and processors; that the
# fit could not be judged; and the VMs whose disk size is missing from the sums.
function Add-ReportFitChecks {
    param($Checks, $Data)
    $fit = $Data.fit
    if (-not $fit.judged) {
        $title = "The fit cannot be judged: this host's $(@($fit.unknown) -join ' and ') could not be read"
        $detail = 'The scan could not read it. For the data volume: check its drive letter in the settings, then scan again (phase 3).'
        Add-ReportCheck -Checks $Checks -Level 'FAIL' -Area 'Fit' -Title $title -Detail $detail -Vms @()
    }
    if ($fit.vms -gt 0) {
        Add-ReportMemoryCheck -Checks $Checks -Fit $fit -Policy $Data.policy
        Add-ReportDiskCheck -Checks $Checks -Fit $fit -Policy $Data.policy
        Add-ReportProcessorCheck -Checks $Checks -Fit $fit -Policy $Data.policy
    }
    $detail = 'Their disks are missing from the sums: the real need is higher.'
    $title = 'The disk size of {0} VM(s) could not be read'
    Add-ReportFlagCheck -Checks $Checks -Data $Data -Flag 'nosize' -Level 'WARN' -Area 'Disk' -Title $title -Detail $detail
}
