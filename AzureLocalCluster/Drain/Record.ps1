# The record of a pause, and what step 24.1 shows. The record is the file HyperV-Node.drain.json next to the script:
# which node of which cluster this wizard paused, when, and every VM and role that was on it. "Resume" brings home
# what the record names; a node that somebody else paused has no record, and the wizard does not resume it. The
# file holds no password.

# The file of the record.
function Get-ChapterTwoDrainRecordPath {
    return (Get-OutputPath 'HyperV-Node.drain.json')
}

# The record as it stands: @{ Cluster; Node; RecordedAt; PausedAt; ResumedAt; InPlacement; Vms; Roles }, or $null
# when there is none or it cannot be read as what this wizard wrote. A newer PowerShell hands a time on as a date:
# it is turned back into the text that was written.
function Read-ChapterTwoDrainRecord {
    $path = Get-ChapterTwoDrainRecordPath
    if (-not [System.IO.File]::Exists($path)) { return $null }
    try { $file = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json -ErrorAction Stop } catch { return $null }
    if (-not "$($file.node)" -or -not "$($file.cluster)") { return $null }
    $time = { param($value) if ($value -is [DateTime]) { return $value.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }; return "$value" }
    $vms = @()
    foreach ($vm in @($file.vms | Where-Object { $_ })) {
        $vms += @{ Name = "$($vm.name)"; Id = "$($vm.id)"; State = "$($vm.state)"; MemoryGB = [double]$vm.memoryGB }
    }
    $roles = @($file.roles | Where-Object { $_ } | ForEach-Object { @{ Name = "$($_.name)"; Kind = "$($_.kind)" } })
    return @{ Cluster = "$($file.cluster)"; Node = "$($file.node)"; RecordedAt = (& $time $file.recordedAt); PausedAt = (& $time $file.pausedAt)
        ResumedAt = (& $time $file.resumedAt); InPlacement = [bool]$file.inPlacement; Vms = $vms; Roles = $roles }
}

# Writes the record. The new text is whole before the file is put in its place.
function Save-ChapterTwoDrainRecord {
    param($Record)
    $vms = @($Record.Vms | ForEach-Object { [ordered]@{ name = "$($_.Name)"; id = "$($_.Id)"; state = "$($_.State)"; memoryGB = [double]$_.MemoryGB } })
    $roles = @($Record.Roles | ForEach-Object { [ordered]@{ name = "$($_.Name)"; kind = "$($_.Kind)" } })
    $note = 'The node of a cluster that this wizard paused, with every VM and role that was on it. Entry 24 writes it. No password is in it.'
    $text = [ordered]@{ _note = $note; cluster = "$($Record.Cluster)"; node = "$($Record.Node)"; recordedAt = "$($Record.RecordedAt)"
        pausedAt = "$($Record.PausedAt)"; resumedAt = "$($Record.ResumedAt)"; inPlacement = [bool]$Record.InPlacement; vms = $vms; roles = $roles }
    $path = Get-ChapterTwoDrainRecordPath
    [System.IO.File]::WriteAllText("$path.new", ($text | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))
    [System.IO.File]::Copy("$path.new", $path, $true)
    [System.IO.File]::Delete("$path.new")
}

# The time of now, as the record keeps it.
function Get-ChapterTwoDrainNow {
    return [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
}

# The roles that a node owns and that a drain moves, from what the cluster says: every role but the place where
# the cluster keeps storage that nobody uses, which always has an owner.
function Get-DrainRolesOf {
    param($Cluster, [string]$Node)
    return @($Cluster.Roles | Where-Object { "$($_.Owner)" -eq $Node -and "$($_.Kind)" -ne 'AvailableStorage' })
}

# The roles of a node that are no VM: the services of the cluster and of the system.
function Get-DrainServicesOf {
    param($Cluster, [string]$Node)
    return @(Get-DrainRolesOf -Cluster $Cluster -Node $Node | Where-Object { "$($_.Kind)" -ne 'VirtualMachine' })
}

# One row of a table: what was read, and its value.
function Get-DrainRow {
    param([string]$Read, [string]$Value)
    return [pscustomobject]@{ Read = $Read; Value = $Value }
}

# The rows of the nodes: each with its state, its memory and its VMs, or why it could not be read.
function Get-DrainNodeRows {
    param($Drain)
    foreach ($node in @($Drain.Cluster.Nodes)) {
        $facts = Get-DrainNodeFacts -Drain $Drain -Name "$($node.Name)"
        $text = "$("$($node.State)".ToLower())"
        if ($facts) {
            $sum = [math]::Round((@($facts.Vms | ForEach-Object { [double]$_.MemoryGB }) | Measure-Object -Sum).Sum, 1)
            $text += "; $($facts.TotalGB) GB of memory, $($facts.FreeGB) GB free; $(@($facts.Vms).Count) VM(s) with $sum GB"
        }
        if ($Drain.Problems["$($node.Name)"]) { $text += "; not read: $($Drain.Problems["$($node.Name)"])" }
        Get-DrainRow -Read "Node $($node.Name)" -Value $text
    }
}

# The table of step 24.1: the cluster, its nodes, its witness, and what is on the node that is paused.
function Get-DrainRows {
    param($Drain)
    Get-DrainRow -Read 'Cluster' -Value "$($Drain.Cluster.Name), read through its node $($Drain.Via)"
    Get-DrainNodeRows -Drain $Drain
    $witness = 'none'
    if ("$($Drain.Cluster.Witness.Kind)") { $witness = "$($Drain.Cluster.Witness.Kind), $("$($Drain.Cluster.Witness.State)".ToLower())" }
    Get-DrainRow -Read 'Witness' -Value $witness
    Get-DrainRow -Read 'To pause' -Value "$($Drain.Node)"
    $mine = Get-DrainNodeFacts -Drain $Drain -Name "$($Drain.Node)"
    foreach ($vm in @($mine.Vms)) { Get-DrainRow -Read 'VM on it' -Value "$($vm.Name): $("$($vm.State)".ToLower()), $($vm.MemoryGB) GB" }
    foreach ($role in @(Get-DrainServicesOf -Cluster $Drain.Cluster -Node "$($Drain.Node)")) { Get-DrainRow -Read 'Role on it' -Value "$($role.Name)" }
    $placement = 'this cluster has no VM placement of Azure Local'
    if ($Drain.Placement.Known) { $placement = "the VM placement of Azure Local holds $(@($Drain.Placement.Nodes) -join ', ')" }
    if ($Drain.Problems['placement']) { $placement = "the VM placement was not read: $($Drain.Problems['placement'])" }
    Get-DrainRow -Read 'VM placement' -Value $placement
}
