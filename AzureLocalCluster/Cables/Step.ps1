# Task 13.5 for real: cables and switch. It reads what every network port of the server that task 13.1 named hears
# by LLDP: the switch, or the server, at the other end of each cable, and what a switch says about the settings that
# storage with RDMA needs. Windows hears nothing until its LLDP agent is on, so the task asks first: after a yes it
# switches the agent on for the ports that are up, reads for a minute at most, and switches it off again where it
# was off (Cables/Read.ps1). It signs in to no switch. A no leaves the task out, and the step goes on.
# What it judges: every port hears a device; the storage ports are cabled as the parameters say (to the other
# server of the start, or to switches); the other ports hear a switch; and, for storage through switches, the
# switch says a frame size of 9216 or more and priority flow control on priority 3. A setting that a switch does
# not say by LLDP is NOT CHECKED, with what must hold on the switch: never OK.

$script:CablesTexts = [ordered]@{ 'N-1' = 'Every network port that is up hears the device at the other end of its cable'
    'N-2' = 'The storage ports are cabled as the parameters say'
    'N-3' = 'Every port that is not cabled to another server of the start hears a switch'
    'N-4' = 'The switch says the settings that storage with RDMA needs' }

# The task, from its texts in the data file. Its question is asked before anything is switched on. What it changes
# is a server that becomes a node, not this server: its own mark says what (the mark of the data file).
function New-ChapterTwoRealStep13x5 {
    param($Data)
    $ask = 'Switch LLDP on for the network ports of this server for a minute, and off again after the read?'
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'node'; Ask = $ask; OnNo = 'skip'; Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @(); LeftOn = @() }
        Again = $true }
    $step.Ready = { param($c, $s) Get-HardwareStepLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-CablesStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-CablesStep -Step $s }
    return (New-FlowStep @step)
}

# One line with its result.
function Get-CablesLine {
    param([string]$Id, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $script:CablesTexts[$Id] -Result $Result -Found $Found -Do $Do)
}

# N-1: every port that is up heard a device. A port that heard nothing is NOT CHECKED: the device there may send
# no LLDP, which says nothing about the cable.
function Get-CablesHeardLine {
    param([object[]]$Neighbours)
    $none = @{ Result = 'NOT CHECKED'; Found = 'no network port of the server is up' }
    if ($Neighbours.Count -eq 0) { return (Get-CablesLine -Id 'N-1' @none -Do 'Connect its ports, then choose this step again.') }
    $silent = @($Neighbours | Where-Object { -not $_.Heard } | ForEach-Object { $_.Port })
    $all = "$($Neighbours.Count) of $($Neighbours.Count) ports heard a device"
    if ($silent.Count -eq 0) { return (Get-CablesLine -Id 'N-1' -Result 'OK' -Found $all) }
    $quiet = @{ Result = 'NOT CHECKED'; Found = "$($silent -join ', ') heard nothing in a minute: the device there sends no LLDP, or seldom" }
    return (Get-CablesLine -Id 'N-1' @quiet -Do 'Switch LLDP on at that device, or read there on which port the cable ends.')
}

# N-2: the storage ports. Without switches, two ports of this server hear another server of the start, each on a
# port of its own; through switches, no port hears another server. $Others: @{ Wanted; Names; Ports }: how many
# other servers start the cluster, their names of today, and the hardware addresses of their ports.
function Get-CablesStorageLine {
    param([object[]]$Neighbours, [bool]$Switches, $Others)
    $later = @{ Result = 'NOT CHECKED'; Found = 'the name of today of another server of the start is not known yet' }
    $laterDo = 'Choose this step for that server too; then this line is read.'
    if ($Others.Wanted -gt @($Others.Names).Count) { return (Get-CablesLine -Id 'N-2' @later -Do $laterDo) }
    $whose = { param($n) Get-CablesServer -Neighbour $n -Names $Others.Names -Ports $Others.Ports }
    $direct = @($Neighbours | Where-Object { $_.Heard -and (& $whose $_) })
    $ends = @($direct | ForEach-Object { "$($_.Port) hears $(& $whose $_) (its port $($_.DevicePort))" }) -join '; '
    $fix = 'or change the answer about the storage in task 9.2.'
    $none = 'no port is cabled to another server: storage runs through switches'
    if ($Switches -and $direct.Count -eq 0) { return (Get-CablesLine -Id 'N-2' -Result 'OK' -Found $none) }
    $wrong = "the parameters say storage through switches, and $ends"
    if ($Switches) { return (Get-CablesLine -Id 'N-2' -Result 'MISSING' -Found $wrong -Do "Cable the storage ports to the switches, $fix") }
    $own = @($direct | ForEach-Object { $_.DevicePort } | Select-Object -Unique).Count
    $good = "$($ends): storage runs on cables between the servers"
    if ($direct.Count -ge 2 -and $own -eq $direct.Count) { return (Get-CablesLine -Id 'N-2' -Result 'OK' -Found $good) }
    $few = "the parameters say storage without switches, and $($direct.Count) port(s) of this server hear another server of the start on a port of its own"
    return (Get-CablesLine -Id 'N-2' -Result 'MISSING' -Found $few -Do "Cable two ports of this server to two ports of the other server, $fix")
}

# N-3: every port that is not cabled to another server of the start hears a switch: the management network needs
# one, and nothing else belongs on such a port. A switch is a device that says of itself that it is a bridge or a
# router. A device that does not say what it is (a computer, a server outside the plan, a switch that leaves that
# part out) is NOT CHECKED with its name, never OK: what it is must be read at that device.
function Get-CablesSwitchLine {
    param([object[]]$Neighbours, $Others)
    $rest = @($Neighbours | Where-Object { $_.Heard -and -not (Get-CablesServer -Neighbour $_ -Names $Others.Names -Ports $Others.Ports) })
    $ends = { param($list) @($list | ForEach-Object { "$($_.Port) hears $(Get-CablesShort -Text $_.Device) (its port $($_.DevicePort))" }) -join '; ' }
    $other = @($rest | Where-Object { -not $_.IsSwitch })
    $unsaid = @{ Result = 'NOT CHECKED'; Found = "$(& $ends $other), which does not say that it is a switch" }
    $do = 'Read at that device what it is: such a port belongs on a switch.'
    if ($Others.Wanted -gt @($Others.Names).Count) { $do = 'Choose this step for the other server of the start too: a port that hears it is then known.' }
    if ($other.Count -gt 0) { return (Get-CablesLine -Id 'N-3' @unsaid -Do $do) }
    if ($rest.Count -gt 0) { return (Get-CablesLine -Id 'N-3' -Result 'OK' -Found (& $ends $rest)) }
    $silent = @($Neighbours | Where-Object { -not $_.Heard }).Count
    $unknown = @{ Result = 'NOT CHECKED'; Found = "$silent port(s) heard nothing: whether a switch is at their other end is not known" }
    if ($silent -gt 0) { return (Get-CablesLine -Id 'N-3' @unknown -Do 'Line N-1 says what to do.') }
    $none = @{ Result = 'MISSING'; Found = 'no port of the server hears a switch: every port that is up ends at another server of the start' }
    return (Get-CablesLine -Id 'N-3' @none -Do 'Cable the ports of the management network to a switch.')
}

# N-4, for storage through switches: two ports hear a switch that says a frame size of 9216 or more and priority
# flow control on priority 3. Which ports carry storage is not asked in this version, so fewer than two is NOT
# CHECKED with what must hold on the switch: a switch that does not say it by LLDP is read on the switch itself.
function Get-CablesRdmaLine {
    param([object[]]$Neighbours)
    $fit = @($Neighbours | Where-Object { $_.Heard -and $_.FrameSize -ge 9216 -and @($_.Pfc) -contains 3 })
    $good = "$(@($fit | ForEach-Object { $_.Port }) -join ', '): the switch says a frame size of 9216 or more and PFC on priority 3"
    if ($fit.Count -ge 2) { return (Get-CablesLine -Id 'N-4' -Result 'OK' -Found $good) }
    $found = "$($fit.Count) port(s) hear a switch that says a frame size of 9216 or more and PFC on priority 3 (the table shows what each port hears)"
    $do = 'On the switch ports of the storage network: frame size (MTU) 9216 or more, PFC on priority 3, ETS. Read it on the switch itself.'
    return (Get-CablesLine -Id 'N-4' -Result 'NOT CHECKED' -Found $found -Do $do)
}

# The other servers that start the cluster with this one: @{ Wanted; Names; Ports }. Ports holds the hardware
# address of every network port of each of them, read on that server, with its name of today. A server whose ports
# cannot be read is said, and is then known by its name alone.
function Get-CablesOthers {
    param($File, [int]$Index)
    $others = Get-FirewallOthers -File $File -Index $Index
    $others.Ports = @{}
    foreach ($name in @($others.Names)) {
        try { foreach ($address in @(Get-ChapterTwoPortAddresses -Server $name)) { $others.Ports["$address"] = "$name" } }
        catch { Write-Line 'WARN' "The network ports of $name could not be read: a cable to it is known by its name alone." }
    }
    return $others
}

# Every line of the task for one server, from what its ports heard and what the parameters say about storage. A
# cluster that starts with one server has no storage between servers: lines N-2 and N-4 are not there then.
function Get-CablesLines {
    param($File, $Server, [object[]]$Neighbours)
    $others = Get-CablesOthers -File $File -Index ([int]$Server.Index)
    Get-CablesHeardLine -Neighbours $Neighbours
    $switches = [bool]$File.network.storageThroughSwitches
    if ($others.Wanted -gt 0) { Get-CablesStorageLine -Neighbours $Neighbours -Switches $switches -Others $others }
    Get-CablesSwitchLine -Neighbours $Neighbours -Others $others
    if ($others.Wanted -gt 0 -and $switches) { Get-CablesRdmaLine -Neighbours $Neighbours }
}

# The work of the task: on, read, off again; then the table of the ports and the lines. What the ports heard is kept
# for this run: optional task 13.7 takes the switch and the switch port of each storage port from it.
function Invoke-CablesStep {
    param($Ctx, $Step)
    $name = "$($Ctx.Server.Name)"
    Write-Line 'INFO' "LLDP is switched on for the ports of $name that are up, then off again where it was off."
    $read = Get-ChapterTwoPortNeighbours -Server $name
    $Step.Data.LeftOn = @($read.LeftOn)
    if (-not $read.Feature) { throw "Windows on $name has no LLDP agent (the feature Data-Center-Bridging with its LLDP tools): nothing was switched on" }
    $neighbours = @($read.Ports | ForEach-Object { ConvertTo-CablesNeighbour -Port $_ })
    $Ctx.Cables = @{ Server = $name; Neighbours = $neighbours }
    Write-Table (Get-CablesRows -Neighbours $neighbours)
    $Step.Data.Lines = @(Get-CablesLines -File (Read-ChapterTwoParameters) -Server $Ctx.Server -Neighbours $neighbours)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    $note = 'What each network port that is up hears by LLDP: the device at the other end of its cable, and what that device says. No switch was signed in to.'
    Add-ServerReportPart -Ctx $Ctx -Key 'cables' -Title 'Cables and switch' -Lines $Step.Data.Lines -Rows (Get-CablesRows -Neighbours $neighbours) -Note $note
    Add-SwitchReportParts -Ctx $Ctx -File (Read-ChapterTwoParameters) -Neighbours $neighbours
    if (-not (Test-SwitchCarriesStorage -File (Read-ChapterTwoParameters))) {
        Write-Line 'INFO' 'Storage on cables between the servers needs no setting of a switch. No switch was signed in to.'
    }
}

# Reads the task back: LLDP is off again where it was off, and every line is OK, or the task has gaps.
function Test-CablesStep {
    param($Step)
    $left = @($Step.Data.LeftOn)
    $bad = "LLDP is still on for $($left -join ', '), where it was off: switch it off (Disable-NetLldpAgent)"
    if ($left.Count -gt 0) { return (New-StepCheck -Ok $false -Bad $bad) }
    $lines = @($Step.Data.Lines)
    if ($lines.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'no line was read') }
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    return (New-StepCheck -Ok $true -Good "$(Get-ChapterTwoLinesText -Lines $lines); LLDP is off again where it was off" -Gaps:($open -gt 0))
}
