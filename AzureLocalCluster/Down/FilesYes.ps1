# The typed yes of task 17.2: all that is still stored on the old servers may be erased with them. It is asked in every run, and noted with the
# name of the account and the time, in the section files of HyperV-Node.takedown.json. With it stand, for every volume, how many files it held
# then, their size and a number made of their dates: so a later read finds what came, was changed or was exchanged since, and the yes does
# not count for that. Anything but yes takes an earlier yes back.

# The yes on file, as it was written, or $null when there is none.
function Read-DownFileYes {
    $yes = (Read-GuardFile -Kind 'takedown')['files'].yes
    if (-not $yes -or -not "$($yes.at)") { return $null }
    return $yes
}

# Who typed that yes, when, and for how much, in words.
function Get-DownFileYesWho {
    param($Yes)
    $count = Get-DownFileCount -Files ([long]$Yes.count) -Bytes ([long]$Yes.bytes)
    return "yes was typed by $($Yes.by) on $(Get-DownFileWhen -Text (ConvertTo-DrainTime $Yes.at)) UTC for $count"
}

# What came, changed or went away since the yes on file, a sentence for each place. A volume that is gone is told only when everything could be
# read: else it is there, and nobody can see it.
function Get-DownFileNews {
    param($Found, $Yes)
    foreach ($one in @($Found.Places | Where-Object { $_.Seen -and -not $_.Place.System })) {
        $said = Get-DownFileSince -One $one
        if ($said) { $said }
    }
    if ($Found.Unread.Count -gt 0) { return }
    $keys = @($Found.Places | ForEach-Object { $_.Place.Key })
    foreach ($was in @($Yes.places | Where-Object { $_ -and $keys -notcontains "$($_.key)" })) { "$($was.name): the volume was there then, and is gone" }
}

# What stands under the question: what the yes covers, and what it does not cover, because it was not read or not looked at.
function Get-DownFileAskLines {
    param($Found, $Old)
    $sums = Get-DownFileSums -Found $Found
    $lines = @("No record of a move explains $(Get-DownFileCount -Files $sums.Files -Bytes $sums.Bytes).")
    $lines += "Moves kept $(Get-DownFileCount -Files $sums.Kept -Bytes $sums.KeptBytes)."
    $lines += "Of Windows and of programs, counted and not listed: $(Get-DownFileCount -Files $sums.Own -Bytes $sums.OwnBytes)."
    $lines += 'Step 14 erases all of it with the servers. Nobody can fetch it back then.'
    if ($Found.Unread.Count -gt 0) {
        $lines += "NOT CHECKED, so a yes does not cover it: $(Get-FirewallFew -Items $Found.Unread -Show 6). While that is so, tasks 17.4 to 17.6 are left out."
    }
    if ($Found.Out.Count -gt 0) { $lines += "Not looked at: $(Get-FirewallFew -Items $Found.Out -Show 8)." }
    if ($Old) {
        $lines += "In an earlier run $(Get-DownFileYesWho -Yes $Old). Type yes again to keep it: anything else takes it back."
        $news = @(Get-DownFileNews -Found $Found -Yes $Old)
        if ($news.Count -gt 0) { $lines += "That yes does not cover what is there now: $(Get-FirewallFew -Items $news -Show 4)." }
    }
    foreach ($line in $lines) { Split-ChapterTwoText -Text $line -Width 88 }
}

# The places as the yes keeps them, to be compared with a later read: not the parts of the system itself, and not what was not read.
function Get-DownFileYesPlaces {
    param($Found)
    foreach ($one in @($Found.Places | Where-Object { $_.Seen -and -not $_.Place.System })) {
        [ordered]@{ key = $one.Place.Key; name = $one.Name; files = [long]$one.Seen.Held.Files; bytes = [long]$one.Seen.Held.Bytes
            stamp = [long]$one.Seen.Held.Stamp; readAt = "$($one.Seen.At)"; busy = (@($one.Seen.Busy | Where-Object { $_ }) -join '|') }
    }
}

# Writes what was read into the section files of the list, with the yes ($Said) or without one, and reads it back. Throws when the list does
# not say it then.
function Save-DownFileNote {
    param($Found, [bool]$Said)
    $sums = Get-DownFileSums -Found $Found
    $count = $sums.Files + $sums.Kept; $bytes = $sums.Bytes + $sums.KeptBytes
    $yes = $null
    if ($Said) {
        $yes = [ordered]@{ by = (Get-CurrentAccount); at = (Get-ChapterTwoDrainNow); count = $count; bytes = $bytes
            places = @(Get-DownFileYesPlaces -Found $Found) }
    }
    $shares = @($Found.Map.Nodes | ForEach-Object { $_.Seen.Shares } | Where-Object { $_ } | ForEach-Object { "$($_.Name)|$($_.Path)" } | Sort-Object -Unique)
    $files = [ordered]@{ readAt = $Found.ReadAt; unexplained = $sums.Files; kept = $sums.Kept; bytes = $bytes; disks = $sums.Disks; shares = $shares.Count
        unread = @($Found.Unread); system = $sums.Own; notLooked = @($Found.Out); yes = $yes }
    Save-DownSections -Sections ([ordered]@{ files = $files })
    $back = Read-DownFileYes
    if ([bool]$back -ne $Said -or ($Said -and (ConvertTo-DrainTime $back.at) -ne $yes.at)) {
        throw 'the list of step 17 does not say what was answered after it was written'
    }
}

# Asks for the yes and notes the answer. Returns $true when yes was typed just now. In a session that cannot ask nothing is asked and nothing is
# written: the yes on file stays. The same when no volume was read: there is nothing yet that a yes could cover.
function Confirm-DownFiles {
    param($Found, $Old)
    if (-not (Test-CanAsk)) {
        Write-ChapterTwoWrapped -Status 'INFO' -Text 'Nobody can answer in this session: nothing is asked, and what an earlier run noted stays as it is.'
        return $false
    }
    if (@($Found.Places | Where-Object { $_.Seen }).Count -eq 0) {
        Write-ChapterTwoWrapped -Status 'WARN' -Text 'No volume was read, so there is nothing that a yes could cover: it is not asked for.'
        return $false
    }
    $said = Read-TypedYes -Question 'May all these files be erased with the servers?' -Why @(Get-DownFileAskLines -Found $Found -Old $Old)
    if (-not $said -and -not (Test-CanAsk)) { return $false }
    Save-DownFileNote -Found $Found -Said $said
    if ($said) { Write-ChapterTwoWrapped -Status 'OK' -Text "Noted: $(Get-DownFileYesWho -Yes (Read-DownFileYes))."; return $true }
    $text = 'No yes was typed: nothing may be erased yet. The files stay where they are, and tasks 17.4 to 17.6 are left out.'
    if ($Old) { $text += ' The yes of the earlier run is taken back.' }
    Write-ChapterTwoWrapped -Status 'WARN' -Text $text
    return $false
}

# What came or changed in one place since the yes, in a sentence; '' when nothing did.
function Get-DownFileSince {
    param($One)
    $was = $One.Was; $then = $One.Seen.Then
    if (-not $was) { return "$($One.Name) was no part of it" }
    if ([long]$then.Newer -gt 0) {
        $names = @($then.Names | Where-Object { $_ } | ForEach-Object { "$($One.Place.Prefix)$_" })
        return "$($One.Name): $(Format-Number $then.Newer) of its files came or were written since ($(Get-FirewallFew -Items $names -Show 2))"
    }
    if ([long]$then.Files -eq [long]$was.files -and [long]$then.Bytes -eq [long]$was.bytes -and [long]$then.Stamp -eq [long]$was.stamp) { return '' }
    $before = Get-DownFileCount -Files ([long]$was.files) -Bytes ([long]$was.bytes)
    $after = Get-DownFileCount -Files ([long]$then.Files) -Bytes ([long]$then.Bytes)
    return "$($One.Name): its files are not the same (then $before; now $after): some went away, or were exchanged"
}

# The folders that are not compared with the yes, because something writes there all the time, by their full names.
function Get-DownFileLoud {
    param($Found, [switch]$Fresh)
    foreach ($one in @($Found.Places | Where-Object { $_.Seen })) {
        $names = @("$($one.Was.busy)" -split '\|')
        if ($Fresh) { $names = @($one.Seen.Busy) }
        foreach ($name in @($names | Where-Object { $_ })) { "$($one.Place.Prefix)$name on $($one.Place.On)" }
    }
}

# U-2: the yes that is on file covers what is there now. $Fresh: it was typed just now, for this very read, so nothing is compared.
function Get-DownFileYesLine {
    param($Found, $Yes, [switch]$Fresh)
    $with = @{ Id = 'U-2'; Text = $script:DownFileTexts['U-2'] }
    $do = 'Run task 17.2 again: it shows what is there now, and asks again.'
    if (-not $Yes) { return (New-ChapterTwoLine @with -Result 'MISSING' -Found 'nobody typed yes for these files' -Do $do) }
    $who = Get-DownFileYesWho -Yes $Yes
    $news = @()
    if (-not $Fresh) { $news = @(Get-DownFileNews -Found $Found -Yes $Yes) }
    if ($news.Count -gt 0) { return (New-ChapterTwoLine @with -Result 'MISSING' -Found "$who, but $(Get-FirewallFew -Items $news -Show 3)" -Do $do) }
    if ($Found.Unread.Count -gt 0) {
        return (New-ChapterTwoLine @with -Result 'NOT CHECKED' -Found "$who, but not all was read: $(Get-FirewallFew -Items $Found.Unread -Show 2)" -Do $do)
    }
    if (-not $Fresh) { $who += '. Since then no file came, changed or went away, but for logs and what is of Windows and of programs' }
    $loud = @(Get-DownFileLoud -Found $Found -Fresh:$Fresh)
    if ($loud.Count -gt 0) { $who += ". Not compared, because something writes there all the time: $(Get-FirewallFew -Items $loud -Show 4)" }
    return (New-ChapterTwoLine @with -Result 'OK' -Found $who)
}
