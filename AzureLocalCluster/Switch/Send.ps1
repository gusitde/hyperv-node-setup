# Task 13.7, the sending. All of it is one conversation with one switch. The switch proves once more that it is the one
# which the storage ports hear, and is read once more: one that changed since the person saw its settings gets nothing.
# Then the lines are typed, one at a time and each only at its own place (Switch/Talk.ps1). The change holds only when
# the switch took every line and every setting of its ports reads OK afterwards; else what can be in effect is taken
# back in the same conversation. When the connection breaks in between, the task says that lines may be left on the
# switch, and never that they were taken back.

# Why nothing may be sent to a switch now, or '': no conversation, another switch, an answer that is not whole, or a
# switch that does not show any more what the person saw when its name was typed.
function Get-SwitchHold {
    param($Talk, $Switch)
    if (-not $Talk.Open) { return $Talk.Why }
    $stranger = Get-SwitchStranger -Talk $Talk -Targets $Switch.Targets
    if ($stranger) { return $stranger }
    $now = Read-SwitchNow -Talk $Talk -Ports $Switch.PortNames
    if (-not $now.All) { return "this time not everything was read ($(Get-FirewallFew -Items $now.Unread -Show 2))" }
    $differs = @(Compare-SwitchReads -Before $Switch.Read -After $now)
    if ($differs.Count -gt 0) { return "it changed since the table above, in: $($differs -join '; '). Choose r below: the task then reads it anew" }
    return ''
}

# Leaves the configuration of the switch, from wherever in it the conversation stands. Returns $true when the prompt
# then says that it stands outside.
function Exit-SwitchConfiguration {
    param($Talk)
    if (-not (Test-SwitchPlace -Talk $Talk -Place '')) { $null = Read-SwitchAnswer -Talk $Talk -Line 'end' }
    return (Test-SwitchPlace -Talk $Talk -Place '')
}

# Types one block of a change, and stops at the first line that the switch did not take. Returns @{ Why; Left }: Why is ''
# when it took them all; Left is the block as far as it can be in effect now, with the lines that take back what was
# typed, the last one first, or $null when nothing of it can be.
function Send-SwitchBlock {
    param($Talk, $Block)
    $in = Send-SwitchLine -Talk $Talk -Line $Block.Enter -From 'config' -To $Block.Place
    if (-not $in.May) { return @{ Why = $in.Why; Left = $null } }
    $left = @{ Enter = $Block.Enter; Place = $Block.Place; Vlan = $Block.Vlan; Undo = @() }
    $why = $in.Why
    for ($i = 0; -not $why -and $i -lt @($Block.Send).Count; $i++) {
        $one = Send-SwitchLine -Talk $Talk -Line $Block.Send[$i] -From $Block.Place -To $Block.Place
        if ($one.May) { $left.Undo = @($Block.Undo[$i]) + $left.Undo }
        $why = $one.Why
    }
    if (-not $why) { $why = (Send-SwitchLine -Talk $Talk -Line 'exit' -From $Block.Place -To 'config').Why }
    return @{ Why = $why; Left = $left }
}

# Types the blocks of a change, one after the other, up to the first that was not taken whole. Returns @{ Why; Left },
# with every block that can be in effect now, the last one first.
function Send-SwitchBlocks {
    param($Talk, [object[]]$Blocks)
    $sent = @{ Why = (Send-SwitchLine -Talk $Talk -Line 'configure terminal' -From '' -To 'config').Why; Left = @() }
    foreach ($block in @($Blocks)) {
        if ($sent.Why) { break }
        $one = Send-SwitchBlock -Talk $Talk -Block $block
        $sent.Why = $one.Why
        if ($one.Left) { $sent.Left = @($one.Left) + $sent.Left }
    }
    return $sent
}

# Takes the lines of one port back, each only inside that port. A line that the switch does not take is no reason to
# leave out the others: whether the port is as it was is read afterwards.
function Undo-SwitchPort {
    param($Talk, $Block)
    $in = Send-SwitchLine -Talk $Talk -Line $Block.Enter -From 'config' -To $Block.Place
    if (-not $in.Ok) { return }
    foreach ($line in @($Block.Undo)) { $null = Send-SwitchLine -Talk $Talk -Line $line -From $Block.Place -To $Block.Place }
    $null = Send-SwitchLine -Talk $Talk -Line 'exit' -From $Block.Place -To 'config'
}

# Takes back a VLAN that this change made, once its ports are out of it. One that names a port by now stays: somebody
# else uses it. One whose row was not read stays too.
function Undo-SwitchVlan {
    param($Talk, $Block)
    $table = ConvertFrom-SwitchVlans -Answer (Read-SwitchAnswer -Talk $Talk -Line 'show vlan | no-more')
    if ($null -eq $table -or -not $table.ContainsKey([int]$Block.Vlan)) { return }
    $users = @(Get-SwitchVlanUsers -Table $table -Vlan ([int]$Block.Vlan))
    if ($users.Count -gt 0) { Write-Line 'WARN' "VLAN $($Block.Vlan) stays: it names $(Get-FirewallFew -Items $users -Show 3)."; return }
    $null = Send-SwitchLine -Talk $Talk -Line 'configure terminal' -From '' -To 'config'
    $null = Send-SwitchLine -Talk $Talk -Line "no $($Block.Enter)" -From 'config' -To 'config'
    $null = Exit-SwitchConfiguration -Talk $Talk
}

# Takes back what a send can have left on the switch, in the same conversation: the ports first, then the VLANs. Whether
# the switch shows again what it showed before is not judged here.
function Undo-SwitchBlocks {
    param($Talk, [object[]]$Left)
    if (-not (Exit-SwitchConfiguration -Talk $Talk)) { return }
    $null = Send-SwitchLine -Talk $Talk -Line 'configure terminal' -From '' -To 'config'
    foreach ($block in @($Left | Where-Object { -not $_.Vlan })) { Undo-SwitchPort -Talk $Talk -Block $block }
    $null = Exit-SwitchConfiguration -Talk $Talk
    foreach ($block in @($Left | Where-Object { $_.Vlan })) { Undo-SwitchVlan -Talk $Talk -Block $block }
}

# Why a change does not hold, or '': a line that was not taken, a read afterwards that is not whole, or a setting that
# does not read OK. $Rows: the rows of the switch, judged again after the send.
function Get-SwitchSendDoubt {
    param([string]$Why, $Read, [object[]]$Rows)
    if ($Why) { return $Why }
    if (-not $Read.All) { return "after the lines were sent not everything was read ($(Get-FirewallFew -Items $Read.Unread -Show 2))" }
    $open = @($Rows | Where-Object { "$($_.Result)" -ne 'OK' } | ForEach-Object { "$($_.SwitchPort) $($_.Setting) ($($_.Result))" })
    if ($open.Count -gt 0) { return "after the lines were sent it does not read OK: $(Get-FirewallFew -Items $open -Show 4)" }
    return ''
}

# How a change that did not hold ended, once it was taken back or could not be: 'back', the switch shows what it showed
# before anything was sent; or 'left', when it does not or was not read whole: the person is told what to do. While
# lines of an earlier try may still be on that switch, the task does not say that none is left: it shows what it showed
# before this try, and Write-SwitchLeft names the others.
function Complete-SwitchBack {
    param($Step, $Switch, $Sent)
    $name = Get-CablesShort -Text "$($Switch.Name)" -Max 30
    if ($Switch.Read.All) { $Sent.Differs = @(Compare-SwitchReads -Before $Sent.Was -After $Switch.Read) }
    if ($Switch.Read.All -and $Sent.Differs.Count -eq 0) {
        $Sent.State = 'back'
        $earlier = @(Get-SwitchUnsettled -Step $Step -Key "$($Switch.Key)").Count
        if ($earlier -gt 0) { Write-Line 'INFO' "${name}: it shows what it showed before this try." }
        else { Write-Line 'OK' "${name}: nothing of the lines is left; it shows what it showed before." }
        return
    }
    $Sent.State = 'left'; $Sent.Said = $Step.Data.Try
    $now = 'what it has now was not read'
    if ($Switch.Read.All) { $now = "it differs from before in: $($Sent.Differs -join '; ')" }
    $say = "${name}: lines of this task may still be on it ($now). Choose r below: the task then reads it again and offers what is missing."
    Write-ChapterTwoWrapped -Status 'WARN' -Text "$say $(Get-SwitchByHand -Sent $Sent)"
}

# Says that a send was stopped while its lines were typed (Ctrl+C, or an error): how it ended is not known, and nothing was
# taken back. It is said in the finally of the send, before anything else: after Ctrl+C nothing but that runs any more.
function Write-SwitchStopped {
    param($Step, $Sent)
    $Sent.Said = $Step.Data.Try
    $say = "$(Get-CablesShort -Text "$($Sent.Switch)" -Max 30): the sending was stopped. Lines of this task may be on it now, and none was taken back."
    Write-ChapterTwoWrapped -Status 'WARN' -Text "$say $(Get-SwitchByHand -Sent $Sent)"
}

# The change itself, in an open conversation, once its file is saved: the lines, the read after them, and the taking back
# of a change that does not hold. The record says how it ended, in State: held, back or left.
function Complete-SwitchChange {
    param($Talk, $Step, $File, $Switch, $Change, $Sent)
    $name = Get-CablesShort -Text "$($Switch.Name)" -Max 30
    $typed = Send-SwitchBlocks -Talk $Talk -Blocks $Change.Blocks
    $null = Exit-SwitchConfiguration -Talk $Talk
    $rows = @(Read-SwitchAgain -Talk $Talk -Step $Step -File $File -Switch $Switch)
    $Sent.Why = Get-SwitchSendDoubt -Why $typed.Why -Read $Switch.Read -Rows $rows
    if (-not $Sent.Why) {
        $Sent.State = 'held'
        $Sent.Differs = @(Compare-SwitchReads -Before $Sent.Was -After $Switch.Read)
        $save = 'It is not saved for the next start of the switch: its people do that.'
        Write-ChapterTwoWrapped -Status 'OK' -Text "${name}: sent and read back. Before and after differ in: $($Sent.Differs -join '; '). $save"
        return
    }
    $back = @('', ' The lines are taken back.')[[int]($Talk.Open -and @($typed.Left).Count -gt 0)]
    Write-ChapterTwoWrapped -Status 'WARN' -Text "${name}: $($Sent.Why).$back"
    Undo-SwitchBlocks -Talk $Talk -Left $typed.Left
    $null = Read-SwitchAgain -Talk $Talk -Step $Step -File $File -Switch $Switch
    Complete-SwitchBack -Step $Step -Switch $Switch -Sent $Sent
}

# The record of a send, which stands before its first line is typed: @{ Switch; Key; Try; Said; Ports; File; Was; State; Why;
# Differs }, State 'open' until it is known. What the switch showed is saved first, with the lines and the lines that take
# them back (File).
function New-SwitchSent {
    param($Step, $Switch, $Change)
    $sent = @{ Switch = "$($Switch.Name)"; Key = "$($Switch.Key)"; Try = $Step.Data.Try; Said = 0; Was = $Switch.Read; State = 'open'; Why = ''
        Ports = @($Change.Blocks | Where-Object { -not $_.Vlan } | ForEach-Object { $_.Place }); Differs = @()
        File = (Save-SwitchBefore -Switch $Switch -Change $Change) }
    $saved = "Saved before anything is sent: what $(Get-CablesShort -Text $sent.Switch -Max 30) showed, the lines, and the lines that take them back, in"
    Write-ChapterTwoWrapped -Status 'OK' -Text "$saved $(Get-SwitchFileSaid -Path $sent.File)."
    $Step.Data.Sent = @($Step.Data.Sent) + @($sent)
    return $sent
}

# Sends the lines of one switch, after its name was typed: the ports are heard once more first (a port whose cable
# moved gets nothing); then one conversation, in which nothing is sent when Get-SwitchHold names a reason. When nothing
# was sent although the name was typed, Unsent of the switch keeps the reason: the task then fails.
function Send-SwitchChange {
    param($Ctx, $Step, $File, $Switch, $Change)
    $name = Get-CablesShort -Text "$($Switch.Name)" -Max 30
    if (-not (Test-SwitchPortsSteady -Server "$($Ctx.Server.Name)" -Targets $Switch.Targets)) {
        $Switch.Unsent = 'a cable moved'
        Write-Line 'WARN' "Nothing was sent to ${name}. Choose task 13.5 again, then this task."
        return
    }
    Write-Line 'INFO' "The lines are sent to $name now: ssh asks the password once more."
    $sent = $null
    $talk = Open-SwitchTalk -Address $Switch.Address -User $Switch.User
    $in = $talk.Open
    try {
        $Switch.Unsent = Get-SwitchHold -Talk $talk -Switch $Switch
        if ($Switch.Unsent) {
            Write-ChapterTwoWrapped -Status 'WARN' -Text "Nothing was sent to ${name}: $($Switch.Unsent)."
            if (-not $in) { Wait-SwitchEnter }
            return
        }
        $sent = New-SwitchSent -Step $Step -Switch $Switch -Change $Change
        Complete-SwitchChange -Talk $talk -Step $Step -File $File -Switch $Switch -Change $Change -Sent $sent
    }
    finally {
        if ($sent -and $sent.State -eq 'open') { Write-SwitchStopped -Step $Step -Sent $sent }
        $null = Close-SwitchTalk -Talk $talk
    }
}
