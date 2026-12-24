# Task 17.2: what is still stored on the old servers. Step 14 erases all of it, so it is shown before anybody agrees: every shared volume, every
# cluster disk that is no shared volume, and every drive of every server, the one that Windows starts from too (without the Windows folder).
# The files that no record of a move explains stand first. Then the task asks for a typed yes, and for the backup of the VMs. The answers
# go into HyperV-Node.takedown.json; nothing on an old server is changed or copied. Three lines say how it stands: U-1, everything was read;
# U-2, a typed yes covers what is there now; U-3, the answers about the backup are complete. Tasks 17.4 to 17.6 need all three.

# What each of the three lines says when it is OK.
$script:DownFileTexts = @{ 'U-1' = 'Every volume, cluster disk and file share of the old servers was read'
    'U-2' = 'A typed yes covers every file that is there now'
    'U-3' = 'The answers about the backup are complete' }

# The task, from its texts in Steps/Step17.psd1.
function New-ChapterTwoRealStep17x2 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-DownFileLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-DownFileStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FirewallStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out, or ''. Throws when the list of step 17 cannot be read: then nothing is read and nothing is asked.
function Get-DownFileLeftOut {
    param($Ctx)
    $why = Get-DownReleasedWhy
    if ($why) { return $why }
    if (-not "$((Get-DownRun -Ctx $Ctx).Name)") { return 'task 17.1 did not name the old cluster in this run' }
    return ''
}

# What hinders one place from counting as read, in a sentence, or '': no server could read it, the time was over, or a folder is closed. The
# folders of Windows and of programs that are closed to this account do not hinder it: they are named under what was not looked at.
function Get-DownFileHole {
    param($One)
    if (-not $One.Seen) { return "$($One.Name): it was not read ($($One.Why))" }
    if ($One.Seen.Cut) {
        return "$($One.Name): the read was ended after $script:DownFileMinutes minutes, with $(Format-Number $One.Seen.Files) files counted by then"
    }
    if ([int]$One.Seen.ClosedCount -eq 0) { return '' }
    $names = @($One.Seen.Closed | Where-Object { $_ } | ForEach-Object { "$($One.Place.Prefix)$($_.Path) ($("$($_.Why)".TrimEnd('.')))" })
    return "$($One.Name): $($One.Seen.ClosedCount) folder(s) could not be opened: $(Get-FirewallFew -Items $names -Show 3)"
}

# Puts one place into what was found: what hinders it goes to Unread, or, for a part of the system itself, to Out; so do the links that were not
# followed and the closed folders of Windows and of programs.
function Join-DownFileSeen {
    param($Found, $One)
    $hole = Get-DownFileHole -One $One
    if ($One.Place.System) { if ($hole) { $Found.Out += $hole } } else { $One.Hole = $hole; if ($hole) { $Found.Unread += $hole } }
    $Found.Places += $One
    if (-not $One.Seen) { return }
    $few = { param($list) Get-FirewallFew -Items @($list | Where-Object { $_ } | ForEach-Object { "$($One.Place.Prefix)$_" }) -Show 3 }
    if ([int]$One.Seen.LinkCount -gt 0) { $Found.Out += "$($One.Name): $($One.Seen.LinkCount) link(s) to another place: $(& $few $One.Seen.Links)" }
    if ([int]$One.Seen.ShutCount -eq 0) { return }
    $Found.Out += "$($One.Name): $($One.Seen.ShutCount) folder(s) of Windows or of a program, closed to this account: $(& $few $One.Seen.Shut)"
}

# Reads everything: @{ ReadAt; Map; Places; Unread; Out; Doubts }. Map: what the servers say of themselves (Read-DownFileMap). Places: one table for
# each volume (Read-DownFilePlace), with Hole, what hinders it. Unread: what was not read. Out: what was not looked at on purpose. Doubts: why a
# record explains nothing. $Yes: the yes on file, which the volumes are compared with. It changes nothing and throws nothing for a read that fails.
function Read-DownFiles {
    param($Ctx, $Yes)
    $known = Get-DownFileKnown -Ctx $Ctx
    $found = @{ ReadAt = (Get-ChapterTwoDrainNow); Map = (Read-DownFileMap -Ctx $Ctx); Places = @(); Doubts = @($known.Doubts) }
    $all = Get-DownFilePlaces -Map $found.Map
    $found.Unread = @($found.Map.Unread) + @($all.Unread)
    $found.Out = @($found.Map.Out) + @($all.Out)
    $n = 0
    foreach ($place in $all.Places) {
        $n++
        Write-ChapterTwoWrapped -Status 'INFO' -Text "Volume $n of $($all.Places.Count): $(Get-DownFilePlaceName -Place $place) is read now."
        Join-DownFileSeen -Found $found -One (Read-DownFilePlace -Place $place -Known $known -Yes $Yes)
    }
    return $found
}

# U-1: everything was read.
function Get-DownFileReadLine {
    param($Found)
    $with = @{ Id = 'U-1'; Text = $script:DownFileTexts['U-1'] }
    if ($Found.Unread.Count -gt 0) {
        $few = "$($Found.Unread.Count) not read: $(Get-FirewallFew -Items $Found.Unread -Show 3)"
        $do = 'Make it readable: switch the server on, bring the disk online, unlock the volume, or take the closed folder over. Then run task 17.2 again.'
        return (New-ChapterTwoLine @with -Result 'NOT CHECKED' -Found $few -Do $do)
    }
    $sums = Get-DownFileSums -Found $Found
    $said = "$($sums.Read) volume(s) on $($sums.Servers) server(s), without the Windows folders: no record of a move explains " +
        "$(Get-DownFileCount -Files $sums.Files -Bytes $sums.Bytes); moves kept $(Get-DownFileCount -Files $sums.Kept -Bytes $sums.KeptBytes)"
    if ($Found.Out.Count -gt 0) { $said += ". What was not looked at is named on the page of task 17.2: $($Found.Out.Count) thing(s)" }
    return (New-ChapterTwoLine @with -Result 'OK' -Found $said)
}

# The three lines, from what was read. $Fresh: the yes was typed just now, for this very read.
function Get-DownFileLineList {
    param($Ctx, $Found, [switch]$Fresh)
    Get-DownFileReadLine -Found $Found
    Get-DownFileYesLine -Found $Found -Yes (Read-DownFileYes) -Fresh:$Fresh
    Get-DownBackupLine -Ctx $Ctx
}

# The work of the task: read, show, ask for the yes, ask for the backup, and say how the three lines stand. The lines of an earlier read go
# first: when this one breaks off, nobody goes on with what was true then.
function Invoke-DownFileStep {
    param($Ctx, $Step)
    $Step.Data.Lines = @(); (Get-DownRun -Ctx $Ctx).FileLines = @()
    $old = Read-DownFileYes
    $said = 'The names, sizes and dates of the files on the old servers are read now, each volume on a server that has it. No file is opened. A volume ' +
        "with a million files takes some minutes, and no volume is read for more than $script:DownFileMinutes minutes."
    Write-ChapterTwoWrapped -Status 'INFO' -Text $said
    $found = Read-DownFiles -Ctx $Ctx -Yes $old
    Show-DownFiles -Found $found
    $fresh = Confirm-DownFiles -Found $found -Old $old
    Read-DownBackup -Ctx $Ctx
    $Step.Data.Lines = @(Get-DownFileLineList -Ctx $Ctx -Found $found -Fresh:$fresh)
    (Get-DownRun -Ctx $Ctx).FileLines = $Step.Data.Lines
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    if (@($Step.Data.Lines | Where-Object { $_.Result -ne 'OK' }).Count -eq 0) { return }
    Write-ChapterTwoWrapped -Status 'INFO' -Text 'Until all three lines are OK, tasks 17.4, 17.5 and 17.6 are left out.'
}

# Reads all of it once more, asks nothing, and returns the three lines; they stand in $Ctx.Down.FileLines too. What cannot be read is a line NOT
# CHECKED: it throws nothing. Task 17.6 calls it right before it writes a release.
function Get-DownFileLines {
    param($Ctx)
    try { $lines = @(Get-DownFileLineList -Ctx $Ctx -Found (Read-DownFiles -Ctx $Ctx -Yes (Read-DownFileYes))) }
    catch {
        $why = $_
        $lines = @('U-1', 'U-2', 'U-3' | ForEach-Object { New-ChapterTwoLineUnread -Id $_ -Text $script:DownFileTexts[$_] -Problem $why })
    }
    (Get-DownRun -Ctx $Ctx).FileLines = $lines
    return $lines
}
