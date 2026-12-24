# The questions of task 17.2 about the backup. After the release every VM lives on one server until the next one has joined: then a backup is all
# that is left when that server fails, and it counts only when a VM was restored from it. So four things are asked: which backup holds the VMs,
# which VMs are not in it, which VM was restored from it, and when. The answers stand in the section backup of HyperV-Node.takedown.json, and
# a later run proposes them. Nothing here looks into a backup: the page says what a person said, with the name of the account and the time.

# The names of the VMs that a backup must hold: every VM of the lists of task 17.1, but for those that were given up on purpose.
function Get-DownBackupVms {
    param($Ctx)
    $vms = @((Get-DownRun -Ctx $Ctx).Vms | Where-Object { $_ -and "$($_.Name)" -and "$($_.Where)" -ne 'given up' })
    return @($vms | ForEach-Object { "$($_.Name)" } | Sort-Object -Unique)
}

# A date as the list keeps it, year-month-day; '' when the text is none.
function ConvertTo-DownBackupDate {
    param($Value)
    $culture = [System.Globalization.CultureInfo]::InvariantCulture
    if ($Value -is [DateTime]) { return $Value.ToString('yyyy-MM-dd', $culture) }
    $when = [DateTime]::MinValue
    if (-not [DateTime]::TryParseExact("$Value".Trim(), 'yyyy-MM-dd', $culture, [System.Globalization.DateTimeStyles]'None', [ref]$when)) { return '' }
    return $when.ToString('yyyy-MM-dd', $culture)
}

# How many days ago a date of that form was, by the clock of this server; below 0 when it has not come yet.
function Get-DownBackupDays {
    param([string]$Date)
    $when = [DateTime]::ParseExact($Date, 'yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
    return [int][math]::Floor(((Get-Date).Date - $when).TotalDays)
}

# What was answered about the backup, or $null when nothing was: @{ Name; Without; RestoredVm; RestoredOn; By; At; Said; Vms }. Without: the VMs that
# are not in it. Said: whether that question was answered at all: no name then means that every VM is in it. Vms: the VMs of the lists
# when it was answered. An answer that did not come is ''.
function Get-DownBackup {
    $was = (Read-GuardFile -Kind 'takedown')['backup']
    if (-not $was) { return $null }
    $names = { param($list) @($list | Where-Object { $_ } | ForEach-Object { "$_" }) }
    return @{ Name = "$($was.name)"; Without = @(& $names $was.without); RestoredVm = "$($was.restoredVm)"
        RestoredOn = (ConvertTo-DownBackupDate $was.restoredOn); By = "$($was.by)"; At = (ConvertTo-DrainTime $was.at)
        Said = ($null -ne $was.without); Vms = @(& $names $was.vms) }
}

# The name of the backup, as it was typed: @{ Value; Doubt }. Doubt says why an answer cannot be used, and Value is then nothing.
function Test-DownBackupName {
    param([string]$Typed)
    if ($Typed.Length -lt 3 -or $Typed.Length -gt 120) { return @{ Doubt = 'the name of a backup, a job or a place has 3 to 120 characters' } }
    return @{ Value = $Typed; Doubt = '' }
}

# The VMs that are not in the backup: the word none, or names with commas or semicolons between them. Every name must be one of the lists, and is
# kept as the lists write it.
function Test-DownBackupWithout {
    param([string]$Typed, $Ask)
    if ($Typed -eq 'none') { return @{ Value = @(); Doubt = '' } }
    $sign = ','
    if ($Typed.Contains(';')) { $sign = ';' }
    $parts = @($Typed)
    if ($Ask.Vms -notcontains $Typed) { $parts = @($Typed -split $sign | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
    $strange = @($parts | Where-Object { $Ask.Vms -notcontains $_ })
    if ($strange.Count -gt 0) { return @{ Doubt = "no VM of the lists has this name: $($strange -join '; ')" } }
    if ($parts.Count -eq 0) { return @{ Doubt = 'it names no VM: type none when every VM is in the backup' } }
    return @{ Value = @($Ask.Vms | Where-Object { $parts -contains $_ }); Doubt = '' }
}

# The VM that was restored from the backup: one of the lists, and none that is said not to be in it.
function Test-DownBackupVm {
    param([string]$Typed, $Ask)
    $name = @($Ask.Vms | Where-Object { $_ -eq $Typed })[0]
    if (-not $name) { return @{ Doubt = 'no VM of the lists has this name: a restore counts when it was one of them' } }
    if ($Ask.Without -contains $name) { return @{ Doubt = 'it was said just now that this VM is not in the backup' } }
    return @{ Value = $name; Doubt = '' }
}

# The day of that restore: a date that is not in the future.
function Test-DownBackupDay {
    param([string]$Typed)
    $date = ConvertTo-DownBackupDate $Typed
    if (-not $date) { return @{ Doubt = 'a date is typed as year-month-day, like 2026-12-12' } }
    if ((Get-DownBackupDays -Date $date) -lt 0) { return @{ Doubt = 'this day has not come yet by the clock of this server' } }
    return @{ Value = $date; Doubt = '' }
}

# One answer, asked three times at most: Enter takes the value in [ ]; without one it leaves the question open. Returns what the rule ($Test, the
# name of one of the functions above) makes of it, or $null when no answer came that can be used.
function Read-DownBackupOne {
    param([string]$Text, [string]$Proposal, [string]$Test, $Ask)
    $prompt = "  $Text (Enter = no answer)"
    if ($Proposal) { $prompt = "  $Text [$Proposal]" }
    for ($try = 1; $try -le 3; $try++) {
        $typed = "$(Read-Answer $prompt)".Trim()
        if (-not $typed) { $typed = $Proposal }
        if (-not $typed) { return $null }
        $with = @{ Typed = $typed }
        if ($Ask) { $with.Ask = $Ask }
        $seen = & $Test @with
        if (-not $seen.Doubt) { return $seen }
        Write-ParametersDoubt -Typed $typed -Doubt $seen.Doubt
    }
    Write-Line 'WARN' 'Three answers could not be used: this question stays open.'
    return $null
}

# What a question proposes from an earlier answer: only what is still true of the lists. When a VM came to them since, nobody has said yet whether
# it is in the backup, so that question proposes nothing.
function Get-DownBackupProposals {
    param($Old, [string[]]$Vms)
    $out = @{ Name = "$($Old.Name)"; Without = ''; Vm = ''; Day = "$($Old.RestoredOn)" }
    if (-not $Old) { return $out }
    $came = @($Vms | Where-Object { $Old.Vms -notcontains $_ })
    if ($Old.Said -and $came.Count -eq 0) {
        $out.Without = (@($Old.Without | Where-Object { $Vms -contains $_ }) -join '; ')
        if (-not $out.Without) { $out.Without = 'none' }
    }
    if ($Vms -contains $Old.RestoredVm) { $out.Vm = $Old.RestoredVm }
    return $out
}

# The four questions, one after the other, and the answers as the list keeps them. Another backup than the one of an earlier answer gets no
# proposal from it: what was restored from the one says nothing about the other.
function Read-DownBackupAll {
    param($Old, [string[]]$Vms)
    $was = Get-DownBackupProposals -Old $Old -Vms $Vms
    $ask = @{ Vms = $Vms; Without = @() }
    $said = $null
    $name = Read-DownBackupOne -Text 'The backup that holds the VMs: its name, and where it is' -Proposal $was.Name -Test 'Test-DownBackupName'
    if ("$($name.Value)" -ne $was.Name) { $was = Get-DownBackupProposals -Old $null -Vms $Vms }
    $without = Read-DownBackupOne -Text 'The VMs that are not in it, with commas, or none' -Proposal $was.Without -Test 'Test-DownBackupWithout' -Ask $ask
    if ($without) { $said = @($without.Value); $ask.Without = $said }
    $vm = Read-DownBackupOne -Text 'The VM that was restored from it' -Proposal $was.Vm -Test 'Test-DownBackupVm' -Ask $ask
    $day = Read-DownBackupOne -Text 'The day of that restore, like 2026-12-12' -Proposal $was.Day -Test 'Test-DownBackupDay'
    return [ordered]@{ name = "$($name.Value)"; without = $said; restoredVm = "$($vm.Value)"; restoredOn = "$($day.Value)"; by = (Get-CurrentAccount)
        at = (Get-ChapterTwoDrainNow); vms = $Vms }
}

# Asks the four questions and notes what was answered, also when an answer is missing: the next run asks for the rest. In a session that cannot
# ask, and when task 17.1 named no VM, nothing is asked and nothing is written: what an earlier run noted stays.
function Read-DownBackup {
    param($Ctx)
    $vms = @(Get-DownBackupVms -Ctx $Ctx)
    if (-not (Test-CanAsk) -or $vms.Count -eq 0) { return }
    Write-Section -Title 'THE BACKUP'
    $lead = 'After the release every VM lives on one server until the next one has joined. If that server fails then, a backup is all that is left, ' +
        "and it counts when a VM was restored from it. The VMs of the lists ($($vms.Count)): $($vms -join '; ')."
    Write-Explain @(Split-ChapterTwoText -Text $lead -Width 88)
    $answers = Read-DownBackupAll -Old (Get-DownBackup) -Vms $vms
    if (Test-CanAsk) { Save-DownSections -Sections ([ordered]@{ backup = $answers }) }
}

# What is missing in the answers, or no longer fits the lists, each in a few words.
function Get-DownBackupGaps {
    param($Said, [string[]]$Vms)
    if (-not "$($Said.Name)") { 'the name of the backup is missing' }
    if (-not $Said.Said) { 'nobody said which VMs are not in it' }
    $came = @($Vms | Where-Object { $Said.Vms -notcontains $_ })
    if ($Said.Said -and $came.Count -gt 0) { "$($came.Count) VM(s) came to the lists after the answer: $(Get-FirewallFew -Items $came -Show 6)" }
    if (-not "$($Said.RestoredVm)") { 'nobody said which VM was restored from it' }
    elseif ($Vms -notcontains $Said.RestoredVm) { "the VM that was restored, $($Said.RestoredVm), is in none of the lists" }
    elseif ($Said.Without -contains $Said.RestoredVm) { "$($Said.RestoredVm) cannot be restored from a backup that does not hold it" }
    if (-not "$($Said.RestoredOn)") { 'the day of the restore is missing' }
    elseif ((Get-DownBackupDays -Date $Said.RestoredOn) -lt 0) { "the day of the restore, $($Said.RestoredOn), has not come yet by the clock of this server" }
}

# U-3: the answers about the backup are there, and fit the VMs of the lists. The VMs without a backup are named with their number: they do not
# hold the work up, and task 17.6 says it once more before it releases a server.
function Get-DownBackupLine {
    param($Ctx)
    $with = @{ Id = 'U-3'; Text = $script:DownFileTexts['U-3'] }
    $vms = @(Get-DownBackupVms -Ctx $Ctx)
    if ($vms.Count -eq 0) {
        $found = 'task 17.1 named no VM in this run, so nobody can say what a backup must hold'
        return (New-ChapterTwoLine @with -Result 'NOT CHECKED' -Found $found -Do 'Run task 17.1 again.')
    }
    $said = Get-DownBackup
    $gaps = @('nothing was answered yet')
    if ($said) { $gaps = @(Get-DownBackupGaps -Said $said -Vms $vms) }
    if ($gaps.Count -gt 0) { return (New-ChapterTwoLine @with -Result 'MISSING' -Found ($gaps -join '; ') -Do 'Run task 17.2 again: it asks for the backup.') }
    $none = @($vms | Where-Object { $said.Without -contains $_ })
    $holds = "it holds all $($vms.Count) VMs"
    if ($none.Count -gt 0) { $holds = "$($none.Count) of $($vms.Count) VMs have NO BACKUP: $(Get-FirewallFew -Items $none -Show 12)" }
    $days = Get-DownBackupDays -Date $said.RestoredOn
    $found = "$($said.By) said on $(Get-DownFileWhen -Text $said.At) UTC of the backup '$($said.Name)': $holds; $($said.RestoredVm) was restored from it on " +
        "$($said.RestoredOn), $days day(s) ago"
    return (New-ChapterTwoLine @with -Result 'OK' -Found $found)
}
