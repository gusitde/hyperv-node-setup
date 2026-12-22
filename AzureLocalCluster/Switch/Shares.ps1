# Task 13.7, the shares of a port and the marking of congestion, and the rows of the task. A share is read along
# the way a switch with OS10 gives it: the priority of a frame is its traffic class; a map from traffic class to
# queue names the queue; a class of the kind queuing stands for that queue; a policy of the kind queuing gives the
# class its share, and the profile that marks congestion (ECN). All of these but their three lines at the port are
# settings of the switch as a whole: the task reads them and never changes them.

# What a policy and a map give one priority: @{ Percent; Profile }, or $null when the way to its share breaks off
# (the map names no queue for it, no class stands for the queue, or the policy does not hold the class).
function Get-SwitchShare {
    param($Qos, [string]$Policy, [string]$Map, [int]$Priority)
    $queue = Get-SwitchQueue -Map @($Qos.Maps[$Map]) -Priority $Priority
    if (-not $queue) { return $null }
    $classes = @($Qos.Queues.Keys | Where-Object { "$($Qos.Queues[$_])" -eq $queue })
    $entry = @(@($Qos.Shares[$Policy]) | Where-Object { $_ -and $classes -contains "$($_.Class)" } | Select-Object -First 1)
    if ($entry.Count -eq 0) { return $null }
    return @{ Percent = [int]("0$($entry[0].Percent)" -replace '\D', ''); Profile = "$($entry[0].Profile)" }
}

# True when a policy and a map give the storage and the heartbeat of the cluster the shares that the plan asks.
function Test-SwitchSharesFit {
    param($Qos, [string]$Policy, [string]$Map, $Wanted)
    $storage = Get-SwitchShare -Qos $Qos -Policy $Policy -Map $Map -Priority $Wanted.Priority
    $beat = Get-SwitchShare -Qos $Qos -Policy $Policy -Map $Map -Priority $Wanted.Beat
    return ($storage -and $beat -and $storage.Percent -ge $Wanted.Share -and $beat.Percent -ge $Wanted.BeatShare)
}

# A policy and a map of the switch that give the shares of the plan: @{ Policy; Map }, or $null when it has none.
function Get-SwitchSharesPair {
    param($Qos, $Wanted)
    foreach ($policy in @($Qos.Shares.Keys | Sort-Object)) {
        foreach ($map in @($Qos.Maps.Keys | Sort-Object)) {
            if (Test-SwitchSharesFit -Qos $Qos -Policy $policy -Map $map -Wanted $Wanted) { return @{ Policy = "$policy"; Map = "$map" } }
        }
    }
    return $null
}

# The shares of the port: switched on, with a policy and a map that give the storage and the heartbeat their shares.
function Get-SwitchSharesJudgement {
    param($Port, $Switch, $Wanted)
    $unread = Get-SwitchUnread -Port $Port -Switch $Switch
    if ($unread) { return $unread }
    $need = "priority $($Wanted.Priority) $($Wanted.Share) percent or more, priority $($Wanted.Beat) $($Wanted.BeatShare) percent or more"
    if (Test-SwitchSharesFit -Qos $Switch.Qos -Policy "$($Port.Queuing)" -Map "$($Port.QosMap)" -Wanted $Wanted) {
        $on = ($Port.Ets -or $Switch.Qos.Ets)
        if ($on) { return (New-SwitchJudgement -Result 'OK' -Has "on, with the policy $($Port.Queuing) and the map $($Port.QosMap) ($need)") }
        return (New-SwitchJudgement -Result 'MISSING' -Has 'not switched on at the port' -Fix 'port' -Send @('ets mode on') -Undo @('no ets mode on'))
    }
    $pair = Get-SwitchSharesPair -Qos $Switch.Qos -Wanted $Wanted
    if (-not $pair) { return (New-SwitchJudgement -Result 'MISSING' -Has "the switch has no policy and map that give $need" -Fix 'switch') }
    $send = @("service-policy output type queuing $($pair.Policy)", "qos-map traffic-class $($pair.Map)")
    $undo = @("no service-policy output type queuing $($pair.Policy)", "no qos-map traffic-class $($pair.Map)")
    if ("$($Port.Queuing)") { $undo[0] = "service-policy output type queuing $($Port.Queuing)" }
    if ("$($Port.QosMap)") { $undo[1] = "qos-map traffic-class $($Port.QosMap)" }
    if (-not ($Port.Ets -or $Switch.Qos.Ets)) { $send += 'ets mode on'; $undo += 'no ets mode on' }
    $set = ("$($Port.Queuing)" -or "$($Port.QosMap)")
    $said = @('no policy and map for the shares at the port', "its policy and map do not give $need")[[int][bool]$set]
    return (New-SwitchJudgement -Result @('MISSING', 'DIFFERENT')[[int][bool]$set] -Has $said -Fix 'port' -Send $send -Undo $undo)
}

# The marking of congestion (ECN) for the storage: the class of the storage in the policy of the shares names a
# profile that marks congestion. It is a setting of the switch as a whole: the row says what is missing, and
# nothing is sent. The policy is the one of the port, or, before the port has one, the one that the task would name.
function Get-SwitchEcnJudgement {
    param($Port, $Switch, $Wanted)
    $unread = Get-SwitchUnread -Port $Port -Switch $Switch
    if ($unread) { return $unread }
    $policy = "$($Port.Queuing)"; $map = "$($Port.QosMap)"
    $pair = Get-SwitchSharesPair -Qos $Switch.Qos -Wanted $Wanted
    if (-not (Test-SwitchSharesFit -Qos $Switch.Qos -Policy $policy -Map $map -Wanted $Wanted) -and $pair) { $policy = $pair.Policy; $map = $pair.Map }
    $share = Get-SwitchShare -Qos $Switch.Qos -Policy $policy -Map $map -Priority $Wanted.Priority
    if (-not $share) { return (New-SwitchJudgement -Result 'MISSING' -Has 'the switch has no class for the storage in a policy of the shares' -Fix 'switch') }
    $marks = ($share.Profile -and @($Switch.Qos.Ecn) -contains $share.Profile)
    if ($marks) { return (New-SwitchJudgement -Result 'OK' -Has "on, by the profile $($share.Profile)") }
    return (New-SwitchJudgement -Result 'MISSING' -Has "the class of the storage in the policy $policy names no profile that marks congestion" -Fix 'switch')
}

# The six judgements of one port, in the order of the settings of task 13.6.
function Get-SwitchJudgements {
    param($Target, $Switch, $Wanted, [bool]$Two)
    $port = $Switch.Ports["$($Target.SwitchPort)"]
    if (-not $port) { $port = @{ Read = $false } }
    Get-SwitchVlanJudgement -Switch $Switch -Wanted $Wanted -Two $Two
    Get-SwitchPortJudgement -Port $port -Wanted $Wanted
    Get-SwitchFrameJudgement -Port $port -Wanted $Wanted
    Get-SwitchPfcJudgement -Port $port -Switch $Switch -Wanted $Wanted
    Get-SwitchSharesJudgement -Port $port -Switch $Switch -Wanted $Wanted
    Get-SwitchEcnJudgement -Port $port -Switch $Switch -Wanted $Wanted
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
