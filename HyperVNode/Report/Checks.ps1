# The findings of the report's Checks tab. FAIL: it stops something. WARN: it needs a step or a
# decision first. PASS: it was checked and is fine. INFO: worth knowing.

# Adds one finding to the list of the Checks tab.
function Add-ReportCheck {
    param($Checks, $Level, $Area, $Title, $Detail, $Vms)
    $null = $Checks.Add([ordered]@{ level = $Level; area = $Area; title = $Title; detail = $Detail; vms = @($Vms) })
}

# The names of the cluster's VMs that carry one flag (Set-VMFit sets the flags).
function Get-ReportFlagNames {
    param($Data, $Flag)
    return @($Data.vms | Where-Object { $_.side -eq 'cluster' -and @("$($_.flags)" -split ',') -contains $Flag } | ForEach-Object { $_.name })
}

# Adds a finding for the VMs that carry one flag, when there are any. {0} in the title is their number.
function Add-ReportFlagCheck {
    param($Checks, $Data, [string]$Flag, [string]$Level, [string]$Area, [string]$Title, [string]$Detail)
    $names = @(Get-ReportFlagNames -Data $Data -Flag $Flag)
    if ($names.Count -eq 0) { return }
    Add-ReportCheck -Checks $Checks -Level $Level -Area $Area -Title ($Title -f $names.Count) -Detail $Detail -Vms $names
}

# The findings about what the scan covers: a cluster that could not be read, nodes that were left out.
function Add-ReportScopeChecks {
    param($Checks, $Data)
    if ($Data.cluster.error) {
        Add-ReportCheck -Checks $Checks -Level 'FAIL' -Area 'Scope' -Title 'The cluster could not be read' -Detail $Data.cluster.error -Vms @()
    }
    foreach ($n in @($Data.nodes | Where-Object { $_.state -eq 'Up' -and -not $_.scanned })) {
        $title = "The node $($n.name) could not be scanned: its VMs are missing from this report"
        Add-ReportCheck -Checks $Checks -Level 'WARN' -Area 'Scope' -Title $title -Detail "$($n.error)" -Vms @()
    }
    foreach ($n in @($Data.nodes | Where-Object { $_.state -ne 'Up' })) {
        $title = "The node $($n.name) is $($n.state): its VMs are missing from this report"
        Add-ReportCheck -Checks $Checks -Level 'WARN' -Area 'Scope' -Title $title -Detail 'Scan again when the node is up.' -Vms @()
    }
}

# The finding about the storage of the cluster, from which every move reads.
function Add-ReportSourceChecks {
    param($Checks, $Data)
    $st = $Data.cluster.storage
    $again = 'Read it again right before each move window.'
    if (-not ($st -and $st.known)) {
        $detail = "It is worth knowing before a move: a move reads every block of a VM from it. Look at it in the cluster's own tools."
        Add-ReportCheck -Checks $Checks -Level 'INFO' -Area 'Source' -Title "The health of the cluster's storage could not be read" -Detail $detail -Vms @()
        return
    }
    $level = 'PASS'
    $title = "The cluster's storage is healthy: $($st.virtualDisks) virtual disk(s), no storage job running"
    $detail = "Read from one node at the scan. $again"
    if ([int]$st.jobs -gt 0) {
        $level = 'WARN'
        $title = "The cluster runs $($st.jobs) storage job(s) (repair or rebalancing)"
        $detail = 'Wait until they end before VMs move: a move reads every block of a VM and competes with the repair.'
    }
    if (@($st.unhealthy).Count -gt 0) {
        $level = 'WARN'
        $title = "The cluster's storage is not healthy: $(@($st.unhealthy) -join ', ')"
        $detail = 'Let the cluster repair its volumes before VMs move: a move reads every block of a VM from them.'
    }
    Add-ReportCheck -Checks $Checks -Level $level -Area 'Source' -Title $title -Detail $detail -Vms @()
}

# The findings of the Checks tab: what blocks VMs, what needs a decision first, what is fine.
function Get-ReportChecks {
    param($Data)
    $checks = New-Object System.Collections.ArrayList
    if (-not $Data.cluster.name) {
        $detail = 'On the first page choose phase 2 to name the cluster, then phase 3 to scan it and phase 4 for this report.'
        Add-ReportCheck -Checks $checks -Level 'INFO' -Area 'Scope' -Title 'No cluster is linked: only this host was scanned' -Detail $detail -Vms @()
        return $checks.ToArray()
    }
    Add-ReportScopeChecks -Checks $checks -Data $Data
    Add-ReportSourceChecks -Checks $checks -Data $Data
    Add-ReportBlockerChecks -Checks $checks -Data $Data
    Add-ReportFitChecks -Checks $checks -Data $Data
    Add-ReportStepChecks -Checks $checks -Data $Data
    Add-ReportPathChecks -Checks $checks -Data $Data
    return $checks.ToArray()
}
