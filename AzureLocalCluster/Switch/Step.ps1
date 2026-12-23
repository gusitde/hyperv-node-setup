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
        Data = @{ Reads = "$($Data.Reads)"; Try = 0; Targets = @(); Switches = @{}; Rows = @(); Sent = @(); Heard = @(); Crossed = $false }; Again = $true }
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
    $client = 'the OpenSSH client of Windows (System32\OpenSSH\ssh.exe) is not on this server: an administrator adds it'
    if (-not (Get-ChapterTwoSwitchClient)) { return $client }
    return ''
}

# Puts what a switch showed into the facts of the switch, where the judgement reads it.
function Set-SwitchRead {
    param($Switch, $Read)
    $Switch.Read = $Read; $Switch.Vlans = $Read.Vlans; $Switch.Table = $Read.Table; $Switch.DefaultVlan = $Read.DefaultVlan
    $Switch.Qos = $Read.Qos; $Switch.QosRead = [bool]$Read.QosRead; $Switch.Ports = $Read.Ports
}

# The facts of one switch for this try, with nothing read yet. $Also: ports of it that an earlier try read before it sent
# lines, when it is not known how that ended. They are read too, so that this read can settle it.
function Get-SwitchToRead {
    param([object[]]$Targets, [string[]]$Also = @())
    $switch = @{ Name = "$($Targets[0].Device)"; Key = "$($Targets[0].Key)"; Targets = @($Targets); Why = ''; Unsent = '' }
    $switch.PortNames = @(@($Targets | ForEach-Object { "$($_.SwitchPort)" }) + @($Also | Where-Object { $_ }) | Select-Object -Unique)
    Set-SwitchRead -Switch $switch -Read (ConvertFrom-SwitchRead -Ports $switch.PortNames)
    return $switch
}

# One switch: one conversation, and the read. ssh shows the fingerprint of the switch on the first contact and asks
# whether it is the right one, then asks the password. A switch that does not answer, that does not run OS10, or that is
# not the one which the storage ports hear is not read: its rows read NOT READ. Why keeps the reason, also when the
# connection broke in the middle of the read: the task then fails, and r reads again.
function Read-SwitchOne {
    param($Switch)
    $name = Get-CablesShort -Text $Switch.Name -Max 30
    Write-Explain @("The OpenSSH client of Windows ($(Get-ChapterTwoSwitchClient)) signs in to $name now.",
        'It asks in its own words. On the first contact it shows the fingerprint of the switch: compare it with the one',
        'that the people of the network gave you, and type yes only when it is the same. Then it asks the password of',
        'the account: wait for that question. The password goes to ssh alone: the wizard does not see it or keep it.')
    $talk = Open-SwitchTalk -Address $Switch.Address -User $Switch.User
    $in = $talk.Open
    try {
        $Switch.Why = $talk.Why
        if ($in) { $Switch.Why = Get-SwitchStranger -Talk $talk -Targets $Switch.Targets }
        if (-not $Switch.Why) {
            Write-Line 'INFO' "$name answers. Its settings are read now."
            Set-SwitchRead -Switch $Switch -Read (Read-SwitchNow -Talk $talk -Ports $Switch.PortNames)
            $Switch.Why = $talk.Why
        }
    }
    finally { $null = Close-SwitchTalk -Talk $talk }
    if ($Switch.Why) { Write-ChapterTwoWrapped -Status 'WARN' -Text "$($Switch.Name) was not read: $($Switch.Why)." }
    if (-not $in) { Wait-SwitchEnter }
}

# One try of the task. A send of an earlier try (r after a failure) stays on record until a read settles it, and is
# named at the end of each try, also of one that ends early.
function Invoke-SwitchPortsStep {
    param($Ctx, $Step)
    $data = $Step.Data
    $data.Try++; $data.Rows = @(); $data.Heard = @(); $data.Switches = @{}; $data.Crossed = $false
    try { Invoke-SwitchTry -Ctx $Ctx -Step $Step -File (Read-ChapterTwoParameters) }
    catch {
        $left = Get-SwitchSentCount -Step $Step -State 'open', 'left'
        if ($left -eq 0) { throw }
        Write-SwitchLeft -Step $Step
        throw "lines may still be on $left switch(es): see the WARN lines. This try ended early: $($_.Exception.Message)"
    }
    Write-SwitchLeft -Step $Step
}

# The work of a try: the two storage ports, where each switch is reached, each switch read, the rows, and for each switch
# what follows from them (Invoke-SwitchOffer). Every question about the switches comes before the first sign-in, so
# that no question of the wizard follows right after a password. What was read is kept for the check of the task.
function Invoke-SwitchTry {
    param($Ctx, $Step, $File)
    $data = $Step.Data
    $data.Targets = @(Read-SwitchStoragePorts -Server "$($Ctx.Server.Name)" -Neighbours $Ctx.Cables.Neighbours -File $File)
    $keys = @($data.Targets | ForEach-Object { "$($_.Key)" } | Select-Object -Unique)
    foreach ($key in $keys) {
        $also = @(Get-SwitchUnsettled -Step $Step -Key $key | ForEach-Object { @($_.Was.Ports.Keys) })
        $data.Switches[$key] = Get-SwitchToRead -Targets @($data.Targets | Where-Object { "$($_.Key)" -eq $key }) -Also $also
        Read-SwitchPlace -Switch $data.Switches[$key]
    }
    foreach ($key in $keys) { Read-SwitchOne -Switch $data.Switches[$key] }
    Update-SwitchRows -Step $Step -File $File
    Write-Table @($data.Rows | Select-Object Port, 'Switch port', Setting, 'The switch has', Result)
    Write-SwitchVlanLimits -Rows $data.Rows
    $data.Crossed = Test-SwitchCrossed -Rows $data.Rows
    if (-not $data.Crossed) { foreach ($key in $keys) { Invoke-SwitchOffer -Ctx $Ctx -Step $Step -File $File -Switch $data.Switches[$key] } }
    Update-SwitchSent -Step $Step
    if ((Get-SwitchSentCount -Step $Step -State 'held') -gt 0) { $data.Heard = @(Get-SwitchHeardLines -Ctx $Ctx -File $File -Targets $data.Targets) }
}

# What an OK for a storage VLAN does not say, below the table: this task reads that the VLAN is there and what else is in it.
function Write-SwitchVlanLimits {
    param([object[]]$Rows)
    if (@($Rows | Where-Object { $_.Index -eq 0 -and "$($_.Result)" -eq 'OK' }).Count -eq 0) { return }
    $said = 'Not read by this task: whether a storage VLAN has an address on its switch, and what the other ports in it are. An uplink, or ' +
        'a link to another switch, does not belong in a storage VLAN: only the people of the network know which port that is.'
    Write-ChapterTwoWrapped -Status 'INFO' -Text $said
}

# True when a switch has the VLAN of the other storage network and not its own. The person at the console can have chosen
# the two ports in the other order: every row is then judged for the wrong VLAN. So nothing is offered, on no switch,
# and nobody is asked to take a VLAN away.
function Test-SwitchCrossed {
    param([object[]]$Rows)
    $row = @($Rows | Where-Object { "$($_.Judged.Fix)" -eq 'order' })[0]
    if (-not $row) { return $false }
    $own = $row.Wanted.Vlan
    $said = "$($row.Port) was chosen for VLAN $own, and $($row.'Switch port') is on a switch that has VLAN $($row.Wanted.Other) and not VLAN ${own}: " +
        'the two ports may have been chosen in the other order. Nothing is offered and nothing is sent. Choose r below, and choose them the ' +
        'other way round. When the order was right, that VLAN is for the people of the network to set.'
    Write-ChapterTwoWrapped -Status 'WARN' -Text $said
    return $true
}

# Why no line is offered to a switch, as the line of the console that says it (@{ Status; Text }), or $null. All rows OK:
# nothing is to be sent. A row that was not read or cannot be judged: nothing is sent on a guess. A setting that is for the
# people of the network (of the switch as a whole, or of a port that something else may use): it is named in a file for
# them, and nothing is sent to this switch, not even a line of a port.
function Get-SwitchNoOffer {
    param($Switch, [object[]]$Rows)
    $name = Get-CablesShort -Text "$($Switch.Name)" -Max 30
    $open = @($Rows | Where-Object { "$($_.Result)" -ne 'OK' })
    if ($open.Count -eq 0) { return @{ Status = 'OK'; Text = "${name}: every setting of its storage port(s) reads OK. Nothing is sent." } }
    if (-not $Switch.Read.All) {
        $unread = Get-FirewallFew -Items $Switch.Read.Unread -Show 3
        return @{ Status = 'WARN'; Text = "${name}: not everything was read ($unread). Nothing is sent on a guess." }
    }
    $dark = @($open | Where-Object { "$($_.Result)" -eq 'NOT READ' }).Count
    $why = "${name}: $dark setting(s) cannot be judged by this task: the table says why. Nothing is sent on a guess."
    if ($dark -gt 0) { return @{ Status = 'WARN'; Text = $why } }
    $theirs = @($open | Where-Object { "$($_.Judged.Fix)" -eq 'switch' })
    if ($theirs.Count -eq 0) { return $null }
    $path = Save-SwitchForTeam -Switch $Switch -Rows $Rows
    $said = "${name}: $($theirs.Count) setting(s) that the wizard never sets are not as the storage needs. Nothing is sent to this switch."
    return @{ Status = 'WARN'; Text = "$said They are named for the people of the network in $(Get-SwitchFileSaid -Path $path)." }
}

# What follows from the rows of one switch: a line that says why nothing is offered (Get-SwitchNoOffer); else the lines of
# its ports and its VLAN are shown, and sent after the name of the switch was typed.
function Invoke-SwitchOffer {
    param($Ctx, $Step, $File, $Switch)
    $name = Get-CablesShort -Text "$($Switch.Name)" -Max 30
    $rows = @($Step.Data.Rows | Where-Object { "$($_.Key)" -eq "$($Switch.Key)" })
    $no = Get-SwitchNoOffer -Switch $Switch -Rows $rows
    if ($no) { Write-ChapterTwoWrapped -Status $no.Status -Text $no.Text; return }
    $change = Get-SwitchChange -Rows $rows
    Write-Line 'INFO' "$name at $($Switch.Address): these $(@($change.Send).Count) line(s) set its storage port(s) and VLAN as the storage needs:"
    Write-Explain @($change.Send | ForEach-Object { "    $_" })
    $ask = "Send these lines to $name now? Nothing else is sent, and nothing is saved for its next start."
    $typed = Read-TypedWord -Question $ask -Hint "the name of the switch ($($Switch.Name))" -Word "$($Switch.Name)"
    if (-not $typed) { Write-Line 'INFO' "Nothing was sent to $name."; return }
    Send-SwitchChange -Ctx $Ctx -Step $Step -File $File -Switch $Switch -Change $change
}
