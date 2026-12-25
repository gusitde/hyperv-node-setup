# One VM of the cluster against this host: what stops it as it is, and what needs a task first.
# Every finding is @{ Flag; Text }: the flag is for the report page, the text for the reader.

# A VM that is larger than this host could not start here. Judged only when the host was read.
function Get-VMSizeBlockers {
    param($Vm, $HostCap)
    $found = @()
    if (-not $HostCap.known) { return $found }
    if ([int]$HostCap.logical -gt 0 -and [int]$Vm.cpu -gt [int]$HostCap.logical) {
        $found += @{ Flag = 'toobig'; Text = "$($Vm.cpu) virtual processors, more than the $($HostCap.logical) logical processors of this host" }
    }
    $usable = [double]$HostCap.memoryGB - [double]$script:FitPolicy.HostReserveGB
    if ([double]$HostCap.memoryGB -gt 0 -and [double]$Vm.memNeedGB -gt $usable) {
        $found += @{ Flag = 'toobig'; Text = "needs $(Format-Number $Vm.memNeedGB) GB of memory, more than this host can give" }
    }
    return $found
}

# What stops a VM on this host as it is.
function Get-VMBlockers {
    param($Vm, $HostCap, [string[]]$HostVersions)
    $found = @()
    if (@($HostVersions).Count -gt 0 -and @($HostVersions) -notcontains "$($Vm.version)") {
        $found += @{ Flag = 'version'; Text = "configuration version $($Vm.version) does not run on this host" }
    }
    if ([int]$Vm.passThrough -gt 0) { $found += @{ Flag = 'passthrough'; Text = 'pass-through disk' } }
    if ([int]$Vm.devices -gt 0) { $found += @{ Flag = 'device'; Text = 'assigned device or GPU partition' } }
    if ($Vm.sharedDisk) { $found += @{ Flag = 'shared'; Text = 'shared virtual disk (guest cluster)' } }
    $found += @(Get-VMSizeBlockers -Vm $Vm -HostCap $HostCap)
    return $found
}

# The processors of the node a VM runs on against this host's. $Node: the capacity of that node.
function Get-VMProcessorNotes {
    param($Vm, $HostCap, $Node)
    if (-not ($Node -and $Node.known -and $HostCap.known)) { return @() }
    if ($Node.cpuVendor -and $HostCap.cpuVendor -and $Node.cpuVendor -ne $HostCap.cpuVendor) {
        return @(@{ Flag = 'vendor'; Text = 'other processor maker: moves only shut down' })
    }
    if ($Node.cpuId -ne $HostCap.cpuId -and $Vm.compat -eq $false) {
        return @(@{ Flag = 'compat'; Text = 'processor compatibility is off and the processors differ: Hyper-V checks that at the move' })
    }
    if ($Node.cpuId -ne $HostCap.cpuId -and "$($Vm.compatMode)" -eq 'CommonClusterFeatureSet') {
        $text = "processor compatibility follows the cluster's own processors, which differ from this host's: Hyper-V checks that at the move"
        return @(@{ Flag = 'compatmode'; Text = $text })
    }
    return @()
}

# What needs a task or a decision before the VM moves.
function Get-VMNotes {
    param($Vm, $HostCap, [string[]]$HostSwitches, $Node)
    $found = @()
    foreach ($switch in @("$($Vm.switches)" -split '; ' | Where-Object { $_ })) {
        if (@($HostSwitches) -notcontains $switch) { $found += @{ Flag = 'switch'; Text = "no switch '$switch' on this host" } }
    }
    $found += @(Get-VMProcessorNotes -Vm $Vm -HostCap $HostCap -Node $Node)
    $own = 'looks like a VM of Azure Local itself (Arc resource bridge or AKS): left out of the fit'
    if ($Vm.platform) { $found += @{ Flag = 'platform'; Text = $own } }
    if ($Vm.tpm) { $found += @{ Flag = 'tpm'; Text = 'virtual TPM: its key protector must be on this host first' } }
    if ("$($Vm.tpmWhy)") { $found += @{ Flag = 'tpm'; Text = 'whether it has a virtual TPM could not be read' } }
    if ([int]$Vm.iso -gt 0) { $found += @{ Flag = 'iso'; Text = 'an ISO is attached: eject it first' } }
    if ([int]$Vm.checkpoints -gt 0) { $found += @{ Flag = 'checkpoint'; Text = "$($Vm.checkpoints) checkpoint(s)" } }
    if ($Vm.replication) { $found += @{ Flag = 'replica'; Text = "Hyper-V Replica ($($Vm.replication))" } }
    if ($null -eq $Vm.usedGB) { $found += @{ Flag = 'nosize'; Text = 'disk size could not be read' } }
    return $found
}

# The flags that only describe the VM's state.
function Get-VMStateFlags {
    param($Vm)
    $flags = @()
    if (-not $Vm.running) { $flags += 'off' }
    if ("$($Vm.state)" -eq 'Saved') { $flags += 'saved' }
    if ($Vm.dynamic) { $flags += 'dynamic' }
    if ($Vm.clustered) { $flags += 'clustered' }
    return $flags
}

# Marks one VM of the cluster against this host. movable: nothing stops it as it is. counted: it is
# in the fit unless the reader of the report decides otherwise (a VM of Azure Local itself is not).
function Set-VMFit {
    param($Vm, $HostCap, [string[]]$HostVersions, [string[]]$HostSwitches, $Node)
    $block = @(Get-VMBlockers -Vm $Vm -HostCap $HostCap -HostVersions $HostVersions)
    $notes = @(Get-VMNotes -Vm $Vm -HostCap $HostCap -HostSwitches $HostSwitches -Node $Node)
    $found = @($block) + @($notes)
    $flags = @($found | ForEach-Object { $_.Flag }) + @(Get-VMStateFlags -Vm $Vm)
    $texts = @($found | ForEach-Object { $_.Text } | Where-Object { $_ })
    $Vm.flags = (@($flags | Select-Object -Unique) -join ',')
    $Vm.blockers = (@($block | ForEach-Object { $_.Text }) -join '; ')
    $Vm.movable = ($block.Count -eq 0)
    $Vm.counted = ($Vm.movable -and -not $Vm.platform)
    $Vm.otherSide = 'ok'
    if ($texts.Count -gt 0) { $Vm.otherSide = ($texts -join '; ') }
}
