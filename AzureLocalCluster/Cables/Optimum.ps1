# The switch report of task 13.6, for the people of the network: what a top-of-rack switch must be set to for
# Azure Local, with the values of this plan, and what each port of the server heard from its switch, held against
# those settings. The settings are Microsoft's (Cables/Switches.psd1 names the pages and the day they were read);
# the switches named are Dell's, of Microsoft's list. Nothing here signs in to a switch or changes one: the page
# names the settings, and a person sets them. The commands are the maker's: the page names Dell's guide and prints
# no command. A setting that a switch does not say by LLDP is NOT SAID, never OK.

# Microsoft's settings and its list of Dell switches, as copied into this kit.
function Get-ChapterTwoSwitchPlan {
    return (Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'Switches.psd1'))
}

# The two storage VLANs: those of the parameters, or the two that Azure Local uses when the parameters name none.
function Get-SwitchVlans {
    param($File, $Plan)
    $own = @($File.network.storageVlans | Where-Object { [int]$_ -gt 0 } | ForEach-Object { [int]$_ })
    if ($own.Count -ge 2) { return @($own[0], $own[1]) }
    return @([int]$Plan.Storage.Vlans[0], [int]$Plan.Storage.Vlans[1])
}

# True when a switch carries the storage of the cluster: only when the parameters say so. They say nothing about it
# for a cluster of one server, which has no storage between servers, and task 13.5 reads a plan that says nothing as
# storage on cables between the servers: the page reads it the same way, so that it never contradicts the task.
function Test-SwitchCarriesStorage {
    param($File)
    return [bool]$File.network.storageThroughSwitches
}

# The share of a port that the heartbeat of the cluster gets, by the speed of the port ("25 Gbps").
function Get-SwitchClusterShare {
    param($Plan, [string]$Speed)
    $fast = ($Speed -match '\A\s*(\d+(\.\d+)?)\s*Gbps' -and [double]$Matches[1] -ge [double]$Plan.Cluster.FastFrom)
    if ($fast) { return [int]$Plan.Cluster.ShareFast }
    return [int]$Plan.Cluster.ShareSlow
}

# One setting as a row of the page.
function New-SwitchSettingRow {
    param([string]$Setting, [string]$Value, [string]$From)
    return [pscustomobject]@{ Setting = $Setting; 'For this cluster' = $Value; From = $From }
}

# The settings that hold for every cluster: the switch itself, the rack, LLDP and the VLANs.
function Get-SwitchGeneralRows {
    param($Plan)
    $page = 'Microsoft: Physical network requirements'
    $dell = @($Plan.Dell | ForEach-Object { "$($_.Models) ($($_.System) $($_.From) or later)" }) -join '; '
    $lldp = 'On, on every port to a server. It says: the VLAN of the port, the names of at least 10 VLANs, link aggregation, the sharing '
    $lldp += 'of bandwidth (ETS: configuration and recommendation), priority flow control, and the largest frame.'
    $kind = "One that its maker tested for Azure Local. Of Dell, Microsoft lists: $dell."
    $carried = 'The VLANs of management and of the VMs, as your network plan says, on every port that carries them.'
    New-SwitchSettingRow -Setting 'The switch' -Value $kind -From "$page, read on $($Plan.Read)"
    New-SwitchSettingRow -Setting 'The rack' -Value 'Every server of the cluster in the same rack, on the same top-of-rack switches.' -From $page
    New-SwitchSettingRow -Setting 'LLDP (802.1AB)' -Value $lldp -From $page
    New-SwitchSettingRow -Setting 'VLANs (802.1Q)' -Value $carried -From $page
}

# The settings for storage through switches, with the VLANs of the plan.
function Get-SwitchStorageRows {
    param($Plan, [int[]]$Vlans)
    $design = 'Microsoft: reference design, storage through switches'
    $qos = 'Microsoft: reference for the QoS policy of the switch'
    $s = $Plan.Storage
    $c = $Plan.Cluster
    $tagged = "VLAN $($Vlans[0]) on the first switch only, VLAN $($Vlans[1]) on the second only: tagged, with no address on the switch, and never carried "
    $tagged += 'from one switch to the other.'
    $ports = 'Trunk. The storage VLAN of that switch is the only VLAN allowed. Untagged frames go to a VLAN that is used for nothing else. '
    $ports += 'An edge port for spanning tree.'
    $pfc = "On, for priority $($s.Priority) only: the storage is the one class that loses no frame. Set on the switch itself: Azure Local sets no DCBX on a "
    $pfc += 'server, so nothing is negotiated.'
    $ets = "Priority $($s.Priority), storage: at least $($s.Share) percent. Priority $($c.Priority), the heartbeat of the cluster: "
    $ets += "$($c.ShareFast) percent on a port of $($c.FastFrom) Gbps or more, $($c.ShareSlow) percent on a slower one. All else: the rest. "
    $ets += 'Rates for what comes in: none, or the same as these.'
    New-SwitchSettingRow -Setting 'Storage VLANs' -Value $tagged -From $design
    New-SwitchSettingRow -Setting 'Ports to the storage adapters' -Value $ports -From $design
    New-SwitchSettingRow -Setting 'Largest frame' -Value "$($Plan.FrameSize) bytes on the ports to the servers." -From $qos
    New-SwitchSettingRow -Setting 'Priority flow control (802.1Qbb)' -Value $pfc -From $qos
    New-SwitchSettingRow -Setting 'Shares of a port (ETS, 802.1Qaz)' -Value $ets -From $qos
    New-SwitchSettingRow -Setting 'Congestion notification (ECN)' -Value 'On, for the storage class.' -From $qos
}

# Every setting of the page for this plan. Without storage on the switch there is nothing to set for it.
function Get-SwitchOptimumRows {
    param($File)
    $plan = Get-ChapterTwoSwitchPlan
    $rows = @(Get-SwitchGeneralRows -Plan $plan)
    $none = 'No storage of this cluster goes through the switch: it carries none of it, and needs no setting for it.'
    if (Test-SwitchCarriesStorage -File $File) { $rows += @(Get-SwitchStorageRows -Plan $plan -Vlans (Get-SwitchVlans -File $File -Plan $plan)) }
    else { $rows += New-SwitchSettingRow -Setting 'Storage' -Value $none -From 'Microsoft: reference for the QoS policy of the switch' }
    $commands = 'This page names the settings, not the commands of a switch. For SmartFabric OS10 they are in Dell''s reference guide of switch '
    $commands += 'configurations for RoCE and iWARP, written for its systems for Azure Local. The wizard signs in to no switch and changes none for '
    $commands += 'this page; optional task 13.7 reads a Dell switch with OS10 itself, and sends lines of the storage ports only after its name is typed.'
    $rows += New-SwitchSettingRow -Setting 'The commands' -Value $commands -From 'Dell'
    return $rows
}

# What the page says above the settings: what the plan says about the storage.
function Get-SwitchOptimumNote {
    param($File)
    $plan = Get-ChapterTwoSwitchPlan
    $says = 'names no switch for the storage: it goes over cables between the servers, or the cluster has one server'
    if (Test-SwitchCarriesStorage -File $File) { $says = 'says: the storage goes through switches' }
    return "For the people of the network. The plan $says. Microsoft's pages were read on $($plan.Read): compare with the pages themselves before a deployment."
}
