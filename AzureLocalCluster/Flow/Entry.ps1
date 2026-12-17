# One entry of chapter 2: what it is for, the list of its steps, its steps one by one, and its results table.
# In this build most steps are a dry run: shown and asked as they will be, and nothing is changed. A step that this
# build has for real does its work between them (Tools/Step.ps1 is the first): the head of the entry, the list and
# the results table say which is which.

# True when an entry still has a step that only shows itself. The page then marks an entry that ran as shown as a
# dry run, never as done (Start/ChapterTwo.ps1 of HyperVNode). An entry whose steps are all real is none.
function Test-ChapterTwoEntryDry {
    param([int]$Key)
    $steps = @((Get-ChapterTwoEntry -Key $Key).Steps | ForEach-Object { New-ChapterTwoFlowStep -Data $_ })
    return (@($steps | Where-Object { -not $_.Action }).Count -gt 0)
}

# A step of the data file as a step of the flow: the real step when this build has one for it (a function named
# New-ChapterTwoRealStep and the id with x for its dot: New-ChapterTwoRealStep20x1), else the step of the dry run.
function New-ChapterTwoFlowStep {
    param($Data)
    $maker = "New-ChapterTwoRealStep$("$($Data.Id)" -replace '\.', 'x')"
    if (Test-Path -LiteralPath "function:$maker") { return (& $maker -Data $Data) }
    return (New-ChapterTwoStep -Data $Data)
}

# The steps that do their work for real, in words: 'step 20.1', 'steps 20.1 and 20.2', 'steps 20.1, 20.2 and 20.3';
# '' when the entry has none.
function Get-ChapterTwoRealText {
    param([object[]]$Steps)
    $ids = @($Steps | Where-Object { $_.Action } | ForEach-Object { "$($_.Id)" })
    if ($ids.Count -eq 0) { return '' }
    if ($ids.Count -eq 1) { return "step $($ids[0])" }
    return "steps $(@($ids[0..($ids.Count - 2)]) -join ', ') and $($ids[-1])"
}

# The lines that open an entry: what it is for, where it runs, what kind of entry it is, its way back, and which
# of its steps do real work in this build: one, some, or all of them.
function Write-ChapterTwoEntryHead {
    param($Entry, [object[]]$Steps = @())
    Write-Title "Entry $($Entry.Key) - $($Entry.Title)"
    Write-Explain @($Entry.Lead)
    Write-Line 'INFO' "Runs on: $($Entry.Runs)."
    Write-Line 'INFO' "$($Entry.Kind)"
    Write-Line 'INFO' "Way back: $(@($Entry.Back) -join ' ')"
    $real = Get-ChapterTwoRealText -Steps $Steps
    $dry = @($Steps | Where-Object { -not $_.Action }).Count
    if ($real -and $dry -eq 0) {
        Write-Line 'WARN' 'IN THIS VERSION every step of this entry does its work for real, each after its own questions.'
        return
    }
    if ($real) {
        $does = 'does its work for real, after its own question'
        if ($real -like 'steps *') { $does = 'do their work for real, each after its own questions' }
        Write-Line 'WARN' "IN THIS VERSION $real $does. Every other step of this entry is a DRY RUN:"
        Write-Line 'WARN' 'it is shown and asked as it will be, and changes nothing. The names and figures in the texts of those steps are examples.'
        return
    }
    Write-Line 'WARN' 'DRY RUN OF CHAPTER 2: every step is shown and asked as it will be, and nothing is changed.'
    Write-Line 'WARN' 'No server, no directory and no cloud is touched. The names and figures in the texts are examples.'
}

# The list before the steps, as a phase of chapter 1 shows it: TODO for a step that will change something,
# INFO for a step that only reads, or that writes one file of its own and changes nothing else. A step that does
# real work in this build says so.
function Write-ChapterTwoDryList {
    param([object[]]$Steps)
    $title = 'Dry run first: nothing is changed'
    if (Get-ChapterTwoRealText -Steps $Steps) { $title = 'The steps of this entry' }
    Write-Title $title
    foreach ($step in @($Steps)) {
        $kind = ''
        if ($step.Action) { $kind = ' (real in this version)' }
        $does = 'it reads'
        if (@($step.Marks) -contains 'WRITES ONE FILE') { $does = 'it writes one file, and changes nothing else' }
        if ($step.Changes) { Write-Line 'TODO' "$($step.Id) $($step.Name)${kind}: $("$($step.Ask)".TrimEnd('?'))" }
        else { Write-Line 'INFO' "$($step.Id) $($step.Name)${kind}: $does" }
    }
}

# Runs the steps of an entry in order: a real step through the step engine of the wizard, any other as a dry run.
# It ends at the last step, at a question answered with no, or at a step that failed. Returns @{ Exit; Rows }: Exit 0
# when every step was shown or done, 1 when a step read everything and found a line missing or not checked (the
# entry goes on after such a step), 2 when an answer stopped the entry, 3 when a step failed. A sign-in to an iDRAC
# that a step of the entry made is given back when the entry ends, however it ends; before that, what an install
# opened on this server is closed, and its image is deleted.
function Invoke-ChapterTwoSteps {
    param([object[]]$Steps, $Ctx = @{ Exit = $null; Restart = $false })
    $rows = @()
    $exit = 0
    try {
        for ($i = 0; $i -lt $Steps.Count; $i++) {
            if ($Steps[$i].Action) { $row = Invoke-FlowStep -Step $Steps[$i] -Number ($i + 1) -Total $Steps.Count -Ctx $Ctx }
            else { $row = Invoke-DryStep -Step $Steps[$i] -Number ($i + 1) -Total $Steps.Count }
            $rows += $row
            if ($row.Result -eq 'GAPS') { $exit = 1 }
            if ($row.Result -eq 'FAIL') { $exit = 3; break }
            if ($row.Result -eq 'STOP') { $exit = 2; break }
        }
    }
    finally {
        Close-ChapterTwoInstall -Ctx $Ctx
        Close-ChapterTwoIdrac -Ctx $Ctx
    }
    return @{ Exit = $exit; Rows = @(Get-FlowRows -Steps $Steps -Rows $rows) }
}

# One entry of chapter 2, by its key (20 to 30). Returns its exit code.
function Invoke-ChapterTwoEntry {
    param([int]$Key)
    $entry = Get-ChapterTwoEntry -Key $Key
    $steps = @($entry.Steps | ForEach-Object { New-ChapterTwoFlowStep -Data $_ })
    Write-ChapterTwoEntryHead -Entry $entry -Steps $steps
    Write-ChapterTwoDryList -Steps $steps
    $run = Invoke-ChapterTwoSteps -Steps $steps
    Write-DetailStepRows -Rows $run.Rows
    $kind = 'dry run'
    $real = Get-ChapterTwoRealText -Steps $steps
    if ($real) { $kind = "$real real, the others a dry run" }
    if ($real -and @($steps | Where-Object { -not $_.Action }).Count -eq 0) { $kind = 'every step real' }
    Write-FlowSummary -Title "Entry $Key - $($entry.Title)" -Kind $kind -Rows $run.Rows
    return [int]$run.Exit
}
