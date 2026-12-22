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
        Data = @{ Reads = "$($Data.Reads)"; Rows = @(); Sent = @(); Heard = @() }; Again = $true }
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

# One switch: where it is reached, the first contact, and the read. The first contact is one show command, as Dell
# writes it: ssh shows the fingerprint of the switch and asks whether it is the right one, then asks the password.
# A switch that does not answer, or that does not say that it runs OS10, is not read: its rows read NOT READ.
function Read-SwitchOne {
    param([object[]]$Targets)
    $switch = @{ Name = "$($Targets[0].Device)"; Key = "$($Targets[0].Key)"; PortNames = @($Targets | ForEach-Object { "$($_.SwitchPort)" }) }
    Set-SwitchRead -Switch $switch -Read (ConvertFrom-SwitchRead -Text '' -Ports $switch.PortNames)
    Read-SwitchPlace -Switch $switch
    Write-Explain @('ssh asks now, in its own words. On the first contact it shows the fingerprint of the switch: compare it with',
        'the one that the people of the network gave you, and type yes only when it is the same. Then it asks the',
        'password of the account: it goes to ssh alone. The wizard does not see it and does not keep it.')
    $hello = Invoke-ChapterTwoSwitchSession -Address $switch.Address -User $switch.User -Command 'show version'
    $why = ''
    if ("$($hello.Text)" -notmatch 'OS10') { $why = 'it does not say that it runs SmartFabric OS10, which is all that this task reads' }
    if ($hello.Exit -ne 0) { $why = "ssh ended with $($hello.Exit)" }
    if ($why) { Write-ChapterTwoWrapped -Status 'WARN' -Text "$($switch.Name) was not read: $why."; return $switch }
    Write-Line 'INFO' "$(Get-CablesShort -Text $switch.Name -Max 30) answers. Its settings are read now: ssh asks the password once more."
    $said = Invoke-ChapterTwoSwitchSession -Address $switch.Address -User $switch.User -Lines (@(Get-SwitchReadCommands -Ports $switch.PortNames) + @('exit'))
    Set-SwitchRead -Switch $switch -Read (ConvertFrom-SwitchRead -Text "$($said.Text)" -Ports $switch.PortNames)
    return $switch
}

# The work of the task: the two storage ports, each switch read, the rows, and for each switch what follows from
# them (Invoke-SwitchOffer). What was read is kept for the check of the task.
function Invoke-SwitchPortsStep {
    param($Ctx, $Step)
    $file = Read-ChapterTwoParameters
    $targets = @(Read-SwitchStoragePorts -Server "$($Ctx.Server.Name)" -Neighbours $Ctx.Cables.Neighbours -File $file)
    $switches = @{}
    foreach ($key in @($targets | ForEach-Object { "$($_.Key)" } | Select-Object -Unique)) {
        $switches[$key] = Read-SwitchOne -Targets @($targets | Where-Object { "$($_.Key)" -eq $key })
    }
    $Step.Data.Rows = @(Get-SwitchReadRows -File $file -Targets $targets -Switches $switches)
    Write-Table @($Step.Data.Rows | Select-Object Port, 'Switch port', Setting, 'The switch has', Result)
    foreach ($key in @($switches.Keys | Sort-Object)) {
        $mine = @{ Ctx = $Ctx; Step = $Step; File = $file; Switch = $switches[$key]; Targets = @($targets | Where-Object { "$($_.Key)" -eq $key }) }
        Invoke-SwitchOffer @mine
    }
    $held = @($Step.Data.Sent | Where-Object { $_ -and -not $_.Restored })
    if ($held.Count -gt 0) { $Step.Data.Heard = @(Get-SwitchHeardLines -Ctx $Ctx -File $file -Targets $targets) }
}

# What follows from the rows of one switch. All OK: nothing is sent. A row that was not read: nothing is sent on a
# guess. A setting that is for the people of the network (of the switch as a whole, or of a port that something else
# may use): it is named in a file for them, and nothing is sent to this switch, not even a line of a port. Else the
# lines of its ports and its VLAN are shown, and sent after the name of the switch was typed.
function Invoke-SwitchOffer {
    param($Ctx, $Step, $File, $Switch, [object[]]$Targets)
    $name = Get-CablesShort -Text "$($Switch.Name)" -Max 30
    $rows = @($Step.Data.Rows | Where-Object { "$($_.Key)" -eq "$($Switch.Key)" })
    $open = @($rows | Where-Object { "$($_.Result)" -ne 'OK' })
    if ($open.Count -eq 0) { Write-Line 'OK' "${name}: every setting of its storage port(s) reads OK. Nothing is sent."; return }
    $unread = @($open | Where-Object { "$($_.Result)" -eq 'NOT READ' })
    if ($unread.Count -gt 0) { Write-Line 'WARN' "${name}: not everything was read. Nothing is sent on a guess."; return }
    $theirs = @($open | Where-Object { "$($_.Judged.Fix)" -eq 'switch' })
    if ($theirs.Count -gt 0) {
        $path = Save-SwitchForTeam -Switch $Switch -Rows $rows
        $said = "${name}: $($theirs.Count) setting(s) that the wizard never sets are not as the storage needs. They are named in"
        Write-ChapterTwoWrapped -Status 'WARN' -Text "$said $path for the people of the network. Nothing is sent to this switch."
        return
    }
    $change = Get-SwitchChange -Rows $rows
    Write-Line 'INFO' "${name}: these $(@($change.Send).Count) line(s) set its storage port(s) and VLAN as the storage needs:"
    Write-Explain @($change.Send | ForEach-Object { "    $_" })
    $ask = "Send these lines to $name now? Nothing else is sent, and nothing is saved for its next start."
    $typed = Read-TypedWord -Question $ask -Hint "the name of the switch ($($Switch.Name))" -Word "$($Switch.Name)"
    if (-not $typed) { Write-Line 'INFO' "Nothing was sent to $name."; return }
    Send-SwitchChange -Ctx $Ctx -Step $Step -File $File -Switch $Switch -Targets $Targets -Change $change
}
