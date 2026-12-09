# The findings of the Checks tab about what needs a step or a decision before a move.

# The findings about processors: another maker, or another model with compatibility off.
function Add-ReportProcessorSteps {
    param($Checks, $Data)
    $flag = @{ Checks = $Checks; Data = $Data; Level = 'WARN'; Area = 'Processors' }
    $detail = 'A running VM cannot move between Intel and AMD: these move shut down.'
    Add-ReportFlagCheck @flag -Flag 'vendor' -Title "{0} VM(s) run on processors of another maker than this host's" -Detail $detail
    $detail = "This host: $($Data.host.cpuModel). Hyper-V checks at the move whether the VM can run on these processors" +
        ' (Compare-VM shows it beforehand). If it refuses: turn processor compatibility on with the VM shut down once, or move the VM shut down.' +
        ' Helper: entry 12.1 of the wizard turns it on. Risk of the fix: the setting cannot change while the VM runs, so a running VM is shut' +
        ' down and started again (minutes without its guest); afterwards the guest sees fewer processor features.'
    $title = '{0} VM(s) have processor compatibility off, and this host has another processor model'
    Add-ReportFlagCheck @flag -Flag 'compat' -Title $title -Detail $detail
    $detail = 'Their compatibility mode is CommonClusterFeatureSet: they use the processor features that all nodes of the cluster share,' +
        ' which can be more than this host has. Hyper-V checks at the move. If it refuses: set MinimumFeatureSet with the VM shut down once' +
        ' (Set-VMProcessor -CompatibilityForMigrationMode MinimumFeatureSet), or move the VM shut down.' +
        ' Helper: entry 12.2 of the wizard sets it. Risk of the fix: as for 12.1, a running VM is shut down and started again.'
    $title = "{0} VM(s) have processor compatibility in the cluster's own mode, and this host has another processor model"
    Add-ReportFlagCheck @flag -Flag 'compatmode' -Title $title -Detail $detail
}

# The findings about the network: switch names this host does not have, and the VLANs in use.
function Add-ReportNetworkSteps {
    param($Checks, $Data)
    $detail = "This host has: $(@($Data.host.switches) -join ', '). Hyper-V refuses a move when the VM's switch is not found here:" +
        ' make a switch of the same name on this host first, or give the VM another switch as part of the move.'
    $title = '{0} VM(s) use a virtual switch name this host does not have'
    Add-ReportFlagCheck -Checks $Checks -Data $Data -Flag 'switch' -Level 'WARN' -Area 'Network' -Title $title -Detail $detail
    $cluster = @($Data.vms | Where-Object { $_.side -eq 'cluster' })
    $vlans = @($cluster | ForEach-Object { "$($_.vlans)" -split ', ' } | Where-Object { $_ } | Sort-Object { [int]$_ } -Unique)
    if ($vlans.Count -eq 0) { return }
    $detail = 'The physical switch ports of this host must carry these VLANs tagged, or the VMs have no network after the move.' +
        ' VLANs of trunk cards are not read here.'
    Add-ReportCheck -Checks $Checks -Level 'INFO' -Area 'Network' -Title "The VMs use the VLAN IDs $($vlans -join ', ')" -Detail $detail -Vms @()
}

# The findings about single VMs: a virtual TPM, an attached ISO, checkpoints, Hyper-V Replica.
function Add-ReportVMSteps {
    param($Checks, $Data)
    $flag = @{ Checks = $Checks; Data = $Data; Level = 'WARN' }
    $detail = "The VM's key protector must be usable on this host before the move, or the VM does not start here." +
        " On Azure Local a VM with Trusted launch keeps its key in the cluster's own key vault: plan that move with the cluster's owner."
    Add-ReportFlagCheck @flag -Flag 'tpm' -Area 'Security' -Title '{0} VM(s) have a virtual TPM' -Detail $detail
    $detail = 'An attached ISO stops the move (0xC03A0014) unless this host reaches the same path: eject it first.' +
        ' Helper: entry 12.3 of the wizard takes it out. Risk of the fix: no restart; the guest loses the disc at once.'
    Add-ReportFlagCheck @flag -Flag 'iso' -Area 'Disk' -Title '{0} VM(s) have an ISO attached' -Detail $detail
    $detail = 'Checkpoints move too and make the move longer: delete or apply them first. Their data is counted in the sizes of this report.' +
        ' Helper: entry 12.4 of the wizard deletes the checkpoints that a person made. Risk of the fix: it cannot be taken back; the merge' +
        ' needs free room on the volume and loads the storage; no restart.'
    Add-ReportFlagCheck @flag -Flag 'checkpoint' -Area 'Disk' -Title '{0} VM(s) have checkpoints' -Detail $detail
    $detail = 'Replication is set up again after the move.'
    Add-ReportFlagCheck @flag -Flag 'replica' -Area 'Platform' -Title '{0} VM(s) take part in Hyper-V Replica' -Detail $detail
}

# The findings about the state of the VMs: roles of the cluster, and VMs that are not running.
function Add-ReportStateSteps {
    param($Checks, $Data)
    $names = @(Get-ReportFlagNames -Data $Data -Flag 'clustered')
    if ($names.Count -gt 0) {
        $detail = 'A VM leaves its cluster role before it moves off the cluster (Remove-ClusterGroup <vm> -RemoveResources keeps the VM).' +
            " A VM that Azure manages on Azure Local keeps its Azure resource behind: plan that with the cluster's owner."
        Add-ReportCheck -Checks $Checks -Level 'WARN' -Area 'Platform' -Title "$($names.Count) VM(s) are roles of the cluster" -Detail $detail -Vms @()
    }
    $detail = 'They are counted with their start-up memory, and only their disks (and a saved state) take move time.'
    Add-ReportFlagCheck -Checks $Checks -Data $Data -Flag 'off' -Level 'INFO' -Area 'Scope' -Title '{0} VM(s) are not running' -Detail $detail
}

# The finding about Windows Server licences: on this host the guests need licences of their own.
function Add-ReportLicenceNote {
    param($Checks, $Data)
    $level = 'INFO'
    $title = 'Check the Windows Server licences of the VMs that move'
    if ("$($Data.host.os)" -match 'Standard') {
        $level = 'WARN'
        $title = 'This host runs Windows Server Standard: its licence covers two Windows Server VMs'
    }
    $detail = 'On Azure Local the Windows Server guests may be licensed through the cluster (its Windows Server subscription or' +
        ' Azure Hybrid Benefit). On this host they need Windows Server licences of their own: Standard covers two Windows Server VMs' +
        " for each full licensing of the host's cores, Datacenter any number. Windows Server Datacenter: Azure Edition runs only on" +
        ' Azure and Azure Local.'
    Add-ReportCheck -Checks $Checks -Level $level -Area 'Platform' -Title $title -Detail $detail -Vms @()
}

# The two notes that every report with a cluster carries: this host is one server, and one copy only.
function Add-ReportReminders {
    param($Checks)
    $detail = 'After the move the VMs have no failover to another server: a host fault or its maintenance stops them.' +
        ' Plan backup and restore for it.'
    Add-ReportCheck -Checks $Checks -Level 'INFO' -Area 'Platform' -Title 'This host is one server' -Detail $detail -Vms @()
    $title = 'One copy only: check that the VM is gone from the cluster after its move'
    $detail = "A copy left behind with the same network address takes the VM's traffic," +
        ' and a second copy of a domain controller damages the directory.' +
        ' A live move removes the original by itself; an export or a copy does not.' +
        ' Move domain controllers one at a time and check their replication after each.'
    Add-ReportCheck -Checks $Checks -Level 'INFO' -Area 'After a move' -Title $title -Detail $detail -Vms @()
}

# The findings about what needs a step or a decision before a move, and the standing notes.
function Add-ReportStepChecks {
    param($Checks, $Data)
    Add-ReportProcessorSteps -Checks $Checks -Data $Data
    Add-ReportNetworkSteps -Checks $Checks -Data $Data
    Add-ReportVMSteps -Checks $Checks -Data $Data
    Add-ReportStateSteps -Checks $Checks -Data $Data
    Add-ReportLicenceNote -Checks $Checks -Data $Data
    Add-ReportReminders -Checks $Checks
}
