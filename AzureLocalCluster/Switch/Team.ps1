# Task 13.7, what is left to the people of the network: the settings of the switch as a whole that the storage needs, and
# what else a storage port carries. The wizard sets none of it. It writes a file for them, with what the switch has and
# with the lines in the form of Dell's guide.

# What a storage port needs that the wizard does not send, because only the people of the network know what is in use:
# the VLAN of its untagged frames, the other VLANs that it allows, a port channel that it is a member of, and lines that
# the task does not know.
function Get-SwitchTeamPortLines {
    param($Wanted)
    return @("! A storage port carries VLAN $($Wanted.Vlan) alone, has no address of its own, and is a member of no port channel.",
        '! Untagged frames go to a VLAN that is used for nothing else. What another VLAN, an address or a port channel of this',
        '! port is for, its own people know:',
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
    $path = Get-SwitchFilePath -Switch $Switch -What 'for-the-network-team'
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
