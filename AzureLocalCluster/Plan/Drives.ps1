# Task 10.4: can the first server start a cluster alone? Its data drives (Plan/Read.ps1) are held against
# Microsoft's rule for a system of one machine (the figures and their source: Plan/Lines.ps1): one drive type, NVMe
# or SSD, and two or more drives of 500 GB or more. A hard disk among them is what Microsoft's own checker refuses
# ("Expected all flash", task 13.3): this task says it before a server is paused or installed. A drive that does
# not say what it is, that sits behind a RAID controller or on another bus, is not known: NOT CHECKED, never OK. What
# the drives give the VMs as a two-way mirror, for gate B, is made here too.

# What a drive is, for the rule: HDD when it says so, on any bus; RAID behind a RAID controller (Azure Local takes a
# data drive only as it is, passed through); NVMe or SCM by its bus; on SAS or SATA what it says itself (SSD or
# Unspecified); on any other bus the name of that bus, which is not known.
function Get-PlanDriveType {
    param($Drive)
    if ("$($Drive.Kind)" -eq 'HDD') { return 'HDD' }
    if ("$($Drive.Bus)" -in 'RAID', 'NVMe', 'SCM') { return "$($Drive.Bus)" }
    if ("$($Drive.Bus)" -in 'SAS', 'SATA') { return "$($Drive.Kind)" }
    return "$($Drive.Bus)"
}

# The flash drives among the data drives of a server that the rule takes: NVMe drives and SSDs.
function Get-PlanFlashDrives {
    param([object[]]$Drives)
    return @($Drives | Where-Object { $_ -and (Get-PlanDriveType -Drive $_) -in 'NVMe', 'SSD' })
}

# The drives that are not known for the rule: behind a RAID controller, not saying what they are, or on another bus.
function Get-PlanUnknownDrives {
    param([object[]]$Drives)
    return @($Drives | Where-Object { $_ -and (Get-PlanDriveType -Drive $_) -notin 'NVMe', 'SSD', 'SCM', 'HDD' })
}

# What to do about drives that are not known.
function Get-PlanHbaDo {
    param([string]$Name)
    return "Read the drives of $Name at its controller: Azure Local takes each data drive as it is, passed through (HBA mode), never behind RAID."
}

# What a two-way mirror holds on drives of these sizes, in bytes. Each of its two copies lies on another drive: so
# half of all of them, and never more than the drives besides the largest hold. What the largest drive has beyond
# the others has no second drive to mirror to: two drives of 800 GB and 400 GB mirror 400 GB, not 600 GB.
function Get-PlanMirrorBytes {
    param([object[]]$Drives)
    $total = [double]0
    $largest = [double]0
    foreach ($drive in @($Drives | Where-Object { $_ })) {
        $total += [double]$drive.Bytes
        if ([double]$drive.Bytes -gt $largest) { $largest = [double]$drive.Bytes }
    }
    return [math]::Min($total / 2, $total - $largest)
}

# True when the largest flash drive holds more than the other flash drives can mirror.
function Test-PlanDrivesUneven {
    param([object[]]$Drives)
    $flash = @(Get-PlanFlashDrives -Drives $Drives)
    $total = [double]0
    foreach ($drive in $flash) { $total += [double]$drive.Bytes }
    return ((Get-PlanMirrorBytes -Drives $flash) -lt ($total / 2))
}

# What the first server gives the VMs as disk space once it is a system of one machine, in GB: its flash drives as
# a two-way mirror, less the infrastructure volume. $null when no drive was read.
function Get-PlanDrivesRoom {
    param([object[]]$Drives)
    if (@($Drives | Where-Object { $_ }).Count -eq 0) { return $null }
    $mirror = Get-PlanMirrorBytes -Drives @(Get-PlanFlashDrives -Drives $Drives)
    $room = [math]::Round($mirror / 1GB - [double]$script:PlanRules.InfrastructureGB, 1)
    return [math]::Max([double]0, [double]$room)
}

# A size as makers write it: 1.6 TB, 480 GB (1000 bytes for a kilobyte).
function Get-PlanDriveSize {
    param([double]$Bytes)
    $way = [System.Globalization.CultureInfo]::InvariantCulture
    if ($Bytes -ge 1e12) { return [string]::Format($way, '{0:0.#} TB', $Bytes / 1e12) }
    return [string]::Format($way, '{0:0} GB', $Bytes / 1e9)
}

# The drives in words, by type and size: '4 SSD of 1.6 TB, 3 HDD of 2.4 TB'.
function Get-PlanDrivesText {
    param([object[]]$Drives)
    $groups = [ordered]@{}
    foreach ($drive in @($Drives | Where-Object { $_ })) {
        $key = "$(Get-PlanDriveType -Drive $drive) of $(Get-PlanDriveSize -Bytes ([double]$drive.Bytes))"
        $groups[$key] = [int]$groups[$key] + 1
    }
    return (@($groups.Keys | ForEach-Object { "$($groups[$_]) $_" }) -join ', ')
}

# Why the drives of the first server cannot be judged, as @{ Found; Do }, or $null: the server is not known or not
# read, its drives were not read, or it named none.
function Get-PlanDrivesOpen {
    param($Plan)
    $open = Get-PlanFirstOpen -Plan $Plan
    if ($open) { return $open }
    $name = "$($Plan.First.Name)"
    $again = "Run task 10.1 again: the drives are read on $name itself, by an administrator of it."
    if ("$($Plan.First.DrivesWhy)") { return @{ Found = "the drives of $name could not be read: $($Plan.First.DrivesWhy)"; Do = $again } }
    if (@($Plan.First.Drives | Where-Object { $_ }).Count -eq 0) { return @{ Found = "$name named no data drive"; Do = (Get-PlanHbaDo -Name $name) } }
    return $null
}

# The drives that are not known, in words, or '': how many sit behind a RAID controller, how many do not say what
# they are, and how many sit on another bus (named).
function Get-PlanUnknownText {
    param([string[]]$Types)
    $raid = @($Types | Where-Object { $_ -eq 'RAID' }).Count
    $mute = @($Types | Where-Object { $_ -eq 'Unspecified' }).Count
    $buses = @($Types | Where-Object { $_ -notin 'NVMe', 'SSD', 'SCM', 'HDD', 'RAID', 'Unspecified' })
    $parts = @()
    if ($raid -gt 0) { $parts += "$raid drive(s) sit behind a RAID controller" }
    if ($mute -gt 0) { $parts += "$mute drive(s) do not say what they are" }
    if ($buses.Count -gt 0) { $parts += "$($buses.Count) drive(s) sit on another bus ($(@($buses | Sort-Object -Unique) -join ', '))" }
    return ($parts -join '; ')
}

# FS-1: one drive type, NVMe or SSD, and no hard disk.
function Get-PlanDriveTypeLine {
    param($Plan)
    $drives = @($Plan.First.Drives | Where-Object { $_ })
    $types = @($drives | ForEach-Object { Get-PlanDriveType -Drive $_ })
    $text = "$($Plan.First.Name) has $(Get-PlanDrivesText -Drives $drives)"
    $hard = @($types | Where-Object { $_ -eq 'HDD' }).Count
    $out = 'Take the hard disks out of the server, or start the new cluster on a server with flash drives only: Microsoft''s own checker '
    $out += 'refuses the mix in task 13.3 ("Expected all flash"). Or let it start with two servers (task 9.2): servers that start together '
    $out += 'may have hard disks next to flash drives, but then both are freed before the new cluster is formed.'
    if ($hard -gt 0) { return (Get-PlanLine -Id 'FS-1' -Result 'MISSING' -Found "${text}: a system of one machine takes no hard disk" -Do $out) }
    $kinds = @($types | Where-Object { $_ -in 'NVMe', 'SSD', 'SCM' } | Sort-Object -Unique)
    $one = 'A system of one machine has one drive type, NVMe or SSD: take the drives of the other types out, or start on another server.'
    if ($kinds.Count -gt 1) { return (Get-PlanLine -Id 'FS-1' -Result 'MISSING' -Found "${text}: $($kinds.Count) drive types ($($kinds -join ', '))" -Do $one) }
    $scm = "${text}: storage-class memory is neither NVMe nor SSD"
    if ($kinds -contains 'SCM') { return (Get-PlanLine -Id 'FS-1' -Result 'MISSING' -Found $scm -Do $one) }
    $unknown = Get-PlanUnknownText -Types $types
    if ($unknown) { return (Get-PlanLine -Id 'FS-1' -Result 'NOT CHECKED' -Found "${text}: $unknown" -Do (Get-PlanHbaDo -Name "$($Plan.First.Name)")) }
    return (Get-PlanLine -Id 'FS-1' -Result 'OK' -Found "${text}, and no hard disk")
}

# FS-2: two or more flash drives of 500 GB or more. Drives that are not known make it NOT CHECKED when the known
# ones are too few: they may be such drives.
function Get-PlanDriveCountLine {
    param($Plan)
    $flash = @(Get-PlanFlashDrives -Drives @($Plan.First.Drives))
    $large = @($flash | Where-Object { [double]$_.Bytes -ge [double]$script:PlanRules.DriveBytes }).Count
    $found = "$large of the $($flash.Count) flash drive(s) of $($Plan.First.Name) have 500 GB or more"
    if ($large -ge [int]$script:PlanRules.DriveCount) { return (Get-PlanLine -Id 'FS-2' -Result 'OK' -Found $found) }
    $unknown = @(Get-PlanUnknownDrives -Drives @($Plan.First.Drives)).Count
    $hba = Get-PlanHbaDo -Name "$($Plan.First.Name)"
    if ($unknown -gt 0) { return (Get-PlanLine -Id 'FS-2' -Result 'NOT CHECKED' -Found "$found; $unknown drive(s) are not known" -Do $hba) }
    $do = "Microsoft asks for $($script:PlanRules.DriveCount) data drives of 500 GB or more in each server: add drives, or start on another server."
    return (Get-PlanLine -Id 'FS-2' -Result 'MISSING' -Found $found -Do $do)
}

# The two lines of task 10.4.
function Get-PlanDriveLines {
    param($Plan)
    $open = Get-PlanDrivesOpen -Plan $Plan
    if ($open) { return @('FS-1', 'FS-2' | ForEach-Object { Get-PlanLine -Id $_ -Result 'NOT CHECKED' -Found $open.Found -Do $open.Do }) }
    Get-PlanDriveTypeLine -Plan $Plan
    Get-PlanDriveCountLine -Plan $Plan
}
