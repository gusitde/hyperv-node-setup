# Task 13.7 for real, and optional: the storage ports on the switches. Tasks 13.5 and 13.6 only listen (LLDP) and
# name the settings; this task signs in to the Dell switches (SmartFabric OS10) that the two storage ports of the
# server hear, after a yes, and reads what they have for those ports: every setting of the switch report, one for
# one, as OK, DIFFERENT, MISSING or NOT READ. The read changes nothing. Where only lines of a port or its storage
# VLAN are missing, it offers to send exactly those, after the name of the switch was typed; where a setting of the
# switch as a whole is missing, it names it for the people of the network and sends nothing to that switch.
# A no to its question leaves the task out, and the step goes on: nothing in the wizard waits for it.
# NOT RUN AGAINST A REAL SWITCH YET (22 December 2026): see Switch/Session.ps1.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep13x7 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'switch'; Ask = "$($Data.Ask)"; OnNo = 'skip'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Try = 0; Targets = @(); Switches = @{}; Rows = @(); Sent = @(); Heard = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-SwitchStepLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-SwitchPortsStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-SwitchPortsStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out, or '': it needs the server of task 13.1, a person at the console, a plan whose storage
# goes through switches, what task 13.5 heard in this run, two ports that hear a switch, and the OpenSSH client.
function Get-SwitchStepLeftOut {
    param($Ctx)
    $leftOut = Get-HardwareStepLeftOut -Ctx $Ctx
    if ($leftOut) { return $leftOut }
    if (-not (Test-CanAsk)) { return 'this session cannot ask: the questions of this task are asked at the console of the server' }
    $cables = 'the parameters say that the storage goes over cables between the servers (task 9.2): no switch carries it'
    if (-not (Test-SwitchCarriesStorage -File (Read-ChapterTwoParameters))) { return $cables }
    $heard = 'task 13.5 has not read the cables of this server in this run: it hears on which switch port each cable ends'
    if (-not $Ctx.Cables -or "$($Ctx.Cables.Server)" -ne "$($Ctx.Server.Name)") { return $heard }
    $few = 'fewer than two ports of this server hear a switch and have a link with a speed (task 13.5): the storage needs two'
    if (@(Get-SwitchCandidates -Neighbours $Ctx.Cables.Neighbours).Count -lt 2) { return $few }
    if (-not (Get-ChapterTwoSwitchClient)) { return 'the OpenSSH client of Windows (ssh.exe) is not on this server: an administrator adds it' }
    return ''
}

# Puts what a switch showed into the facts of the switch, where the judgement reads it.
function Set-SwitchRead {
    param($Switch, $Read)
    $Switch.Read = $Read; $Switch.Vlans = $Read.Vlans; $Switch.Qos = $Read.Qos; $Switch.QosRead = [bool]$Read.QosRead; $Switch.Ports = $Read.Ports
}

# One switch: where it is reached, one conversation, and the read. ssh shows the fingerprint of the switch on the first
# contact and asks whether it is the right one, then asks the password. A switch that does not answer, that does not
# run OS10, or that is not the one which the storage ports hear is not read: its rows read NOT READ. Why keeps the
# reason, also when the connection broke in the middle of the read: the task then fails, and r reads again.
function Read-SwitchOne {
    param([object[]]$Targets)
    $switch = @{ Name = "$($Targets[0].Device)"; Key = "$($Targets[0].Key)"; Targets = @($Targets); Unsent = '' }
    $switch.PortNames = @($Targets | ForEach-Object { "$($_.SwitchPort)" })
    Set-SwitchRead -Switch $switch -Read (ConvertFrom-SwitchRead -Ports $switch.PortNames)
    Read-SwitchPlace -Switch $switch
    Write-Explain @('ssh asks now, in its own words. On the first contact it shows the fingerprint of the switch: compare it with',
        'the one that the people of the network gave you, and type yes only when it is the same. Then it asks the',
        'password of the account: it goes to ssh alone. The wizard does not see it and does not keep it.')
    $talk = Open-SwitchTalk -Address $switch.Address -User $switch.User
    try {
        $switch.Why = $talk.Why
        if ($talk.Open) { $switch.Why = Get-SwitchStranger -Talk $talk -Targets $Targets }
        if (-not $switch.Why) {
            Write-Line 'INFO' "$(Get-CablesShort -Text $switch.Name -Max 30) answers. Its settings are read now."
            Set-SwitchRead -Switch $switch -Read (Read-SwitchNow -Talk $talk -Ports $switch.PortNames)
            $switch.Why = $talk.Why
        }
    }
    finally { $null = Close-SwitchTalk -Talk $talk }
    if ($switch.Why) { Write-ChapterTwoWrapped -Status 'WARN' -Text "$($switch.Name) was not read: $($switch.Why)." }
    return $switch
}

# The work of the task: the two storage ports, each switch read, the rows, and for each switch what follows from
# them (Invoke-SwitchOffer). What was read is kept for the check of the task. A send of an earlier try (r after a
# failure) stays on record until this read settles it (Update-SwitchSent).
function Invoke-SwitchPortsStep {
    param($Ctx, $Step)
    $file = Read-ChapterTwoParameters
    $data = $Step.Data
    $data.Try++; $data.Rows = @(); $data.Heard = @(); $data.Switches = @{}
    $data.Targets = @(Read-SwitchStoragePorts -Server "$($Ctx.Server.Name)" -Neighbours $Ctx.Cables.Neighbours -File $file)
    foreach ($key in @($data.Targets | ForEach-Object { "$($_.Key)" } | Select-Object -Unique)) {
        $data.Switches[$key] = Read-SwitchOne -Targets @($data.Targets | Where-Object { "$($_.Key)" -eq $key })
    }
    Update-SwitchRows -Step $Step -File $file
    Write-Table @($data.Rows | Select-Object Port, 'Switch port', Setting, 'The switch has', Result)
    foreach ($key in @($data.Switches.Keys | Sort-Object)) { Invoke-SwitchOffer -Ctx $Ctx -Step $Step -File $file -Switch $data.Switches[$key] }
    Update-SwitchSent -Step $Step
    if ((Get-SwitchSentCount -Step $Step -State 'held') -gt 0) { $data.Heard = @(Get-SwitchHeardLines -Ctx $Ctx -File $file -Targets $data.Targets) }
}

# What follows from the rows of one switch. All OK: nothing is sent. A row that was not read: nothing is sent on a
# guess. A setting that is for the people of the network (of the switch as a whole, or of a port that something else
# may use): it is named in a file for them, and nothing is sent to this switch, not even a line of a port. Else the
# lines of its ports and its VLAN are shown, and sent after the name of the switch was typed.
function Invoke-SwitchOffer {
    param($Ctx, $Step, $File, $Switch)
    $name = Get-CablesShort -Text "$($Switch.Name)" -Max 30
    $rows = @($Step.Data.Rows | Where-Object { "$($_.Key)" -eq "$($Switch.Key)" })
    $open = @($rows | Where-Object { "$($_.Result)" -ne 'OK' })
    if ($open.Count -eq 0) { Write-Line 'OK' "${name}: every setting of its storage port(s) reads OK. Nothing is sent."; return }
    if (-not $Switch.Read.All) {
        $unread = Get-FirewallFew -Items $Switch.Read.Unread -Show 3
        Write-ChapterTwoWrapped -Status 'WARN' -Text "${name}: not everything was read ($unread). Nothing is sent on a guess."
        return
    }
    $theirs = @($open | Where-Object { "$($_.Judged.Fix)" -eq 'switch' })
    if ($theirs.Count -gt 0) {
        $path = Save-SwitchForTeam -Switch $Switch -Rows $rows
        $said = "${name}: $($theirs.Count) setting(s) that the wizard never sets are not as the storage needs. Nothing is sent to this switch."
        Write-ChapterTwoWrapped -Status 'WARN' -Text "$said They are named for the people of the network in $(Get-SwitchFileSaid -Path $path)."
        return
    }
    $change = Get-SwitchChange -Rows $rows
    Write-Line 'INFO' "${name}: these $(@($change.Send).Count) line(s) set its storage port(s) and VLAN as the storage needs:"
    Write-Explain @($change.Send | ForEach-Object { "    $_" })
    $ask = "Send these lines to $name now? Nothing else is sent, and nothing is saved for its next start."
    $typed = Read-TypedWord -Question $ask -Hint "the name of the switch ($($Switch.Name))" -Word "$($Switch.Name)"
    if (-not $typed) { Write-Line 'INFO' "Nothing was sent to $name."; return }
    Send-SwitchChange -Ctx $Ctx -Step $Step -File $File -Switch $Switch -Change $change
}
