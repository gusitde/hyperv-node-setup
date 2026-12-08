# The "Not listed" lines: why a disk or partition of 100 GB or more gives no place for the VMs.

# Adds one line to $script:StorageWhyNot. OnlyWhenEmpty: it is shown only when the STORAGE list
# has no row at all.
function Add-StorageWhyNot {
    param([string]$Text, [bool]$OnlyWhenEmpty)
    $script:StorageWhyNot += [pscustomobject]@{ Text = $Text; OnlyWhenEmpty = $OnlyWhenEmpty }
}

# Why big disks and partitions are not in the STORAGE list, with what to do (see Get-StorageCandidates).
function Write-StorageWhyNot {
    param([bool]$Empty)
    foreach ($w in @($script:StorageWhyNot)) {
        if ($w.OnlyWhenEmpty -and -not $Empty) { continue }
        Write-Line 'INFO' "Not listed: $($w.Text)"
    }
}

# Why a disk is never used for the VMs, with what to do ('' for a disk that can be used).
function Get-StorageSkipReason {
    param($Disk, [int]$Number)
    if ("$($Disk.BusType)" -in $script:SkipPlaceBusTypes) { return 'USB, SD, virtual, iSCSI and Fibre Channel disks are not used for the VMs' }
    if ($Disk.IsClustered) { return 'a disk of a failover cluster is not used' }
    if ($Disk.IsOffline) {
        return ('it is offline. If it belongs to this server only, bring it online (Disk Management: right-click the disk > Online, ' +
            "or Set-Disk -Number $Number -IsOffline `$false), then choose phase 1 again")
    }
    if ($Disk.IsReadOnly) {
        return "it is read-only. If it belongs to this server only: Set-Disk -Number $Number -IsReadOnly `$false, then choose phase 1 again"
    }
    return ''
}

# Why a disk of 100 GB or more that holds C: gives no place, with what to do. $Head is the disk's
# text, $Style its partition style.
function Get-StorageHoldsCText {
    param([string]$Head, [string]$Style)
    if ($Style -ne 'GPT') {
        return ("${Head}: it holds C:, and C: itself is never used for the VMs; it is an MBR disk, whose free space is not used. " +
            'Make a second virtual disk in the PERC (iDRAC: Storage > Virtual Disks), then choose phase 1 again.')
    }
    return ("${Head}: it holds C: and has no free space of 100 GB or more, and C: itself is never used for the VMs. " +
        'Shrink C: to make room (Disk Management: right-click C: > Shrink Volume): the freed space is then listed.')
}
