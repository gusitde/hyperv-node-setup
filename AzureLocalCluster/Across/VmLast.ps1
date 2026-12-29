# Tasks V.6 and V.7 of one VM in task 16.4, after task V.5 has seen it on the node that took it. These are production
# VMs: nothing is started and nothing is deleted without an answer for it, and Enter is no. V.6 starts a VM that was
# off before its move, after a yes: it may be off on purpose. V.7 deletes the old disk files that the move by copy
# kept on the node the VM came from, after the typed word yes, and then the folders of the VM there that they leave
# empty. Any other answer leaves the files: the line of the VM and the record of the step name them.

# Why task V.6 or V.7 is left out, or '': the halt of V.1, the move was not made, or task V.5 did not see the VM on
# the node that took it as it should be there.
function Get-AcrossAfterLeftOut {
    param($Ctx)
    $left = Get-AcrossCareOnLeftOut -Ctx $Ctx
    if ($left) { return $left }
    if (-not $Ctx.Verified) { return "task V.5 did not see $($Ctx.Name) on $($Ctx.Scan.Node.Name) as it should be there" }
    return ''
}

# Why task V.6 is left out, or '': as V.7 (Get-AcrossAfterLeftOut), or task V.1 read the VM running. The task is
# shown from the state of the scan; a VM that was started since then ran when task V.1 read it, task V.3 started it
# again, and a VM that runs is never started a second time.
function Get-AcrossStartLeftOut {
    param($Ctx)
    $left = Get-AcrossAfterLeftOut -Ctx $Ctx
    if ($left) { return $left }
    if ("$($Ctx.StateBefore)" -eq 'Running') { return "$($Ctx.Name) ran when task V.1 read it: task V.3 started it again" }
    if ($Ctx.OneYes -and -not (Get-AcrossOffSince -Ctx $Ctx)) { return 'the one yes for this run starts no VM that was off: it stays off' }
    return ''
}

# Completes task V.6 before its head is shown: a node that task V.5 could not ask for the VM is a risk of its start. Returns
# why the task is left out, or ''.
function Set-AcrossStartRisk {
    param($Ctx, $Step)
    $left = Get-AcrossStartLeftOut -Ctx $Ctx
    if ($left) { return $left }
    $Step.Risk = @($Step.Risk) + @(Get-AcrossTwiceRisk -Where $Ctx.Where)
    return ''
}

# What task V.6 says of the VM: that it was off before its move, or that it ran until an earlier move of it was cut
# off (Get-AcrossOffSince): then it is off because of that run, and not on purpose.
function Get-AcrossStartText {
    param($Ctx)
    $cut = Get-AcrossOffSince -Ctx $Ctx
    if ($cut) {
        return @{ Was = "ran until the move of $cut was cut off"
            Why = 'that run had shut it down for its copy. A VM that is off is started only after a yes. A no (Enter) leaves it off.' }
    }
    return @{ Was = 'was off before its move'; Why = 'a VM that is off may be off on purpose: it is started only after a yes. A no (Enter) leaves it off.' }
}

# V.6: a VM that was off before its move is started, after a yes. Not shown for a VM that ran: task V.3 started it
# again, and task V.5 read it running.
function New-AcrossStartStep {
    param($Ctx)
    $to = "$($Ctx.Scan.Node.Name) of $($Ctx.Scan.To.Name)"
    $say = Get-AcrossStartText -Ctx $Ctx
    $step = @{ Id = 'V.6'; Name = 'Start it'; Changes = 'clustervm'; OnNo = 'skip'; Applies = ("$($Ctx.StateBefore)" -ne 'Running')
        Ask = "$($Ctx.Name) $($say.Was): start it on $to now?"
        Command = "Start-VM -VM (Get-VM -Id $(ConvertTo-QuotedLiteral $Ctx.Id) -ComputerName $(ConvertTo-QuotedLiteral "$($Ctx.Scan.Node.Fqdn)"))"
        What = @("starts $($Ctx.Name) on $to. It $($say.Was), and this move left it off.")
        Why = @($say.Why)
        Risk = @("$($Ctx.Name) runs from now on, with its network cards as task V.1 showed them.") }
    $step.Ready = { param($c, $s) Set-AcrossStartRisk -Ctx $c -Step $s }
    $step.Action = { param($c, $s) $null = Start-MoveCopyVM -Plan $c.Plan -Cfg $c.Cfg -Beat '' }
    $step.Check = { param($c, $s) Test-AcrossStarted -Ctx $c }
    return (New-FlowStep @step)
}

# Reads task V.6 back: the VM runs on the node that took it. Its network is not judged: it was off before the move, and
# no address of it is known.
function Test-AcrossStarted {
    param($Ctx)
    $to = "$($Ctx.Scan.Node.Name)"
    $state = "$((Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Scan.Node.Fqdn)").State)"
    $Ctx.Runs = ($state -eq 'Running')
    $good = "$($Ctx.Name) runs on $to now; its network is not checked"
    return (New-StepCheck -Ok $Ctx.Runs -Good $good -Bad "$($Ctx.Name) is $state on $to, it does not run")
}

# V.7: the old disk files on the node that the VM came from, which the move by copy kept there. Deleted after the
# typed word yes, and only once task V.5 saw the VM where it should be. Any other answer (Enter too) leaves them.
function New-AcrossOldStep {
    param($Ctx)
    $from = "$($Ctx.Node.Name)"
    $to = "$($Ctx.Scan.Node.Name) of $($Ctx.Scan.To.Name)"
    $step = @{ Id = 'V.7'; Name = 'The old disk files'; Changes = 'cluster'; Marks = @('DELETES FILES'); Typed = $true; OnNo = 'skip'; Again = $true
        Ask = "Delete the old disk files of $($Ctx.Name) on ${from}?"
        Why = @("$($Ctx.Name) is on $to now, with its copied files, and task V.5 saw it there. These files are the copy that its move",
            "kept on ${from}: a way back, until you have seen the VM work.")
        Risk = @(Get-AcrossOldRisk -Ctx $Ctx) }
    $step.Ready = { param($c, $s) Set-AcrossOldText -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Remove-AcrossOldFiles -Ctx $c }
    $step.Check = { param($c, $s) Test-AcrossOldGone -Ctx $c }
    return (New-FlowStep @step)
}

# The old disk files that the move kept, each as it is now on the node the VM came from (Get-MoveKeptFile: there, gone,
# or unread).
function Get-AcrossOldFiles {
    param($Ctx)
    return @(@($Ctx.Plan.Kept | Where-Object { $_ }) | ForEach-Object { Get-MoveKeptFile -Fqdn "$($Ctx.Node.Fqdn)" -Path "$_" })
}

# The risk of task V.7. A VM that has lost its network is not working yet: its old files are the way back.
function Get-AcrossOldRisk {
    param($Ctx)
    if ("$($Ctx.NetLost)") { "$($Ctx.Name) runs WITHOUT its network (task V.5): keep these files until it works." }
    'It cannot be taken back: the files are deleted, not put into a recycle bin.'
    "Afterwards the copy on $($Ctx.Scan.Node.Name) of $($Ctx.Scan.To.Name) is the only copy of $($Ctx.Name), apart from your backups."
}

# Why the old disk files of a VM ($Paths) are not deleted now: @{ Stop; Dark }, read now. Stop: the VM is not on one node of its new
# cluster alone (they may be its only other copy then), a VM of the old cluster still uses one of them (as its disk, or as a disk
# that its own stands on), or that cluster has a role whose VM nobody shows. Dark: a node of the old cluster that did not say what
# its VMs use, as sentences: the question names it as a risk.
function Get-AcrossOldStop {
    param($Ctx, [string[]]$Paths)
    $where = Find-AcrossVm -Scan $Ctx.Scan -Id $Ctx.Id
    $places = @(Get-MovePlaces -Where $where)
    $new = @($Ctx.Scan.To.Nodes | ForEach-Object { "$($_.Name)" })
    if ($places.Count -ne 1 -or $new -notcontains "$($places[0])") {
        $at = "$($Ctx.Name) is $(Get-MoveWhereText -Where $where)$(Get-AcrossMuteEnd -Where $where)"
        return @{ Stop = "$at, not on one node of $($Ctx.Scan.To.Name) alone: these files may be its only other copy"; Dark = @() }
    }
    $use = Read-AcrossUsers -Cluster $Ctx.Scan.From -Where $where -Places $Paths
    $stop = "$($use.Held)"
    if ($use.Vms.Count -gt 0) { $stop = "$(Get-AcrossUserText -Vms $use.Vms) still uses one of them" }
    return @{ Stop = $stop; Dark = @($use.Dark) }
}

# What the server that a full name leads to says of itself, now: '' when it is a node of the cluster $Of, else the end of a sentence about
# it. One that was freed and installed again answers under its old name, and there the path of an old disk file can be the disk that the
# VM runs on. No answer is no proof.
function Get-AcrossNodeDoubt {
    param([string]$Fqdn, [string]$Of)
    $now = Find-Cluster -Name $Fqdn
    if (-not "$($now.Error)" -and "$($now.Name)" -eq $Of) { return '' }
    if ("$($now.Error)") { return "did not say which cluster it is a node of now ($("$($now.Error)".TrimEnd('.')))" }
    return "is a node of $($now.Name) now, and not of $Of"
}

# Why nothing is deleted on the node that the VM came from, or '': that server is asked itself (Get-AcrossNodeDoubt). From then on the old
# files are said to be on the old cluster (OldAt), and not on that server.
function Get-AcrossOldDoubt {
    param($Ctx)
    $of = "$($Ctx.Scan.From.Name)"
    $doubt = Get-AcrossNodeDoubt -Fqdn "$($Ctx.Node.Fqdn)" -Of $of
    if (-not $doubt) { return '' }
    $Ctx.OldAt = $of
    return "$($Ctx.Node.Name) $doubt"
}

# Completes task V.7 before its head is shown: each old file as it is now, with its size, the risk and the command.
# Returns why the task is left out, or ''. The files of a VM that was not moved are no old files: they are the VM. A file
# that a VM of the old cluster still uses, or may use, is not old either (Get-AcrossOldStop), and on a server that is a node of
# another cluster by now nothing is (Get-AcrossOldDoubt).
function Set-AcrossOldText {
    param($Ctx, $Step)
    $left = Get-AcrossAfterLeftOut -Ctx $Ctx
    if ($left -and $Ctx.Moved) { return "${left}: its old disk files stay on $($Ctx.Node.Name)" }
    if ($left) { return $left }
    if ($Ctx.OneYes) { return "the one yes for this run deletes no file: its old disk files stay on $($Ctx.Node.Name)" }
    $doubt = Get-AcrossOldDoubt -Ctx $Ctx
    if ($doubt) { return "${doubt}: nothing is deleted there" }
    $now = @(Get-AcrossOldFiles -Ctx $Ctx)
    $blind = @($now | Where-Object { $_.State -eq 'unread' } | ForEach-Object { "$($_.Path)" })
    if ($blind.Count -gt 0) { return "$($blind -join '; ') could not be looked at now: the old disk files stay on $($Ctx.Node.Name)" }
    $there = @($now | Where-Object { $_.State -eq 'there' })
    if ($there.Count -eq 0) { return "no old disk file of $($Ctx.Name) is left on $($Ctx.Node.Name)" }
    $Step.What = @("deletes the $($there.Count) old disk file(s) of $($Ctx.Name) on $($Ctx.Node.Name) that its move kept:") +
        @($there | ForEach-Object { "$($_.Path) ($(Format-MoveFileSize $_.Bytes))" }) +
        @("Then the folders of $($Ctx.Name) there that they leave empty. Nothing else is touched.")
    $look = Get-AcrossOldStop -Ctx $Ctx -Paths @($there | ForEach-Object { "$($_.Path)" })
    if ($look.Stop) { return "$($look.Stop): the old disk files stay on $($Ctx.Node.Name)" }
    $Ctx.OldDark = @($look.Dark)
    $Step.Risk = @(Get-AcrossOldRisk -Ctx $Ctx) + @($look.Dark | ForEach-Object { "${_}: a VM there may still use these files." })
    $Step.Command = @($there | ForEach-Object { "Remove-Item -LiteralPath $(ConvertTo-QuotedLiteral "$($_.Open)") -Force" }) -join '; '
    return ''
}

# The nodes of which it is not known what their VMs use ($Dark), without those that the question of task V.7 named as a risk ($Known). The
# reason counts too: a node that was down at the question and is up and silent now can run a VM on these files, and that is a new risk.
# One that is down, listed no more or a server of the other cluster now is none, whatever it was before.
function Get-AcrossNewDark {
    param([string[]]$Dark, [string[]]$Known)
    $told = @($Known | ForEach-Object { "$_" -replace ' \(.*\z', '' })
    $less = '\((its cluster lists it no more|its cluster shows it as down|it is .* by now.*)\)\z'
    foreach ($one in @($Dark | Where-Object { $_ -and $Known -notcontains "$_" })) {
        if ($told -notcontains ("$one" -replace ' \(.*\z', '') -or "$one" -notmatch $less) { $one }
    }
}

# The work of task V.7: every kept file is looked at again right before it is deleted, and so is who uses it, where the VM is, and, last
# of all, whose node the server is: the question can have waited for hours. When one of these stops it now, or is not known and the
# question did not say so, nothing is deleted. Then the folders of the VM that are left empty (Remove-AcrossEmptyFolders). However it
# ends, the files that are still named afterwards are those that were there and were not deleted: a delete that fails
# halfway never leaves a record that names a file as kept which is gone.
function Remove-AcrossOldFiles {
    param($Ctx)
    $now = @(Get-AcrossOldFiles -Ctx $Ctx)
    $blind = @($now | Where-Object { $_.State -eq 'unread' } | ForEach-Object { "$($_.Path)" })
    if ($blind.Count -gt 0) { throw "$($blind -join '; ') could not be looked at now. Nothing was deleted." }
    $there = @($now | Where-Object { $_.State -eq 'there' })
    $look = Get-AcrossOldStop -Ctx $Ctx -Paths @($there | ForEach-Object { "$($_.Path)" })
    $stop = @(@($look.Stop) + @(Get-AcrossNewDark -Dark $look.Dark -Known $Ctx.OldDark) + @(Get-AcrossOldDoubt -Ctx $Ctx) | Where-Object { $_ })
    if ($stop.Count -gt 0) { throw "looked at again right before the delete: $($stop -join '; '). Nothing was deleted." }
    $done = @()
    try {
        foreach ($file in $there) { Remove-Item -LiteralPath $file.Open -Force -ErrorAction Stop; $done += "$($file.Path)" }
        $folders = @($now | ForEach-Object { [System.IO.Path]::GetDirectoryName("$($_.Open)") })
        foreach ($own in @('Virtual Machines', 'Snapshots' | Where-Object { "$($Ctx.FromFolder)" })) {
            $folders += ConvertTo-MoveCopyPath -Fqdn "$($Ctx.Node.Fqdn)" -Path (Join-Path "$($Ctx.FromFolder)" $own)
        }
        $Ctx.Folders = @(Remove-AcrossEmptyFolders -Name $Ctx.Name -Folders $folders)
    }
    finally { $Ctx.KeptLeft = @($there | Where-Object { $done -notcontains "$($_.Path)" } | ForEach-Object { "$($_.Path)" }) }
}

# The folders that a VM leaves empty on the node it came from once its old disk files are deleted. A folder is deleted
# only when it holds nothing and it is the VM's own folder (it bears the VM's name) or lies right in it: any other
# folder stays, empty or not. Seen on a real run: the folder of the VM was left with two empty folders in it. Returns
# the folders that were deleted.
function Remove-AcrossEmptyFolders {
    param([string]$Name, [string[]]$Folders)
    $parents = @($Folders | Where-Object { $_ } | ForEach-Object { [System.IO.Path]::GetDirectoryName("$_") })
    $own = @($parents | Where-Object { $_ -and [System.IO.Path]::GetFileName($_) -ieq $Name } | Select-Object -Unique)
    $inner = @($Folders | Where-Object { $_ -and $own -contains [System.IO.Path]::GetDirectoryName("$_") } | Select-Object -Unique)
    $gone = @()
    foreach ($dir in @($inner) + @($own)) {
        if (-not [System.IO.Directory]::Exists($dir)) { continue }
        if (@(Get-ChildItem -LiteralPath $dir -Force -ErrorAction Stop).Count -gt 0) { continue }
        Remove-Item -LiteralPath $dir -Force -ErrorAction Stop
        $gone += $dir
    }
    return $gone
}

# Reads task V.7 back: every old disk file that the move kept is gone. What is still there stays named for the line
# of the VM and the record.
function Test-AcrossOldGone {
    param($Ctx)
    $left = @(Get-AcrossOldFiles -Ctx $Ctx | Where-Object { $_.State -ne 'gone' } | ForEach-Object { "$($_.Path)" })
    $Ctx.KeptLeft = $left
    $good = "the old disk files of $($Ctx.Name) on $($Ctx.Node.Name) are deleted"
    if (@($Ctx.Folders).Count -gt 0) { $good += ", and the $(@($Ctx.Folders).Count) folder(s) that they left empty" }
    return (New-StepCheck -Ok ($left.Count -eq 0) -Good $good -Bad "still there, or not to be looked at: $($left -join '; ')")
}
