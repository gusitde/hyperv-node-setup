# Task 13.7, how it ended. The rows of the task are judged from the last read of each switch. After a send that held, the
# storage ports are heard once more (LLDP), as task 13.5 hears them. The row of the task says how many settings read OK,
# to how many switches lines were sent, and never that the task is done while lines of it may be left on a switch.

# The rows of the task, judged anew from what each switch showed last.
function Update-SwitchRows {
    param($Step, $File)
    $Step.Data.Rows = @(Get-SwitchReadRows -File $File -Targets $Step.Data.Targets -Switches $Step.Data.Switches)
}

# Reads a switch again in an open conversation, and judges the rows of the task anew. Returns the rows of this switch.
function Read-SwitchAgain {
    param($Talk, $Step, $File, $Switch)
    Set-SwitchRead -Switch $Switch -Read (Read-SwitchNow -Talk $Talk -Ports $Switch.PortNames)
    Update-SwitchRows -Step $Step -File $File
    return @($Step.Data.Rows | Where-Object { "$($_.Key)" -eq "$($Switch.Key)" })
}

# The sends of this run whose lines may still be on their switch: 'open', how it ended is not known, or 'left'. $Key: only
# those to one switch.
function Get-SwitchUnsettled {
    param($Step, [string]$Key = '')
    return @($Step.Data.Sent | Where-Object { @('open', 'left') -contains $_.State -and (-not $Key -or $_.Key -eq $Key) })
}

# A send whose lines may be left on its switch counts as left until a later read of this run settles it: the switch shows
# again what it showed before that send ('back'), or every port that got its lines is a storage port of this try too, and
# every setting of that switch reads OK ('held'). A read of other ports says nothing about the ports of that send.
function Update-SwitchSent {
    param($Step)
    foreach ($sent in @(Get-SwitchUnsettled -Step $Step)) {
        $switch = $Step.Data.Switches[$sent.Key]
        if (-not $switch -or -not $switch.Read.All) { continue }
        if (@(Compare-SwitchReads -Before $sent.Was -After $switch.Read).Count -eq 0) { $sent.State = 'back'; continue }
        $rows = @($Step.Data.Rows | Where-Object { "$($_.Key)" -eq $sent.Key })
        $open = @($rows | Where-Object { "$($_.Result)" -ne 'OK' })
        $elsewhere = @($sent.Ports | Where-Object { @($rows | ForEach-Object { "$($_.SwitchPort)" }) -notcontains $_ })
        if ($rows.Count -gt 0 -and $open.Count -eq 0 -and $elsewhere.Count -eq 0) { $sent.State = 'held' }
    }
}

# Names each send whose lines may still be on their switch, with its ports and the file that holds the lines to take them
# back: at the end of a try, for the sends of the tries before it. The try that made a send says so itself (Said).
function Write-SwitchLeft {
    param($Step)
    foreach ($sent in @(Get-SwitchUnsettled -Step $Step | Where-Object { $_.Said -ne $Step.Data.Try })) {
        $sent.Said = $Step.Data.Try
        $where = "$(Get-CablesShort -Text "$($sent.Switch)" -Max 30) (port $($sent.Ports -join ', '))"
        $say = "Lines that this task sent in try $($sent.Try) may still be on ${where}."
        Write-ChapterTwoWrapped -Status 'WARN' -Text "$say $(Get-SwitchByHand -Sent $sent)"
    }
}

# On how many switches a send of this run ended in one of these states. $Try: only the sends of that try.
function Get-SwitchSentCount {
    param($Step, [string[]]$State, [int]$Try = 0)
    $these = @($Step.Data.Sent | Where-Object { $State -contains $_.State -and (-not $Try -or $_.Try -eq $Try) })
    return @($these | ForEach-Object { $_.Key } | Sort-Object -Unique).Count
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

# Why the task failed, or '': lines that may be left on a switch; a change of this try that did not hold; two ports that may
# have been chosen in the other order; lines whose switch was named and that were not sent; and a switch that was not
# read (no sign-in, another switch, a connection that broke). The WARN lines above say why, and after such a failure
# the task can be tried again at once.
function Get-SwitchStepFault {
    param($Step)
    $see = 'see the WARN lines'
    $left = Get-SwitchSentCount -Step $Step -State 'open', 'left'
    if ($left -gt 0) { return "lines may still be on $left switch(es): $see" }
    if ($Step.Data.Crossed) { return "the two ports may have been chosen in the other order: $see" }
    $back = Get-SwitchSentCount -Step $Step -State 'back' -Try $Step.Data.Try
    if ($back -gt 0) { return "the lines did not hold on $back switch(es), and none is left there: $see" }
    $unsent = @($Step.Data.Switches.Values | Where-Object { $_.Unsent }).Count
    if ($unsent -gt 0) { return "nothing was sent to $unsent switch(es) whose name was typed: $see" }
    $unread = @($Step.Data.Switches.Values | Where-Object { $_.Why }).Count
    if ($unread -gt 0) { return "$unread switch(es) could not be read: $see" }
    return ''
}

# Reads the task back. A fault fails it (Get-SwitchStepFault). Else the row says how many settings read OK on how many
# switches, to how many switches lines were sent, and whether the ports hear them by LLDP; anything that is not OK
# makes it read GAPS. The row is short: the console shows it on one line, and the lines above it name the switches.
function Test-SwitchPortsStep {
    param($Step)
    $rows = @($Step.Data.Rows)
    if ($rows.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'no switch was read') }
    $fault = Get-SwitchStepFault -Step $Step
    if ($fault) { return (New-StepCheck -Ok $false -Bad $fault) }
    $open = @($rows | Where-Object { "$($_.Result)" -ne 'OK' }).Count
    $count = @($rows | ForEach-Object { "$($_.Key)" } | Sort-Object -Unique).Count
    $good = "$($rows.Count - $open) of $($rows.Count) settings OK on $count switch(es)"
    $held = Get-SwitchSentCount -Step $Step -State 'held'
    $none = @('nothing was sent', 'no line of this task is left')[[int](@($Step.Data.Sent).Count -gt 0)]
    if ($held -eq 0) { return (New-StepCheck -Ok $true -Good "$good; $none" -Gaps:($open -gt 0)) }
    $deaf = @($Step.Data.Heard | Where-Object { "$($_.Result)" -ne 'OK' } | ForEach-Object { "$($_.Id)" })
    $good += "; lines sent to $held, read back"
    if ($deaf.Count -eq 0) { return (New-StepCheck -Ok $true -Good "$good; N-4 and N-5 OK" -Gaps:($open -gt 0)) }
    return (New-StepCheck -Ok $true -Good "$good; LLDP not yet: $($deaf -join ', ')" -Gaps)
}
