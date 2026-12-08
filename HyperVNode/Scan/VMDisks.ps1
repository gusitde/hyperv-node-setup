# The disks of one VM: what they hold today and how far they can grow.

# The size of one virtual disk with every parent it stands on. A VM with checkpoints (or any
# differencing disk) is attached to its newest difference file; the data is in the parents, and a
# move carries the whole chain. Returns @{ Max; Used; Known }, in bytes.
function Get-VhdChainSize {
    param([hashtable]$Remote, [string]$Path)
    $size = @{ Max = [int64]0; Used = [int64]0; Known = $true }
    try {
        $vhd = Get-VHD @Remote -Path $Path -ErrorAction Stop
        $size.Max = [int64]$vhd.Size
        $size.Used = [int64]$vhd.FileSize
        for ($level = 0; $level -lt 64 -and "$($vhd.ParentPath)"; $level++) {
            $vhd = Get-VHD @Remote -Path "$($vhd.ParentPath)" -ErrorAction Stop
            $size.Used += [int64]$vhd.FileSize
        }
    }
    catch { $size.Known = $false }
    return $size
}

# What the hard disks of a VM add up to. Returns @{ Count; DiskGB; UsedGB; PassThrough; Shared }.
# DiskGB and UsedGB are $null when a disk file could not be read, and 0 for a VM without disk files.
function Get-VMDiskFacts {
    param($Vm, [hashtable]$Remote)
    $drives = @(Get-VMHardDiskDrive -VM $Vm -ErrorAction SilentlyContinue)
    $facts = @{ Count = $drives.Count; DiskGB = 0; UsedGB = 0; PassThrough = 0; Shared = $false }
    $max = [int64]0; $used = [int64]0; $known = $true; $files = 0
    foreach ($d in $drives) {
        if ($null -ne $d.DiskNumber -or -not $d.Path) { $facts.PassThrough++; continue }
        $files++
        if ("$($d.Path)" -like '*.vhds' -or $d.SupportPersistentReservations) { $facts.Shared = $true }
        $size = Get-VhdChainSize -Remote $Remote -Path "$($d.Path)"
        $max += $size.Max; $used += $size.Used
        if (-not $size.Known) { $known = $false }
    }
    if ($files -eq 0) { return $facts }
    $facts.DiskGB = $null; $facts.UsedGB = $null
    if ($known) { $facts.DiskGB = [math]::Round($max / 1GB, 1); $facts.UsedGB = [math]::Round($used / 1GB, 1) }
    return $facts
}
