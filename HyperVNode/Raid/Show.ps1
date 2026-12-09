# The tables of the RAID page: the controllers, their disks, their RAID drives. They are printed
# before and after every change, so the log of a run holds the state on both sides of it.

# The bays of the disks of a RAID drive, in order: "2, 3, 4, 5, 7".
function Get-RaidBaysText {
    param([string[]]$Paths)
    $bays = @($Paths | ForEach-Object { if ("$_" -match 'Disk\.Bay\.(\d+)') { [int]$Matches[1] } } | Sort-Object)
    return ($bays -join ', ')
}

# What Windows shows for a RAID drive: its disk number, its letters, or that it is offline.
function Get-RaidWindowsText {
    param($Volume)
    if ($Volume.WindowsCount -gt 1) { return 'more than one disk fits' }
    $w = $Volume.Windows
    if (-not $w) { return 'no disk' }
    if ($w.Offline) { return "disk $($w.Number), offline" }
    $letters = @(Get-RaidDiskLetters -Number $w.Number | ForEach-Object { "$_`:" })
    if ($letters.Count -gt 0) { return "disk $($w.Number) ($($letters -join ' '))" }
    return "disk $($w.Number), $($w.Style)"
}

# One disk as its row of the DISKS table. Use says what holds the disk, or why it cannot go into a
# new RAID drive ('free': it can).
function ConvertTo-RaidDiskRow {
    param($Disk, [int]$Number, [hashtable]$LeftOut)
    $why = Get-RaidDiskWhyNot -Disk $Disk -LeftOut $LeftOut
    $use = 'free'
    if ($why) { $use = $why }
    return [pscustomobject]@{ '#' = $Number; Bay = $Disk.Bay; Kind = "$($Disk.Media) $($Disk.Protocol)"; Size = (Format-Size $Disk.Bytes)
        Health = $Disk.Health; State = $Disk.Raid; Spare = $Disk.Spare; Use = $use; Controller = $Disk.Controller; Disk = $Disk; Free = (-not $why) }
}

# The disks of every controller as rows, numbered through: the number is what is typed to mark a
# disk.
function Get-RaidDiskRows {
    param($State, [hashtable]$LeftOut = @{})
    $rows = @()
    foreach ($d in @($State.Controllers | ForEach-Object { $_.Disks | Sort-Object { $_.Bay } })) {
        $rows += (ConvertTo-RaidDiskRow -Disk $d -Number ($rows.Count + 1) -LeftOut $LeftOut)
    }
    return $rows
}

# One RAID drive as its row of the RAID DRIVES table.
function ConvertTo-RaidVolumeRow {
    param($Volume)
    $doing = ''
    if (@($Volume.Running).Count -gt 0) { $doing = ($Volume.Running -join '; ') }
    return [pscustomobject]@{ No = $Volume.Number; Name = $Volume.Name; Level = $Volume.Level; Size = (Format-Size $Volume.Bytes)
        Health = $Volume.Health; State = $Volume.Raid; Bays = (Get-RaidBaysText -Paths $Volume.Drives)
        Windows = (Get-RaidWindowsText -Volume $Volume); Doing = $doing; Controller = $Volume.Controller; Volume = $Volume }
}

# The RAID drives of every controller as rows.
function Get-RaidVolumeRows {
    param($State)
    return @($State.Controllers | ForEach-Object { $_.Volumes | Sort-Object { $_.Number } } | ForEach-Object { ConvertTo-RaidVolumeRow -Volume $_ })
}

# Prints the state: one head per controller with how it is set, then the two tables. The columns
# that hold the objects themselves are left out, and the controller column too when there is one.
function Show-RaidState {
    param($State, [hashtable]$LeftOut = @{})
    $hide = @('Disk', 'Free', 'Volume')
    if (@($State.Controllers).Count -le 1) { $hide += 'Controller' }
    foreach ($c in @($State.Controllers)) {
        Write-Section "RAID CONTROLLER $($c.Id)"
        Write-Line 'INFO' "$($c.Model), firmware $($c.Firmware). It makes a change: $(@($c.ApplyTimes) -join ', ')."
        Write-Line 'INFO' "As it is set for a failed or returning disk: $(@($c.Settings) -join '; ')."
    }
    Write-Section 'DISKS'
    Write-Table (@(Get-RaidDiskRows -State $State -LeftOut $LeftOut) | Select-Object -Property * -ExcludeProperty $hide)
    Write-Section 'RAID DRIVES'
    $volumes = @(Get-RaidVolumeRows -State $State | Select-Object -Property * -ExcludeProperty $hide)
    if ($volumes.Count -eq 0) { Write-Line 'INFO' 'There is no RAID drive.' }
    Write-Table $volumes
}
