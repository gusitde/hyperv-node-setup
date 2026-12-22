# Task 14.6 for real: the first settings of the new system, in the order of Microsoft's own page for the install
# of Azure Local. Windows Update is locked (the deployment of Azure Local installs the updates itself, and an
# update that Windows installs before it makes the deployment fail); remote management refuses a sign-in with a
# plain password and a message that is not encrypted; and the system gets its time source, because Azure and
# Active Directory refuse a server whose clock is off. The task works in the new system, over its remote
# management, and reads back what it set.

# What is set, on the new system. $Time: the time sources.
$script:NewSettingsApply = {
    param([string[]]$Time)
    $updates = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'
    if (-not (Test-Path -LiteralPath $updates)) { $null = New-Item -Path $updates -Force }
    Set-ItemProperty -LiteralPath $updates -Name NoAutoUpdate -Value 1 -Type DWord
    Set-Item -Path WSMan:\localhost\Service\Auth\Basic -Value $false
    Set-Item -Path WSMan:\localhost\Service\AllowUnencrypted -Value $false
    $peers = (@($Time | ForEach-Object { "$_,0x8" }) -join ' ')
    $null = & w32tm.exe /config "/manualpeerlist:$peers" /syncfromflags:manual /update
    $null = & w32tm.exe /resync /force
}

# What is read back, on the new system: the three settings, the time sources, and its clock.
$script:NewSettingsRead = {
    $updates = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' -ErrorAction SilentlyContinue
    $time = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\Parameters' -ErrorAction SilentlyContinue
    @{ Locked = ([int]$updates.NoAutoUpdate -eq 1); Basic = "$((Get-Item -Path WSMan:\localhost\Service\Auth\Basic).Value)"
        Plain = "$((Get-Item -Path WSMan:\localhost\Service\AllowUnencrypted).Value)"; Peers = "$($time.NtpServer)"; Kind = "$($time.Type)"
        Clock = [DateTime]::UtcNow.ToString('o') }
}

# The task, from its texts in the data file.
function New-ChapterTwoRealStep14x6 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'new server'; Ask = 'Apply the first settings on the new system?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Time = @() }; Again = $true }
    $step.Ready = { param($c, $s) Set-NewSettingsPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-NewSettingsStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-NewSettingsStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Prepares the task before its head is shown: its question names the server. Returns why it is left out, or ''.
function Set-NewSettingsPlan {
    param($Ctx, $Step)
    $leftOut = Get-NewSystemLeftOut -Ctx $Ctx
    if ($leftOut) { return $leftOut }
    $Step.Ask = "Apply the first settings on the new system of $($Ctx.Idrac.Plan.name)?"
    return ''
}

# The time sources of the new system. Step 9 asks them once, with the other parameters: when the parameters name
# them, they are taken and nothing is asked here. A parameters file of an earlier version names none: then they
# are asked here, and the DNS servers of the plan are proposed, because in a domain they are its domain
# controllers, and those are its clocks. Names or addresses, with a space between.
function Read-NewTimeSources {
    $network = (Read-ChapterTwoParameters).network
    $named = @($network.timeServers | ForEach-Object { "$_" } | Where-Object { $_ })
    if ($named.Count -gt 0) { Write-Line 'INFO' 'The time sources are the time servers of the parameters (step 9): nothing is asked here.'; return $named }
    $proposed = @($network.dnsServers | ForEach-Object { "$_" } | Where-Object { $_ }) -join ' '
    Write-Explain @('The new system takes its time from the servers that you name: as a rule the domain controllers.',
        "Proposed: the DNS servers of the parameters ($proposed). Enter takes them.")
    $typed = "$(Read-Answer '  The time sources, with a space between them, like dc01.corp.example 10.10.50.10')".Trim()
    if (-not $typed) { $typed = $proposed }
    $list = @($typed -split '[\s,;]+' | Where-Object { $_ })
    $bad = @($list | Where-Object { $_ -notmatch '\A[A-Za-z0-9][A-Za-z0-9.\-]*\z' })
    if ($list.Count -eq 0 -or $bad.Count -gt 0) { throw "these are no names or addresses of time sources: $typed. Nothing was set" }
    return $list
}

# The work of the task: the new system is opened and proven, the time sources are asked, and the settings are set.
function Invoke-NewSettingsStep {
    param($Ctx, $Step)
    $server = Open-ChapterTwoNewServer -Ctx $Ctx
    Write-Line 'OK' "The new system answers as $($server.Name), service tag $($server.Tag), installed $($server.Installed) UTC."
    $Step.Data.Time = @(Read-NewTimeSources)
    Write-Line 'INFO' "The first settings are set on $($server.Name), over its remote management."
    Write-Line 'INFO' "Its time sources: $($Step.Data.Time -join ', ')."
    $null = Invoke-ChapterTwoOnNewServer -Server $server -Script $script:NewSettingsApply -Arguments @(, [string[]]$Step.Data.Time)
}

# Reads the task back: the three settings are as they must be, the time sources are the ones that were named, and
# the clock of the new system is within two minutes of the clock of this server.
function Test-NewSettingsStep {
    param($Ctx, $Step)
    $server = $Ctx.NewServer
    $now = Invoke-ChapterTwoOnNewServer -Server $server -Script $script:NewSettingsRead
    $wrong = @()
    if (-not $now.Locked) { $wrong += 'Windows Update is not locked' }
    if ("$($now.Basic)" -ne 'false') { $wrong += 'remote management takes a sign-in with a plain password' }
    if ("$($now.Plain)" -ne 'false') { $wrong += 'remote management takes messages that are not encrypted' }
    $missing = @($Step.Data.Time | Where-Object { "$($now.Peers)" -notlike "*$_,0x8*" })
    if ($missing.Count -gt 0 -or "$($now.Kind)" -ne 'NTP') { $wrong += "the time sources are not set ($($now.Peers))" }
    $apart = [math]::Abs(([DateTime]::Parse("$($now.Clock)").ToUniversalTime() - [DateTime]::UtcNow).TotalSeconds)
    if ($apart -gt 120) { $wrong += "its clock is $([int]$apart) seconds from the clock of this server" }
    if ($wrong.Count -gt 0) { return (New-StepCheck -Ok $false -Bad "$($server.Name): $($wrong -join '; ')") }
    $good = "$($server.Name): updates locked; remote management encrypted only; time from $(@($Step.Data.Time).Count) source(s)"
    return (New-StepCheck -Ok $true -Good $good)
}
