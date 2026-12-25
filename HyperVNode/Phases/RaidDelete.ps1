# The RAID page: a RAID drive is deleted. Everything on it is lost, so the wizard never offers the
# drive Windows starts from, a drive that holds Windows, the page file, the wizard or files of
# Hyper-V; the others are deleted only after the typed word yes.

# The RAID drives that may be deleted, as rows of the RAID DRIVES table. Each of the others gets a
# line that says why it is not offered.
function Get-RaidDeleteRows {
    param($State)
    $protected = Get-ProtectedDisks -Disks @(Get-Disk -ErrorAction SilentlyContinue)
    $hyperv = @(Get-RaidHyperVLetters)
    $can = @()
    foreach ($row in @(Get-RaidVolumeRows -State $State)) {
        $why = Get-RaidDeleteWhyNot -Volume $row.Volume -Protected $protected -HyperV $hyperv
        if (-not $why) { $why = Get-RaidControllerWhyNot -Controller (Get-RaidControllerOf -State $State -Item $row.Volume) }
        if ($why) { Write-Line 'INFO' "RAID drive $($row.No) '$($row.Name)' is not offered: $why."; continue }
        $can += $row
    }
    return $can
}

# One RAID drive as a line of the list to choose from.
function Get-RaidRowText {
    param($Row)
    return "RAID drive $($Row.No) '$($Row.Name)': $($Row.Level), $($Row.Size), $($Row.State), bays $($Row.Bays), Windows: $($Row.Windows)"
}

# Task R.1: sends the delete (Send-RaidChange) and waits for the iDRAC's job. After the delete the
# record is written: what the drive was, and its disks that were not in good health are left out
# from now on.
function Remove-RaidVolume {
    param($Ctx)
    $v = $Ctx.Volume
    $answer = Send-RaidChange -Session $Ctx.Session -Method 'DELETE' -Path $v.Path
    if ([int]$answer.Status -notin 200, 202, 204) { throw "the iDRAC refused to delete it ($(Get-IdracSaid -Answer $answer)). Nothing was changed" }
    $job = Wait-IdracJob -Session $Ctx.Session -Location $answer.Location -What "Delete RAID drive $($v.Number)"
    if (-not $job.Ok) { throw $job.Text }
    $left = @(Add-RaidRecordDeleted -Volume $v -Disks $Ctx.Members)
    if ($left.Count -gt 0) { Write-Line 'INFO' "Left out from now on, as not in good health in the deleted drive: the disk in bay $($left -join ', ')." }
    Write-Line 'OK' "R.1 done: RAID drive $($v.Number) '$($v.Name)' is deleted"
}

# The iDRAC is read until it shows the drive no more, for at most the minutes of the settings.
function Test-RaidVolumeGone {
    param($Ctx)
    $session = $Ctx.Session
    $path = $Ctx.Volume.Path
    $wait = @{ Read = { [int](Invoke-IdracRequest -Session $session -Path $path).Status }; Done = { param($s) $s[0] -eq 404 }
        Seconds = 60 * $session.JobMinutes; PollSeconds = $session.PollSeconds }
    $status = @(Wait-ForValue @wait)[0]
    $bad = "the iDRAC still shows the RAID drive (HTTP $status)"
    return (New-StepCheck -Ok ($status -eq 404) -Good "the iDRAC shows no RAID drive $($Ctx.Volume.Number) any more" -Bad $bad)
}

# The task. Its text names the drive, its disks and the disk of Windows it is, so that the typed
# yes is given to exactly what is erased.
function Get-RaidDeleteSteps {
    param($Ctx)
    $row = $Ctx.Row
    $bad = @($Ctx.Members | Where-Object { $_.Health -ne 'OK' -or $_.Raid -ne 'Online' } | ForEach-Object { "bay $($_.Bay) ($($_.Health), $($_.Raid))" })
    $what = @("deletes RAID drive $($row.No) '$($row.Name)' on the controller $($Ctx.Volume.Controller): $($row.Level), $($row.Size), $($row.State).",
        "Its disks: bays $($row.Bays). To Windows it is: $($row.Windows).",
        'EVERYTHING ON IT IS LOST: its volumes, and every file on them. Its disks become free.')
    if ($Ctx.Volume.Windows -and $Ctx.Volume.Windows.Offline) { $what += 'Windows holds this disk offline: the wizard cannot read what is on it.' }
    if ($bad.Count -gt 0) { $what += "Not in good health in it: $($bad -join '; '). Such a disk is left out when a new RAID drive is made." }
    $one = @{ Id = 'R.1'; Name = "Delete RAID drive $($row.No)"; Changes = 'server'; Marks = @('ERASES A RAID DRIVE'); Typed = $true; What = $what
        Why = 'its disks are needed for a new RAID drive, or the drive is not to be used any more.'
        Command = "DELETE $($Ctx.Volume.Path) (Redfish, through the iDRAC)"
        Ask = "Delete RAID drive $($row.No) '$($row.Name)' ($($row.Size)) and everything on it?" }
    return @(New-FlowStep @one -Action { param($c) Remove-RaidVolume -Ctx $c } -Check { param($c) Test-RaidVolumeGone -Ctx $c })
}

# Has the drive chosen and runs the task. Returns the exit code: 0 deleted or nothing to delete,
# 2 nothing was chosen or the typed yes was not given, 3 the task failed.
function Invoke-RaidDelete {
    param($Cfg, $Session, $State)
    $can = @(Get-RaidDeleteRows -State $State)
    if ($can.Count -eq 0) { Write-Line 'INFO' 'No RAID drive can be deleted here.'; return 0 }
    $options = @($can | ForEach-Object { Get-RaidRowText -Row $_ }) + @('None: back')
    $pick = Read-Choice -Question 'Which RAID drive is deleted? EVERYTHING ON IT IS LOST.' -Options $options
    if ($pick -lt 0 -or $pick -ge $can.Count) { Write-Line 'INFO' 'Nothing was changed.'; return 2 }
    $volume = $can[$pick].Volume
    $controller = Get-RaidControllerOf -State $State -Item $volume
    $members = @($controller.Disks | Where-Object { @($volume.Drives) -contains $_.Path })
    $ctx = @{ Exit = $null; Cfg = $Cfg; Session = $Session; Volume = $volume; Row = $can[$pick]; Members = $members }
    Set-HelperTask
    $run = Invoke-FlowSteps -Title "Delete RAID drive $($volume.Number) '$($volume.Name)'" -Steps (Get-RaidDeleteSteps -Ctx $ctx) -Ctx $ctx
    return $run.Exit
}
