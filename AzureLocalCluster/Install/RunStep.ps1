# Task 14.5 for real: the install. The server is told to start once from the virtual drive of its iDRAC, and is
# switched on. Windows Setup then runs alone: it takes the boot mirror and no other disk (Install/Answer.ps1), and
# the new system calls this server when it runs under its planned name and address (Install/First.ps1). Nobody can
# sign in to Windows Setup, so the task watches from outside: what the server has read of the image, and a picture
# of its screen every minute. It ends at the sign of life of the new system, or at its time limit. It never forces
# anything: a server that is not switched off is not touched.

# How long the task watches, in minutes: in all, and without one read of the image by the iDRAC. Begun: how many
# bytes of the image the server must have read since its start before the install counts as begun. The installer
# itself is about 0.6 GB, and a server that started it twice has read 1.2 GB. Windows Setup reads the system image
# (more than 6 GB) only after the script has cleaned the boot mirror. So 2 GB read says: the old system of this
# server is gone. It is counted in bytes that were read, not in how far into the image the reads reached: where a
# file lies in the image is not this wizard's choice.
$script:InstallWatch = @{ Minutes = 150; NoRead = 15; Seconds = 60; Begun = 2GB }

# The task, from its texts in the data file. Its question names the server, and is answered with its service tag.
function New-ChapterTwoRealStep14x5 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'new server'; Ask = 'Install the new system on the server?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Sign = ''; Screen = '' } }
    $step.Ready = { param($c, $s) Set-InstallRunPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-InstallRunStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-InstallRunStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Prepares the task before its head is shown. Returns why it is left out, or ''. A server that the guard refuses throws, and so
# does one that is switched on: its system is shut down by task 14.3 first, never by this task. For a server that step 17
# released the head says what ends here.
function Set-InstallRunPlan {
    param($Ctx, $Step)
    $leftOut = Get-InstallStepLeftOut -Ctx $Ctx
    if (-not $leftOut) { $leftOut = Get-InstallDoneReason -Ctx $Ctx }
    if ($leftOut) { return $leftOut }
    if (-not $Ctx.Install -or -not $Ctx.Install.Media) { return 'task 14.4 has not offered an install image in this run' }
    $plan = $Ctx.Install.Plan
    $guard = Assert-ServerGuard -Ctx $Ctx
    $power = Get-ChapterTwoServerPower -Session $Ctx.Idrac.Session
    if ($power -ne 'Off') { throw "$($plan.Name) is not switched off (it is $power): task 14.3 shuts its system down first. Nothing was started" }
    $Step.Ask = "Install the new system on $($plan.Name) (service tag $($plan.Tag)) now? What is on its boot mirror is replaced."
    $Step.Word = "$($plan.Tag)"
    $Step.Hint = "the service tag of the server ($($plan.Tag))"
    $read = Invoke-ChapterTwoAlone { "$((Get-InstallKept).readBefore."$(Get-IdracServerNumber -Ctx $Ctx)")" }
    $said = 'Nobody read what ran on this server before it was switched off. The service tag that you type is your word'
    $said = "$said that it carried nothing that is still needed."
    if ($read) { $said = "Before it was switched off, its system was read as $($read): it had no VM, and was no node that carried workloads." }
    $over = 'Step 17 released it. With this install the volumes of the old cluster most likely go offline for good: nothing on them can be fetched then.'
    if ($guard.Released) { $said = "$said $over" }
    $Step.What = @($Step.What) + @(Split-ChapterTwoText -Text $said -Width 88)
    return ''
}

# The bytes of the image that were read since the server was started: what the iDRAC read when it was given the
# image, before the start, does not count.
function Get-InstallReadBytes {
    param($Install)
    return [math]::Max([long]0, [long]$Install.Media.Server.Served - [long]$Install.ReadBefore)
}

# One line on what the server has read of the image since its start, for the console.
function Get-InstallReadText {
    param($Install)
    $server = $Install.Media.Server
    $size = [math]::Max([double]$Install.Bytes, 1)
    $far = [math]::Min(100, [math]::Round(100 * [double]$server.Reached / $size))
    $bytes = Get-InstallReadBytes -Install $Install
    if ($bytes -lt 1MB) { return 'the server has not read from the image yet' }
    return "read so far: $([math]::Round([double]$bytes / 1GB, 1)) GB, up to $far percent into the image"
}

# The sign of life of the new system that names the planned server, or ''. A call under another name is no sign.
function Get-InstallSign {
    param($Install)
    $want = "host=$($Install.Plan.Name)&"
    foreach ($sign in @($Install.Media.Server.Signs)) {
        if ("$sign&".ToUpperInvariant().Contains($want.ToUpperInvariant())) { return "$sign" }
    }
    return ''
}

# Why the watch gives up at this minute, or '': the iDRAC never read the image, or the time limit is reached.
function Get-InstallWatchStop {
    param($Install, [int]$Minute)
    $media = $Install.Media
    $never = "the server read nothing of the image in $($script:InstallWatch.NoRead) minutes"
    $never = "$($never): the way of its iDRAC to this server (port $($media.Port)) is closed"
    if ([long]$media.Server.Refused -gt 0) { $never = "$never; a call from $($media.Server.LastRefused) was refused, which is not the address of the iDRAC" }
    if ((Get-InstallReadBytes -Install $Install) -lt 1MB -and $Minute -ge [int]$script:InstallWatch.NoRead) { return $never }
    if ($Minute -lt [int]$script:InstallWatch.Minutes) { return '' }
    return "the new system gave no sign of life in $Minute minutes ($(Get-InstallReadText -Install $Install))"
}

# Keeps a note, once, when the install has begun: the server has read so much of the image that Windows Setup is
# at the system image, so the script has cleaned the boot mirror and the old system is gone. Task 14.3 switches a
# server off hard on this note alone. An install that never got that far leaves no note: the old system of the
# server may start again, and is never forced.
function Save-InstallBegun {
    param($Ctx)
    $install = $Ctx.Install
    if ($install.Begun -or (Get-InstallReadBytes -Install $install) -lt [long]$script:InstallWatch.Begun) { return }
    $install.Begun = $true
    Save-GuardState -Ctx $Ctx -State 'install begun'
    $lost = "It could not be noted that the install of $($Ctx.Idrac.Plan.name) has begun. If it breaks off, task 14.3 does not know that"
    $lost = "$lost the old system is gone, and switches nothing off hard: do that at the iDRAC then"
    Save-ChapterTwoNote -Work { Save-InstallServerStarted -Index (Get-IdracServerNumber -Ctx $Ctx) -Image $install.From } -Lost $lost
}

# Watches the install, minute by minute. Returns the sign of life. Throws with what was seen when it gives up.
function Wait-InstallSign {
    param($Ctx, $Step)
    $install = $Ctx.Install
    $screen = Join-Path "$($install.Folder)" 'screen.png'
    $said = ''
    for ($minute = 1; $true; $minute++) {
        Start-Sleep -Seconds ([int]$script:InstallWatch.Seconds)
        $sign = Get-InstallSign -Install $install
        if ($sign) { return $sign }
        try { if (Save-ChapterTwoScreen -Session $Ctx.Idrac.Session -Path $screen) { $Step.Data.Screen = $screen } } catch { $null = $_ }
        Save-InstallBegun -Ctx $Ctx
        $text = Get-InstallReadText -Install $install
        if ($text -ne $said -or $minute % 10 -eq 0) { Write-Line 'INFO' "Minute ${minute}: $text." }
        $said = $text
        $stop = Get-InstallWatchStop -Install $install -Minute $minute
        if ($stop) { throw "$stop. The last picture of its screen: $($Step.Data.Screen)" }
    }
}

# The work of the task: one start from the virtual drive, the watch, and the virtual drive given back. However the
# watch ends, the server is told to start from its own disk again, and the image is taken out of the drive. The guard is
# asked once more first: the question can have stood open for hours.
function Invoke-InstallRunStep {
    param($Ctx, $Step)
    $null = Assert-ServerGuard -Ctx $Ctx
    $session = $Ctx.Idrac.Session
    $name = "$($Ctx.Install.Plan.Name)"
    $Ctx.Install.ReadBefore = [long]$Ctx.Install.Media.Server.Served
    $Ctx.Install.Begun = $false
    try {
        Set-ChapterTwoBootOnce -Session $session -From 'VCD-DVD'
        Set-ChapterTwoServerPower -Session $session -Kind 'On'
        Write-Line 'INFO' "$name is switched on and starts from the install image. Windows Setup runs alone from here."
        Write-Line 'INFO' 'A picture of its screen is kept, and renewed every minute:'
        Write-Line 'INFO' "  $(Join-Path "$($Ctx.Install.Folder)" 'screen.png')"
        $Step.Data.Sign = Wait-InstallSign -Ctx $Ctx -Step $Step
    }
    finally {
        try { Set-ChapterTwoBootOnce -Session $session -From 'Normal' } catch { $null = $_ }
        try { Dismount-ChapterTwoMedia -Session $session } catch { $null = $_ }
    }
    Write-Line 'OK' "The new system of $name called: it runs under its name and its address."
}

# Whether the new system answers at its planned address, on the port of its remote management (5986).
function Test-InstallAnswers {
    param([string]$Address, [int]$Milliseconds = 3000)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $wait = $client.BeginConnect($Address, 5986, $null, $null)
        if (-not $wait.AsyncWaitHandle.WaitOne($Milliseconds)) { return $false }
        $client.EndConnect($wait)
        return $true
    }
    catch { return $false }
    finally { $client.Close() }
}

# Reads the task back: the sign of life came, the virtual drive is empty again, and the new system answers at its
# planned address.
function Test-InstallRunStep {
    param($Ctx, $Step)
    $plan = $Ctx.Install.Plan
    if (-not "$($Step.Data.Sign)") { return (New-StepCheck -Ok $false -Bad "the new system of $($plan.Name) gave no sign of life") }
    $left = (Get-ChapterTwoMedia -Session $Ctx.Idrac.Session).Inserted
    if ($left) { return (New-StepCheck -Ok $false -Bad 'the install image is still in the virtual drive of the iDRAC: the server could start from it again') }
    $bad = "the new system of $($plan.Name) called, and does not answer at $($plan.Address) on port 5986: its remote management is not up"
    if (-not (Test-InstallAnswers -Address "$($plan.Address)")) { return (New-StepCheck -Ok $false -Bad $bad) }
    $Ctx.Install.Done = $true
    Save-GuardState -Ctx $Ctx -State 'install begun'
    $lost = "It could not be noted that $($plan.Name) is installed: when you choose step 14 again for it, the wizard offers to install it"
    $lost = "$lost once more. Answer no then"
    Save-ChapterTwoNote -Work { Save-InstallServerDone -Index (Get-IdracServerNumber -Ctx $Ctx) -Image $Ctx.Install.From } -Lost $lost
    return (New-StepCheck -Ok $true -Good "$($plan.Name) runs its new system and answers at $($plan.Address); the virtual drive is empty again")
}
