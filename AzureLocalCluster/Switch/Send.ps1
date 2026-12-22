# Task 13.7, the sending and what is read after it. The lines of one switch go out in one conversation, which reads
# the switch again at its end. The change holds only when the switch refused no line and every setting that a line
# was sent for reads OK afterwards; else the lines are taken back in a second conversation, and the task fails. A
# comparison of what the switch showed before and after is kept and shown. After the last switch the ports are
# heard once more (LLDP), as task 13.5 hears them: the row of the task says whether they hear what was set.

# Why a change did not hold, from the conversation that sent it, or '': the switch refused a line, or a setting
# that a line was sent for does not read OK afterwards. $Rows: the rows of the switch, judged again after the send.
function Get-SwitchSendDoubt {
    param([string]$Text, [object[]]$Rows)
    $refused = @(Get-SwitchRefusals -Text $Text)
    if ($refused.Count -gt 0) { return "the switch refused: $(Get-FirewallFew -Items $refused -Show 3)" }
    $open = @($Rows | Where-Object { "$($_.Result)" -ne 'OK' } | ForEach-Object { "$($_.SwitchPort) $($_.Setting) ($($_.Result))" })
    if ($open.Count -gt 0) { return "after the lines were sent it does not read OK: $(Get-FirewallFew -Items $open -Show 4)" }
    return ''
}

# Takes the lines of a change back, in one conversation, and reads the switch again. Returns what the switch showed
# after it. The lines that take a change back were written into the file of the change before anything was sent:
# when this conversation fails too, a person sends them by hand.
function Undo-SwitchChange {
    param($Switch, $Change)
    Write-Line 'WARN' "The lines are taken back from $(Get-CablesShort -Text "$($Switch.Name)" -Max 30): ssh asks the password once more."
    $typed = Get-SwitchTypedLines -Lines $Change.Undo -Ports $Switch.PortNames
    $said = Invoke-ChapterTwoSwitchSession -Address $Switch.Address -User $Switch.User -Lines $typed
    return (ConvertFrom-SwitchRead -Text "$($said.Text)" -Ports $Switch.PortNames)
}

# The rows of one switch, judged anew from what it shows now, put in the place of its older rows.
function Update-SwitchRows {
    param($Step, $File, $Switch, [object[]]$Targets)
    $new = @(Get-SwitchReadRows -File $File -Targets $Targets -Switches @{ "$($Switch.Key)" = $Switch })
    $Step.Data.Rows = @($Step.Data.Rows | Where-Object { "$($_.Key)" -ne "$($Switch.Key)" }) + $new
    return $new
}

# Sends the lines of one switch, after its name was typed: the ports are heard once more first (a port whose cable
# moved gets nothing); what the switch showed is saved with the lines and the lines that take them back; the lines
# go out and the switch is read again; a change that did not hold is taken back. What was done is kept for the
# check of the task: @{ Switch; Lines; Before; Differs; Why; Restored }.
function Send-SwitchChange {
    param($Ctx, $Step, $File, $Switch, [object[]]$Targets, $Change)
    $name = Get-CablesShort -Text "$($Switch.Name)" -Max 30
    if (-not (Test-SwitchPortsSteady -Server "$($Ctx.Server.Name)" -Targets $Targets)) {
        Write-Line 'WARN' "Nothing was sent to ${name}. Choose task 13.5 again, then this task."
        return
    }
    $sent = @{ Switch = "$($Switch.Name)"; Lines = @($Change.Send); Before = (Save-SwitchBefore -Switch $Switch -Change $Change); Restored = $false }
    $saved = "Saved before anything is sent: what $name showed, the lines, and the lines that take them back, in $($sent.Before)."
    Write-ChapterTwoWrapped -Status 'OK' -Text $saved
    Write-Line 'INFO' "The lines are sent to $name now: ssh asks the password once more."
    $before = $Switch.Read
    $typed = Get-SwitchTypedLines -Lines $Change.Send -Ports $Switch.PortNames
    $said = Invoke-ChapterTwoSwitchSession -Address $Switch.Address -User $Switch.User -Lines $typed
    Set-SwitchRead -Switch $Switch -Read (ConvertFrom-SwitchRead -Text "$($said.Text)" -Ports $Switch.PortNames)
    $sent.Why = Get-SwitchSendDoubt -Text "$($said.Text)" -Rows @(Update-SwitchRows -Step $Step -File $File -Switch $Switch -Targets $Targets)
    $sent.Differs = @(Compare-SwitchReads -Before $before -After $Switch.Read)
    if ($sent.Why) { Restore-SwitchChange -Step $Step -File $File -Switch $Switch -Targets $Targets -Change $Change -Sent $sent -Before $before }
    else { Write-ChapterTwoWrapped -Status 'OK' -Text "${name}: sent and read back. Before and after differ in: $($sent.Differs -join '; ')." }
    $Step.Data.Sent = @($Step.Data.Sent) + @($sent)
}

# A change that did not hold: why is said, the lines are taken back, and the switch is compared with what it showed
# before anything was sent. What still differs is named, with the file that holds the lines to take back by hand.
function Restore-SwitchChange {
    param($Step, $File, $Switch, [object[]]$Targets, $Change, $Sent, $Before)
    $name = Get-CablesShort -Text "$($Switch.Name)" -Max 30
    $Sent.Restored = $true
    Write-ChapterTwoWrapped -Status 'WARN' -Text "${name}: $($Sent.Why). The lines are taken back."
    Set-SwitchRead -Switch $Switch -Read (Undo-SwitchChange -Switch $Switch -Change $Change)
    $null = Update-SwitchRows -Step $Step -File $File -Switch $Switch -Targets $Targets
    $left = @(Compare-SwitchReads -Before $Before -After $Switch.Read)
    if ($left.Count -eq 0) { Write-Line 'OK' "${name}: taken back; it shows what it showed before."; return }
    $hand = "${name}: after the lines were taken back it still differs from before in: $($left -join '; '). The lines to take back"
    Write-ChapterTwoWrapped -Status 'WARN' -Text "$hand by hand are in $($Sent.Before)."
}

# What the storage ports hear by LLDP after a change, judged as task 13.5 judges it: the line of the settings for
# RDMA (N-4), and the rows of the switch report for those ports with their line (N-5). The read switches LLDP on
# for a minute at most and off again where it was off. A switch that says a setting only late, or not at all by
# LLDP, makes these lines read NOT CHECKED: the row of the task then has gaps, and task 13.5 is chosen again later.
function Get-SwitchHeardLines {
    param($Ctx, $File, [object[]]$Targets)
    Write-Line 'INFO' 'The storage ports are heard once more (LLDP), as task 13.5 hears them.'
    $read = Get-ChapterTwoPortNeighbours -Server "$($Ctx.Server.Name)"
    $mine = @($Targets | ForEach-Object { "$($_.Port)" })
    $now = @($read.Ports | ForEach-Object { ConvertTo-CablesNeighbour -Port $_ } | Where-Object { $mine -contains "$($_.Port)" })
    $lines = @((Get-CablesRdmaLine -Neighbours $now), (Get-SwitchPortsLine -Rows @(Get-SwitchPortRows -File $File -Neighbours $now)))
    Write-ChapterTwoLines -Lines $lines
    $late = 'A switch says a new setting by LLDP only after a while: choose task 13.5 again later to hear it.'
    if (@($lines | Where-Object { "$($_.Result)" -ne 'OK' }).Count -gt 0) { Write-ChapterTwoWrapped -Status 'INFO' -Text $late }
    return $lines
}

# Reads the task back. A change that was taken back fails the task (its WARN lines say why, and name the file of the
# change). Else the row says how many settings read OK on how many switches, to how many switches lines were sent,
# and whether the ports hear them by LLDP; anything that is not OK makes it read GAPS. The row is short: the console
# shows it on one line, and the lines above it name the switches.
function Test-SwitchPortsStep {
    param($Step)
    $rows = @($Step.Data.Rows)
    if ($rows.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'no switch was read') }
    $back = @($Step.Data.Sent | Where-Object { $_.Restored }).Count
    if ($back -gt 0) { return (New-StepCheck -Ok $false -Bad "lines taken back on $back switch(es): see the WARN lines") }
    $open = @($rows | Where-Object { "$($_.Result)" -ne 'OK' }).Count
    $count = @($rows | ForEach-Object { "$($_.Key)" } | Sort-Object -Unique).Count
    $good = "$($rows.Count - $open) of $($rows.Count) settings OK on $count switch(es)"
    $sent = @($Step.Data.Sent).Count
    if ($sent -eq 0) { return (New-StepCheck -Ok $true -Good "$good; nothing was sent" -Gaps:($open -gt 0)) }
    $deaf = @($Step.Data.Heard | Where-Object { "$($_.Result)" -ne 'OK' } | ForEach-Object { "$($_.Id)" })
    $good += "; lines sent to $sent, read back"
    if ($deaf.Count -eq 0) { return (New-StepCheck -Ok $true -Good "$good; N-4 and N-5 OK" -Gaps:($open -gt 0)) }
    return (New-StepCheck -Ok $true -Good "$good; LLDP not yet: $($deaf -join ', ')" -Gaps)
}
