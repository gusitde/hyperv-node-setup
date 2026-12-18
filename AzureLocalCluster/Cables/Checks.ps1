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

# The shares of the port: the storage and the heartbeat of the cluster each get what Microsoft's policy asks. A class
# that the switch serves strictly first has no share of its own to hold against the policy: a person weighs it.
function Get-SwitchSharesRow {
    param($Neighbour, $Plan)
    $storage = [int]$Plan.Storage.Priority
    $beat = [int]$Plan.Cluster.Priority
    $need = Get-SwitchClusterShare -Plan $Plan -Speed "$($Neighbour.Speed)"
    $wanted = "priority $($storage): $([int]$Plan.Storage.Share) percent or more; priority $($beat): $need percent or more"
    $row = @{ Neighbour = $Neighbour; Setting = 'Shares of the port (ETS)'; Wanted = $wanted }
    $unsaid = 'nothing'
    if ($Neighbour.Ets) { $unsaid = 'that it shares the port, but not how' }
    if ($null -eq $Neighbour.Shares) { return (New-SwitchCheckRow @row -Says $unsaid -Check 'NOT SAID') }
    $has = @([int]$Neighbour.Shares[$storage], [int]$Neighbour.Shares[$beat])
    $first = @($storage, $beat | Where-Object { @($Neighbour.Shares.Strict) -contains $_ })
    $says = "priority $($storage): $($has[0]) percent; priority $($beat): $($has[1]) percent"
    if ($first.Count -gt 0) { return (New-SwitchCheckRow @row -Says "$says; served strictly first: priority $($first -join ', ')" -Check 'LOOK') }
    $check = 'NOT AS STORAGE NEEDS'
    if ($has[0] -ge [int]$Plan.Storage.Share -and $has[1] -ge $need) { $check = 'OK' }
    return (New-SwitchCheckRow @row -Says $says -Check $check)
}

# The storage VLAN: the switch names one of the two on the port, and not both. A switch must name 10 VLANs at
# least, and may stop there: with 10 or more named and none of them a storage VLAN, the list may be cut short, and
# the row is for a person to weigh.
function Get-SwitchVlanRow {
    param($Neighbour, [int[]]$Vlans)
    $row = @{ Neighbour = $Neighbour; Setting = 'Storage VLAN'; Wanted = "VLAN $($Vlans[0]) or VLAN $($Vlans[1]): one of them, tagged" }
    $named = @($Neighbour.Vlans | ForEach-Object { [int]$_ })
    if ($named.Count -eq 0) { return (New-SwitchCheckRow @row -Says 'no VLAN by name' -Check 'NOT SAID') }
    $here = @($Vlans | Where-Object { $named -contains $_ })
    $says = "it names $($named.Count) VLAN(s): $(Get-FirewallFew -Items @($named | ForEach-Object { "$_" }) -Show 8)"
    $check = 'OK'
    if ($here.Count -gt 1) { $check = 'LOOK' }
    if ($here.Count -eq 0) { $check = 'NOT AS STORAGE NEEDS' }
    if ($here.Count -eq 0 -and $named.Count -ge 10) { $check = 'LOOK' }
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

# The switch itself: what it says it is. A version of SmartFabric OS10 is held against the first one of Microsoft's
# list; anything else is for a person to compare with the list.
function Get-SwitchSystemRow {
    param($Neighbour, $Plan)
    $first = "$(@($Plan.Dell | Where-Object { "$($_.System)" -eq 'SmartFabric OS10' })[0].From)"
    $row = @{ Neighbour = $Neighbour; Setting = 'The switch'; Wanted = "of Microsoft's list; of Dell: SmartFabric OS10 $first or later, or SONiC by its model" }
    $about = "$($Neighbour.About)".Trim()
    if (-not $about) { return (New-SwitchCheckRow @row -Says 'nothing' -Check 'NOT SAID') }
    $says = Get-CablesShort -Text ($about -replace '\s+', ' ') -Max 70
    $isOs10 = ($about -match 'OS10' -and $about -match '(?<!\d)(10\.\d+\.\d+)')
    if (-not $isOs10) { return (New-SwitchCheckRow @row -Says $says -Check 'LOOK') }
    $check = 'OK'
    if ([version]$Matches[1] -lt [version]$first) { $check = 'OLDER THAN THE LIST' }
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
    foreach ($n in $heard) {
        Get-SwitchSystemRow -Neighbour $n -Plan $plan
        Get-SwitchUntaggedRow -Neighbour $n -Vlans $vlans
        if (-not $storage) { continue }
        Get-SwitchFrameRow -Neighbour $n -Plan $plan
        Get-SwitchPfcRow -Neighbour $n -Plan $plan
        Get-SwitchSharesRow -Neighbour $n -Plan $plan
        Get-SwitchVlanRow -Neighbour $n -Vlans $vlans
    }
}

# What the page says above the rows.
function Get-SwitchPortNote {
    $note = 'One row for each setting of each port that heard a switch. OK: the switch says what the setting asks. NOT AS STORAGE NEEDS: it says '
    $note += 'something else, which is a fault on a port of the storage network and none on a port for management or VMs. LOOK: it says more than '
    $note += 'the setting asks, or something for a person to weigh. NOT SAID: the switch did not say it by LLDP; read it on the switch itself.'
    return $note
}

# Keeps the two parts of the switch report for task 13.6: the settings for this plan, and the rows of the ports. It
# says in one line what the report will hold; the table itself is in the page, not on the console.
function Add-SwitchReportParts {
    param($Ctx, $File, [object[]]$Neighbours)
    $rows = @(Get-SwitchPortRows -File $File -Neighbours $Neighbours)
    $settings = @(Get-SwitchOptimumRows -File $File)
    $first = @{ Key = 'optimum'; Title = 'What the switch must be set to for Azure Local'; Rows = $settings; Note = (Get-SwitchOptimumNote -File $File) }
    $second = @{ Key = 'ports'; Title = 'What each port heard from its switch, against these settings'; Rows = $rows; Note = (Get-SwitchPortNote) }
    Add-ServerReportPart -Ctx $Ctx @first
    Add-ServerReportPart -Ctx $Ctx @second
    $open = @($rows | Where-Object { "$($_.Check)" -ne 'OK' }).Count
    Write-Line 'INFO' "Switch report: $($settings.Count) setting(s) for Azure Local, $($rows.Count) row(s) of the ports against them, $open not OK."
}
