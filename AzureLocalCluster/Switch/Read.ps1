# Task 13.7, what is read from a switch, and from which one. The read asks for the storage ports, the table of the VLANs
# and the policies and maps for the traffic classes, with show commands alone, each with an answer of its own: what
# got no whole answer is NOT READ, never missing. Before that the switch proves that it is the one which the storage
# ports hear: its address was typed by a person, and the name in a prompt can be the same on two switches.

# The show command for one storage port. "| no-more" lets the switch write an answer without stopping at each page.
function Get-SwitchPortCommand {
    param([string]$Port)
    return "show running-configuration interface $($Port -replace '\Aethernet', 'ethernet ') | no-more"
}

# The show commands for the settings of the switch as a whole: its classes, policies and maps, what holds for every
# port, and the profiles that mark congestion.
function Get-SwitchWholeCommands {
    return @('class-map', 'policy-map', 'qos-map', 'system-qos', 'wred' | ForEach-Object { "show running-configuration $_ | no-more" })
}

# The show command for the maps from the priority of a frame to its traffic class. A release of OS10 may not know it: then
# only OS10's own map (default) can be judged, and a port that trusts by another one reads NOT READ.
$script:SwitchTrustCommand = 'show running-configuration trust-map | no-more'

# The show commands of a read: each storage port of this switch, the VLANs, and the settings of the switch as a whole.
function Get-SwitchReadCommands {
    param([string[]]$Ports)
    $each = @($Ports | Where-Object { $_ } | ForEach-Object { Get-SwitchPortCommand -Port $_ })
    return ($each + @('show vlan | no-more') + @(Get-SwitchWholeCommands) + @($script:SwitchTrustCommand))
}

# True when an answer about the switch as a whole shows settings, or nothing at all: then nothing is set. A text without
# any setting is something else that the switch said, in words that the task does not know: it is not read.
function Test-SwitchShown {
    param($Answer)
    if (-not (Test-SwitchAnswer -Answer $Answer)) { return $false }
    $said = @($Answer.Lines | Where-Object { $_ -match '\S' -and $_ -notmatch '\A\s*!' })
    return ($said.Count -eq 0 -or @($said | Where-Object { $_ -match '\A(class-map|policy-map|qos-map|wred|trust|system\s+qos)\b' }).Count -gt 0)
}

# What a switch showed, from the answers to the commands of a read (command = answer): @{ All; Unread; Text; Ports; Vlans;
# Table; DefaultVlan; Qos; QosRead; Whole }. A port, the table of the VLANs, and the settings of the switch as a whole count as
# read only when their commands got whole answers that the switch did not refuse; All says whether all of them did, and
# Unread names what was not read, with the first command of the switch as a whole that it did not take: another release
# of OS10 may not know it. The command for the trust maps alone may be refused. Without answers it is the read of a
# switch of which nothing is known.
function ConvertFrom-SwitchRead {
    param([hashtable]$Answers = @{}, [string[]]$Ports, [string]$Text = '')
    $read = @{ Text = $Text; Ports = @{}; Vlans = $null; DefaultVlan = (Get-SwitchDefaultVlan -Answer $Answers['show vlan | no-more']) }
    foreach ($port in @($Ports)) { $read.Ports["$port"] = ConvertFrom-SwitchPort -Answer $Answers[(Get-SwitchPortCommand -Port $port)] -Port $port }
    $table = ConvertFrom-SwitchVlans -Answer $Answers['show vlan | no-more']
    if ($null -ne $table) { $read.Vlans = @($table.Keys | Sort-Object); $read.Table = $table }
    $mute = @(Get-SwitchWholeCommands | Where-Object { -not (Test-SwitchShown -Answer $Answers[$_]) })
    $odd = "$(@($mute | Where-Object { $Answers[$_] -and $Answers[$_].Came })[0])" -replace '\s*\|.*\z', ''
    $trust = $Answers[$script:SwitchTrustCommand]
    $read.QosRead = [bool]($mute.Count -eq 0 -and $trust -and $trust.Came)
    $read.Whole = @(Get-SwitchWholeCommands | Where-Object { $mute -notcontains $_ } | ForEach-Object { $Answers[$_].Lines })
    if (Test-SwitchShown -Answer $trust) { $read.Whole += @($trust.Lines) }
    $read.Qos = ConvertFrom-SwitchQos -Lines $read.Whole
    $read.Unread = @($read.Ports.Keys | Sort-Object | Where-Object { -not $read.Ports[$_].Read } | ForEach-Object { "port $_" })
    if ($null -eq $read.Vlans) { $read.Unread += 'the VLANs' }
    if (-not $read.QosRead) { $read.Unread += "the policies and maps$(@('', ": the switch did not take '$odd'")[[int][bool]$odd])" }
    $read.All = ($read.Unread.Count -eq 0)
    return $read
}

# Reads a switch in an open conversation, with every command of a read.
function Read-SwitchNow {
    param($Talk, [string[]]$Ports)
    $answers = @{}
    $from = $Talk.Text.Length
    foreach ($command in @(Get-SwitchReadCommands -Ports $Ports)) { $answers[$command] = Read-SwitchAnswer -Talk $Talk -Line $command }
    return (ConvertFrom-SwitchRead -Answers $answers -Ports $Ports -Text $Talk.Text.Substring($from))
}

# Why the switch that answers is not the one that a storage port hears, or ''. It must say that it runs OS10. The proof
# is its identity, the chassis id that a switch sends by LLDP: task 13.5 heard it at the port of the server, and the
# switch itself says which one it sends on that port of its own ("Device ID").
function Get-SwitchStranger {
    param($Talk, [object[]]$Targets)
    $about = Read-SwitchAnswer -Talk $Talk -Line 'show version | no-more'
    if (-not (Test-SwitchAnswer -Answer $about)) { return "it did not answer 'show version' $($Talk.Why)".TrimEnd() }
    if ("$($about.Lines)" -notmatch 'OS10') { return 'it does not say that it runs SmartFabric OS10, which is all that this task reads' }
    foreach ($target in @($Targets)) {
        $answer = Read-SwitchAnswer -Talk $Talk -Line "show lldp interface $($target.SwitchPort -replace '\Aethernet', 'ethernet ') local-device | no-more"
        $id = @($answer.Lines | ForEach-Object { if ($_ -match '\A\s*Device ID\s*:\s*(\S+)') { $Matches[1] } })[0]
        if (-not (Test-SwitchAnswer -Answer $answer) -or -not $id) { return "it does not say which identity it sends on its port $($target.SwitchPort)" }
        if (($id -replace '[^0-9A-Za-z]', '') -ine ("$($target.Chassis)" -replace '[^0-9A-Za-z]', '')) {
            $who = "it calls itself $($Talk.Name) and sends the identity $id, and $($target.Port) hears $($target.Chassis)"
            return "another switch answers at that address: $who"
        }
    }
    return ''
}

# The settings of the switch as a whole that a read holds, as one text: what two reads of a switch are compared by.
function Get-SwitchWholeText {
    param($Read)
    $blocks = @(Get-SwitchBlocks -Lines @($Read.Whole) -Start '(class-map|policy-map|qos-map|trust|wred)\s|system\s+qos')
    return (@($blocks | ForEach-Object { "$($_.Head)|$($_.Lines -join '|')" }) -join "`n")
}

# What differs between two reads of one switch, in words, as a list: the ports whose lines differ, the VLANs that came
# or went, and whether the policies and maps of the switch read the same. After a change it must name the storage
# ports and the storage VLAN and nothing else; before one, and after one was taken back, it must be empty. Both reads
# must be whole (All): what was not read is no difference. A port of the first read that the second did not ask for
# counts as one that differs.
function Compare-SwitchReads {
    param($Before, $After)
    $said = @()
    foreach ($port in @($Before.Ports.Keys | Sort-Object)) {
        $was = (@($Before.Ports[$port].Lines | Sort-Object) -join "`n")
        if ($was -ne (@($After.Ports[$port].Lines | Sort-Object) -join "`n")) { $said += "port $port" }
    }
    $came = @($After.Vlans | Where-Object { @($Before.Vlans) -notcontains $_ })
    $went = @($Before.Vlans | Where-Object { @($After.Vlans) -notcontains $_ })
    if ($came.Count -gt 0) { $said += "VLAN $(ConvertTo-SwitchList -Numbers $came) (new)" }
    if ($went.Count -gt 0) { $said += "VLAN $(ConvertTo-SwitchList -Numbers $went) (gone)" }
    if ((Get-SwitchWholeText -Read $Before) -ne (Get-SwitchWholeText -Read $After)) { $said += 'the policies and maps of the switch' }
    return $said
}
