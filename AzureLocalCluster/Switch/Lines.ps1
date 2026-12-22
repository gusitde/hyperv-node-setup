# Task 13.7, the judgement: what a switch has for each storage port, held against the settings that task 13.6 writes
# into the switch report. The settings and their order are those of Get-SwitchStorageRows (Cables/Optimum.ps1), with
# the values of Cables/Switches.psd1 and the VLANs of the plan: one row here for each of them and each port, so the
# two can never disagree. The words of a row: OK, the switch has what the setting asks; DIFFERENT, it has something
# else; MISSING, it has nothing of it; NOT READ, the switch did not show it, or shows something that this task cannot
# judge, which is never taken for missing.
# ONE RULE decides what may be sent: a line is offered only for a port on which nothing is set yet but what the storage
# needs. A setting that somebody else made (another VLAN, a policy, a port channel, an address) is never replaced: the
# row says what is there, and leaves it to the people of the network, like every setting of the switch as a whole.

# What a storage port needs, from the plan: @{ Frame; Priority; Share; Beat; BeatShare; Vlan; Other }. Vlan is the
# storage VLAN of the port's own storage network, Other the VLAN of the other one.
function Get-SwitchWanted {
    param($Plan, [int[]]$Vlans, [int]$Index, [string]$Speed)
    return @{ Frame = [int]$Plan.FrameSize; Priority = [int]$Plan.Storage.Priority; Share = [int]$Plan.Storage.Share
        Beat = [int]$Plan.Cluster.Priority; BeatShare = [int](Get-SwitchClusterShare -Plan $Plan -Speed $Speed)
        Vlan = [int]$Vlans[$Index]; Other = [int]$Vlans[1 - $Index] }
}

# One judgement: @{ Result; Has; Fix; Send; Undo; Vlan }. Fix says who sets it right: 'port' (lines of the port: Send
# holds them and Undo, one for one, the lines that take them back; or the storage VLAN that is to be made on the
# switch: Vlan holds its number), 'switch' (a setting of the switch as a whole, or of a port that serves something
# else: never sent), 'order' (the person at the console: the two ports may have been chosen in the other order), or ''
# for a row that is OK or was not read.
function New-SwitchJudgement {
    param([string]$Result, [string]$Has, [string]$Fix = '', [string[]]$Send = @(), [string[]]$Undo = @(), [int]$Vlan = 0)
    return @{ Result = $Result; Has = $Has; Fix = $Fix; Send = @($Send); Undo = @($Undo); Vlan = $Vlan }
}

# The map by which a port trusts the priority that a frame carries: its own, or the one that "system qos" names for every
# port. Without one the task offers the map of OS10 itself, which has the name default.
function Get-SwitchTrustName {
    param($Port, $Switch)
    foreach ($name in "$($Port.Trust)", "$($Switch.Qos.Trust)") { if ($name) { return $name } }
    return 'default'
}

# The judgement of a setting that needs the port and the policies of the switch, when one of them was not shown, when
# "system qos" has lines for every port that this task does not judge, or when the priorities go through a trust map that
# the switch did not show whole; else $null. What is not known must never read as something that is not there.
function Get-SwitchUnread {
    param($Port, $Switch)
    $hidden = 'the port or the policies of the switch were not shown'
    if (-not $Port.Read -or -not $Switch.QosRead) { return (New-SwitchJudgement -Result 'NOT READ' -Has $hidden) }
    $trust = Get-SwitchTrustName -Port $Port -Switch $Switch
    $why = ''
    if (@($Switch.Qos.Trusts[$trust]).Count -ne 8) { $why = "the priorities go through the trust map $trust, which the switch did not show whole" }
    if (@($Switch.Qos.System).Count -gt 0) {
        $why = "'system qos' has a line for every port that this task does not judge: '$(Get-CablesShort -Text "$(@($Switch.Qos.System)[0])" -Max 50)'"
    }
    if ($why) { return (New-SwitchJudgement -Result 'NOT READ' -Has $why) }
    return $null
}

# The storage VLAN: it is there on this switch, and the VLAN of the other storage network is not (with two switches:
# a VLAN that both have is carried over the link between them). A VLAN that is not there is made; one too many is
# for the people of the network: the wizard removes no VLAN that was there before it. Only the other one there: the two
# ports may have been chosen in the other order, and nobody is asked to take a VLAN away that may be the right one.
# The row that is OK names what else is in the VLAN: whether an uplink is among it, only they know. $Port: the storage port.
function Get-SwitchVlanJudgement {
    param($Switch, $Wanted, [bool]$Two, [string]$Port)
    if ($null -eq $Switch.Vlans) { return (New-SwitchJudgement -Result 'NOT READ' -Has 'the table of the VLANs was not shown') }
    $own = (@($Switch.Vlans) -contains $Wanted.Vlan)
    $other = ($Two -and @($Switch.Vlans) -contains $Wanted.Other)
    $both = "VLAN $($Wanted.Vlan) and VLAN $($Wanted.Other) are both there: this switch must have VLAN $($Wanted.Vlan) alone"
    if ($own -and $other) { return (New-SwitchJudgement -Result 'DIFFERENT' -Has $both -Fix 'switch') }
    if ($own) {
        $others = @(Get-SwitchVlanOthers -Table $Switch.Table -Vlan $Wanted.Vlan -Port $Port)
        $with = @('no other port is in it', "also in it: $(Get-FirewallFew -Items $others)")[[int]($others.Count -gt 0)]
        return (New-SwitchJudgement -Result 'OK' -Has "VLAN $($Wanted.Vlan) is there; $with")
    }
    $crossed = "VLAN $($Wanted.Other) is there and VLAN $($Wanted.Vlan) is not: that is the other storage network"
    if ($other) { return (New-SwitchJudgement -Result 'DIFFERENT' -Has $crossed -Fix 'order') }
    return (New-SwitchJudgement -Result 'MISSING' -Has "VLAN $($Wanted.Vlan) is not there" -Fix 'port' -Vlan $Wanted.Vlan)
}

# What a switch has in a VLAN beside a storage port, as its table of the VLANs names it: ports, ranges of ports and port
# channels, but not the link between two switches of a pair (Get-SwitchVlanUsers).
function Get-SwitchVlanOthers {
    param([hashtable]$Table, [int]$Vlan, [string]$Port)
    return @(Get-SwitchVlanUsers -Table $Table -Vlan $Vlan | Where-Object { ($_ -replace '(?i)\AEth[a-z-]*\s?', 'ethernet') -ne $Port })
}

# The VLAN that the untagged frames of a port go to: the one of its own line, or the default one of the switch. 0 when the
# port has no line and the table of the VLANs marks no default one.
function Get-SwitchUntagged {
    param($Port, $Switch)
    $own = [int]("0$($Port.Access)" -replace '\D', '')
    if ($own) { return $own }
    return [int]$Switch.DefaultVlan
}

# What of a port only the people of the network can judge, in words, or '': untagged frames that go to a storage VLAN,
# other VLANs that the port allows, a port channel that it is a member of, and lines that the task does not know.
# Which VLAN "is used for nothing else" only they know, and another VLAN, the other ports of a channel or an address
# of the port can be in use today, by this server too: the wizard never changes the VLAN of untagged frames, takes no
# VLAN off a port and no port out of a channel, and sets no port that it does not understand whole.
function Get-SwitchPortForPeople {
    param($Port, $Wanted, [int]$Untagged)
    $said = @()
    $more = @($Port.Allowed | Where-Object { $_ -ne $Wanted.Vlan })
    if (@($Wanted.Vlan, $Wanted.Other) -contains $Untagged) { $said += "untagged frames go to the storage VLAN $Untagged" }
    if ($more.Count -gt 0) { $said += "it also allows VLAN $(Get-CablesShort -Text (ConvertTo-SwitchList -Numbers $more) -Max 60)" }
    if ("$($Port.Channel)") { $said += "it is a member of port channel $($Port.Channel)" }
    $other = @($Port.Other | ForEach-Object { "'$(Get-CablesShort -Text "$_" -Max 40)'" })
    if ($other.Count -gt 0) { $said += "it has lines that this task does not know: $(Get-FirewallFew -Items $other -Show 3)" }
    return ($said -join '; ')
}

# The port itself: a trunk that allows the storage VLAN and no other, whose untagged frames go to no storage VLAN,
# and an edge port for spanning tree. What only the people of the network can judge comes first: with it nothing of
# the port is offered. The row that is OK names the VLAN of the untagged frames: whether anything uses it, only they know.
function Get-SwitchPortJudgement {
    param($Port, $Switch, $Wanted)
    if (-not $Port.Read) { return (New-SwitchJudgement -Result 'NOT READ' -Has 'the port was not shown') }
    $untagged = Get-SwitchUntagged -Port $Port -Switch $Switch
    $people = Get-SwitchPortForPeople -Port $Port -Wanted $Wanted -Untagged $untagged
    if ($people) { return (New-SwitchJudgement -Result 'DIFFERENT' -Has $people -Fix 'switch') }
    $allow = "switchport trunk allowed vlan $($Wanted.Vlan)"
    $edge = 'spanning-tree port type edge'
    $parts = @()
    if ("$($Port.Mode)" -ne 'trunk') { $parts += @{ Said = 'mode access'; Send = 'switchport mode trunk'; Undo = 'switchport mode access' } }
    if (@($Port.Allowed) -notcontains $Wanted.Vlan) { $parts += @{ Said = "VLAN $($Wanted.Vlan) is not allowed"; Send = $allow; Undo = "no $allow" } }
    if (-not $Port.Edge) { $parts += @{ Said = 'no edge port'; Send = $edge; Undo = "no $edge" } }
    $where = @("VLAN $untagged", 'the default VLAN')[[int]($untagged -eq 0)]
    if ($parts.Count -eq 0) { return (New-SwitchJudgement -Result 'OK' -Has "a trunk for VLAN $($Wanted.Vlan) alone, an edge port; untagged: $where") }
    return (Join-SwitchParts -Parts $parts)
}

# The judgement of a setting that lacks some lines of the port: what is said of each, its line, and the one that takes it back.
function Join-SwitchParts {
    param([object[]]$Parts)
    $lines = @{ Send = @($Parts | ForEach-Object { $_.Send }); Undo = @($Parts | ForEach-Object { $_.Undo }) }
    return (New-SwitchJudgement -Result 'MISSING' -Has (@($Parts | ForEach-Object { $_.Said }) -join '; ') -Fix 'port' @lines)
}

# The largest frame of the port. A smaller one is the one value of a port that is replaced: its line back is known.
function Get-SwitchFrameJudgement {
    param($Port, $Wanted)
    if (-not $Port.Read) { return (New-SwitchJudgement -Result 'NOT READ' -Has 'the port was not shown') }
    $has = [int]("0$($Port.Mtu)" -replace '\D', '')
    if ($has -ge $Wanted.Frame) { return (New-SwitchJudgement -Result 'OK' -Has "$has bytes") }
    $undo = 'no mtu'
    if ($has -gt 0) { $undo = "mtu $has" }
    $said = @("$has bytes", 'no size set: the default of the switch holds')[[int]($has -eq 0)]
    return (New-SwitchJudgement -Result @('DIFFERENT', 'MISSING')[[int]($has -eq 0)] -Has $said -Fix 'port' -Send @("mtu $($Wanted.Frame)") -Undo @($undo))
}

# The policies of the switch that pause the priority of the storage and no other, by name: one class of the policy pauses,
# for that priority alone, and it stands for the traffic class that the priority has by the trust map.
function Get-SwitchPausePolicies {
    param($Qos, [string]$Trust, [int]$Priority)
    $group = "$(@($Qos.Trusts[$Trust])[$Priority])"
    return @($Qos.Pfc.Keys | Sort-Object | Where-Object {
            $pausing = @($Qos.Pfc[$_])
            $pausing.Count -eq 1 -and "$($pausing[0].Cos)" -eq "$Priority" -and "$($Qos.Groups["$($pausing[0].Class)"])" -eq $group
        })
}

# Priority flow control: on at the port, with a policy that pauses the priority of the storage alone, and the port
# trusts the priority that a frame carries. The policy is a setting of the switch as a whole: when the switch has none,
# or more than one that would do, the row says so and nothing is sent. A policy that the port has already is kept.
function Get-SwitchPfcJudgement {
    param($Port, $Switch, $Wanted)
    $unread = Get-SwitchUnread -Port $Port -Switch $Switch
    if ($unread) { return $unread }
    $fit = @(Get-SwitchPausePolicies -Qos $Switch.Qos -Trust (Get-SwitchTrustName -Port $Port -Switch $Switch) -Priority $Wanted.Priority)
    $own = "$($Port.NetworkQos)"
    $alone = "priority $($Wanted.Priority) alone"
    if ($own -and $fit -notcontains $own) { return (New-SwitchJudgement -Result 'DIFFERENT' -Has "its policy $own does not pause $alone" -Fix 'switch') }
    if (-not $own -and $fit.Count -ne 1) {
        $many = "the switch has $($fit.Count) policies that pause $alone ($(Get-FirewallFew -Items $fit -Show 3)): its people choose one"
        return (New-SwitchJudgement -Result 'MISSING' -Has @("the switch has no policy that pauses $alone", $many)[[int]($fit.Count -gt 1)] -Fix 'switch')
    }
    $name = 'service-policy input type network-qos'; $on = 'priority-flow-control mode on'; $trust = 'trust-map dot1p default'
    $parts = @()
    if (-not $own) { $parts += @{ Said = 'no policy at the port'; Send = "$name $($fit[0])"; Undo = "no $name $($fit[0])" } }
    if (-not $Port.Pfc) { $parts += @{ Said = 'not switched on at the port'; Send = $on; Undo = "no $on" } }
    $blind = 'the port does not trust the priority of a frame'
    if (-not "$($Port.Trust)$($Switch.Qos.Trust)") { $parts += @{ Said = $blind; Send = $trust; Undo = "no $trust" } }
    if ($parts.Count -eq 0) { return (New-SwitchJudgement -Result 'OK' -Has "on, with the policy $own ($alone)") }
    return (Join-SwitchParts -Parts $parts)
}
