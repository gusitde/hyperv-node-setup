# The lines of step 16, and the lists of its VMs. A line reads OK, MISSING or NOT CHECKED, as every line of chapter
# 2 does. The lines X-1 to X-9 say whether the two clusters and the place are fit for a move; then one line for
# each VM says whether it can move, with every reason against it. The reasons are those of the move engine of
# chapter 1 (Move/Blockers.ps1, Move/Critical.ps1), judged against the place on the cluster that takes the VMs: no
# rule is written twice. $Scan is what task 16.2 read (Across/ScanStep.ps1).

$script:AcrossTexts = [ordered]@{ 'X-1' = 'The cluster that the VMs leave answers, and it is an Azure Local system'
    'X-2' = 'The cluster that takes the VMs answers, and it is an Azure Local system'
    'X-3' = 'Every node of both clusters is up, read and reached on TCP 445, or known to be another server by now'
    'X-4' = 'The cluster commands are on this server'
    'X-5' = 'The place for the VMs was read: a node, and a workload volume that is online'
    'X-6' = 'The storage of the cluster that takes the VMs is healthy'
    'X-7' = 'The disks of the VMs that can move fit on the volume, all together'
    'X-8' = 'The memory of the running VMs that can move is free on the node, all together'
    'X-9' = 'Every VM in the care of the cluster that the VMs leave is in this list' }

# One line with its result.
function Get-AcrossLine {
    param([string]$Id, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $script:AcrossTexts[$Id] -Result $Result -Found $Found -Do $Do)
}

# X-1 and X-2: the cluster answers with a node that takes part, and every such node runs Azure Local.
function Get-AcrossSystemLine {
    param([string]$Id, $Cluster)
    $up = @(Get-AcrossUsable -Cluster $Cluster)
    $what = "$($Cluster.Name) with $(@($Cluster.Nodes).Count) node(s)"
    if ($up.Count -eq 0) {
        return (Get-AcrossLine -Id $Id -Result 'NOT CHECKED' -Found "${what}: no node of it could be read" -Do 'Line X-3 says why. Then run the scan again.')
    }
    $other = @(Get-AcrossOtherEditions -Cluster $Cluster)
    $do = 'This step moves VMs between two Azure Local systems. Between Windows Server and Azure Local, step 5 moves them.'
    if ($other.Count -gt 0) { return (Get-AcrossLine -Id $Id -Result 'MISSING' -Found "${what}: $($other -join '; ')" -Do $do) }
    return (Get-AcrossLine -Id $Id -Result 'OK' -Found "$what runs $($up[0].Facts.Os) (build $($up[0].Facts.Build))")
}

# X-3: every node of both clusters takes part. A node that does not is named with its reason; so is a node whose
# VMs could not be read. A node that is down and is a server of the other cluster by now, proven by its service tag, is
# said too, and leaves nothing open: no VM of this cluster is on it any more (Across/Names.ps1).
function Get-AcrossNodesLine {
    param($Scan)
    $out = @()
    $gone = @()
    foreach ($cluster in @($Scan.From, $Scan.To)) {
        $say = { "$(Get-AcrossOwn -Node $_) of $($cluster.Name): $($_.Why)" }
        $out += @($cluster.Nodes | Where-Object { "$($_.Why)" -and -not "$($_.Now)" } | ForEach-Object $say)
        $gone += @($cluster.Nodes | Where-Object { "$($_.Now)" } | ForEach-Object $say)
    }
    $out += @($Scan.Problems.Keys | Sort-Object | ForEach-Object { "${_}: $($Scan.Problems[$_])" })
    $all = @($Scan.From.Nodes).Count + @($Scan.To.Nodes).Count
    $good = "all $all nodes of $($Scan.From.Name) and $($Scan.To.Name)"
    if ($gone.Count -gt 0) { $good = "$($all - $gone.Count) of the $all nodes of $($Scan.From.Name) and $($Scan.To.Name); $($gone -join '; ')" }
    if ($out.Count -eq 0) { return (Get-AcrossLine -Id 'X-3' -Result 'OK' -Found $good) }
    $out += $gone
    $do = 'The VMs of a node that was not read are not in the list, and such a node takes no VM. Run the scan again when it answers.'
    return (Get-AcrossLine -Id 'X-3' -Result 'NOT CHECKED' -Found ($out -join '; ') -Do $do)
}

# X-4: the cluster commands (the Windows feature RSAT-Clustering-PowerShell) are on this server.
function Get-AcrossToolsLine {
    if (Test-ClusterTools) { return (Get-AcrossLine -Id 'X-4' -Result 'OK' -Found 'Get-ClusterGroup is found on this server') }
    return (Get-AcrossLine -Id 'X-4' -Result 'MISSING' -Found 'Get-ClusterGroup is not found on this server' -Do 'Task 16.1 installs them, after your yes.')
}

# X-5: the node and the volume, with the room there. What could not be read of the place is named.
function Get-AcrossPlaceLine {
    param($Scan)
    if (-not $Scan.Target) {
        return (Get-AcrossLine -Id 'X-5' -Result 'NOT CHECKED' -Found "it could not be read: $($Scan.PlaceWhy)" -Do 'Run the scan again.')
    }
    $t = $Scan.Target
    $what = "$($Scan.Node.Name) of $($Scan.To.Name), volume $($Scan.Volume.Path)"
    $stops = @($t.Stops | Where-Object { $_ })
    if ($stops.Count -gt 0) { return (Get-AcrossLine -Id 'X-5' -Result 'MISSING' -Found "${what}: $($stops -join '; ')" -Do 'Bring the volume online.') }
    $unread = @($t.Unread | Where-Object { $_ } | ForEach-Object { "$($_.What) ($($_.Why))" })
    if ($unread.Count -gt 0) {
        return (Get-AcrossLine -Id 'X-5' -Result 'NOT CHECKED' -Found "${what}; not read: $($unread -join '; ')" -Do 'Run the scan again.')
    }
    return (Get-AcrossLine -Id 'X-5' -Result 'OK' -Found "${what}: room for $(Format-GB $t.FreeGB), $(Format-GB $t.FreeMemoryGB) of memory free")
}

# X-6: no virtual disk of the cluster that takes the VMs is unhealthy. A storage job that runs is said, and stops
# nothing here.
function Get-AcrossHealthLine {
    param($Scan)
    $t = $Scan.Target
    if (-not $t) { return (Get-AcrossLine -Id 'X-6' -Result 'NOT CHECKED' -Found 'the place was not read' -Do 'Line X-5 says why.') }
    $why = @($t.Unread | Where-Object { $_ -and "$($_.What)" -like '*health*' } | ForEach-Object { "$($_.Why)" })
    if ($why.Count -gt 0) { return (Get-AcrossLine -Id 'X-6' -Result 'NOT CHECKED' -Found "it could not be read: $($why[0])" -Do 'Run the scan again.') }
    $sick = @($t.Unhealthy | Where-Object { $_ })
    $do = 'No VM is put on a cluster whose storage is not healthy: wait for its repair, then run the scan again.'
    if ($sick.Count -gt 0) { return (Get-AcrossLine -Id 'X-6' -Result 'MISSING' -Found "not healthy: $($sick -join ', ')" -Do $do) }
    return (Get-AcrossLine -Id 'X-6' -Result 'OK' -Found "every virtual disk is healthy; $([int]$t.Jobs) storage job(s) run")
}

# X-7 and X-8: the sum of what the VMs that can move need, held against what the place has free. Each VM is judged
# alone in its own line; these two lines say whether all of them fit together. $Blind: whose size is not in the sum, because nobody
# could read it: the ones that were read may still not fit, but no sum without it says that all of them do.
function Get-AcrossSumLine {
    param([string]$Id, [string]$What, $Need, $Free, [int]$Count, [string]$Blind = '')
    if ($null -eq $Free) { return (Get-AcrossLine -Id $Id -Result 'NOT CHECKED' -Found "the free $What of the place was not read" -Do 'Line X-5 says why.') }
    $found = "$Count VM(s) need $(Format-GB $Need); $(Format-GB $Free) are free"
    if ($Blind) { $found = "$found; $Blind, and it is not in this sum" }
    if ($Blind -and [double]$Need -le [double]$Free) { return (Get-AcrossLine -Id $Id -Result 'NOT CHECKED' -Found $found -Do 'Run the scan again.') }
    if ([double]$Need -le [double]$Free) { return (Get-AcrossLine -Id $Id -Result 'OK' -Found $found) }
    return (Get-AcrossLine -Id $Id -Result 'MISSING' -Found $found -Do "Not all of them fit together: move fewer, or make $What free there first.")
}

# X-9: no role of the cluster that the VMs leave hides its VM. A role that was stopped takes its VM out of Hyper-V: no node shows it, and
# whoever reads the list believes that nothing is left there. The VMs of a node that was not read are not in the list either: X-3 names
# that node, and its roles are not called hidden here. A role on a server that is one of the other cluster by now does hide its VM.
function Get-AcrossHiddenLine {
    param($Scan)
    $from = "$($Scan.From.Name)"
    if ("$($Scan.HiddenWhy)") {
        return (Get-AcrossLine -Id 'X-9' -Result 'NOT CHECKED' -Found "the roles of $from could not be read: $($Scan.HiddenWhy)" -Do 'Run the scan again.')
    }
    $dark = @($Scan.From.Nodes | Where-Object { "$($_.Why)" -and -not "$($_.Now)" } | ForEach-Object { "$($_.Name)" })
    $mute = @($dark + @($Scan.Problems.Keys) | Sort-Object -Unique)
    $also = ''
    if ($mute.Count -gt 0) { $also = "the VMs of $($mute -join ', ') are not in it (line X-3)" }
    $names = @($Scan.Hidden | Where-Object { $_ -and $mute -notcontains (Get-AcrossNameOf -Cluster $Scan.From -Own "$($_.Owner)") } |
            ForEach-Object { "$($_.Role) ($($_.State), on $($_.Owner))" })
    $again = 'Line X-3 says why. Then run the scan again.'
    if ($names.Count -eq 0 -and $also) { return (Get-AcrossLine -Id 'X-9' -Result 'NOT CHECKED' -Found $also -Do $again) }
    if ($names.Count -eq 0) { return (Get-AcrossLine -Id 'X-9' -Result 'OK' -Found "no role of $from hides its VM") }
    $do = 'A role that is stopped hides its VM from every list. Start the role in the cluster (its VM can be shut down afterwards), then run the scan again.'
    return (Get-AcrossLine -Id 'X-9' -Result 'MISSING' -Do $do -Found (
            @("$($names.Count) role(s) of $from hide their VM: $($names -join ', ')", $also | Where-Object { $_ }) -join '; '))
}

# The lines X-1 to X-9 of a scan.
function Get-AcrossLines {
    param($Scan)
    $can = @($Scan.List.Can | Where-Object { $_ })
    $running = @($can | Where-Object { $_.running })
    $disk = [double](($can | ForEach-Object { [double]$_.usedGB } | Measure-Object -Sum).Sum)
    $memory = [double](($running | ForEach-Object { [double]$_.memNeedGB } | Measure-Object -Sum).Sum)
    $free = @{ Disk = $null; Memory = $null }
    if ($Scan.Target) { $free.Disk = $Scan.Target.FreeGB; $free.Memory = $Scan.Target.FreeMemoryGB }
    return @((Get-AcrossSystemLine -Id 'X-1' -Cluster $Scan.From), (Get-AcrossSystemLine -Id 'X-2' -Cluster $Scan.To),
        (Get-AcrossNodesLine -Scan $Scan), (Get-AcrossToolsLine), (Get-AcrossPlaceLine -Scan $Scan), (Get-AcrossHealthLine -Scan $Scan),
        (Get-AcrossSumLine -Id 'X-7' -What 'room' -Need $disk -Free $free.Disk -Count $can.Count -Blind "$(Get-CatchUpUnsized -Rows $can)"),
        (Get-AcrossSumLine -Id 'X-8' -What 'memory' -Need $memory -Free $free.Memory -Count $running.Count), (Get-AcrossHiddenLine -Scan $Scan))
}

# The domain controllers of the domain, by the names that its directory gives them, read as step 10 reads them
# (Get-PlanControllerRead). A directory that cannot be read, or names none, is said in a WARN line: no VM of the
# list is then told as a domain controller.
function Read-AcrossControllers {
    $read = Get-PlanControllerRead
    if ("$($read.Why)") { Write-Line 'WARN' "The domain controllers of the domain are not known ($($read.Why)): no VM of the list is told as one." }
    return @($read.Names)
}

# The sentence for a VM that the directory names a domain controller (its name up to the first dot, as step 10
# tells one): a warning, not a stop. Seen on a real run: a domain controller could be marked with no word about it.
function Get-AcrossControllerWarn {
    param($Scan, $Row)
    if (-not (Test-PlanController -Name "$($Row.name)" -Controllers @($Scan.Controllers))) { return @() }
    return @('the directory names it a domain controller: move it alone, after the other VMs, and only while another domain ' +
        'controller of the domain runs')
}

# Everything that the list sees against the move of one VM to the place, as sentences: what the move engine
# holds against it there (the VM itself, the room, twins and names, its cards), a VM of its id or name on another
# node of that cluster, a disk that stands on another disk (a move by copy takes only disks that stand alone), that
# it is a domain controller, and what an earlier run that was cut off left of its move. The processors are not judged:
# the VM is shut down, copied and started again.
# The folder, the cluster role and the shut-down are judged when the VM is moved.
function Get-AcrossReasons {
    param($Scan, $Row)
    $found = @(Get-MoveBlockers -Row $Row -Target $Scan.Target -Where $null -FolderState '' -Cpu $null -Live 'yes')
    $found += @(Get-AcrossSideReasons -Side $Scan.Side -Row $Row)
    $found += @(Get-AcrossControllerWarn -Scan $Scan -Row $Row)
    $found += @(Get-AcrossLeftWarn -Scan $Scan -Row $Row)
    return @(@($found) + @(Get-MoveCopyParentBlockers -Row $Row) | Where-Object { $_ })
}

# The VMs of a scan sorted into the lists of a move: Can, Cannot (@{ Row; Why } with every reason, the critical
# ones first) and Warn (@{ Row; Why } for a VM of Can with a warning). $Open: id of a VM -> what an earlier run
# of this step left half done for it; such a VM is never offered for marking.
function Get-AcrossLists {
    param($Scan, [hashtable]$Open = @{})
    $out = @{ Can = @(); Cannot = @(); Warn = @() }
    foreach ($row in @($Scan.Rows | Where-Object { $_ })) {
        $left = "$($Open["$($row.id)"])"
        $why = @(@($left) + @(Get-AcrossReasons -Scan $Scan -Row $row) | Where-Object { $_ })
        Add-MoveListRow -Out $out -Row $row -Parts (Split-MoveReasons -Row $row -Target $Scan.Target -Open $left -All $why)
    }
    return $out
}

# What a VM that can be marked with a warning asks of whoever marks it: a domain controller moves alone and last, and
# what is left of a move that was cut off is looked at first.
function Get-AcrossWarnDo {
    param($Scan, $Row)
    if (@(Get-AcrossControllerWarn -Scan $Scan -Row $Row).Count -gt 0) {
        return 'It can be marked: move a domain controller alone, after the other VMs, while another one runs.'
    }
    if (@(Get-AcrossLeftWarn -Scan $Scan -Row $Row).Count -gt 0) {
        return 'It can be marked. Right before the VMs are marked, the step says what is left of that run, and what to do first.'
    }
    return 'It can be marked: the move settles it, or stops.'
}

# Whether a VM is a control plane VM of Azure Local itself, by the whole form of its name: a long hexadecimal id,
# "-control-plane-", a number and eight hexadecimal digits. Every Azure Local has one (its Arc resource bridge). The
# rule that keeps a VM from being moved (Test-PlatformVMName) is wider on purpose: it holds back what only looks like
# a VM of Azure Local or of AKS, and such a VM may be one of the customer's own.
function Test-AcrossOwnVm {
    param($Row)
    return ("$($Row.name)" -match '\A[0-9a-fA-F]{40,}-control-plane-[0-9]+-[0-9a-fA-F]{8}\z')
}

# The line of such a VM: it stays on its cluster, and nothing is to be set right for it. Seen on a real run: the page
# read "not ready" for this VM alone.
function Get-AcrossOwnLine {
    param($Scan, [string]$Id, $Row)
    return (New-ChapterTwoLine -Id $Id -Text "$($Row.name) on $($Row.computer) stays where it is" -Result 'OK' -Found (
            "it is a control plane VM of Azure Local itself (told by its name): it belongs to $($Scan.From.Name), and nobody moves it by hand"))
}

# What to do about a VM that cannot be marked: its reasons are set right. A VM that is held back for its name alone
# may be one of the customer's own: another name is enough then.
function Get-AcrossStopDo {
    param($Row)
    if (-not $Row.platform) { return 'Set it right, then run the scan again.' }
    return ('This step never moves a VM with such a name. When it is a VM of your own, give it another name in Hyper-V and run the scan again; ' +
        'when it belongs to Azure Local or to AKS, it stays with its cluster.')
}

# One line for each VM of the list, V-1 on: OK when nothing is held against its move, MISSING with every reason
# when a critical finding keeps it out of the list, NOT CHECKED with its warnings when it can be marked and the
# move settles them (the switch for a card is chosen then). A VM of Azure Local itself stays: Get-AcrossOwnLine.
function Get-AcrossVmLines {
    param($Scan)
    $lines = @()
    $n = 0
    foreach ($row in @($Scan.Rows | Where-Object { $_ })) {
        $n++
        if (Test-AcrossOwnVm -Row $row) { $lines += (Get-AcrossOwnLine -Scan $Scan -Id "V-$n" -Row $row); continue }
        $text = "$($row.name) on $($row.computer) can move ($("$($row.state)".ToLowerInvariant()), $(Format-GB $row.usedGB) on disk)"
        $stopped = @($Scan.List.Cannot | Where-Object { $_ -and "$($_.Row.id)" -eq "$($row.id)" })[0]
        $warned = @($Scan.List.Warn | Where-Object { $_ -and "$($_.Row.id)" -eq "$($row.id)" })[0]
        $line = @{ Id = "V-$n"; Text = $text; Result = 'OK'; Found = "nothing is held against its move to $($Scan.Node.Name)" }
        if ($warned) { $line.Result = 'NOT CHECKED'; $line.Found = @($warned.Why) -join '; '; $line.Do = (Get-AcrossWarnDo -Scan $Scan -Row $row) }
        if ($stopped) { $line.Result = 'MISSING'; $line.Found = @($stopped.Why) -join '; '; $line.Do = (Get-AcrossStopDo -Row $row) }
        $lines += (New-ChapterTwoLine @line)
    }
    return $lines
}
