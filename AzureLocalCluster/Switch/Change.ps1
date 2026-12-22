# Task 13.7, what is read from a switch and what may be sent to it. The read asks for the storage ports, the table
# of the VLANs and the policies and maps for the traffic classes, with show commands alone. A change is sent only
# after the name of the switch was typed, and it holds nothing but lines of the storage ports and the storage VLAN
# of that switch: no line of the switch as a whole (a policy, a class, a map, "system qos") is ever sent, and no
# VLAN or port is removed. Before anything is sent, what the switch showed is saved to a file, with the lines that
# will be sent and the lines that take them back; after it, the switch is read again, and when it does not show what
# was asked, or refused a line, the lines are taken back. Nothing is written to the start-up configuration: what
# was sent holds until the switch restarts, and the people of the network save it when they agree.

# The show commands of a read: each storage port of this switch, then the VLANs and the settings for the traffic
# classes. "| no-more" lets the switch write an answer without stopping at each page.
function Get-SwitchReadCommands {
    param([string[]]$Ports)
    $shows = @($Ports | ForEach-Object { "show running-configuration interface $($_ -replace '\Aethernet', 'ethernet ')" })
    $shows += @('show vlan', 'show running-configuration class-map', 'show running-configuration policy-map',
        'show running-configuration qos-map', 'show running-configuration system-qos', 'show running-configuration wred')
    return @($shows | ForEach-Object { "$_ | no-more" })
}

# What a switch showed, from the text of a conversation: @{ Text; Ports; Vlans; Qos; QosRead }. A port or a table
# that the text does not hold is not read. The policies count as read only when the switch took every one of their
# five commands: a policy that was not shown must never read as a policy that is not there.
function ConvertFrom-SwitchRead {
    param([string]$Text, [string[]]$Ports)
    $read = @{ Text = "$Text"; Ports = @{}; Vlans = (ConvertFrom-SwitchVlans -Text $Text); Qos = (ConvertFrom-SwitchQos -Text $Text) }
    foreach ($port in @($Ports)) { $read.Ports["$port"] = ConvertFrom-SwitchPort -Text $Text -Port $port }
    $asked = @(Get-SwitchReadCommands -Ports @() | Where-Object { $_ -notlike 'show vlan*' })
    $read.QosRead = (@($asked | Where-Object { -not (Test-SwitchCommandTaken -Text $Text -Command $_) }).Count -eq 0)
    return $read
}

# The lines that the task may send to one switch, from the rows of its ports: @{ Send; Undo; Ports; Vlans }. Send
# makes the storage VLAN first and then sets each port under its own "interface" line; Undo takes the same lines
# back, the ports first. Only a row whose judgement names a line of the port or of its VLAN gives lines.
function Get-SwitchChange {
    param([object[]]$Rows)
    $mine = @($Rows | Where-Object { "$($_.Judged.Fix)" -eq 'port' })
    $vlan = @($mine | Where-Object { "$(@($_.Judged.Send)[0])" -like 'interface vlan *' })
    $send = @($vlan | ForEach-Object { $_.Judged.Send } | Select-Object -Unique)
    $back = @()
    $ports = @($mine | Where-Object { $vlan -notcontains $_ } | ForEach-Object { "$($_.SwitchPort)" } | Select-Object -Unique)
    foreach ($port in $ports) {
        $rows = @($mine | Where-Object { "$($_.SwitchPort)" -eq $port -and $vlan -notcontains $_ })
        $enter = "interface $($port -replace '\Aethernet', 'ethernet ')"
        $send += @($enter) + @($rows | ForEach-Object { $_.Judged.Send }) + @('exit')
        $undo = @($rows | ForEach-Object { $_.Judged.Undo })
        [array]::Reverse($undo)
        $back += @($enter) + $undo + @('exit')
    }
    $back += @($vlan | ForEach-Object { $_.Judged.Undo } | Select-Object -Unique)
    $made = @($vlan | ForEach-Object { [int](("$(@($_.Judged.Send)[0])" -split '\s+')[-1]) } | Sort-Object -Unique)
    return @{ Send = @($send); Undo = @($back); Ports = $ports; Vlans = $made }
}

# The lines of a change as they are typed to the switch: into its configuration mode, the lines, out of it again;
# then the same show commands as the read, so that one conversation sends and reads back.
function Get-SwitchTypedLines {
    param([string[]]$Lines, [string[]]$Ports)
    return @('configure terminal') + @($Lines) + @('end') + @(Get-SwitchReadCommands -Ports $Ports) + @('exit')
}

# The lines of a text in which the switch refused something: they start with its percent sign.
function Get-SwitchRefusals {
    param([string]$Text)
    return @(Get-SwitchTextLines -Text $Text | Where-Object { $_ -match '^\s*%' } | ForEach-Object { $_.Trim() })
}

# Saves what belongs to a change of one switch, before it is sent: what the switch showed, the lines that will be
# sent and the lines that take them back, each under its own heading. Returns the path. The file holds no password:
# the wizard never has one.
function Save-SwitchBefore {
    param($Switch, $Change)
    $stamp = [DateTime]::UtcNow.ToString('yyyyMMdd-HHmmss')
    $path = Get-OutputPath -Name "HyperV-Node.switch-$("$($Switch.Name)" -replace '[^A-Za-z0-9-]', '_')-before-$stamp.txt"
    $lines = @("# $($Switch.Name) at $($Switch.Address), before task 13.7 sent anything ($stamp UTC).", '# What the switch showed:')
    $lines += @(Get-SwitchTextLines -Text "$($Switch.Read.Text)")
    $lines += @('', '# The lines that task 13.7 sends (after "configure terminal"):') + @($Change.Send)
    $lines += @('', '# The lines that take them back (after "configure terminal"):') + @($Change.Undo)
    [System.IO.File]::WriteAllLines($path, [string[]]$lines)
    return $path
}

# The settings of the switch as a whole that a read holds, as one text: what two reads of a switch are compared by.
function Get-SwitchWholeText {
    param($Read)
    $kinds = 'class-map\s', 'policy-map\s', 'qos-map\s', 'system\s+qos', 'wred\s'
    $blocks = @($kinds | ForEach-Object { Get-SwitchBlocks -Text $Read.Text -Start $_ })
    return (@($blocks | ForEach-Object { "$($_.Head)|$($_.Lines -join '|')" }) -join "`n")
}

# What differs between two reads of one switch, in words, as a list: the ports whose lines differ, the VLANs that
# came or went, and whether the policies and maps of the switch read the same. It is the comparison that the task
# shows after a change: it must name the storage ports and the storage VLAN, and nothing else.
function Compare-SwitchReads {
    param($Before, $After)
    $said = @()
    foreach ($port in @($After.Ports.Keys | Sort-Object)) {
        if ((@($Before.Ports[$port].Lines) -join "`n") -ne (@($After.Ports[$port].Lines) -join "`n")) { $said += "port $port" }
    }
    $came = @($After.Vlans | Where-Object { @($Before.Vlans) -notcontains $_ })
    $went = @($Before.Vlans | Where-Object { @($After.Vlans) -notcontains $_ })
    if ($came.Count -gt 0) { $said += "VLAN $($came -join ', ') (new)" }
    if ($went.Count -gt 0) { $said += "VLAN $($went -join ', ') (gone)" }
    if ((Get-SwitchWholeText -Read $Before) -ne (Get-SwitchWholeText -Read $After)) { $said += 'the policies and maps of the switch' }
    return $said
}

# What a storage port needs that the wizard does not send, because only the people of the network know what is in use:
# the VLAN of its untagged frames, the other VLANs that it allows, and a port channel that it is a member of.
function Get-SwitchTeamPortLines {
    param($Wanted)
    return @("! A storage port carries VLAN $($Wanted.Vlan) alone, and is a member of no port channel. Untagged frames go to a VLAN that is",
        '! used for nothing else. What another VLAN or a port channel of this port is for, its own people know:',
        ' switchport access vlan <a VLAN used for nothing else>', ' no switchport trunk allowed vlan <each other VLAN>', ' no channel-group')
}

# The lines of one setting of the switch as a whole, in the form of Dell's OS10 User Guide (its example "Configure
# RoCE on the switch"), with the values of the plan and names that only show the form: for the people of the
# network to check against Dell's guide and their own names. The wizard writes them into a file and never sends them.
function Get-SwitchTeamLines {
    param([int]$Index, $Wanted)
    $s = $Wanted.Priority; $b = $Wanted.Beat; $rest = 100 - $Wanted.Share - $Wanted.BeatShare
    $alone = "! VLAN $($Wanted.Other) belongs on the other switch alone: take it off this one, or keep it off the link between the switches."
    if ($Index -eq 0) { return @($alone) }
    if ($Index -eq 1) { return @(Get-SwitchTeamPortLines -Wanted $Wanted) }
    if ($Index -eq 3) {
        return @('class-map type network-qos AZL_STORAGE', " match qos-group $s", 'policy-map type network-qos AZL_PFC', ' class AZL_STORAGE', '  pause',
            "  pfc-cos $s", 'system qos', ' trust-map dot1p default')
    }
    $shares = @('qos-map traffic-class AZL_QUEUES', " queue 0 qos-group 0-$($s - 1),$($s + 1)-$($b - 1)", " queue $s qos-group $s")
    $shares += @(" queue $b qos-group $b", 'class-map type queuing AZL_Q0', ' match queue 0', "class-map type queuing AZL_Q$s", " match queue $s")
    $shares += @("class-map type queuing AZL_Q$b", " match queue $b", 'policy-map type queuing AZL_ETS', ' class AZL_Q0', "  bandwidth percent $rest")
    $shares += @(" class AZL_Q$s", "  bandwidth percent $($Wanted.Share)", " class AZL_Q$b", "  bandwidth percent $($Wanted.BeatShare)")
    if ($Index -eq 4) { return $shares }
    return @('wred AZL_ECN', ' random-detect ecn', ' ! its thresholds: as the guide of Dell gives them for the speed of the port',
        'policy-map type queuing AZL_ETS',
        " class AZL_Q$s", '  random-detect AZL_ECN')
}

# What a storage port needs and only the people of the network set (Fix 'switch'): written for them next to the
# script, each with what the switch has and with its lines in the form of Dell's guide. The wizard never sends them.
# Returns the path.
function Save-SwitchForTeam {
    param($Switch, [object[]]$Rows)
    $path = Get-OutputPath -Name "HyperV-Node.switch-$("$($Switch.Name)" -replace '[^A-Za-z0-9-]', '_')-for-the-network-team.txt"
    $lines = @("! $($Switch.Name) at $($Switch.Address): what its storage ports need and only the people of the network set.",
        '! Task 13.7 of the wizard read this and sent nothing: neither a setting of the switch as a whole nor what else a port carries is its own.',
        "! The lines below have the form of Dell's OS10 User Guide, with the values of the plan. Their names only show the",
        "! form. They were not run on a switch by the wizard: check them against Dell's reference guide of switch",
        '! configurations for RoCE and iWARP (its systems for Azure Local) before use.')
    foreach ($row in @($Rows | Where-Object { "$($_.Judged.Fix)" -eq 'switch' })) {
        $lines += @('', "! $($row.'Switch port'), $($row.Setting): $($row.Result). $($row.'The switch has').")
        $lines += @(Get-SwitchTeamLines -Index ([int]$row.Index) -Wanted $row.Wanted)
    }
    [System.IO.File]::WriteAllLines($path, [string[]]$lines)
    return $path
}
