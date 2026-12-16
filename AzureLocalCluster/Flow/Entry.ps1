# One entry of chapter 2: what it is for, its dry run list, its steps one by one, and its results table.
# In this build every entry is a dry run: it shows and asks, and changes nothing.

# True when an entry only shows its steps and changes nothing. In this build every entry of chapter 2 does. The
# page then marks an entry that ran as shown as a dry run, never as done (Start/ChapterTwo.ps1 of HyperVNode).
function Test-ChapterTwoEntryDry {
    param([int]$Key)
    $null = $Key
    return $true
}

# The lines that open an entry: what it is for, where it runs, what kind of entry it is, and its way back.
function Write-ChapterTwoEntryHead {
    param($Entry)
    Write-Title "Entry $($Entry.Key) - $($Entry.Title)"
    Write-Explain @($Entry.Lead)
    Write-Line 'INFO' "Runs on: $($Entry.Runs)."
    Write-Line 'INFO' "$($Entry.Kind)"
    Write-Line 'INFO' "Way back: $(@($Entry.Back) -join ' ')"
    Write-Line 'WARN' 'DRY RUN OF CHAPTER 2: every step is shown and asked as it will be, and nothing is changed.'
    Write-Line 'WARN' 'No server, no directory and no cloud is touched. The names and figures in the texts are examples.'
}

# The list before the steps, as a phase of chapter 1 shows it: TODO for a step that will change something,
# INFO for a step that only reads.
function Write-ChapterTwoDryList {
    param([object[]]$Steps)
    Write-Title 'Dry run first: nothing is changed'
    foreach ($step in @($Steps)) {
        if ($step.Changes) { Write-Line 'TODO' "$($step.Id) $($step.Name): $("$($step.Ask)".TrimEnd('?'))" }
        else { Write-Line 'INFO' "$($step.Id) $($step.Name): it reads" }
    }
}

# Runs the steps of an entry as a dry run, in order, until the last one or a question answered with no.
# Returns @{ Exit; Rows }: Exit 0 when every step was shown, 2 when an answer stopped the entry.
function Invoke-ChapterTwoSteps {
    param([object[]]$Steps)
    $rows = @()
    $exit = 0
    for ($i = 0; $i -lt $Steps.Count; $i++) {
        $row = Invoke-DryStep -Step $Steps[$i] -Number ($i + 1) -Total $Steps.Count
        $rows += $row
        if ($row.Result -eq 'STOP') { $exit = 2; break }
    }
    return @{ Exit = $exit; Rows = @(Get-FlowRows -Steps $Steps -Rows $rows) }
}

# One entry of chapter 2, by its key (20 to 30). Returns its exit code.
function Invoke-ChapterTwoEntry {
    param([int]$Key)
    $entry = Get-ChapterTwoEntry -Key $Key
    Write-ChapterTwoEntryHead -Entry $entry
    $steps = @($entry.Steps | ForEach-Object { New-ChapterTwoStep -Data $_ })
    Write-ChapterTwoDryList -Steps $steps
    $run = Invoke-ChapterTwoSteps -Steps $steps
    Write-DetailStepRows -Rows $run.Rows
    Write-FlowSummary -Title "Entry $Key - $($entry.Title) (dry run)" -Rows $run.Rows
    return [int]$run.Exit
}
