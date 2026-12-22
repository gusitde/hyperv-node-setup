# Task 13.7, the questions: which two ports of the server carry the storage, and for each switch its address and
# the account that signs in. The ports come from what task 13.5 heard by LLDP in this run: a port is offered only
# when it heard a switch and has a link with a speed. A port that just got its link can still show the device that
# was at the end of its cable before (seen on real servers, 21 December 2026), so the switch and the port that it
# names are read a second time before anything is sent (Test-SwitchPortsSteady), and a port that then hears
# something else gets nothing.

# The forms of the two typed answers. Both stand on the command line of ssh as account@address: each starts with a
# letter or a digit, so that neither can be read as a switch of ssh itself, and holds no space and no quote.
$script:SwitchAddressForm = '\A[A-Za-z0-9][A-Za-z0-9.:-]{0,252}\z'
$script:SwitchUserForm = '\A[A-Za-z0-9][A-Za-z0-9._-]{0,31}\z'

# The ports of a server that can be storage ports for this task: they heard a switch, the switch named its own
# port, and the port has a link with a speed.
function Get-SwitchCandidates {
    param([object[]]$Neighbours)
    return @($Neighbours | Where-Object { $_ -and $_.Heard -and $_.IsSwitch -and "$($_.DevicePort)" -and "$($_.Speed)" -match '[1-9]' })
}

# One storage port as the task keeps it: @{ Port; Speed; Index; Key; Device; Chassis; SwitchPort }. Key tells the
# switches apart (the chassis id and the name together, as the switch report does); Chassis is the identity that the
# switch must name itself before it is read (Get-SwitchStranger); Index is 0 for the port of the first storage network
# and 1 for the second, which decides the VLAN.
function New-SwitchTarget {
    param($Neighbour, [int]$Index)
    return @{ Port = "$($Neighbour.Port)"; Speed = "$($Neighbour.Speed)"; Index = $Index; Key = "$($Neighbour.Chassis)|$($Neighbour.Device)"
        Device = "$($Neighbour.Device)"; Chassis = "$($Neighbour.Chassis)"; SwitchPort = (Get-SwitchPortName -Port "$($Neighbour.DevicePort)") }
}

# Asks which port carries the first storage network and which the second. The ports that step 15 already keeps as
# the storage ports are proposed. Returns the two storage ports.
function Read-SwitchStoragePorts {
    param([string]$Server, [object[]]$Neighbours, $File)
    $plan = Get-ChapterTwoSwitchPlan
    $vlans = Get-SwitchVlans -File $File -Plan $plan
    $left = @(Get-SwitchCandidates -Neighbours $Neighbours)
    $kept = @($File.deployment.storagePorts | Where-Object { $_ } | ForEach-Object { "$_" })
    $targets = @()
    foreach ($index in 0, 1) {
        $options = @($left | ForEach-Object { "$($_.Port): $(Get-CablesShort -Text "$($_.Device)" -Max 30), its port $($_.DevicePort)" })
        $default = [array]::IndexOf(@($left | ForEach-Object { "$($_.Port)" }), "$(@($kept)[$index])")
        $word = @('first', 'second')[$index]
        $pick = Read-Choice -Question "Which port of $Server carries the $word storage network (VLAN $($vlans[$index]))?" -Options $options -Default $default
        if ($pick -lt 0) { throw 'no port was chosen for the storage' }
        $targets += New-SwitchTarget -Neighbour $left[$pick] -Index $index
        $left = @($left | Where-Object { "$($_.Port)" -ne "$($targets[-1].Port)" })
    }
    return $targets
}

# A typed answer that must have a form. Enter keeps the proposal. A form that is not met is said and asked again,
# up to three times.
function Read-SwitchTyped {
    param([string]$Question, [string]$Proposal, [string]$Form, [string]$Rule)
    for ($try = 1; $try -le 3; $try++) {
        $shown = "  $Question"
        if ($Proposal) { $shown += " [$Proposal]" }
        $answer = "$(Read-Answer $shown)".Trim()
        if (-not $answer) { $answer = $Proposal }
        if ($answer -match $Form) { return $answer }
        Write-Line 'WARN' "'$answer' cannot be used: $Rule."
    }
    throw 'no answer that can be used was given'
}

# Asks where a switch is reached and which account signs in. The address is typed: LLDP names the switch and its
# port, and this version reads no address from it.
function Read-SwitchPlace {
    param($Switch)
    $name = Get-CablesShort -Text "$($Switch.Name)" -Max 30
    $address = @{ Question = "The address of the switch $name for the sign-in (SSH), like 10.10.50.250"; Form = $script:SwitchAddressForm }
    $Switch.Address = Read-SwitchTyped @address -Proposal '' -Rule 'an address like 10.10.50.250, or a name, without spaces'
    $account = @{ Question = "The account that signs in to $name"; Form = $script:SwitchUserForm }
    $Switch.User = Read-SwitchTyped @account -Proposal 'admin' -Rule 'a name of letters, digits, dots, hyphens or underscores'
}

# True when every storage port still hears, in a second read of LLDP, the switch and the port that it heard in task
# 13.5, and still has its link. The read switches LLDP on for the ports for a minute at most and off again, as task
# 13.5 does. A port that hears something else is named in a WARN line.
function Test-SwitchPortsSteady {
    param([string]$Server, [object[]]$Targets)
    Write-Line 'INFO' "The storage ports of $Server are heard once more (LLDP) before anything is sent."
    $read = Get-ChapterTwoPortNeighbours -Server $Server
    if (@($read.LeftOn).Count -gt 0) { Write-Line 'WARN' "LLDP is still on for $(@($read.LeftOn) -join ', '), where it was off (Disable-NetLldpAgent)." }
    $now = @(Get-SwitchCandidates -Neighbours @($read.Ports | ForEach-Object { ConvertTo-CablesNeighbour -Port $_ }))
    $steady = $true
    foreach ($target in @($Targets)) {
        $port = @($now | Where-Object { "$($_.Port)" -eq "$($target.Port)" })[0]
        $again = $null
        if ($port) { $again = New-SwitchTarget -Neighbour $port -Index 0 }
        if ($again -and $again.Key -eq "$($target.Key)" -and $again.SwitchPort -eq "$($target.SwitchPort)") { continue }
        $steady = $false
        $moved = "$($target.Port) does not hear $($target.Device), port $($target.SwitchPort), any more: its cable moved, or the first read was an old one."
        Write-ChapterTwoWrapped -Status 'WARN' -Text $moved
    }
    return $steady
}
