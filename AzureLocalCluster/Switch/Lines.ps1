# Task 13.7, the judgement: what a switch has for each storage port, held against the settings that task 13.6 writes
# into the switch report. The settings and their order are those of Get-SwitchStorageRows (Cables/Optimum.ps1), with
# the values of Cables/Switches.psd1 and the VLANs of the plan: one row here for each of them and each port, so the
# two can never disagree. The words of a row: OK, the switch has what the setting asks; DIFFERENT, it has something
# else; MISSING, it has nothing of it; NOT READ, the switch did not show it, which is never taken for missing.
# Each row that is not OK also says who sets it right: a line of the port or its VLAN, which the task offers to
# send after a yes, or a setting of the switch as a whole, which the wizard never changes.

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
# else: never sent), or '' for a row that is OK or was not read.
function New-SwitchJudgement {
    param([string]$Result, [string]$Has, [string]$Fix = '', [string[]]$Send = @(), [string[]]$Undo = @(), [int]$Vlan = 0)
    return @{ Result = $Result; Has = $Has; Fix = $Fix; Send = @($Send); Undo = @($Undo); Vlan = $Vlan }
}

# The judgement of a setting that needs the port and the policies of the switch, when one of them was not shown, or
# $null: a policy that was not shown must never read as a policy that is not there.
function Get-SwitchUnread {
    param($Port, $Switch)
    if ($Port.Read -and $Switch.QosRead) { return $null }
    return (New-SwitchJudgement -Result 'NOT READ' -Has 'the port or the policies of the switch were not shown')
}

# The storage VLAN: it is there on this switch, and the VLAN of the other storage network is not (with two switches:
# a VLAN that both have is carried over the link between them). A VLAN that is not there is made; one too many is
# for the people of the network: the wizard removes no VLAN that was there before it.
function Get-SwitchVlanJudgement {
    param($Switch, $Wanted, [bool]$Two)
    if ($null -eq $Switch.Vlans) { return (New-SwitchJudgement -Result 'NOT READ' -Has 'the table of the VLANs was not shown') }
    $both = "VLAN $($Wanted.Vlan) and VLAN $($Wanted.Other) are both there: this switch must have VLAN $($Wanted.Vlan) alone"
    if ($Two -and @($Switch.Vlans) -contains $Wanted.Other) { return (New-SwitchJudgement -Result 'DIFFERENT' -Has $both -Fix 'switch') }
    if (@($Switch.Vlans) -contains $Wanted.Vlan) { return (New-SwitchJudgement -Result 'OK' -Has "VLAN $($Wanted.Vlan) is there") }
    return (New-SwitchJudgement -Result 'MISSING' -Has "VLAN $($Wanted.Vlan) is not there" -Fix 'port' -Vlan $Wanted.Vlan)
}

# What of a port only the people of the network can judge, in words, or '': untagged frames that go to a storage VLAN,
# other VLANs that the port allows, a port channel that it is a member of, and lines that the task does not know.
# Which VLAN "is used for nothing else" only they know, and another VLAN, the other ports of a channel or an address
# of the port can be in use today, by this server too: the wizard never changes the VLAN of untagged frames, takes no
# VLAN off a port and no port out of a channel, and sets no port that it does not understand whole.
function Get-SwitchPortForPeople {
    param($Port, $Wanted)
    $said = @()
    $untagged = [int]("0$($Port.Access)" -replace '\D', '')
    $more = @($Port.Allowed | Where-Object { $_ -ne $Wanted.Vlan })
    if (@($Wanted.Vlan, $Wanted.Other) -contains $untagged) { $said += "untagged frames go to the storage VLAN $untagged" }
    if ($more.Count -gt 0) { $said += "it also allows VLAN $(Get-CablesShort -Text (ConvertTo-SwitchList -Numbers $more) -Max 60)" }
    if ("$($Port.Channel)") { $said += "it is a member of port channel $($Port.Channel)" }
    $other = @($Port.Other | ForEach-Object { "'$(Get-CablesShort -Text "$_" -Max 40)'" })
    if ($other.Count -gt 0) { $said += "it has lines that this task does not know: $(Get-FirewallFew -Items $other -Show 3)" }
    return ($said -join '; ')
}

# The port itself: a trunk that allows the storage VLAN and no other, whose untagged frames go to no storage VLAN,
# and an edge port for spanning tree. What only the people of the network can judge comes first: with it nothing of
# the port is offered.
function Get-SwitchPortJudgement {
    param($Port, $Wanted)
    if (-not $Port.Read) { return (New-SwitchJudgement -Result 'NOT READ' -Has 'the port was not shown') }
    $people = Get-SwitchPortForPeople -Port $Port -Wanted $Wanted
    if ($people) { return (New-SwitchJudgement -Result 'DIFFERENT' -Has $people -Fix 'switch') }
    $allow = "switchport trunk allowed vlan $($Wanted.Vlan)"
    $mode = "$($Port.Mode)"
    if (-not $mode) { $mode = 'access' }
    $parts = @()
    if ($mode -ne 'trunk') { $parts += @{ Said = "mode $mode"; Send = 'switchport mode trunk'; Undo = "switchport mode $mode" } }
    if (@($Port.Allowed) -notcontains $Wanted.Vlan) { $parts += @{ Said = "VLAN $($Wanted.Vlan) is not allowed"; Send = $allow; Undo = "no $allow" } }
    if (-not $Port.Edge) { $parts += @{ Said = 'no edge port'; Send = 'spanning-tree port type edge'; Undo = 'no spanning-tree port type edge' } }
    if ($parts.Count -eq 0) { return (New-SwitchJudgement -Result 'OK' -Has "a trunk for VLAN $($Wanted.Vlan) alone, an edge port") }
    $said = @($parts | ForEach-Object { $_.Said }) -join '; '
    $lines = @{ Send = @($parts | ForEach-Object { $_.Send }); Undo = @($parts | ForEach-Object { $_.Undo }) }
    $result = @('MISSING', 'DIFFERENT')[[int]("$($Port.Mode)" -and $mode -ne 'trunk')]
    return (New-SwitchJudgement -Result $result -Has $said -Fix 'port' @lines)
}

# The largest frame of the port.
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

# The name of a policy of the switch that pauses the priority of the storage and no other, or ''.
function Get-SwitchPausePolicy {
    param($Qos, [int]$Priority)
    $fit = @($Qos.Pfc.Keys | Sort-Object | Where-Object { @($Qos.Pfc[$_]).Count -eq 1 -and [int]@($Qos.Pfc[$_])[0] -eq $Priority })
    if ($fit.Count -eq 0) { return '' }
    return "$($fit[0])"
}

# Priority flow control: on at the port, with a policy that pauses the priority of the storage alone, and the port
# trusts the priority that a frame carries. The policy is a setting of the switch as a whole: when the switch has
# none, the row says so and nothing is sent.
function Get-SwitchPfcJudgement {
    param($Port, $Switch, $Wanted)
    $unread = Get-SwitchUnread -Port $Port -Switch $Switch
    if ($unread) { return $unread }
    $policy = Get-SwitchPausePolicy -Qos $Switch.Qos -Priority $Wanted.Priority
    $none = "the switch has no policy that pauses priority $($Wanted.Priority) alone"
    if (-not $policy) { return (New-SwitchJudgement -Result 'MISSING' -Has $none -Fix 'switch') }
    $name = 'service-policy input type network-qos'
    $own = "$($Port.NetworkQos)"
    $pauses = @($Switch.Qos.Pfc[$own])
    $wrong = [bool]($own -and -not ($pauses.Count -eq 1 -and [int]$pauses[0] -eq $Wanted.Priority))
    $on = 'priority-flow-control mode on'
    $parts = @()
    if (-not $own) { $parts += @{ Said = 'no policy at the port'; Send = "$name $policy"; Undo = "no $name $policy" } }
    if ($wrong) { $parts += @{ Said = "its policy $own pauses priority $($pauses -join ', ')"; Send = "$name $policy"; Undo = "$name $own" } }
    if (-not $Port.Pfc) { $parts += @{ Said = 'not switched on at the port'; Send = $on; Undo = "no $on" } }
    $trust = @{ Said = 'the port does not trust the priority of a frame'; Send = 'trust-map dot1p default'; Undo = 'no trust-map dot1p default' }
    if (-not "$($Port.Trust)" -and -not "$($Switch.Qos.Trust)") { $parts += $trust }
    if ($parts.Count -eq 0) { return (New-SwitchJudgement -Result 'OK' -Has "on, with the policy $own (priority $($Wanted.Priority) alone)") }
    $said = @($parts | ForEach-Object { $_.Said }) -join '; '
    $lines = @{ Send = @($parts | ForEach-Object { $_.Send }); Undo = @($parts | ForEach-Object { $_.Undo }) }
    return (New-SwitchJudgement -Result @('MISSING', 'DIFFERENT')[[int]$wrong] -Has $said -Fix 'port' @lines)
}
