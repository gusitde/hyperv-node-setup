# What the iDRAC shows of the RAID controllers of this server: every disk, every RAID drive (the
# iDRAC calls it a virtual disk), and the disk of Windows that each RAID drive is.

# One disk of a controller, from its Redfish page. Bay is the slot it sits in; Raid is what the
# controller does with it (Online: part of a RAID drive, Ready: unused, Failed ...).
function ConvertTo-RaidDisk {
    param($Drive)
    $dell = $null
    if ($Drive.Oem -and $Drive.Oem.Dell) { $dell = $Drive.Oem.Dell.DellPhysicalDisk }
    $bay = -1
    if ("$($Drive.Id)" -match 'Disk\.Bay\.(\d+)') { $bay = [int]$Matches[1] }
    return @{ Path = "$($Drive.'@odata.id')"; Id = "$($Drive.Id)"; Bay = $bay; Media = "$($Drive.MediaType)"; Protocol = "$($Drive.Protocol)"
        Bytes = [int64]$Drive.CapacityBytes; Health = "$($Drive.Status.Health)"; State = "$($Drive.Status.State)"; Raid = "$($dell.RaidStatus)"
        Spare = "$($Drive.HotspareType)"; Predicted = [bool]$Drive.FailurePredicted; Model = "$($Drive.Model)".Trim()
        Serial = "$($Drive.SerialNumber)".Trim(); Volumes = @(Get-OdataPaths -Links $Drive.Links.Volumes); Controller = '' }
}

# One RAID drive, from its Redfish page. Target is the number under which the controller hands it
# to Windows; Raid is its state as the controller says it (Online, Degraded, Failed).
function ConvertTo-RaidVolume {
    param($Volume)
    $dell = $null
    if ($Volume.Oem -and $Volume.Oem.Dell) { $dell = $Volume.Oem.Dell.DellVolume }
    $number = -1
    if ("$($Volume.Id)" -match 'Disk\.Virtual\.(\d+)') { $number = [int]$Matches[1] }
    $target = $number
    if ("$($dell.VirtualDiskTargetID)" -match '\A\d+\z') { $target = [int]$dell.VirtualDiskTargetID }
    $level = "$(Get-ObjProp -Obj $Volume -Names 'RAIDType', 'VolumeType')"
    $running = @(@($Volume.Operations) | Where-Object { $_ -and $_.OperationName } | ForEach-Object { "$($_.OperationName) $($_.PercentageComplete) %" })
    return @{ Path = "$($Volume.'@odata.id')"; Id = "$($Volume.Id)"; Number = $number; Target = $target; Level = $level
        Name = "$(Get-ObjProp -Obj $Volume -Names 'DisplayName', 'Name')"; Bytes = [int64]$Volume.CapacityBytes; Health = "$($Volume.Status.Health)"
        Raid = "$($dell.RaidStatus)"; Drives = @(Get-OdataPaths -Links $Volume.Links.Drives); Running = $running; Controller = ''
        Windows = $null; WindowsCount = 0 }
}

# How the controller is set for what happens by itself when a disk fails or comes back: every
# setting whose name speaks of a rebuild, a copy back, a spare, a foreign configuration or an
# automatic configuration, as "name value" texts. Read from the pages the iDRAC has for it.
function Get-RaidControllerSettings {
    param($Session, $Storage)
    $sets = @()
    if ($Storage.Oem -and $Storage.Oem.Dell) { $sets += $Storage.Oem.Dell.DellController }
    foreach ($first in @($Storage.StorageControllers | Select-Object -First 1)) { if ($first) { $sets += $first.ControllerRates } }
    foreach ($path in @(Get-OdataPaths -Links $Storage.Controllers)) {
        $list = (Invoke-IdracRequest -Session $Session -Path $path).Json
        foreach ($one in @(Get-OdataPaths -Links $list.Members)) {
            $page = (Invoke-IdracRequest -Session $Session -Path $one).Json
            if ($page -and $page.Oem -and $page.Oem.Dell) { $sets += $page.Oem.Dell.DellStorageController }
        }
    }
    $out = [ordered]@{}
    foreach ($p in @($sets | Where-Object { $_ } | ForEach-Object { $_.PSObject.Properties })) {
        if ($p.Name -match 'Rebuild|Copyback|Hotspare|Foreign|AutoConfig|Reconstruct' -and "$($p.Value)" -ne '') { $out["$($p.Name)"] = "$($p.Value)" }
    }
    return @($out.Keys | ForEach-Object { "$_ $($out[$_])" })
}

# One RAID controller with its disks and its RAID drives. ApplyTimes: when it makes a change
# (Immediate: at once, while the server runs).
function Read-RaidController {
    param($Session, [string]$Path)
    $c = Get-IdracJson -Session $Session -Path $Path
    $first = @($c.StorageControllers) | Select-Object -First 1
    $disks = @(Get-OdataPaths -Links $c.Drives | ForEach-Object { ConvertTo-RaidDisk -Drive (Get-IdracJson -Session $Session -Path $_) })
    $list = Get-IdracJson -Session $Session -Path "$Path/Volumes"
    $volumes = @(Get-OdataPaths -Links $list.Members | ForEach-Object { ConvertTo-RaidVolume -Volume (Get-IdracJson -Session $Session -Path $_) })
    foreach ($item in @($disks) + @($volumes)) { $item.Controller = "$($c.Id)" }
    $times = @($list.'@Redfish.OperationApplyTimeSupport'.SupportedValues | Where-Object { $_ } | ForEach-Object { "$_" })
    return @{ Path = $Path; Id = "$($c.Id)"; Model = "$($first.Model)"; Firmware = "$($first.FirmwareVersion)"; Disks = $disks; Volumes = $volumes
        Levels = @($first.SupportedRAIDTypes | Where-Object { $_ } | ForEach-Object { "$_" }); ApplyTimes = $times
        Settings = @(Get-RaidControllerSettings -Session $Session -Storage $c) }
}

# The disks of Windows with the number under which their controller hands them over (the SCSI
# target, read as a number: the text of a disk's location is written in the language of Windows).
function Get-RaidWindowsDisks {
    $targets = @{}
    foreach ($d in @(Get-CimInstance -ClassName Win32_DiskDrive -ErrorAction SilentlyContinue)) { $targets[[int]$d.Index] = [int]$d.SCSITargetId }
    $out = @()
    foreach ($d in @(Get-Disk -ErrorAction SilentlyContinue)) {
        $n = [int]$d.Number
        $target = -1
        if ($targets.ContainsKey($n)) { $target = $targets[$n] }
        $out += @{ Number = $n; Target = $target; Bytes = [int64]$d.Size; Bus = "$($d.BusType)"; Offline = [bool]$d.IsOffline
            Boot = [bool]$d.IsBoot; System = [bool]$d.IsSystem; Style = "$($d.PartitionStyle)" }
    }
    return $out
}

# Finds the disk of Windows that a RAID drive is: bus RAID, the same target number, the same size
# (within one part in a hundred). Windows holds the one that fits; with more than one that fit
# (two controllers), WindowsCount says so and none is taken.
function Set-RaidVolumeWindows {
    param($Volume, [object[]]$Disks)
    $fit = @($Disks | Where-Object {
            $_.Bus -eq 'RAID' -and $_.Target -eq $Volume.Target -and [math]::Abs($_.Bytes - $Volume.Bytes) -le ($Volume.Bytes / 100) })
    $Volume.WindowsCount = $fit.Count
    $Volume.Windows = $null
    if ($fit.Count -eq 1) { $Volume.Windows = $fit[0] }
}

# Everything the RAID page works with: @{ Controllers; Windows }. Only controllers that make RAID
# drives are read (their name in the iDRAC starts with RAID); the BOSS card that holds Windows on
# many servers is not one of them and is never touched.
function Read-RaidState {
    param($Session)
    $list = Get-IdracJson -Session $Session -Path "$($Session.SystemPath)/Storage"
    $paths = @(Get-OdataPaths -Links $list.Members | Where-Object { $_ -match '/RAID\.[^/]+\z' })
    $controllers = @($paths | ForEach-Object { Read-RaidController -Session $Session -Path $_ })
    $null = Update-HostStorageCache -ErrorAction SilentlyContinue
    $windows = @(Get-RaidWindowsDisks)
    foreach ($c in $controllers) { foreach ($v in @($c.Volumes)) { Set-RaidVolumeWindows -Volume $v -Disks $windows } }
    return @{ Controllers = $controllers; Windows = $windows }
}
