# What keeps a VM from being marked for a move, and what only warns. A critical finding keeps it
# out: the VM stays in the list, faded, with its reason, and it cannot be marked. Everything else
# that the list already sees against the move is a warning: the VM can be marked, and its own check
# before the move (the first step of its flow) judges it again and stops it with nothing changed.
# It only reads.

# A configuration version that the destination does not run, as a sentence. Nothing when it runs
# it, or when the versions of the destination are not known.
function Get-MoveVersionBlockers {
    param($Row, $Target)
    $versions = @($Target.Versions | Where-Object { $_ })
    if ($versions.Count -eq 0 -or $versions -contains "$($Row.version)") { return @() }
    $at = Get-MoveTargetText $Target
    return @("its configuration version $($Row.version) does not run on $at (which runs $($versions -join ', ')): a VM cannot be taken " +
        'to an older configuration version, not even shut down')
}

# Hardware that does not travel with a VM: a pass-through disk, an assigned device or a GPU
# partition, a shared virtual disk.
function Get-MoveHardwareBlockers {
    param($Row)
    $found = @()
    if ([int]$Row.passThrough -gt 0) { $found += 'it has a pass-through disk: a physical disk does not travel with a VM' }
    if ([int]$Row.devices -gt 0) { $found += 'it has an assigned device or a GPU partition: hardware of its server does not travel with a VM' }
    if ($Row.sharedDisk) { $found += 'it has a shared virtual disk (a guest cluster): such a disk does not travel with one VM' }
    return $found
}

# The room that the destination lacks for this one VM alone: free space for its disks (what they
# hold now plus 5 percent plus 10 GB), and free memory for a VM that runs (what it needs plus 2 GB).
function Get-MoveFitBlockers {
    param($Row, $Target)
    $at = Get-MoveTargetText $Target
    $found = @()
    if ($null -ne $Row.usedGB -and $null -ne $Target.FreeGB) {
        $need = [math]::Round([double]$Row.usedGB * 1.05 + 10, 1)
        $free = "$(Format-Number $Target.FreeGB 1) GB are free on the volume"
        if ($Target.Limit -eq 'pool') { $free = "the storage pool that all volumes of the cluster share has room for $(Format-Number $Target.FreeGB 1) GB" }
        if ($need -gt [double]$Target.FreeGB) { $found += "too little free space on ${at}: its disks need $(Format-Number $need 1) GB; $free" }
    }
    if ($Row.running -and $null -ne $Target.FreeMemoryGB) {
        $need = [math]::Round([double]$Row.memNeedGB + 2, 1)
        $free = "$(Format-Number $Target.FreeMemoryGB 1) GB are free"
        if ($need -gt [double]$Target.FreeMemoryGB) { $found += "too little free memory on $at for a running VM: it needs $(Format-Number $need 1) GB, $free" }
    }
    return $found
}

# The critical findings of one VM for a move to $Target, as sentences: an entry that an earlier run
# left open ($Open), a VM of Azure Local itself, a configuration version the destination does not
# run, hardware that does not travel, a twin, a name or a fixed MAC address that is there already,
# and a VM that does not fit there even alone.
function Get-MoveCriticalReasons {
    param($Row, $Target, [string]$Open = '')
    $found = @($Open | Where-Object { $_ })
    $platform = Get-MovePlatformWhy -Row $Row
    if ($platform) { $found += $platform }
    $found += @(Get-MoveVersionBlockers -Row $Row -Target $Target)
    $found += @(Get-MoveHardwareBlockers -Row $Row)
    $found += @(Get-MoveTwinBlockers -Row $Row -Target $Target -Where $null)
    $found += @(Get-MoveFitBlockers -Row $Row -Target $Target)
    return @($found | Where-Object { $_ })
}

# Puts one VM into the lists of a flow ($Out: @{ Can; Cannot; Warn }) from its sorted reasons
# ($Parts: Split-MoveReasons): a critical finding puts it into Cannot with every reason, the critical
# ones first; else it is in Can, and with a warning also in Warn.
function Add-MoveListRow {
    param($Out, $Row, $Parts)
    if (@($Parts.Critical).Count -gt 0) {
        $Out.Cannot += @{ Row = $Row; Why = @(@($Parts.Critical) + @($Parts.Warn)) }
        return
    }
    $Out.Can += $Row
    if (@($Parts.Warn).Count -gt 0) { $Out.Warn += @{ Row = $Row; Why = @($Parts.Warn) } }
}

# Sorts what the list sees against the move of one VM: @{ Critical; Warn }. $All is every reason
# of the list for it; Warn is what $All holds beyond the critical findings.
function Split-MoveReasons {
    param($Row, $Target, [string]$Open = '', [string[]]$All = @())
    $critical = @(Get-MoveCriticalReasons -Row $Row -Target $Target -Open $Open)
    $warn = @($All | Where-Object { $_ -and $critical -notcontains $_ })
    return @{ Critical = $critical; Warn = $warn }
}
