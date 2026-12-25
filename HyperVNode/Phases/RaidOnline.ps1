# The RAID page: an empty RAID drive is brought online in Windows. Windows holds a new disk offline
# where its policy for new disks says so (the policy OfflineShared takes the drive of a RAID
# controller for a shared one; seen on a real server). Step 1 never lists an offline disk, so the
# wizard brings the drive online itself, and only an EMPTY one: a disk that Windows shows as RAW
# (no partition table). A drive that holds anything is not offered: it may belong to another system.

# The RAID drives that can be brought online, as rows of the RAID DRIVES table.
function Get-RaidOnlineRows {
    param($State)
    return @(Get-RaidVolumeRows -State $State | Where-Object { $_.Volume.Windows -and $_.Volume.Windows.Offline -and $_.Volume.Windows.Style -eq 'RAW' })
}

# Brings the disk of $Ctx.Disk online and makes it writable.
function Set-RaidDiskOnline {
    param($Ctx, $Step)
    $n = [int]$Ctx.Disk
    Set-Disk -Number $n -IsOffline $false -ErrorAction Stop
    Set-Disk -Number $n -IsReadOnly $false -ErrorAction Stop
    Write-Line 'OK' "$($Step.Id) done: disk $n is online"
}

# The disk is read back: online, and writable.
function Test-RaidDiskOnline {
    param($Ctx)
    $d = Get-Disk -Number ([int]$Ctx.Disk) -ErrorAction SilentlyContinue
    $ok = ($d -and -not $d.IsOffline -and -not $d.IsReadOnly)
    $good = "Windows holds disk $($Ctx.Disk) online and writable: step 1 lists it as a place for the VMs"
    return (New-StepCheck -Ok ([bool]$ok) -Good $good -Bad "disk $($Ctx.Disk) is still offline or read-only")
}

# What the task says of the disk it brings online.
function Get-RaidOnlineWhat {
    param([int]$Disk, [string]$Drive)
    return @("brings disk $Disk of Windows online and makes it writable. It is $Drive, and it is empty (RAW).",
        'Nothing is written to it: step 1 makes the volume, after its own question.')
}

# After a drive was made: the task is left out when Windows holds the new disk online already, and
# its text is completed with the disk number that Windows gave the new drive.
function Get-RaidOnlineReady {
    param($Ctx, $Step)
    $w = $null
    if ($Ctx.Made) { $w = $Ctx.Made.Windows }
    if (-not $w) { return 'Windows shows no disk for the new drive' }
    $Ctx.Disk = [int]$w.Number
    $d = Get-Disk -Number $Ctx.Disk -ErrorAction SilentlyContinue
    if ($d -and -not $d.IsOffline -and -not $d.IsReadOnly) { return "Windows holds disk $($Ctx.Disk) online already" }
    $Step.What = @(Get-RaidOnlineWhat -Disk $Ctx.Disk -Drive "the new RAID drive '$($Ctx.Name)'")
    return ''
}

# The task. $Ready is given when the disk is known only after an earlier task of the same run.
function New-RaidOnlineStep {
    param([string]$Id, [string[]]$What, [scriptblock]$Ready)
    $one = @{ Id = $Id; Name = 'Bring the RAID drive online'; Changes = 'server'; OnNo = 'skip'; What = $What; Command = 'Set-Disk -IsOffline $false'
        Why = 'Windows holds the new disk offline (its policy for new disks), and step 1 never lists an offline disk.'
        Ask = 'Bring this empty disk online?' }
    $do = { param($c, $s) Set-RaidDiskOnline -Ctx $c -Step $s }
    return (New-FlowStep @one -Ready $Ready -Action $do -Check { param($c) Test-RaidDiskOnline -Ctx $c })
}

# The entry of the RAID page, for a drive that is there already. Returns the exit code.
function Invoke-RaidOnline {
    param($Cfg, $State)
    $can = @(Get-RaidOnlineRows -State $State)
    if ($can.Count -eq 0) { Write-Line 'INFO' 'No RAID drive is held offline by Windows and empty (RAW): there is nothing to bring online.'; return 0 }
    $options = @($can | ForEach-Object { Get-RaidRowText -Row $_ }) + @('None: back')
    $pick = Read-Choice -Question 'Which empty RAID drive is brought online in Windows?' -Options $options
    if ($pick -lt 0 -or $pick -ge $can.Count) { Write-Line 'INFO' 'Nothing was changed.'; return 2 }
    $row = $can[$pick]
    $ctx = @{ Exit = $null; Cfg = $Cfg; Disk = [int]$row.Volume.Windows.Number }
    $what = Get-RaidOnlineWhat -Disk $ctx.Disk -Drive "RAID drive $($row.No) '$($row.Name)' ($($row.Level), $($row.Size))"
    Set-HelperTask
    $run = Invoke-FlowSteps -Title "Bring RAID drive $($row.No) '$($row.Name)' online" -Steps @(New-RaidOnlineStep -Id 'O.1' -What $what) -Ctx $ctx
    return $run.Exit
}
