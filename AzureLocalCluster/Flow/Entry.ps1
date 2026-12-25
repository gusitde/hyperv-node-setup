# One step of chapter 2: what it is for, the list of its tasks, its tasks one by one, and its results table.
# In this build most tasks are a dry run: shown and asked as they will be, and nothing is changed. A task that this
# build has for real does its work between them (Tools/Step.ps1 is the first): the head of the step, the list and
# the results table say which is which.

# True when this build does the work of a task; any other task is a dry run, which only shows what it would do. A text that promises what
# a task does asks here first.
function Test-ChapterTwoTaskReal {
    param([string]$Id)
    return (Test-Path -LiteralPath "function:New-ChapterTwoRealStep$($Id -replace '\.', 'x')")
}

# True when a step still has a task that only shows itself. The page then marks a step that ran as shown as a
# dry run, never as done (Start/ChapterTwo.ps1 of HyperVNode). A step whose tasks are all real is none.
function Test-ChapterTwoEntryDry {
    param([int]$Key)
    $steps = @((Get-ChapterTwoEntry -Key $Key).Tasks | ForEach-Object { New-ChapterTwoFlowStep -Data $_ })
    return (@($steps | Where-Object { -not $_.Action }).Count -gt 0)
}

# A task of the data file as a task of the flow: the real task when this build has one for it (a function named
# New-ChapterTwoRealStep and the id with x for its dot: New-ChapterTwoRealStep7x1), else the task of the dry run.
function New-ChapterTwoFlowStep {
    param($Data)
    $maker = "New-ChapterTwoRealStep$("$($Data.Id)" -replace '\.', 'x')"
    if (Test-Path -LiteralPath "function:$maker") { return (& $maker -Data $Data) }
    return (New-ChapterTwoStep -Data $Data)
}

# The tasks that do their work for real, in words: 'task 7.1', 'tasks 7.1 and 7.2', 'tasks 7.1, 7.2 and 7.3';
# '' when the step has none.
function Get-ChapterTwoRealText {
    param([object[]]$Steps)
    $ids = @($Steps | Where-Object { $_.Action } | ForEach-Object { "$($_.Id)" })
    if ($ids.Count -eq 0) { return '' }
    if ($ids.Count -eq 1) { return "task $($ids[0])" }
    return "tasks $(@($ids[0..($ids.Count - 2)]) -join ', ') and $($ids[-1])"
}

# The lines that open a step: what it is for, where it runs, what kind of step it is, its way back, and which
# of its tasks do real work in this build: one, some, or all of them. A build for the lab says first that it is one.
function Write-ChapterTwoEntryHead {
    param($Entry, [object[]]$Steps = @())
    Write-Title "Step $($Entry.Key) - $($Entry.Title)"
    $lab = Get-LabBuildText
    if ($lab) { Write-ChapterTwoWrapped -Status 'WARN' -Text $lab }
    Write-Explain @($Entry.Lead)
    Write-Line 'INFO' "Runs on: $($Entry.Runs)."
    Write-Line 'INFO' "$($Entry.Kind)"
    Write-Line 'INFO' "Way back: $(@($Entry.Back) -join ' ')"
    $real = Get-ChapterTwoRealText -Steps $Steps
    $dry = @($Steps | Where-Object { -not $_.Action }).Count
    if ($real -and $dry -eq 0) {
        Write-Line 'WARN' 'IN THIS VERSION every task of this step does its work for real, each after its own questions.'
        return
    }
    if ($real) {
        $does = 'does its work for real, after its own question'
        if ($real -like 'tasks *') { $does = 'do their work for real, each after its own questions' }
        Write-Line 'WARN' "IN THIS VERSION $real $does. Every other task of this step is a DRY RUN:"
        Write-Line 'WARN' 'it is shown and asked as it will be, and changes nothing. The names and figures in the texts of those tasks are examples.'
        return
    }
    Write-Line 'WARN' 'DRY RUN OF CHAPTER 2: every task is shown and asked as it will be, and nothing is changed.'
    Write-Line 'WARN' 'No server, no directory and no cloud is touched. The names and figures in the texts are examples.'
}

# The list before the tasks, as a step of chapter 1 shows it: TODO for a task that will change something,
# INFO for a task that only reads, or that writes one file of its own and changes nothing else. A task that does
# real work in this build says so.
function Write-ChapterTwoDryList {
    param([object[]]$Steps)
    $title = 'Dry run first: nothing is changed'
    if (Get-ChapterTwoRealText -Steps $Steps) { $title = 'The tasks of this step' }
    Write-Title $title
    foreach ($step in @($Steps)) {
        $kind = ''
        if ($step.Action) { $kind = ' (real in this version)' }
        $does = 'it reads'
        if (@($step.Marks) -contains 'WRITES ONE FILE') { $does = 'it writes one file, and changes nothing else' }
        if (@($step.Marks) -contains 'WRITES FILES') { $does = 'it writes files of its own, and changes nothing else' }
        if ($step.Changes) { Write-Line 'TODO' "$($step.Id) $($step.Name)${kind}: $("$($step.Ask)".TrimEnd('?'))" }
        else { Write-Line 'INFO' "$($step.Id) $($step.Name)${kind}: $does" }
    }
}

# The exit of a step that a task stopped: 2 when an answer stopped it; 1 when a check of the task found what stops
# the step, or when nobody could answer its question. Nobody stopped it then: the step is not complete, and the
# first page must not say "stopped by you". The task engine marks a row that its check stopped with Found, and
# the steps of chapter 1 read the same mark (Get-FlowEnd); what they return for it is their own. After a question
# that nobody could answer no note is written (Start/ChapterTwo.ps1 of HyperVNode): the first page keeps what it
# showed, and the run ends with exit code 1.
function Get-ChapterTwoStopExit {
    param($Row)
    if ($Row.PSObject.Properties['Found'] -and $Row.Found) { return 1 }
    if (-not (Test-CanAsk)) { return 1 }
    return 2
}

# Runs the tasks of a step in order: a real task through the task engine of the wizard, any other as a dry run.
# It ends at the last task, at a question answered with no or that nobody could answer, at a task whose check
# stops the step, or at a task that failed. Returns @{ Exit; Rows }: Exit 0 when every task was shown or done, 1
# when a task read everything and found a line missing or not checked (the step goes on after such a task), when
# a check of a task stopped the step, or when nobody could answer a question; 2 when an answer stopped the step;
# 3 when a task failed. A sign-in to an iDRAC that a task of the step made is given back when the step ends,
# however it ends; before that, what an install opened on this server is closed, and its image is deleted.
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
            if ($row.Result -eq 'STOP') { $exit = Get-ChapterTwoStopExit -Row $row; break }
        }
    }
    finally {
        Close-ChapterTwoInstall -Ctx $Ctx
        Close-ChapterTwoIdrac -Ctx $Ctx
    }
    return @{ Exit = $exit; Rows = @(Get-FlowRows -Steps $Steps -Rows $rows) }
}

# True when a real task of a step changes something: a server, a cluster, the directory, Azure or a switch. Such a step does not
# start from a folder of the wizard that others can change (Stop-AtOpenFolder of HyperVNode): what is saved there names the servers
# that step 14 erases and the files that step 16 deletes. A step that only reads, or writes files of the wizard, can be chosen. The
# WARN at the start names these steps (Start/Folder.ps1 of HyperVNode; tests/Chapter2.OpenFolder.Tests.ps1 compares the two).
function Test-ChapterTwoEntryChanges {
    param([object[]]$Steps)
    return (@($Steps | Where-Object { $_.Action -and $_.Changes }).Count -gt 0)
}

# One step of chapter 2, by its key (7 to 18). Returns its exit code: 1, and no task has begun, when the step changes something and
# the folder of the wizard is open to others.
function Invoke-ChapterTwoEntry {
    param([int]$Key)
    $entry = Get-ChapterTwoEntry -Key $Key
    $steps = @($entry.Tasks | ForEach-Object { New-ChapterTwoFlowStep -Data $_ })
    if ((Test-ChapterTwoEntryChanges -Steps $steps) -and (Stop-AtOpenFolder -What "Step $Key")) { return 1 }
    Write-ChapterTwoEntryHead -Entry $entry -Steps $steps
    Write-ChapterTwoDryList -Steps $steps
    $run = Invoke-ChapterTwoSteps -Steps $steps
    Write-DetailStepRows -Rows $run.Rows
    $kind = 'dry run'
    $real = Get-ChapterTwoRealText -Steps $steps
    if ($real) { $kind = "$real real, the others a dry run" }
    if ($real -and @($steps | Where-Object { -not $_.Action }).Count -eq 0) { $kind = 'every task real' }
    Write-FlowSummary -Title "Step $Key - $($entry.Title)" -Kind $kind -Rows $run.Rows
    return [int]$run.Exit
}
