# Task 10.4: can the first server start a cluster alone? Its data drives (Plan/Read.ps1) are held against
# Microsoft's rule for a system of one machine (the figures and their source: Plan/Lines.ps1): one drive type, NVMe
# or SSD, and two or more drives of 500 GB or more. A hard disk among them is what Microsoft's own checker refuses
# ("Expected all flash", task 13.3): this task says it before a server is paused or installed. A drive that does
# not say what it is, is NOT CHECKED, never OK.

# What a drive is, for the rule: NVMe by its bus, else what it says itself (SSD, HDD, SCM or Unspecified).
function Get-PlanDriveType {
    param($Drive)
    if ("$($Drive.Bus)" -eq 'NVMe') { return 'NVMe' }
    return "$($Drive.Kind)"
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

# Why the drives of the first server cannot be judged, or '': the server is not known, or its drives were not read.
function Get-PlanDrivesOpen {
    param($Plan)
    if (-not $Plan.First -or -not "$($Plan.First.Name)") { return "which server starts the new cluster is not known: $($Plan.First.Why)" }
    if ("$($Plan.First.DrivesWhy)") { return "the drives of $($Plan.First.Name) could not be read: $($Plan.First.DrivesWhy)" }
    if (@($Plan.First.Drives | Where-Object { $_ }).Count -eq 0) { return "$($Plan.First.Name) named no data drive" }
    return ''
}

# FS-1: one drive type, NVMe or SSD, and no hard disk.
function Get-PlanDriveTypeLine {
    param($Plan)
    $drives = @($Plan.First.Drives | Where-Object { $_ })
    $types = @($drives | ForEach-Object { Get-PlanDriveType -Drive $_ })
    $text = "$($Plan.First.Name) has $(Get-PlanDrivesText -Drives $drives)"
    $hard = @($types | Where-Object { $_ -eq 'HDD' }).Count
    $out = 'Take the hard disks out of the server, or start the new cluster on a server with flash drives only: Microsoft''s own checker '
    $out += 'refuses the mix in task 13.3 ("Expected all flash").'
    if ($hard -gt 0) { return (Get-PlanLine -Id 'FS-1' -Result 'MISSING' -Found "${text}: a system of one machine takes no hard disk" -Do $out) }
    $mute = @($types | Where-Object { $_ -notin 'NVMe', 'SSD', 'SCM' }).Count
    $pass = 'Read the drives at the controller of the server: Azure Local needs each drive passed through as it is (HBA mode), not as a RAID volume.'
    if ($mute -gt 0) { return (Get-PlanLine -Id 'FS-1' -Result 'NOT CHECKED' -Found "${text}: $mute drive(s) do not say what they are" -Do $pass) }
    $kinds = @($types | Sort-Object -Unique)
    $one = 'A system of one machine has one drive type: take the drives of one type out, or start on a server with one type.'
    if ($kinds.Count -gt 1) { return (Get-PlanLine -Id 'FS-1' -Result 'MISSING' -Found "${text}: $($kinds.Count) drive types ($($kinds -join ', '))" -Do $one) }
    return (Get-PlanLine -Id 'FS-1' -Result 'OK' -Found "${text}, and no hard disk")
}

# FS-2: two or more flash drives of 500 GB or more.
function Get-PlanDriveCountLine {
    param($Plan)
    $flash = @(Get-PlanFlashDrives -Drives @($Plan.First.Drives))
    $large = @($flash | Where-Object { [double]$_.Bytes -ge [double]$script:PlanRules.DriveBytes }).Count
    $found = "$large of the $($flash.Count) flash drive(s) of $($Plan.First.Name) have 500 GB or more"
    if ($large -ge [int]$script:PlanRules.DriveCount) { return (Get-PlanLine -Id 'FS-2' -Result 'OK' -Found $found) }
    $do = "Microsoft asks for $($script:PlanRules.DriveCount) data drives of 500 GB or more in each server: add drives, or start on another server."
    return (Get-PlanLine -Id 'FS-2' -Result 'MISSING' -Found $found -Do $do)
}

# The two lines of task 10.4.
function Get-PlanDriveLines {
    param($Plan)
    $open = Get-PlanDrivesOpen -Plan $Plan
    $do = 'Name the servers in the parameters (task 9.2) and let task 13.1 ask the name of the first one today; then read again.'
    if ($open) { return @('FS-1', 'FS-2' | ForEach-Object { Get-PlanLine -Id $_ -Result 'NOT CHECKED' -Found $open -Do $do }) }
    Get-PlanDriveTypeLine -Plan $Plan
    Get-PlanDriveCountLine -Plan $Plan
}
