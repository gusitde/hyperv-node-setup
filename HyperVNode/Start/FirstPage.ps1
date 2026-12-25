# The first page: three groups. The helpers come first, each under a letter of its own: what stands around the work
# (the validation of the first day, the storage, the test VM, the fixes for the VMs, the settings, the logs, the
# update, the import, the catch-up with a cluster that was built without this wizard, the way out). Then the steps of
# the work, numbered straight through: chapter 1 is the steps 1 to 6; chapter 2 (when its folder is in the kit:
# Start/ChapterTwo.ps1) is the steps 7 to 18. A step has tasks, and a task carries the number of its step: task 1.3
# is the third task of step 1. The operator types a letter or a number. Nothing is chosen with switches.
# Text: what a helper is for; its line says it until the helper was used. Short: its name in the line that says how its last use ended
# (Start/HelperState.ps1). Checks: it only looks at something, so it can end well and say that not all is OK.
$script:HelpersHeading = 'Helpers'
$script:FirstPageHelpers = @(
    @{ Key = 'R'; Phase = 0; Action = 'rights'; Short = 'Day 0: validate this server'; Checks = $true
        Text = 'Day 0: validate this server and this account before anything else (it only reads)' }
    @{ Key = 'D'; Phase = 0; Action = 'storage'; Short = 'Storage: make a RAID drive'
        Text = 'Storage: make a RAID drive for the VMs (before step 1, only where it is needed)' }
    @{ Key = 'T'; Phase = 0; Action = 'check'; Short = 'Check the test VM'; Checks = $true; Text = 'Check the test VM: is it ready to move?' }
    @{ Key = 'P'; Phase = 0; Action = 'prepare'; Short = 'Prepare the test VM for a move'
        Text = 'Prepare the test VM for a move (the ISO leaves it)' }
    @{ Key = 'F'; Phase = 0; Action = 'fix'; Short = 'Fix issues'
        Text = 'Fix issues: helpers for what the report found on the VMs (each is explained and asked)' }
    @{ Key = 'S'; Phase = 0; Action = 'settings'; Short = 'Settings'; Text = 'Settings: show them, or have the questions asked again' }
    @{ Key = 'L'; Phase = 0; Action = 'logs'; Short = 'Logs: collect them in one zip'
        Text = 'Logs: collect them in one zip for support (it only reads, and writes one zip file)' }
    @{ Key = 'U'; Phase = 0; Action = 'update'; Short = 'Update'
        Text = 'Update: put a newer version of the wizard into this folder (what you have done stays)' }
    @{ Key = 'I'; Phase = 0; Action = 'import'; Short = 'Import'
        Text = 'Import: bring what an earlier install saved into this folder (its folder is not changed)' }
    @{ Key = 'C'; Phase = 0; Action = 'catchup'; Short = 'Catch up'
        Text = 'Catch up: read a cluster that was built without this wizard, and show what is left' }
    @{ Key = 'X'; Phase = 0; Action = 'exit'; Short = 'Exit'; Text = 'Exit' }
)

# The helpers of the page, each with its line and its mark: what it is for, or how its last use ended and when ($State: the notes of
# Read-HelperState). The catch-up only when chapter 2 is in the kit, for it is a part of it.
function Get-FirstPageHelpers {
    param([hashtable]$State = @{})
    $two = [System.IO.Directory]::Exists((Join-Path (Get-ChapterTwoFolder) 'Steps'))
    foreach ($helper in @($script:FirstPageHelpers | Where-Object { $two -or $_.Action -ne 'catchup' })) {
        $note = $State["$($helper.Key)"]
        $text = "$($helper.Text)"
        if ($note) { $text = Get-HelperUsedLine -Helper $helper -Note $note }
        @{ Key = $helper.Key; Phase = $helper.Phase; Action = $helper.Action; Text = $text; Mark = (Get-HelperMark -Note $note) }
    }
}

# The steps of the first page, in the order of the work: the six steps of chapter 1, then the steps of chapter 2
# when chapter 2 is in the kit. The number of a line is its place in this list, from 1: step 1 is number 1. Each has
# its Text (number, name, and how its last run ended), its Mark for the sign in the margin (Get-PhaseMark), and
# either the Phase it runs (chapter 1) or the Action chapter2 with its Key. NotNeeded: the step was settled without
# a run (step 2, when VMs move by copy); the status line does not count it as done.
function Get-FirstPageEntries {
    param([hashtable]$State, [hashtable]$Live = @{})
    $entries = @()
    foreach ($p in $script:Phases) {
        $said = Get-PhaseStateText -State $State -Phase $p.Number
        $now = ''
        if ($Live.ContainsKey("$($p.Number)")) { $now = "$($Live["$($p.Number)"])"; $said = $now }
        $note = $State["$($p.Number)"]
        $mark = Get-PhaseMark -Note $note -Live $now -NoWork (@($Live['NoWork']) -contains "$($p.Number)")
        $entries += @{ Text = (Get-StepPageLine -Number $p.Number -Title $p.Title -Said $said); Phase = $p.Number; Action = ''
            Mark = $mark; NotNeeded = [bool]"$($note.notNeeded)" }
    }
    return @($entries) + @(Get-ChapterTwoPageEntries -State $State)
}

# Does what was chosen: a step of chapter 1, a step of chapter 2, or a helper; each notes how it ended. Returns its exit code.
function Invoke-FirstPageEntry {
    param($Entry, $Cfg)
    if ($Entry.Phase -gt 0) { return (Invoke-Phase -Number $Entry.Phase -Cfg $Cfg) }
    if ($Entry.Action -eq 'chapter2') { return (Invoke-ChapterTwoFromPage -Key ([int]$Entry.Key)) }
    return (Invoke-FirstPageHelper -Entry $Entry -Cfg $Cfg)
}

# The work of a helper, by its action. Returns its exit code.
function Invoke-HelperAction {
    param([string]$Action, $Cfg)
    switch ($Action) {
        'check' { return (Invoke-CheckReady -Cfg $Cfg) }
        'prepare' { return (Invoke-PrepareMove -Cfg $Cfg) }
        'settings' { return (Show-Settings -Cfg $Cfg) }
        'storage' { return (Invoke-StoragePage -Cfg $Cfg) }
        'rights' { return (Invoke-CheckRights -Cfg $Cfg) }
        'fix' { return (Invoke-FixIssues -Cfg $Cfg) }
        'logs' { return (Invoke-SupportZip -Cfg $Cfg) }
        'update' { return (Invoke-UpdateEntry -Cfg $Cfg) }
        'import' { return (Invoke-ImportEntry -Cfg $Cfg) }
        'catchup' { return (Invoke-CatchUpFromPage -Cfg $Cfg) }
    }
    return 0
}

# The headings of the first page: one before the first helper, and one before the first step of each chapter. They
# are named by the letter or the number that the line shows (Write-ChoiceList).
function Get-FirstPageHeadings {
    param([object[]]$Entries)
    $heading = @{ "$($script:FirstPageHelpers[0].Key)" = $script:HelpersHeading; '1' = $script:ChapterOneHeading }
    $two = @($Entries | Where-Object { $_.Action -eq 'chapter2' })
    if ($two.Count -gt 0) { $heading["$($two[0].Key)"] = $script:ChapterTwoHeading }
    return $heading
}

# The line under the list that names the catch-up, or none: step 11 has run, and none of the steps that build the new cluster has.
function Get-FirstPageHint {
    param([object[]]$Entries)
    $ran = @($Entries | Where-Object { $_.Action -eq 'chapter2' -and "$($_.Mark)" } | ForEach-Object { [int]$_.Key })
    if ($ran -notcontains 11 -or @($ran | Where-Object { $_ -in 12..15 }).Count -gt 0) { return }
    return 'Was the new cluster built without this wizard? C reads it, and goes on from there.'
}

# The marks of the first page, and the lines under its list. A step carries a mark when it has run: the check mark
# when done, ! when it ended any other way, ~ for a step of chapter 2 that has tasks which are a dry run in this
# version. A step that is not needed carries the check mark too: its line says why, and it is counted apart, never
# as done. A helper that was used carries the same marks, and is not counted. The lines under the list say what the
# marks mean, and how far each chapter is: on one line, or one line per chapter when one line would break in a word.
# One more names the catch-up while it is the likely way on. Returns @{ Mark; Foot } for Read-Choice: Mark by the
# number or the letter that the line shows.
function Get-FirstPageStatus {
    param([object[]]$Entries, [object[]]$Helpers = @())
    $mark = @{}
    for ($i = 0; $i -lt $Entries.Count; $i++) { if ("$($Entries[$i].Mark)") { $mark["$($i + 1)"] = "$($Entries[$i].Mark)" } }
    foreach ($helper in @($Helpers | Where-Object { $_ -and "$($_.Mark)" })) { $mark["$($helper.Key)"] = "$($helper.Mark)" }
    $one = @($Entries | Where-Object { $_.Phase -gt 0 })
    $two = @($Entries | Where-Object { $_.Action -eq 'chapter2' })
    $settled = @($one | Where-Object { $_.Mark -eq 'done' })
    $less = @($settled | Where-Object { $_.NotNeeded }).Count
    $said = "chapter 1: $($settled.Count - $less) of $($one.Count) steps done$(if ($less -gt 0) { ", $less not needed" })"
    if ($two.Count -eq 0) { return @{ Mark = $mark; Foot = @((Get-ChoiceMarkLegend), "Status: $said") } }
    $second = "chapter 2: $(Get-ChapterTwoStatusText -Entries $two)"
    $foot = @((Get-ChoiceMarkLegend), "Status: $said; $second")
    if ($foot[1].Length -gt 98) { $foot = @((Get-ChoiceMarkLegend), "Status: $said", "        $second") }
    return @{ Mark = $mark; Foot = @($foot) + @(Get-FirstPageHint -Entries $Entries) }
}

# Shows the list and takes the choice. Returns what was chosen (a step or a helper), or $null for X (Exit) and for
# no usable answer. With $OfferNext, Enter takes the next step of chapter 1 to do; without it a letter or a number
# must be typed. Enter never takes a step of chapter 2, and never step 5 or 6: their number is always typed.
function Read-FirstPageChoice {
    param($Cfg, [bool]$OfferNext = $true)
    $state = Read-PhaseState
    $live = Get-PhaseLive -Cfg $Cfg -State $state
    $entries = @(Get-FirstPageEntries -State $state -Live $live)
    Write-Title 'First page'
    Write-Line 'INFO' "Settings from: $($Cfg.Source)"
    if ($live.ContainsKey('5')) { Write-MoveBrokenLines }
    $default = -1
    if ($OfferNext) { $default = (Get-NextPhase -State $state -Live $live) - 1 }
    $helpers = @(Get-FirstPageHelpers -State (Read-HelperState))
    $status = Get-FirstPageStatus -Entries $entries -Helpers $helpers
    $list = @{ Options = @($entries | ForEach-Object { $_.Text }); Default = $default; From = 1; KeysFirst = $true
        Key = @($helpers | ForEach-Object { $_.Key }); KeyText = @($helpers | ForEach-Object { $_.Text })
        Heading = (Get-FirstPageHeadings -Entries $entries); Mark = $status.Mark; Foot = $status.Foot }
    $pick = Read-Choice -Question 'What would you like to do?' @list
    if ($pick -lt 0) { return $null }
    if ($pick -lt $entries.Count) { return $entries[$pick] }
    $helper = $helpers[$pick - $entries.Count]
    if ($helper.Action -eq 'exit') { return $null }
    return $helper
}

# The first page, shown again after each thing done, until X (Exit) is chosen, Windows must restart, the
# folder holds a new version of the wizard (helper U) or the files of an earlier install (helper I), or
# nobody answers any more. After a round in which nothing was typed (Enter alone took the next step
# and answered everything in it), Enter no longer takes a step: a letter or a number must be typed. So a
# session without a person shows one dry run at most and ends. After a failed task one line names helper L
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
