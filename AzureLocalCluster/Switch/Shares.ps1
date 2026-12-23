# Task 13.7, the shares of a port and the marking of congestion, and the rows of the task. A share is read along
# the way a switch with OS10 gives it: the trust map gives the priority of a frame its traffic class; a map from traffic
# class to queue names the queue; a class of the kind queuing stands for that queue; a policy of the kind queuing gives
# the class its share, and the profile that marks congestion (ECN). All of these but their three lines at the port are
# settings of the switch as a whole: the task reads them and never changes them.
# As in task 13.5, a share that the storage has only together with other traffic is not its share.

# The queue of each of the eight priorities, in their order, by a trust map and a map from traffic class to queue. Empty
# when one of the two is not there or was not shown whole.
function Get-SwitchQueues {
    param($Qos, [string]$Trust, [string]$Map)
    $groups = @($Qos.Trusts[$Trust])
    $queues = @($Qos.Maps[$Map])
    if ($groups.Count -ne 8 -or $queues.Count -ne 8) { return @() }
    return @($groups | ForEach-Object { $queues[$_] })
}

# What a policy gives one priority: @{ Percent; Profile; Alone }, or $null when the way to its share breaks off (no queue
# is known for it, no class of the policy stands for that queue, or more than one does). Alone: no other priority goes
# to its queue. $Queues: the queue of each priority (Get-SwitchQueues).
function Get-SwitchShare {
    param($Qos, [string]$Policy, [object[]]$Queues, [int]$Priority)
    if (@($Queues).Count -ne 8) { return $null }
    $queue = "$($Queues[$Priority])"
    $classes = @($Qos.Queues.Keys | Where-Object { "$($Qos.Queues[$_])" -eq $queue })
    $entry = @(@($Qos.Shares[$Policy]) | Where-Object { $_ -and $classes -contains "$($_.Class)" })
    if ($entry.Count -ne 1) { return $null }
    return @{ Percent = [int]("0$($entry[0].Percent)" -replace '\D', ''); Profile = "$($entry[0].Profile)"
        Alone = (@($Queues | Where-Object { "$_" -eq $queue }).Count -eq 1) }
}

# True when a policy and a map give the storage and the heartbeat of the cluster the shares that the plan asks, each in a
# queue of its own, and no class of the policy has a line that decides more than its share (served strictly first, a limit).
function Test-SwitchSharesFit {
    param($Qos, [string]$Trust, [string]$Policy, [string]$Map, $Wanted)
    $queues = @(Get-SwitchQueues -Qos $Qos -Trust $Trust -Map $Map)
    $storage = Get-SwitchShare -Qos $Qos -Policy $Policy -Queues $queues -Priority $Wanted.Priority
    $beat = Get-SwitchShare -Qos $Qos -Policy $Policy -Queues $queues -Priority $Wanted.Beat
    if (-not $storage -or -not $beat -or -not $storage.Alone -or -not $beat.Alone) { return $false }
    if (@(@($Qos.Shares[$Policy]) | Where-Object { @($_.Other).Count -gt 0 }).Count -gt 0) { return $false }
    return ($storage.Percent -ge $Wanted.Share -and $beat.Percent -ge $Wanted.BeatShare)
}

# True when the class of the storage in a policy names a profile of the switch that marks congestion.
function Test-SwitchMarks {
    param($Qos, [string]$Trust, [string]$Policy, [string]$Map, $Wanted)
    $queues = @(Get-SwitchQueues -Qos $Qos -Trust $Trust -Map $Map)
    $share = Get-SwitchShare -Qos $Qos -Policy $Policy -Queues $queues -Priority $Wanted.Priority
    return [bool]($share -and $share.Profile -and @($Qos.Ecn) -contains $share.Profile)
}

# The policies and maps of the switch that give the shares of the plan, each as @{ Policy; Map }. A policy or a map that
# the port has already is kept: only pairs with it count. Of several, those that also mark congestion.
function Get-SwitchSharesPairs {
    param($Port, $Switch, $Wanted)
    $about = @{ Qos = $Switch.Qos; Trust = (Get-SwitchTrustName -Port $Port -Switch $Switch); Wanted = $Wanted }
    $policies = @($Switch.Qos.Shares.Keys | Where-Object { -not "$($Port.Queuing)" -or $_ -eq "$($Port.Queuing)" } | Sort-Object)
    $maps = @($Switch.Qos.Maps.Keys | Where-Object { -not "$($Port.QosMap)" -or $_ -eq "$($Port.QosMap)" } | Sort-Object)
    $pairs = @(foreach ($policy in $policies) {
            foreach ($map in $maps) { if (Test-SwitchSharesFit @about -Policy $policy -Map $map) { @{ Policy = "$policy"; Map = "$map" } } }
        })
    $marking = @($pairs | Where-Object { Test-SwitchMarks @about -Policy $_.Policy -Map $_.Map })
    if ($marking.Count -gt 0) { return $marking }
    return $pairs
}

# Why no line for the shares can be named, as a judgement: the port has a policy or a map that does not give them, the
# switch has none that does, or it has several and only its own people know which is the one for the storage.
function Get-SwitchSharesRefusal {
    param($Port, [object[]]$Pairs, [string]$Need)
    $set = @("$($Port.Queuing)", "$($Port.QosMap)" | Where-Object { $_ })
    if (@($Pairs).Count -gt 1) {
        $names = Get-FirewallFew -Items @($Pairs | ForEach-Object { "$($_.Policy) with $($_.Map)" }) -Show 3
        $many = "the switch has $(@($Pairs).Count) pairs of policy and map for them ($names): its people choose"
        return (New-SwitchJudgement -Result 'MISSING' -Has $many -Fix 'switch')
    }
    $wrong = "the port has $($set -join ' and '), which does not give $Need, or not in a way that this task can judge"
    if ($set.Count -gt 0) { return (New-SwitchJudgement -Result 'DIFFERENT' -Has $wrong -Fix 'switch') }
    return (New-SwitchJudgement -Result 'MISSING' -Has "the switch has no policy and map that give $Need" -Fix 'switch')
}

# The shares of the port: switched on, with a policy and a map that give the storage and the heartbeat their shares, each
# in a queue of its own. Lines are named only when exactly one policy and map of the switch would do.
function Get-SwitchSharesJudgement {
    param($Port, $Switch, $Wanted)
    $unread = Get-SwitchUnread -Port $Port -Switch $Switch
    if ($unread) { return $unread }
    $need = "priority $($Wanted.Priority) alone $($Wanted.Share) percent or more, priority $($Wanted.Beat) alone $($Wanted.BeatShare) percent or more"
    $pairs = @(Get-SwitchSharesPairs -Port $Port -Switch $Switch -Wanted $Wanted)
    if ($pairs.Count -ne 1) { return (Get-SwitchSharesRefusal -Port $Port -Pairs $pairs -Need $need) }
    $policy = "service-policy output type queuing $($pairs[0].Policy)"; $map = "qos-map traffic-class $($pairs[0].Map)"
    $parts = @()
    if (-not "$($Port.Queuing)") { $parts += @{ Said = 'no policy for the shares at the port'; Send = $policy; Undo = "no $policy" } }
    if (-not "$($Port.QosMap)") { $parts += @{ Said = 'no map to the queues'; Send = $map; Undo = "no $map" } }
    if (-not ($Port.Ets -or $Switch.Qos.Ets)) { $parts += @{ Said = 'not switched on at the port'; Send = 'ets mode on'; Undo = 'no ets mode on' } }
    if ($parts.Count -gt 0) { return (Join-SwitchParts -Parts $parts) }
    return (New-SwitchJudgement -Result 'OK' -Has "on, with the policy $($pairs[0].Policy) and the map $($pairs[0].Map) ($need)")
}

# The marking of congestion (ECN) for the storage: the class of the storage in the policy of the shares names a
# profile that marks congestion. It is a setting of the switch as a whole: the row says what is missing, and
# nothing is sent. The policy is the one of the port, or, before the port has one, the one that the task would name:
# the marking then comes with that policy and its map, and it is not on before the port has both.
function Get-SwitchEcnJudgement {
    param($Port, $Switch, $Wanted)
    $unread = Get-SwitchUnread -Port $Port -Switch $Switch
    if ($unread) { return $unread }
    $pairs = @(Get-SwitchSharesPairs -Port $Port -Switch $Switch -Wanted $Wanted)
    $pair = @{ Policy = "$($Port.Queuing)"; Map = "$($Port.QosMap)" }
    if ($pairs.Count -gt 0) { $pair = $pairs[0] }
    $queues = @(Get-SwitchQueues -Qos $Switch.Qos -Trust (Get-SwitchTrustName -Port $Port -Switch $Switch) -Map $pair.Map)
    $share = Get-SwitchShare -Qos $Switch.Qos -Policy $pair.Policy -Queues $queues -Priority $Wanted.Priority
    if (-not $share) { return (New-SwitchJudgement -Result 'MISSING' -Has 'no class for the storage was found in a policy of the shares' -Fix 'switch') }
    if (-not $share.Profile -or @($Switch.Qos.Ecn) -notcontains $share.Profile) {
        $none = "the class of the storage in the policy $($pair.Policy) names no profile that marks congestion"
        return (New-SwitchJudgement -Result 'MISSING' -Has $none -Fix 'switch')
    }
    $comes = "not on at the port: it comes with the policy $($pair.Policy) and its map (the profile $($share.Profile))"
    if (-not "$($Port.Queuing)" -or -not "$($Port.QosMap)") { return (New-SwitchJudgement -Result 'MISSING' -Has $comes -Fix 'port') }
    return (New-SwitchJudgement -Result 'OK' -Has "on, by the profile $($share.Profile)")
}

# The six judgements of one port, in the order of the settings of task 13.6. When lines of the port would be offered and
# its untagged frames go to another VLAN than the default one of the switch, something may use that VLAN today, this
# server too: the row of the port says so, and leaves the port to the people of the network.
function Get-SwitchJudgements {
    param($Target, $Switch, $Wanted, [bool]$Two)
    $port = $Switch.Ports["$($Target.SwitchPort)"]
    if (-not $port) { $port = @{ Read = $false } }
    $all = @((Get-SwitchVlanJudgement -Switch $Switch -Wanted $Wanted -Two $Two -Port "$($port.Port)"),
        (Get-SwitchPortJudgement -Port $port -Switch $Switch -Wanted $Wanted),
        (Get-SwitchFrameJudgement -Port $port -Wanted $Wanted), (Get-SwitchPfcJudgement -Port $port -Switch $Switch -Wanted $Wanted),
        (Get-SwitchSharesJudgement -Port $port -Switch $Switch -Wanted $Wanted), (Get-SwitchEcnJudgement -Port $port -Switch $Switch -Wanted $Wanted))
    if (-not $port.Read -or $null -eq $Switch.Vlans -or $all[1].Fix -eq 'switch') { return $all }
    $untagged = Get-SwitchUntagged -Port $port -Switch $Switch
    $lines = @($all | Where-Object { $_.Fix -eq 'port' }).Count
    $used = "untagged frames go to VLAN $untagged, which the switch does not mark as its default one: something may use it"
    if ($lines -gt 0 -and $untagged -ne [int]$Switch.DefaultVlan) { $all[1] = New-SwitchJudgement -Result 'DIFFERENT' -Has $used -Fix 'switch' }
    return $all
}

# One row of the task, from the judgement of one setting of one storage port. $About: @{ Target; Switch; Wanted }.
function ConvertTo-SwitchReadRow {
    param([hashtable]$About, $Judged, [int]$Index, [string]$Setting)
    $target = $About.Target
    return [pscustomobject]@{ Port = "$($target.Port)"; 'Switch port' = "$($About.Switch.Name) $($target.SwitchPort)"; Setting = $Setting
        'The switch has' = "$($Judged.Has)"; Result = "$($Judged.Result)"; Judged = $Judged; Key = "$($target.Key)"
        SwitchPort = "$($target.SwitchPort)"; Index = $Index; Wanted = $About.Wanted }
}

# The rows of the task: for each storage port, one row for each setting of task 13.6, with the judgement kept next
# to it (Judged) for the part that sends lines. $Targets: the storage ports, each @{ Port; Speed; Index; Key;
# SwitchPort }; $Switches: what each switch showed, by its key.
function Get-SwitchReadRows {
    param($File, [object[]]$Targets, [hashtable]$Switches)
    $plan = Get-ChapterTwoSwitchPlan
    $vlans = Get-SwitchVlans -File $File -Plan $plan
    $settings = @(Get-SwitchStorageRows -Plan $plan -Vlans $vlans)
    $two = (@($Targets | ForEach-Object { "$($_.Key)" } | Sort-Object -Unique).Count -gt 1)
    foreach ($target in @($Targets)) {
        $switch = $Switches["$($target.Key)"]
        $wanted = Get-SwitchWanted -Plan $plan -Vlans $vlans -Index ([int]$target.Index) -Speed "$($target.Speed)"
        $judged = @(Get-SwitchJudgements -Target $target -Switch $switch -Wanted $wanted -Two $two)
        $about = @{ Target = $target; Switch = $switch; Wanted = $wanted }
        for ($i = 0; $i -lt $settings.Count; $i++) { ConvertTo-SwitchReadRow -About $about -Judged $judged[$i] -Index $i -Setting "$($settings[$i].Setting)" }
    }
}
