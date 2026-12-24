# The record of a pause, and what task 11.1 shows. The record is the file HyperV-Node.drain.json next to the script:
# for each cluster, which of its nodes this wizard paused, when, and every VM and role that was on it. "Resume"
# brings home what the record names. A node that somebody else paused has a record only when step 11 took it as it
# was (paused already and empty): the record then says "found", and nothing to bring home. Each cluster has a record
# of its own: the pause of a node in one cluster never writes over the record of a node in another. The record of a
# node that still waits for its return into the VM placement is set aside when another node of its cluster is chosen:
# it is then kept under the name of the cluster, a slash and the name of the node. When the old cluster is gone its
# records get the time of that end: no node of it counts as paused from then on. The file holds no password.

# The file of the records.
function Get-ChapterTwoDrainRecordPath {
    return (Get-OutputPath 'HyperV-Node.drain.json')
}

# A time of the file as the text that was written: a newer PowerShell hands it on as a date.
function ConvertTo-DrainTime {
    param($Value)
    if ($Value -is [DateTime]) { return $Value.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
    return "$Value"
}

# One record of the file as the wizard uses it: @{ Cluster; Node; RecordedAt; PauseStartedAt; PausedAt; ResumeStartedAt;
# ResumedAt; PlacementPending; PlacementInAt; WaitEndedAt; ReturnOpen; TakenDownAt; InPlacement; Vms; Roles; Found }. Found: the
# node was paused already, by somebody else, when step 11 took it. ReturnOpen: the time of an earlier resume of this node whose
# return into the VM placement was still open when this record was written. TakenDownAt: when the cluster was closed as taken
# down (Close-DrainRecordsOf). The other stamps are written as each part runs (Drain/Standing.ps1).
function ConvertTo-DrainRecord {
    param([string]$Cluster, $Entry)
    $vms = @()
    foreach ($vm in @($Entry.vms | Where-Object { $_ })) {
        $vms += @{ Name = "$($vm.name)"; Id = "$($vm.id)"; State = "$($vm.state)"; MemoryGB = [double]$vm.memoryGB }
    }
    $roles = @($Entry.roles | Where-Object { $_ } | ForEach-Object { @{ Name = "$($_.name)"; Kind = "$($_.kind)" } })
    return @{ Cluster = $Cluster; Node = "$($Entry.node)"; RecordedAt = (ConvertTo-DrainTime $Entry.recordedAt)
        PauseStartedAt = (ConvertTo-DrainTime $Entry.pauseStartedAt); PausedAt = (ConvertTo-DrainTime $Entry.pausedAt)
        ResumeStartedAt = (ConvertTo-DrainTime $Entry.resumeStartedAt); ResumedAt = (ConvertTo-DrainTime $Entry.resumedAt)
        PlacementPending = [bool]$Entry.placementPending
        PlacementInAt = (ConvertTo-DrainTime $Entry.placementInAt); WaitEndedAt = (ConvertTo-DrainTime $Entry.waitEndedAt)
        ReturnOpen = (ConvertTo-DrainTime $Entry.returnOpen); TakenDownAt = (ConvertTo-DrainTime $Entry.takenDownAt)
        InPlacement = [bool]$Entry.inPlacement; Vms = $vms; Roles = $roles; Found = [bool]$Entry.found }
}

# True while the node of a record counts as paused: the time of its pause is noted, no resume is, and its cluster was not
# closed as taken down. Every task that asks which node this wizard holds paused asks here.
function Test-DrainRecordOpen {
    param($Record)
    return [bool]("$($Record.PausedAt)" -and -not "$($Record.ResumedAt)" -and -not "$($Record.TakenDownAt)")
}

# The text of the file, or '' when there is none. It is read while no other window writes it: half a text would say that no
# node is paused, and then task 14.7 would clear drives without asking the old cluster. A file that another program holds
# throws, with the words of Windows.
function Read-DrainText {
    $path = Get-ChapterTwoDrainRecordPath
    if (-not [System.IO.File]::Exists($path)) { return '' }
    return (Invoke-ChapterTwoAlone -Path $path { [System.IO.File]::ReadAllText($path) })
}

# Every record of the file, by the name of its cluster in upper case; empty when there is no file, or it cannot be
# read as what this wizard wrote.
function Read-ChapterTwoDrainRecords {
    $all = @{}
    $text = Read-DrainText
    if (-not $text) { return $all }
    try { $file = $text | ConvertFrom-Json -ErrorAction Stop } catch { return $all }
    if (-not $file.records) { return $all }
    foreach ($entry in @($file.records.PSObject.Properties)) {
        if ("$($entry.Value.node)") { $all["$($entry.Name)".ToUpperInvariant()] = ConvertTo-DrainRecord -Cluster "$($entry.Name)" -Entry $entry.Value }
    }
    return $all
}

# The record of one cluster, or $null when the wizard paused no node of it.
function Read-ChapterTwoDrainRecord {
    param([string]$Cluster)
    return (Read-ChapterTwoDrainRecords)["$Cluster".ToUpperInvariant()]
}

# The name under which the record of a node is set aside. No cluster has a slash in its name.
function Get-DrainAsideName {
    param([string]$Cluster, [string]$Node)
    return "$Cluster/$Node"
}

# Every record that the file holds for one cluster: its own first, then the ones that were set aside.
function Read-DrainRecordsOf {
    param([string]$Cluster)
    $all = Read-ChapterTwoDrainRecords
    $mine = "$Cluster".ToUpperInvariant()
    $keys = @($all.Keys | Where-Object { "$_" -eq $mine -or "$_".StartsWith("$mine/", [System.StringComparison]::Ordinal) } | Sort-Object)
    return @($keys | ForEach-Object { $all[$_] })
}

# Sets the record of another node aside while its return into the VM placement is still open: the record of the
# cluster is about to be written for the node that was chosen now.
function Save-DrainOpenReturn {
    param([string]$Cluster, [string]$Node)
    $old = Read-ChapterTwoDrainRecord -Cluster $Cluster
    if (-not $old -or -not (Get-DrainReturnTime -Record $old) -or "$($old.Node)" -eq $Node) { return }
    $old.Cluster = Get-DrainAsideName -Cluster $Cluster -Node "$($old.Node)"
    Save-ChapterTwoDrainRecord -Record $old
}

# One record as the file holds it.
function ConvertTo-DrainEntry {
    param($Record)
    $vms = @($Record.Vms | ForEach-Object { [ordered]@{ name = "$($_.Name)"; id = "$($_.Id)"; state = "$($_.State)"; memoryGB = [double]$_.MemoryGB } })
    $roles = @($Record.Roles | ForEach-Object { [ordered]@{ name = "$($_.Name)"; kind = "$($_.Kind)" } })
    return [ordered]@{ node = "$($Record.Node)"; recordedAt = "$($Record.RecordedAt)"; pauseStartedAt = "$($Record.PauseStartedAt)"
        pausedAt = "$($Record.PausedAt)"; resumeStartedAt = "$($Record.ResumeStartedAt)"; resumedAt = "$($Record.ResumedAt)"
        placementPending = [bool]$Record.PlacementPending
        placementInAt = "$($Record.PlacementInAt)"; waitEndedAt = "$($Record.WaitEndedAt)"; returnOpen = "$($Record.ReturnOpen)"
        takenDownAt = "$($Record.TakenDownAt)"; inPlacement = [bool]$Record.InPlacement; vms = $vms; roles = $roles; found = [bool]$Record.Found }
}

# Why the file of the records cannot be written, or '': a file that is there and cannot be read as what this wizard
# wrote is never written over. It may hold the record of a node that is paused in another cluster, and that record
# is the only way back for that node.
function Get-ChapterTwoDrainFileDoubt {
    $path = Get-ChapterTwoDrainRecordPath
    if (-not [System.IO.File]::Exists($path)) { return '' }
    $text = Read-DrainText
    try { $file = $text | ConvertFrom-Json -ErrorAction Stop } catch { $file = $null }
    if ($file -and $file.PSObject.Properties['records']) { return '' }
    $said = "$path cannot be read as the records of this wizard, and is not written over."
    return "$said Look at it, and move it aside when it holds no record that is still needed"
}

# Writes the record of one cluster next to the records of the others, while no other window writes the file: task 14.7 asks
# an old cluster only when its record is there.
function Save-ChapterTwoDrainRecord {
    param($Record)
    Invoke-ChapterTwoAlone -Path (Get-ChapterTwoDrainRecordPath) { Write-ChapterTwoDrainRecord -Record $Record }
}

# The write itself. The new text is whole before the file is put in its place. A file that cannot be read is not written
# over: the write throws.
function Write-ChapterTwoDrainRecord {
    param($Record)
    $doubt = Get-ChapterTwoDrainFileDoubt
    if ($doubt) { throw $doubt }
    $all = Read-ChapterTwoDrainRecords
    $all["$($Record.Cluster)".ToUpperInvariant()] = $Record
    $records = [ordered]@{}
    foreach ($key in @($all.Keys | Sort-Object)) { $records["$($all[$key].Cluster)"] = ConvertTo-DrainEntry -Record $all[$key] }
    $note = 'For each cluster, the node that this wizard paused (or found paused), with every VM and role that was on it. ' +
        'A name with a slash holds a node that waits for its return into the VM placement. Step 11 writes it; task 17.9 or the catch-up ' +
        'notes when the cluster is taken down. No password is in it.'
    $text = [ordered]@{ _note = $note; records = $records } | ConvertTo-Json -Depth 6
    $path = Get-ChapterTwoDrainRecordPath
    [System.IO.File]::WriteAllText("$path.new", $text, (New-Object System.Text.UTF8Encoding($false)))
    [System.IO.File]::Copy("$path.new", $path, $true)
    [System.IO.File]::Delete("$path.new")
}

# The time of now, as the record keeps it.
function Get-ChapterTwoDrainNow {
    return [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
}

# Closes every record that the file holds for a cluster that is taken down: its own and the ones that were set aside, also one whose
# node was resumed. Each gets the time of that end once: a second call changes nothing. Returns the nodes of the records that
# it closed now; none when there is nothing to close. Throws when the file cannot be read or written, or does not say it
# afterwards.
function Close-DrainRecordsOf {
    param([string]$Cluster)
    $doubt = Get-ChapterTwoDrainFileDoubt
    if ($doubt) { throw $doubt }
    return @(Invoke-ChapterTwoAlone -Path (Get-ChapterTwoDrainRecordPath) { Write-DrainRecordsEnd -Cluster $Cluster })
}

# The write itself, while no other window writes the file, and the read back. Returns the nodes of the records that it closed.
function Write-DrainRecordsEnd {
    param([string]$Cluster)
    foreach ($record in @(Read-DrainRecordsOf -Cluster $Cluster | Where-Object { -not "$($_.TakenDownAt)" })) {
        $record.TakenDownAt = Get-ChapterTwoDrainNow
        Save-ChapterTwoDrainRecord -Record $record
        "$($record.Node)"
    }
    $left = @(Read-DrainRecordsOf -Cluster $Cluster | Where-Object { -not "$($_.TakenDownAt)" })
    if ($left.Count -gt 0) { throw "the record of step 11 does not say that $Cluster is taken down after it was written" }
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

# The table of task 11.1: the cluster, its nodes, its witness, and what is on the node that is paused.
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
