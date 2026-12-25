# The RAID page: a RAID drive is made from free disks. The disks are marked one by one, the level
# is chosen from a list that says what each level gives and what it survives (no level is taken by
# itself), and the drive is made only after the typed word yes. It is left empty: step 1 makes the
# volume for the VMs on it.

# The marked disks from an answer such as "3,4,5,6,8" (the # of the DISKS table). Returns
# @{ Error; Disks }: a number that is no disk, a disk that is not free, or disks that cannot make
# one drive together are an error that says which.
function Resolve-RaidDiskMarks {
    param([string]$Answer, [object[]]$Rows)
    $disks = @()
    foreach ($n in @("$Answer" -split '[,; ]+' | Where-Object { $_ })) {
        $row = @($Rows | Where-Object { "$($_.'#')" -eq $n }) | Select-Object -First 1
        if (-not $row) { return @{ Error = "'$n' is not a # of the DISKS table."; Disks = @() } }
        if (-not $row.Free) { return @{ Error = "Disk # $n (bay $($row.Bay)) cannot be used: $($row.Use)."; Disks = @() } }
        if (@($disks | Where-Object { $_.Path -eq $row.Disk.Path }).Count -eq 0) { $disks += $row.Disk }
    }
    $why = Get-RaidSetWhyNot -Disks $disks
    if ($why) { return @{ Error = "These disks cannot make one RAID drive: $why."; Disks = @() } }
    return @{ Error = ''; Disks = $disks }
}

# Has the disks marked. Returns them, or none after Enter or three answers that cannot be used.
function Read-RaidDiskMarks {
    param([object[]]$Rows)
    $free = @($Rows | Where-Object { $_.Free } | ForEach-Object { $_.'#' })
    $why = @("Free now: # $($free -join ', ') (the column Use of the DISKS table reads 'free' for them).",
        'Name every disk that goes into the drive, and no other: a disk that is not named stays as it is.')
    for ($try = 1; $try -le 3; $try++) {
        Write-Host ''
        Write-Host '  Disks for the new RAID drive, by their # of the DISKS table (for example 3,4,5)' -ForegroundColor White
        Write-Explain $why
        $answer = "$(Read-Answer '  > (Enter cancels)')".Trim()
        if (-not $answer) { return @() }
        $picked = Resolve-RaidDiskMarks -Answer $answer -Rows $Rows
        if (-not $picked.Error) { return @($picked.Disks) }
        Write-Line 'WARN' $picked.Error
    }
    return @()
}

# Has the level chosen for the marked disks. Returns @{ Level; Bytes; Survives; Text }, or $null.
function Read-RaidLevel {
    param([object[]]$Disks, $Controller)
    $smallest = [int64](@($Disks | ForEach-Object { $_.Bytes }) | Measure-Object -Minimum).Minimum
    $choices = @(Get-RaidLevelChoices -Count $Disks.Count -Smallest $smallest -Supported $Controller.Levels)
    if ($choices.Count -eq 0) { Write-Line 'WARN' "No RAID level of this controller fits $($Disks.Count) disk(s)."; return $null }
    $options = @($choices | ForEach-Object { $_.Text }) + @('None: back')
    $pick = Read-Choice -Question "RAID level for the $($Disks.Count) marked disks: what it gives, and what it survives" -Options $options
    if ($pick -lt 0 -or $pick -ge $choices.Count) { return $null }
    return $choices[$pick]
}

# The name of the new RAID drive as the controller keeps it: letters, digits, - and _, 15 at most.
# Enter takes the label of the data volume (a setting) when it is such a name. Returns '' when
# none was given.
function Read-RaidName {
    param($Cfg)
    $rule = '\A[A-Za-z0-9_-]{1,15}\z'
    $default = ''
    if ("$($Cfg.VolumeLabel)" -match $rule) { $default = "$($Cfg.VolumeLabel)" }
    $prompt = '  > (Enter cancels)'
    if ($default) { $prompt = "  > [$default]" }
    for ($try = 1; $try -le 3; $try++) {
        Write-Host ''
        Write-Host '  Name of the new RAID drive (letters, digits, - and _; 15 at most)' -ForegroundColor White
        $answer = "$(Read-Answer $prompt)".Trim()
        if (-not $answer) { return $default }
        if ($answer -match $rule) { return $answer }
        Write-Line 'WARN' "'$answer' is not such a name."
    }
    return ''
}

# The requests a firmware of the iDRAC may want for a new RAID drive, the newest form first. The
# next one is sent only when the iDRAC answers that it does not understand the one before
# (HTTP 400 or 501): such an answer changes nothing.
function Get-RaidMakeBodies {
    param([string]$Level, [string]$Name, [string[]]$Paths)
    $refs = @($Paths | ForEach-Object { @{ '@odata.id' = "$_" } })
    $base = @{ RAIDType = $Level }
    return @(
        ($base + @{ DisplayName = $Name; Links = @{ Drives = $refs } }),
        ($base + @{ Name = $Name; Links = @{ Drives = $refs } }),
        ($base + @{ Name = $Name; Drives = $refs })
    )
}

# Task R.1: asks the iDRAC to make the drive and waits for its job. When every form of the request
# is refused, the error holds what the iDRAC said to each.
function New-RaidVolume {
    param($Ctx)
    $paths = @($Ctx.Disks | ForEach-Object { $_.Path })
    $answer = $null
    $said = @()
    foreach ($body in @(Get-RaidMakeBodies -Level $Ctx.Level.Level -Name $Ctx.Name -Paths $paths)) {
        $answer = Send-RaidChange -Session $Ctx.Session -Method 'POST' -Path "$($Ctx.Controller.Path)/Volumes" -Body $body
        if ([int]$answer.Status -notin 400, 501) { break }
        $said += (Get-IdracSaid -Answer $answer)
    }
    if ([int]$answer.Status -in 400, 501) { throw "the iDRAC refused to make it ($(@($said | Select-Object -Unique) -join ' | ')). Nothing was changed" }
    if ([int]$answer.Status -notin 200, 201, 202) { throw "the iDRAC refused to make it ($(Get-IdracSaid -Answer $answer)). Nothing was changed" }
    $job = Wait-IdracJob -Session $Ctx.Session -Location $answer.Location -What 'Make the RAID drive'
    if (-not $job.Ok) { throw $job.Text }
    Write-Line 'OK' "R.1 done: the RAID drive '$($Ctx.Name)' is made"
}

# The RAID drive that is made of exactly the marked disks, as the iDRAC shows it now, or none.
function Find-RaidVolumeOf {
    param($Session, [string[]]$Paths)
    $want = (@($Paths | Sort-Object) -join '|')
    $state = Read-RaidState -Session $Session
    return @($state.Controllers | ForEach-Object { $_.Volumes } | Where-Object { (@($_.Drives | Sort-Object) -join '|') -eq $want })
}

# The iDRAC and Windows are read until both show the new drive, for at most the minutes of the
# settings: the drive on exactly the marked disks, and the disk of Windows that it is.
function Test-RaidVolumeMade {
    param($Ctx)
    $session = $Ctx.Session
    $paths = @($Ctx.Disks | ForEach-Object { $_.Path })
    $wait = @{ Read = { Find-RaidVolumeOf -Session $session -Paths $paths }; Done = { param($f) $f.Count -gt 0 -and $f[0].Windows }
        Seconds = 60 * $session.JobMinutes; PollSeconds = $session.PollSeconds }
    $found = @(Wait-ForValue @wait)
    if ($found.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'the iDRAC shows no RAID drive on exactly the marked disks') }
    $v = $found[0]
    $Ctx.Made = $v
    $text = "RAID drive $($v.Number) '$($v.Name)' ($($v.Level), $(Format-Size $v.Bytes), $($v.Raid))"
    if (-not $v.Windows) { return (New-StepCheck -Ok $false -Bad "the iDRAC shows $text, but Windows shows no disk for it") }
    $doing = ''
    if (@($v.Running).Count -gt 0) { $doing = " The controller works on it in the background ($($v.Running -join '; ')): it can be used meanwhile." }
    return (New-StepCheck -Ok $true -Good "$text is there; Windows shows it as disk $($v.Windows.Number).$doing")
}

# The task. Its text names the disks, the level, the room and what the drive survives.
function Get-RaidMakeSteps {
    param($Ctx)
    $bays = @($Ctx.Disks | Sort-Object { $_.Bay } | ForEach-Object { "bay $($_.Bay) ($(Format-Size $_.Bytes))" })
    $what = @("makes the RAID drive '$($Ctx.Name)' on the controller $($Ctx.Controller.Id): $($Ctx.Level.Level), $(Format-Size $Ctx.Level.Bytes).",
        "Its disks: $($bays -join ', '). It survives $($Ctx.Level.Survives).",
        'What these disks held before cannot be read any more afterwards. The other disks and RAID drives stay as they are.',
        'The drive is left empty: step 1 lists it as a place for the VMs and makes the volume on it.')
    $one = @{ Id = 'R.1'; Name = "Make RAID drive '$($Ctx.Name)'"; Changes = 'server'; Typed = $true; What = $what
        Why = 'the VMs need a place that survives a failed disk; step 1 marks it.'
        Command = "POST $($Ctx.Controller.Path)/Volumes (Redfish, through the iDRAC)"
        Ask = "Make the RAID drive '$($Ctx.Name)' ($($Ctx.Level.Level), $(Format-Size $Ctx.Level.Bytes)) from these $($Ctx.Disks.Count) disks?" }
    $ready = { param($c, $st) Get-RaidOnlineReady -Ctx $c -Step $st }
    $online = New-RaidOnlineStep -Id 'R.2' -What 'brings the new RAID drive online in Windows, where Windows holds it offline.' -Ready $ready
    return @((New-FlowStep @one -Action { param($c) New-RaidVolume -Ctx $c } -Check { param($c) Test-RaidVolumeMade -Ctx $c }), $online)
}

# Asks for the disks, the level and the name, then runs the task. Returns the exit code: 0 made or
# nothing to make from, 1 the record of left-out disks cannot be read, 2 an answer was not given,
# 3 the task failed.
function Invoke-RaidMake {
    param($Cfg, $Session, $State)
    $record = Get-RaidPageRecord
    if ($record.Error) { Write-Line 'FAIL' "$($record.Error): the disks that were left out are not known, so no RAID drive is made."; return 1 }
    $rows = @(Get-RaidDiskRows -State $State -LeftOut $record.LeftOut)
    if (@($rows | Where-Object { $_.Free }).Count -eq 0) { Write-Line 'INFO' 'No disk is free for a new RAID drive: the column Use says why.'; return 0 }
    $disks = @(Read-RaidDiskMarks -Rows $rows)
    if ($disks.Count -eq 0) { Write-Line 'INFO' 'Nothing was changed.'; return 2 }
    $controller = Get-RaidControllerOf -State $State -Item $disks[0]
    $stop = Get-RaidControllerWhyNot -Controller $controller
    if ($stop) { Write-Line 'FAIL' "No RAID drive is made: $stop. Nothing was changed."; return 1 }
    $level = Read-RaidLevel -Disks $disks -Controller $controller
    $name = ''
    if ($level) { $name = Read-RaidName -Cfg $Cfg }
    if (-not $level -or -not $name) { Write-Line 'INFO' 'Nothing was changed.'; return 2 }
    $ctx = @{ Exit = $null; Cfg = $Cfg; Session = $Session; Controller = $controller; Disks = $disks; Level = $level; Name = $name; Made = $null; Disk = -1 }
    Set-HelperTask
    $run = Invoke-FlowSteps -Title "Make the RAID drive '$name'" -Steps (Get-RaidMakeSteps -Ctx $ctx) -Ctx $ctx
    return $run.Exit
}
