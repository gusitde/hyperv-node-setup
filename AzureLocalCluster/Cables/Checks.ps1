# What each port of the server heard from its switch, held against the settings of the switch report (Optimum.ps1):
# one row for each setting of each port that heard a switch. The words of a row: OK, the switch says what the
# setting asks. NOT AS STORAGE NEEDS, it says something else: a fault on a port of the storage network, and none on
# a port for management or VMs, which cannot be told apart before the cluster is formed. LOOK, it says more than
# the setting asks, or something that only a person can weigh. OLDER THAN THE LIST, its system is older than the
# first version of Microsoft's list. NOT SAID, the switch did not say it by LLDP: read it on the switch itself.
# What was not said is never OK. Nothing here reaches a switch: the rows come from what task 13.5 heard.

# One check of one port as a row.
function New-SwitchCheckRow {
    param($Neighbour, [string]$Setting, [string]$Wanted, [string]$Says, [string]$Check)
    $switch = "$(Get-CablesShort -Text "$($Neighbour.Device)"), its port $($Neighbour.DevicePort)"
    return [pscustomobject]@{ Port = "$($Neighbour.Port)"; Switch = $switch; Setting = $Setting; Wanted = $Wanted; 'The switch says' = $Says; Check = $Check }
}

# The largest frame of the port.
function Get-SwitchFrameRow {
    param($Neighbour, $Plan)
    $row = @{ Neighbour = $Neighbour; Setting = 'Largest frame'; Wanted = "$($Plan.FrameSize) or more" }
    if ([int]$Neighbour.FrameSize -le 0) { return (New-SwitchCheckRow @row -Says 'nothing' -Check 'NOT SAID') }
    $check = 'OK'
    if ([int]$Neighbour.FrameSize -lt [int]$Plan.FrameSize) { $check = 'NOT AS STORAGE NEEDS' }
    return (New-SwitchCheckRow @row -Says "$([int]$Neighbour.FrameSize)" -Check $check)
}

# Priority flow control: on for the priority of the storage, and for that one only.
function Get-SwitchPfcRow {
    param($Neighbour, $Plan)
    $storage = [int]$Plan.Storage.Priority
    $row = @{ Neighbour = $Neighbour; Setting = 'Priority flow control'; Wanted = "on, for priority $storage only" }
    if ($null -eq $Neighbour.Pfc) { return (New-SwitchCheckRow @row -Says 'nothing' -Check 'NOT SAID') }
    $on = @($Neighbour.Pfc | ForEach-Object { [int]$_ })
    if ($on.Count -eq 0) { return (New-SwitchCheckRow @row -Says 'on for no priority' -Check 'NOT AS STORAGE NEEDS') }
    $check = 'OK'
    if ($on.Count -gt 1) { $check = 'LOOK' }
    if ($on -notcontains $storage) { $check = 'NOT AS STORAGE NEEDS' }
    return (New-SwitchCheckRow @row -Says "on for priority $($on -join ', ')" -Check $check)
}

# The other priorities that a switch puts into the class of one priority: they have one share between them.
function Get-SwitchClassMates {
    param($Shares, [int]$Priority)
    $class = $Shares.Classes[$Priority]
    return @(0..7 | Where-Object { $_ -ne $Priority -and $Shares.Classes[$_] -eq $class })
}

# What a person must weigh in the shares of a port, in words, or '': the heartbeat of the cluster in a class with
# other traffic; a class of the storage or of the heartbeat that is not served by its share (strictly first, or in
# a way of the maker's own): such a class has no share of its own to hold against the policy; and other traffic
# that is served strictly first, before every share, also the share of the storage.
function Get-SwitchSharesDoubt {
    param($Shares, [int]$Storage, [int]$Beat)
    $doubt = @()
    $mates = @(Get-SwitchClassMates -Shares $Shares -Priority $Beat)
    if ($mates.Count -gt 0) { $doubt += "priority $Beat shares its class with priority $($mates -join ', ')" }
    $first = @($Storage, $Beat | Where-Object { @($Shares.Strict) -contains $_ })
    if ($first.Count -gt 0) { $doubt += "served strictly first: priority $($first -join ', ')" }
    $own = @($Storage, $Beat | Where-Object { @($Shares.Other) -contains $_ })
    if ($own.Count -gt 0) { $doubt += "not served by its share: priority $($own -join ', ')" }
    $ahead = @(@($Shares.Strict) | Where-Object { $_ -ne $Storage -and $_ -ne $Beat } | Sort-Object)
    if ($ahead.Count -gt 0) { $doubt += "served before every share: priority $($ahead -join ', ')" }
    return ($doubt -join '; ')
}

# The shares of the port: the storage has a class of its own with the share that Microsoft's policy asks, and the
# heartbeat of the cluster has its share in another class. A share that the storage has only together with other
# traffic is not its share: a switch on which nothing is set gives all traffic one class with all of the port.
function Get-SwitchSharesRow {
    param($Neighbour, $Plan)
    $storage = [int]$Plan.Storage.Priority
    $beat = [int]$Plan.Cluster.Priority
    $need = Get-SwitchClusterShare -Plan $Plan -Speed "$($Neighbour.Speed)"
    $wanted = "priority $storage alone in its class, $([int]$Plan.Storage.Share) percent or more; priority $beat in a class of its own, $need percent or more"
    $row = @{ Neighbour = $Neighbour; Setting = 'Shares of the port (ETS)'; Wanted = $wanted }
    $unsaid = 'nothing'
    if ($Neighbour.Ets) { $unsaid = 'that it shares the port, but not how' }
    if ($null -eq $Neighbour.Shares) { return (New-SwitchCheckRow @row -Says $unsaid -Check 'NOT SAID') }
    $has = @([int]$Neighbour.Shares[$storage], [int]$Neighbour.Shares[$beat])
    $says = "priority $($storage): $($has[0]) percent; priority $($beat): $($has[1]) percent"
    $mates = @(Get-SwitchClassMates -Shares $Neighbour.Shares -Priority $storage)
    $shared = "$says; priority $storage shares its class with priority $($mates -join ', ')"
    if ($mates.Count -gt 0) { return (New-SwitchCheckRow @row -Says $shared -Check 'NOT AS STORAGE NEEDS') }
    $doubt = Get-SwitchSharesDoubt -Shares $Neighbour.Shares -Storage $storage -Beat $beat
    if ($doubt) { return (New-SwitchCheckRow @row -Says "$says; $doubt" -Check 'LOOK') }
    $check = 'NOT AS STORAGE NEEDS'
    if ($has[0] -ge [int]$Plan.Storage.Share -and $has[1] -ge $need) { $check = 'OK' }
    return (New-SwitchCheckRow @row -Says $says -Check $check)
}

# The storage VLANs that more than one switch names on the ports of this server: each belongs on one switch only.
# A switch is known by its chassis id and its name together.
function Get-SwitchVlansTwice {
    param([object[]]$Neighbours, [int[]]$Vlans)
    return @($Vlans | Where-Object {
            $vlan = $_
            $who = @($Neighbours | Where-Object { @($_.Vlans) -contains $vlan } | ForEach-Object { "$($_.Chassis)|$($_.Device)" } | Sort-Object -Unique)
            $who.Count -gt 1
        })
}

# The storage VLAN: the switch names one of the two on the port, and not both. A switch must name 10 VLANs at
# least, and may stop there: with 10 or more named and none of them a storage VLAN, the list may be cut short, and
# the row is for a person to weigh. So is a storage VLAN that another switch names too ($Twice): each storage
# VLAN belongs on one switch only.
function Get-SwitchVlanRow {
    param($Neighbour, [int[]]$Vlans, [int[]]$Twice = @())
    $row = @{ Neighbour = $Neighbour; Setting = 'Storage VLAN'; Wanted = "VLAN $($Vlans[0]) or VLAN $($Vlans[1]): one of them, tagged" }
    $named = @($Neighbour.Vlans | ForEach-Object { [int]$_ })
    if ($named.Count -eq 0) { return (New-SwitchCheckRow @row -Says 'no VLAN by name' -Check 'NOT SAID') }
    $here = @($Vlans | Where-Object { $named -contains $_ })
    $says = "it names $($named.Count) VLAN(s): $(Get-FirewallFew -Items @($named | ForEach-Object { "$_" }) -Show 8)"
    $check = 'OK'
    if ($here.Count -gt 1) { $check = 'LOOK' }
    if ($here.Count -eq 0) { $check = 'NOT AS STORAGE NEEDS' }
    if ($here.Count -eq 0 -and $named.Count -ge 10) { $check = 'LOOK' }
    $both = @($here | Where-Object { $Twice -contains $_ })
    $too = "$says; another switch names VLAN $($both -join ', ') too"
    if ($both.Count -gt 0 -and $check -eq 'OK') { return (New-SwitchCheckRow @row -Says $too -Check 'LOOK') }
    return (New-SwitchCheckRow @row -Says $says -Check $check)
}

# The VLAN of untagged frames: never a storage VLAN, which the servers send tagged.
function Get-SwitchUntaggedRow {
    param($Neighbour, [int[]]$Vlans)
    $row = @{ Neighbour = $Neighbour; Setting = 'VLAN of untagged frames'; Wanted = 'a VLAN that is not a storage VLAN' }
    if ([int]$Neighbour.Vlan -le 0) { return (New-SwitchCheckRow @row -Says 'nothing' -Check 'NOT SAID') }
    $check = 'OK'
    if ($Vlans -contains [int]$Neighbour.Vlan) { $check = 'NOT AS STORAGE NEEDS' }
    return (New-SwitchCheckRow @row -Says "VLAN $([int]$Neighbour.Vlan)" -Check $check)
}

# The switch itself: what it says it is. It reads OK only when it names SmartFabric OS10 with a version, after the
# word "version", that is not older than the first one of Microsoft's list, and a model of that list. Anything
# else, also a version that cannot be read, is for a person to compare with the list: text from a switch never
# stops the task.
function Get-SwitchSystemRow {
    param($Neighbour, $Plan)
    $listed = @($Plan.Dell | Where-Object { "$($_.System)" -eq 'SmartFabric OS10' })
    $first = "$($listed[0].From)"
    $row = @{ Neighbour = $Neighbour; Setting = 'The switch'; Wanted = "of Microsoft's list; of Dell: SmartFabric OS10 $first or later, or SONiC by its model" }
    $about = "$($Neighbour.About)".Trim()
    if (-not $about) { return (New-SwitchCheckRow @row -Says 'nothing' -Check 'NOT SAID') }
    $says = Get-CablesShort -Text ($about -replace '\s+', ' ') -Max 70
    $version = $null
    $isOs10 = ($about -match 'OS10' -and $about -match 'Version:?\s*(10\.\d+\.\d+)' -and [version]::TryParse($Matches[1], [ref]$version))
    $model = @($listed | Where-Object { $about -match "(?<![A-Za-z0-9])(?:$($_.Pattern))" }).Count -gt 0
    if (-not ($isOs10 -and $model)) { return (New-SwitchCheckRow @row -Says $says -Check 'LOOK') }
    $check = 'OK'
    if ($version -lt [version]$first) { $check = 'OLDER THAN THE LIST' }
    return (New-SwitchCheckRow @row -Says $says -Check $check)
}

# Every row: for each port that heard a switch, the switch itself and its VLAN of untagged frames, and, unless the
# plan says that the storage goes over cables between the servers, the four settings of the storage.
function Get-SwitchPortRows {
    param($File, [object[]]$Neighbours)
    $plan = Get-ChapterTwoSwitchPlan
    $heard = @($Neighbours | Where-Object { $_ -and $_.Heard -and $_.IsSwitch })
    $none = [ordered]@{ Port = '-'; Switch = 'no port heard a switch in this run'; Setting = '-'; Wanted = '-'; 'The switch says' = '-'; Check = 'NOT SAID' }
    if ($heard.Count -eq 0) { return @([pscustomobject]$none) }
    $vlans = Get-SwitchVlans -File $File -Plan $plan
    $storage = Test-SwitchCarriesStorage -File $File
    $twice = @(Get-SwitchVlansTwice -Neighbours $heard -Vlans $vlans)
    foreach ($n in $heard) {
        Get-SwitchSystemRow -Neighbour $n -Plan $plan
        Get-SwitchUntaggedRow -Neighbour $n -Vlans $vlans
        if (-not $storage) { continue }
        Get-SwitchFrameRow -Neighbour $n -Plan $plan
        Get-SwitchPfcRow -Neighbour $n -Plan $plan
        Get-SwitchSharesRow -Neighbour $n -Plan $plan
        Get-SwitchVlanRow -Neighbour $n -Vlans $vlans -Twice $twice
    }
}

# The line of the page for the rows: OK when every row reads OK, else NOT CHECKED with how many do not, so that the
# page never reads ready above a row that does not. It is a line of the report only: the row of task 13.5 is
# judged by its own lines, and the switch stays a part that nothing waits for.
function Get-SwitchPortsLine {
    param([object[]]$Rows)
    $text = 'Every setting of every port that heard a switch is as Azure Local needs'
    $open = @($Rows | Where-Object { "$($_.Check)" -ne 'OK' })
    $all = "$($Rows.Count) of $($Rows.Count) row(s) read OK"
    if ($Rows.Count -gt 0 -and $open.Count -eq 0) { return (New-ChapterTwoLine -Id 'N-5' -Text $text -Result 'OK' -Found $all) }
    $do = 'Weigh each row of the table: NOT AS STORAGE NEEDS is a fault on a port of the storage network only. Read on the switch what it did not say.'
    return (New-ChapterTwoLine -Id 'N-5' -Text $text -Result 'NOT CHECKED' -Found "$($open.Count) of $($Rows.Count) row(s) do not read OK" -Do $do)
}

# What the page says above the rows.
function Get-SwitchPortNote {
    $note = 'One row for each setting of each port that heard a switch. OK: the switch says what the setting asks. NOT AS STORAGE NEEDS: it says '
    $note += 'something else, which is a fault on a port of the storage network and none on a port for management or VMs. LOOK: it says more than '
    $note += 'the setting asks, or something for a person to weigh. NOT SAID: the switch did not say it by LLDP; read it on the switch itself.'
    return $note
}

# Keeps the two parts of the switch report for task 13.6: the settings for this plan, and the rows of the ports
# with their line. It says in one line what the report will hold; the table itself is in the page, not on the
# console. The parts of an earlier read of the same run are dropped first. Whatever a switch sent, the task does
# not fail here: parts that cannot be made are said, and the page then holds what the ports heard only.
function Add-SwitchReportParts {
    param($Ctx, $File, [object[]]$Neighbours)
    foreach ($key in 'optimum', 'ports') { if ($Ctx.Report) { $Ctx.Report.Remove($key) } }
    try {
        $rows = @(Get-SwitchPortRows -File $File -Neighbours $Neighbours)
        $settings = @(Get-SwitchOptimumRows -File $File)
        $first = @{ Key = 'optimum'; Title = 'What the switch must be set to for Azure Local'; Rows = $settings; Note = (Get-SwitchOptimumNote -File $File) }
        $second = @{ Key = 'ports'; Title = 'What each port heard from its switch, against these settings'; Rows = $rows; Note = (Get-SwitchPortNote) }
        $second.Lines = @(Get-SwitchPortsLine -Rows $rows)
    }
    catch {
        $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
        Write-Line 'WARN' "The settings and rows of the switch report could not be made ($why): the page holds what the ports heard."
        return
    }
    Add-ServerReportPart -Ctx $Ctx @first
    Add-ServerReportPart -Ctx $Ctx @second
    $open = @($rows | Where-Object { "$($_.Check)" -ne 'OK' }).Count
    Write-Line 'INFO' "Switch report: $($settings.Count) setting(s) for Azure Local, $($rows.Count) row(s) of the ports against them, $open not OK."
}
