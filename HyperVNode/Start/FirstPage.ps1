# The first page: the phases with the result of their last run, and what else the wizard does. With chapter 2
# in the kit the page has two chapters: chapter 1 is this list, under the numbers it always had; chapter 2 follows
# under the numbers 20 and up (Start/ChapterTwo.ps1).
# The operator chooses by number. Nothing is chosen with switches. Five entries have a key of their
# own, so that no number of the list moves: R, the validation of the first day (Rights/Check.ps1),
# 12, the helpers for the issues of the VMs (Phases/Fix.ps1; its steps are 12.1, 12.2 ...), L,
# the zip of the logs for support (Log/SupportZip.ps1), U, the update of the wizard in this
# folder from the zip of a newer version (Start/Update.ps1), and I, the import of what an earlier
# install saved in its folder (Start/Import.ps1).
$script:FixEntry = @{ Text = 'Fix issues: helpers for what the report found on the VMs (each is explained and asked)'; Phase = 0; Action = 'fix' }
$script:RightsEntry = @{ Text = 'Day 0: validate this server and this account before anything else (it only reads)'; Phase = 0; Action = 'rights' }
$script:LogsEntry = @{ Text = 'Logs: collect them in one zip for support (it only reads, and writes one zip file)'; Phase = 0; Action = 'logs' }
$script:UpdateEntry = @{ Text = 'Update: put a newer version of the wizard into this folder (what you have done stays)'; Phase = 0; Action = 'update' }
$script:ImportEntry = @{ Text = 'Import: bring what an earlier install saved into this folder (its folder is not changed)'; Phase = 0; Action = 'import' }

# The entries of the list, in the order of the work: the storage (number 0: it comes before phase 1,
# where a server has no place for the VMs yet), the six phases (phase 1 is number 1), the two things
# for the test VM, the settings and the way out. Each has its Text and either the Phase it runs or the Action it stands for.
# A phase has its Mark too: how its last run ended (Get-PhaseMark), for the sign in the margin of its line.
function Get-FirstPageEntries {
    param([hashtable]$State, [hashtable]$Live = @{})
    $entries = @(@{ Text = 'Storage - make a RAID drive for the VMs (before phase 1, only where it is needed)'; Phase = 0; Action = 'storage' })
    foreach ($p in $script:Phases) {
        $said = Get-PhaseStateText -State $State -Phase $p.Number
        $now = ''
        if ($Live.ContainsKey("$($p.Number)")) { $now = "$($Live["$($p.Number)"])"; $said = $now }
        $text = 'Phase {0} - {1,-24} {2}' -f $p.Number, $p.Title, $said
        $mark = Get-PhaseMark -Note $State["$($p.Number)"] -Live $now -NoWork (@($Live['NoWork']) -contains "$($p.Number)")
        $entries += @{ Text = $text; Phase = $p.Number; Action = ''; Mark = $mark }
    }
    $entries += @{ Text = 'Check the test VM: is it ready to move?'; Phase = 0; Action = 'check' }
    $entries += @{ Text = 'Prepare the test VM for a move (the ISO leaves it)'; Phase = 0; Action = 'prepare' }
    $entries += @{ Text = 'Settings: show them, or have the questions asked again'; Phase = 0; Action = 'settings' }
    $entries += @{ Text = 'Exit'; Phase = 0; Action = 'exit' }
    return $entries
}

# Does what was chosen. Returns its exit code.
function Invoke-FirstPageEntry {
    param($Entry, $Cfg)
    if ($Entry.Phase -gt 0) { return (Invoke-Phase -Number $Entry.Phase -Cfg $Cfg) }
    switch ($Entry.Action) {
        'check' { return (Invoke-CheckReady -Cfg $Cfg) }
        'prepare' { return (Invoke-PrepareMove -Cfg $Cfg) }
        'settings' { return (Show-Settings -Cfg $Cfg) }
        'storage' { return (Invoke-StoragePage -Cfg $Cfg) }
        'rights' { return (Invoke-CheckRights -Cfg $Cfg) }
        'fix' { return (Invoke-FixIssues -Cfg $Cfg) }
        'logs' { return (Invoke-SupportZip -Cfg $Cfg) }
        'update' { return (Invoke-UpdateEntry -Cfg $Cfg) }
        'import' { return (Invoke-ImportEntry -Cfg $Cfg) }
        'chapter2' { return (Invoke-ChapterTwoFromPage -Key ([int]$Entry.Key)) }
    }
    return 0
}

# The entries of the first page that have a key of their own, in the order the page shows them: the entries of
# chapter 2 (20 and up, when chapter 2 is in the kit: Start/ChapterTwo.ps1), then R, 12, L, U and I.
function Get-FirstPageKeyEntries {
    $out = @(Get-ChapterTwoPageEntries | ForEach-Object { @{ Key = "$($_.Key)"; Entry = $_ } })
    $out += @{ Key = 'R'; Entry = $script:RightsEntry }, @{ Key = '12'; Entry = $script:FixEntry }, @{ Key = 'L'; Entry = $script:LogsEntry }
    $out += @{ Key = 'U'; Entry = $script:UpdateEntry }, @{ Key = 'I'; Entry = $script:ImportEntry }
    return $out
}

# The headings of the first page. A kit without chapter 2 has none: its page is as it always was. Else one heading
# stands before the first entry of each chapter, and a blank line before the entries that belong to neither.
function Get-FirstPageHeadings {
    param([object[]]$KeyEntries)
    $two = @($KeyEntries | Where-Object { $_.Entry.Action -eq 'chapter2' })
    if ($two.Count -eq 0) { return @{} }
    return @{ '0' = $script:ChapterOneHeading; "$($two[0].Key)" = $script:ChapterTwoHeading; 'R' = '' }
}

# The marks of the first page, and the lines under its list. A phase and an entry of chapter 2 carry a mark
# when they have run: the check mark when done, ! when it ended any other way, ~ for an entry of chapter 2 that
# has steps which are a dry run in this version. The lines under the list say what the marks mean, and how far each
# chapter is: on one line, or one line per chapter when one line would break in a word.
# Returns @{ Mark; Foot } for Read-Choice: Mark by the number that the line shows.
function Get-FirstPageStatus {
    param([object[]]$Entries, [object[]]$Keyed)
    $mark = @{}
    for ($i = 0; $i -lt $Entries.Count; $i++) { if ("$($Entries[$i].Mark)") { $mark["$i"] = "$($Entries[$i].Mark)" } }
    $two = @($Keyed | Where-Object { $_.Entry.Action -eq 'chapter2' })
    foreach ($k in $two) { if ("$($k.Entry.Mark)") { $mark["$($k.Key)"] = "$($k.Entry.Mark)" } }
    $phases = @($Entries | Where-Object { $_.Phase -gt 0 })
    $said = "$(@($phases | Where-Object { $_.Mark -eq 'done' }).Count) of $($phases.Count) phases done"
    if ($two.Count -eq 0) { return @{ Mark = $mark; Foot = @((Get-ChoiceMarkLegend), "Status: $said") } }
    $second = "chapter 2: $(Get-ChapterTwoStatusText -Entries @($two | ForEach-Object { $_.Entry }))"
    $foot = @((Get-ChoiceMarkLegend), "Status: chapter 1: $said; $second")
    if ($foot[1].Length -gt 98) { $foot = @((Get-ChoiceMarkLegend), "Status: chapter 1: $said", "        $second") }
    return @{ Mark = $mark; Foot = $foot }
}

# Shows the list and takes the choice. Returns the chosen entry, or $null for Exit and for no
# usable answer. With $OfferNext, Enter takes the next phase to do; without it a number must be typed.
# Enter never takes an entry of chapter 2: its number is always typed.
function Read-FirstPageChoice {
    param($Cfg, [bool]$OfferNext = $true)
    $state = Read-PhaseState
    $live = Get-PhaseLive -Cfg $Cfg -State $state
    $entries = @(Get-FirstPageEntries -State $state -Live $live)
    Write-Title 'First page'
    Write-Line 'INFO' "Settings from: $($Cfg.Source)"
    if ($live.ContainsKey('5')) { Write-MoveBrokenLines }
    $options = @($entries | ForEach-Object { $_.Text })
    $default = -1
    if ($OfferNext) { $default = Get-NextPhase -State $state -Live $live }
    $keyed = @(Get-FirstPageKeyEntries)
    $status = Get-FirstPageStatus -Entries $entries -Keyed $keyed
    $keys = @{ Key = @($keyed | ForEach-Object { $_.Key }); KeyText = @($keyed | ForEach-Object { "$($_.Entry.Text)" })
        Heading = (Get-FirstPageHeadings -KeyEntries $keyed); Mark = $status.Mark; Foot = $status.Foot }
    $pick = Read-Choice -Question 'What would you like to do?' -Options $options -Default $default -From 0 @keys
    if ($pick -ge $entries.Count) { return $keyed[$pick - $entries.Count].Entry }
    if ($pick -lt 0 -or $entries[$pick].Action -eq 'exit') { return $null }
    return $entries[$pick]
}

# The first page, shown again after each thing done, until Exit is chosen, Windows must restart, the
# folder holds a new version of the wizard (entry U) or the files of an earlier install (entry I), or
# nobody answers any more. After a round in which nothing was typed (Enter alone took the next phase
# and answered everything in it), Enter no longer takes a phase: a number must be typed. So a session
# without a person shows one dry run at most and ends. After a failed step one line names entry L
# (Write-SupportZipHint). Returns the exit code of the last thing that ran.
function Invoke-FirstPage {
    param($Cfg)
    $code = 0
    $typed = $true
    while (Test-CanAsk) {
        $script:TypedAnswers = 0
        $entry = Read-FirstPageChoice -Cfg $Cfg -OfferNext $typed
        if (-not $entry) { return $code }
        $code = [int]@(Invoke-FirstPageEntry -Entry $entry -Cfg $Cfg)[-1]
        Write-SupportZipHint -ExitCode $code
        if ($code -eq 10 -or $code -eq $script:UpdatedCode) { return $code }
        Write-Host ''
        $null = Read-Answer '  Enter = back to the first page'
        $typed = ($script:TypedAnswers -gt 0)
    }
    return $code
}

# The readiness list of the test VM and of this host. It only reads. Returns 0 without a FAIL, else 1.
function Invoke-CheckReady {
    param($Cfg)
    Write-Title 'Check the test VM: is it ready to move?'
    if (Test-HyperVMissing) { return 1 }
    Write-Line 'INFO' "Settings from: $($Cfg.Source)"
    return (Write-Readiness (Get-ReadinessReport $Cfg))
}
