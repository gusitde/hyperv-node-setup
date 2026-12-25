# Step 5, flow K: remove the old disk files that earlier moves by copy kept at their source. Every
# entry of the record that names kept files is listed with its files and their size. The files of a
# VM are offered only when the wizard can vouch for their removal: they can be looked at, the VM is
# at the other side now and nowhere else, and no VM of the source side uses one of them (for files
# on the cluster: every node could be asked). Each VM is asked on its own with the typed word yes,
# and only the files that the record names are removed.

# Every disk file that a VM of one side uses now (its disks, those of its checkpoints, and the disks
# they stand on), in lower case: the VMs of this server, or those of every usable node ($OnCluster; a
# file on a cluster volume is reached from every node). An error of the read goes to the caller, and
# so does a role of the cluster whose VM none of its nodes shows: nobody sees which files it uses. A cluster without a node
# that can be asked is an error too: nobody was asked. $By, a table, takes the name of a VM for each path.
function Get-MoveKeptUsed {
    param($Run, [bool]$OnCluster, [hashtable]$By = @{})
    $computers = @('')
    if ($OnCluster) { $computers = @($Run.Nodes | Where-Object { $_ } | ForEach-Object { "$($_.Fqdn)" }) }
    if ($computers.Count -eq 0) { throw 'no node of the cluster can be asked' }
    $used = @()
    $ids = @()
    foreach ($fqdn in $computers) {
        $remote = @{}
        if ($fqdn) { $remote['ComputerName'] = $fqdn }
        foreach ($vm in @(Get-VM @remote -ErrorAction Stop)) {
            $ids += "$($vm.VMId)"
            $paths = @(Get-MoveUsedFiles -Vm $vm -Fqdn $fqdn | ForEach-Object { "$($_.Path)"; @($_.Parents) } | Where-Object { $_ })
            foreach ($path in $paths) { $By["$path".ToLowerInvariant()] = "$($vm.Name)" }
            $used += $paths
        }
    }
    if ($OnCluster) { Assert-MoveNoneHidden -Run $Run -Seen $ids }
    return @($used | ForEach-Object { "$_".ToLowerInvariant() })
}

# Throws when the cluster has a role whose VM none of its nodes shows ($Seen: the ids of the VMs that they showed).
function Assert-MoveNoneHidden {
    param($Run, [string[]]$Seen)
    $roles = @(Get-ClusterHiddenVMs -Cluster "$($Run.ClusterAddress)" -Seen $Seen | ForEach-Object { "'$($_.Role)'" })
    if ($roles.Count -eq 0) { return }
    throw ("$($Run.Cluster) has $($roles.Count) role(s) whose VM none of its nodes shows: $($roles -join ', '). A role that is stopped hides its VM: " +
        'start it, or look at its disks yourself')
}

# The disk files that the VMs of one side use now: @{ Paths; By; Why }, By is the name of a VM for each path, Why says that they could not be read. The read
# asks for every disk of every VM of the side, which takes some seconds: a list reads each side once ($Seen, a table
# that its rows share, keeps the answer). Without $Seen it is read now: a removal goes by a read of its own.
function Get-MoveKeptUsedNow {
    param($Run, [bool]$OnCluster, $Seen)
    $side = "cluster: $OnCluster"
    if ($null -ne $Seen -and $Seen.ContainsKey($side)) { return $Seen[$side] }
    $out = @{ Paths = @(); By = @{}; Why = '' }
    try { $out.Paths = @(Get-MoveKeptUsed -Run $Run -OnCluster $OnCluster -By $out.By) } catch { $out.Why = (Get-MoveErrorLine $_).TrimEnd('.') }
    if ($null -ne $Seen) { $Seen[$side] = $out }
    return $out
}

# Why the wizard cannot vouch for the removal of the kept files of a row, or '': where the VM is
# cannot be read, it is not at the other side alone (it was moved again, it is found nowhere, or it
# is on both sides), the files are on the cluster and step 5 does not use every node now (it never
# talks to such a node, so the VMs there cannot be asked), the disks of the VMs of the source side
# cannot be read, or one of those VMs uses a kept file now. $Seen: see Get-MoveKeptUsedNow.
function Get-MoveKeptWhy {
    param($Run, $Row, $Seen)
    $entry = $Row.Entry
    $name = "$($entry.vm)"
    $toHere = ("$($entry.way)" -in 'to this server', 'test back')
    $where = Find-MoveVM -Id "$($entry.id)" -Nodes $Run.Nodes
    if (@($where.Unread).Count -gt 0) { return "where $name is now could not be read ($(@($where.Unread) -join ', ') could not be asked)" }
    $places = @(Get-MovePlaces -Where $where)
    if ($places.Count -ne 1 -or [bool]$where.Here -ne $toHere) {
        return "$name is not at the other side alone now (it is $(Get-MoveWhereText -Where $where)): these files may be its only other copy"
    }
    $unasked = @($Run.Others | Where-Object { $_ } | ForEach-Object { "$($_.Name)" })
    if ($toHere -and $unasked.Count -gt 0) {
        return "the VMs on $($unasked -join ', ') could not be asked whether one of them uses these files (step 5 does not use every node of the cluster now)"
    }
    $used = Get-MoveKeptUsedNow -Run $Run -OnCluster $toHere -Seen $Seen
    if ($used.Why) { return "the disks of the VMs on the side of $($Row.Side) could not be read ($($used.Why))" }
    $busy = @($Row.Files | Where-Object { $used.Paths -contains "$($_.Path)".ToLowerInvariant() }) | Select-Object -First 1
    if ($busy) { return "a VM uses $($busy.Path) now: it is not an old file any more" }
    return ''
}

# Why the kept files of an entry are not even looked at: they are on a node that step 5 does not use now, or on a
# node of another cluster than the one that this run works with (Test-MoveFromHere): nothing is wrong with that node. A run with that
# other cluster offers them only while the VM is on this server: it does not find a VM that went on from here to a third system.
function Get-MoveKeptElsewhere {
    param($Run, $Entry)
    if (Test-MoveFromHere -Run $Run -Entry $Entry) { return "its old files are on $($Entry.from), and step 5 cannot use that node now" }
    return ("its old files are on $($Entry.from), a node of another cluster than $($Run.Cluster), which this run works with: to remove them, " +
        "choose step 5 again with the cluster of $($Entry.from) while $($Entry.vm) is still on this server. Once it has moved on, they are " +
        'removed there by hand')
}

# What the clean-up knows of one entry: @{ Entry; Fqdn; Side; Other; Files; Gone; Why }. $Seen: see Get-MoveKeptUsedNow.
#   Fqdn, Side   where its kept files are: '' and 'this server', or the full name of the node and its name
#   Other        the side the VM went to, for a sentence: 'the cluster' or 'this server'
#   Files        each kept file as it is now (Get-MoveKeptFile); empty when they were not looked at
#   Gone         no kept file is there any more: nothing is left to remove
#   Why          why its files are not offered ('' when they are)
function Get-MoveKeptRow {
    param($Run, $Entry, $Seen)
    $row = @{ Entry = $Entry; Fqdn = ''; Side = 'this server'; Other = 'the cluster'; Files = @(); Gone = $false; Why = '' }
    if ("$($Entry.way)" -in 'to this server', 'test back') {
        $row.Side = "$($Entry.from)"; $row.Other = 'this server'
        $node = @($Run.Nodes | Where-Object { $_ -and "$($_.Name)" -eq "$($Entry.from)" }) | Select-Object -First 1
        if (-not $node) { $row.Why = Get-MoveKeptElsewhere -Run $Run -Entry $Entry; return $row }
        $row.Fqdn = "$($node.Fqdn)"
    }
    $row.Files = @($Entry.kept | Where-Object { $_ } | ForEach-Object { Get-MoveKeptFile -Fqdn $row.Fqdn -Path "$_" })
    if (@($row.Files | Where-Object { $_.State -eq 'unread' }).Count -gt 0) { $row.Why = "its old files on $($row.Side) could not be looked at"; return $row }
    $row.Gone = (@($row.Files | Where-Object { $_.State -eq 'there' }).Count -eq 0)
    if (-not $row.Gone) { $row.Why = Get-MoveKeptWhy -Run $Run -Row $row -Seen $Seen }
    return $row
}

# One entry in the list of the clean-up: the move, each kept file with its size or what became of
# it, and a WARN line with the reason when its files are not offered. Files that nobody looked at get no size.
function Write-MoveKeptRow {
    param($Row)
    $entry = $Row.Entry
    $sum = [int64]0
    foreach ($file in @($Row.Files | Where-Object { $_.State -eq 'there' })) { $sum += [int64]$file.Bytes }
    $now = "$(Format-MoveFileSize $sum) there now"
    if (@($Row.Files | Where-Object { $_.State -ne 'unread' }).Count -eq 0) { $now = 'not looked at now' }
    Write-Line 'INFO' ("$($entry.vm), moved on $($entry.at) from $($entry.from) to $($entry.to): $(@($entry.kept).Count) old file(s) kept on " +
        "$($Row.Side), $now.")
    $words = @{ gone = 'not there any more'; unread = 'could not be looked at' }
    foreach ($path in @($entry.kept | Where-Object { $_ })) {
        $file = @($Row.Files | Where-Object { "$($_.Path)" -eq "$path" }) | Select-Object -First 1
        $is = 'not looked at'
        if ($file -and $file.State -eq 'there') { $is = Format-MoveFileSize $file.Bytes }
        elseif ($file) { $is = $words["$($file.State)"] }
        Write-Line 'INFO' "  $path ($is)"
    }
    if ($Row.Why) { Write-Line 'WARN' "The old files of $($entry.vm) are not offered: $($Row.Why). Nothing of them is removed." }
}

# The entry says that its kept files are gone, with the time, and the record is saved.
function Close-MoveKept {
    param($Run, $Entry)
    $Entry.keptGone = Get-TimeStamp
    $null = Save-MoveRecord -Record $Run.Record
}

# The work of a task K.n: looked at again right before the removal (the VM is still at the other side
# alone, and no VM uses a kept file), then each kept file that is there now is removed. Every file
# is looked at again here, not taken from the list of the page: when the task is tried again, a
# file that an earlier try removed is passed over. Only a path that the record names and
# Test-MoveKeptPath takes is removed. Throws, with nothing removed in this try, when the wizard
# cannot vouch for the removal now, or when a file cannot be looked at.
function Remove-MoveKeptFiles {
    param($Run, $Row)
    $why = Get-MoveKeptWhy -Run $Run -Row $Row
    if ($why) { throw "$why. Nothing was removed in this try." }
    $paths = @($Row.Entry.kept | Where-Object { $_ -and (Test-MoveKeptPath -Path "$_") })
    $now = @($paths | ForEach-Object { Get-MoveKeptFile -Fqdn $Row.Fqdn -Path "$_" })
    $blind = @($now | Where-Object { $_.State -eq 'unread' } | ForEach-Object { "$($_.Path)" })
    if ($blind.Count -gt 0) { throw "$($blind -join '; ') could not be looked at now. Nothing was removed in this try." }
    foreach ($file in @($now | Where-Object { $_.State -eq 'there' })) { Remove-Item -LiteralPath $file.Open -Force -ErrorAction Stop }
}

# Reads a task K.n back: every kept file of the entry is gone now. Then the entry says so with the
# time (Close-MoveKept). A file that is still there, or cannot be looked at, fails the task: the
# entry stays as it was, and the files are offered again.
function Test-MoveKeptGone {
    param($Run, $Row)
    $now = @($Row.Entry.kept | Where-Object { $_ } | ForEach-Object { Get-MoveKeptFile -Fqdn $Row.Fqdn -Path "$_" })
    $left = @($now | Where-Object { $_.State -ne 'gone' } | ForEach-Object { "$($_.Path)" })
    if ($left.Count -eq 0) { Close-MoveKept -Run $Run -Entry $Row.Entry }
    $good = "the old files of $($Row.Entry.vm) on $($Row.Side) are gone, and the record of the moves says so"
    return (New-StepCheck -Ok ($left.Count -eq 0) -Good $good -Bad "still there, or not to be looked at: $($left -join '; ')")
}

# Task K.n for one VM: its kept files are deleted after the typed word yes. A no leaves them. $Number
# counts the VMs that are offered (K.1, K.2, ...): the results table finds the row of a task by its
# id, so two VMs must never share one.
function New-MoveKeptStep {
    param($Row, [int]$Number = 1)
    $entry = $Row.Entry
    $name = "$($entry.vm)"
    $there = @($Row.Files | Where-Object { $_.State -eq 'there' })
    $step = @{ Id = "K.$Number"; Name = "Remove the old files: $name"; Changes = 'server'; Typed = $true; OnNo = 'skip'; OnFail = 'continue'
        Again = $true; Data = $Row }
    if ($Row.Fqdn) { $step.Changes = 'cluster' }
    $step.What = @("deletes the $($there.Count) old disk file(s) of $name on $($Row.Side) that the move of $($entry.at) kept:") +
        @($there | ForEach-Object { "$($_.Path) ($(Format-MoveFileSize $_.Bytes))" }) +
        @('Only these files are deleted: the record of the moves names them. Nothing else in their folders is touched.')
    $step.Why = @("$name is on $($Row.Other) now, with its copied files. These files are the second copy that the run kept at its source.")
    $step.Risk = @('It cannot be taken back: the files are deleted, not put into a recycle bin.',
        "Afterwards the copy on $($Row.Other) is the only copy of $name, apart from your backups.")
    $step.Command = @($there | ForEach-Object { "Remove-Item -LiteralPath $(ConvertTo-QuotedLiteral "$($_.Open)") -Force" }) -join '; '
    $step.Ask = "Delete the old disk files of $name on $($Row.Side)?"
    $step.Action = { param($c, $s) Remove-MoveKeptFiles -Run $c.Run -Row $s.Data }
    $step.Check = { param($c, $s) Test-MoveKeptGone -Run $c.Run -Row $s.Data }
    return (New-FlowStep @step)
}

# The list of the clean-up: each entry is read and written before the next one, so that the list grows while the
# servers answer. What the reads take time for is said before the first. Returns the rows.
function Read-MoveKeptRows {
    param($Run)
    Write-Section 'OLD FILES THAT EARLIER MOVES KEPT'
    $entries = @(Get-MoveKeptEntries -Record $Run.Record)
    Write-Line 'INFO' ("Reading, for each of $($entries.Count) move(s): its old files, where its VM is now, and whether a VM uses one of the files. " +
        'The disks of every VM are read once for that, which takes some time.')
    $seen = @{}
    foreach ($entry in $entries) {
        $row = Get-MoveKeptRow -Run $Run -Entry $entry -Seen $seen
        Write-MoveKeptRow -Row $row
        $row
    }
}

# Flow K. Returns the exit code: 3 when a removal failed, else 1 when the files of a VM were not
# offered, else 2 when a removal was declined, else 0. An entry whose files are all gone already
# gets its note without a question: nothing is left to remove.
function Invoke-MoveKept {
    param($Run)
    Write-Title $script:MoveKeepChoice
    $rows = @(Read-MoveKeptRows -Run $Run)
    foreach ($row in @($rows | Where-Object { $_.Gone })) {
        Write-Line 'INFO' "The old files of $($row.Entry.vm) are not there any more: the record of the moves says so now."
        Close-MoveKept -Run $Run -Entry $row.Entry
    }
    $held = @($rows | Where-Object { $_.Why }).Count
    $offer = @($rows | Where-Object { -not $_.Gone -and -not $_.Why })
    if ($offer.Count -eq 0) { Write-Line 'INFO' 'No old file can be removed now. Nothing was removed.'; return [int]($held -gt 0) }
    $steps = @()
    foreach ($row in $offer) { $steps += New-MoveKeptStep -Row $row -Number ($steps.Count + 1) }
    $flow = Invoke-FlowSteps -Title $script:MoveKeepChoice -Steps $steps -Ctx @{ Exit = $null; Run = $Run }
    $results = @($flow.Rows | ForEach-Object { "$($_.Result)" })
    if ($results -contains 'FAIL') { return 3 }
    if ($held -gt 0) { return 1 }
    if ($results -contains 'SKIP' -or $results -contains 'STOP') { return 2 }
    return 0
}
