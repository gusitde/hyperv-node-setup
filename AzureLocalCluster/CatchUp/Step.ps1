# The catch-up (letter C of the first page): a cluster that was built without this wizard is read, its real values are taken over,
# and what is left is shown. Its six tasks are data (CatchUp/Tasks.psd1) and run through the task engine, as the tasks of a step do. No
# server is changed. What a task reads stays in $Ctx.CatchUp for the tasks after it: Own (the files of this wizard), New (the new
# cluster), Old (the old one), Here (the VMs on this server), Room (what the lines K-4 and K-5 mean for the order of the work), Changes,
# Taken and LeftOut (what task CU.5 found different, whether the file has it, and why it could not compare), Asked (its question was put and
# not answered with yes), and Lines (for the page).

# The texts of the catch-up. A file that is missing or cannot be read is said in a plain sentence.
function Get-CatchUpEntry {
    $name = 'AzureLocalCluster\CatchUp\Tasks.psd1'
    $file = Join-Path $PSScriptRoot 'Tasks.psd1'
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { throw "its tasks are missing ($name). Copy the whole folder from the zip again." }
    $entry = $null
    try { $entry = Import-PowerShellDataFile -LiteralPath $file } catch { $entry = $null }
    if ($null -eq $entry -or "$($entry.Key)" -ne 'C' -or @($entry.Tasks).Count -eq 0) {
        throw "its tasks cannot be read ($name is not as the zip holds it). Copy the whole folder from the zip again."
    }
    return $entry
}

# One task from its texts. Its action says in Data.Said what it read, and in Data.Gaps whether something of it is missing or was not
# read: the row then reads GAPS, and the run goes on. A task that is done once more forgets its gaps first. $More: what else the task
# engine needs for it.
function Get-CatchUpTask {
    param($Data, [scriptblock]$Action, [hashtable]$More = @{})
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Ask = "$($Data.Ask)"; Data = @{ Said = ''; Gaps = $false; Work = $Action }; Again = $true }
    $step.Action = { param($c, $s) $s.Data.Gaps = $false; & $s.Data.Work $c $s }
    $step.Check = { param($c, $s) New-StepCheck -Ok $true -Good "$($s.Data.Said)" -Gaps:([bool]$s.Data.Gaps) }
    foreach ($key in @($More.Keys)) { $step[$key] = $More[$key] }
    return (New-FlowStep @step)
}

function New-ChapterTwoRealStepCUx1 {
    param($Data)
    return (Get-CatchUpTask -Data $Data -Action { param($c, $s) Read-CatchUpOwn -Ctx $c -Step $s })
}

function New-ChapterTwoRealStepCUx2 {
    param($Data)
    return (Get-CatchUpTask -Data $Data -Action { param($c, $s) Read-CatchUpNew -Ctx $c -Step $s })
}

function New-ChapterTwoRealStepCUx3 {
    param($Data)
    return (Get-CatchUpTask -Data $Data -Action { param($c, $s) Read-CatchUpOld -Ctx $c -Step $s })
}

function New-ChapterTwoRealStepCUx4 {
    param($Data)
    return (Get-CatchUpTask -Data $Data -Action { param($c, $s) Read-CatchUpHere -Ctx $c -Step $s })
}

# The one task that asks: after a no nothing is written, and the list of what is left still comes.
function New-ChapterTwoRealStepCUx5 {
    param($Data)
    $more = @{ Changes = 'own files'; OnNo = 'skip'; Choose = { param($c, $s) Get-CatchUpTakeLeftOut -Ctx $c -Step $s } }
    $more.Check = { param($c, $s) Test-CatchUpTaken -Ctx $c -Step $s }
    return (Get-CatchUpTask -Data $Data -More $more -Action { param($c, $s) Save-CatchUpTaken -Ctx $c -Step $s })
}

function New-ChapterTwoRealStepCUx6 {
    param($Data)
    return (Get-CatchUpTask -Data $Data -Action { param($c, $s) Write-CatchUpLeft -Ctx $c -Step $s })
}

# The first line of what an error says, without the words of PowerShell around it.
function Get-CatchUpWhy {
    param($Problem)
    return (("$($Problem.Exception.Message)" -split "`r?`n")[0]).Trim().TrimEnd('.')
}

# The first part of a computer's name, as clusters and servers are compared.
function Get-CatchUpShort {
    param([string]$Name)
    return ("$Name".Trim() -split '\.')[0]
}

# Shows the lines of a task and keeps them for the page: a line that was read once more takes the place of the one before it. They say
# what the row of the task reads. $Advice: the lines whose MISSING says how the work goes best, by their ids. What they say was read: they
# are shown as a warning, and they are no gap.
function Write-CatchUpLines {
    param($Ctx, $Step, [object[]]$Lines, [string[]]$Advice = @())
    Write-ChapterTwoLines -Lines $Lines -Warn $Advice
    $ids = @($Lines | ForEach-Object { "$($_.Id)" })
    $Ctx.CatchUp.Lines = @($Ctx.CatchUp.Lines | Where-Object { $_ -and $ids -notcontains "$($_.Id)" }) + @($Lines)
    $open = @($Lines | Where-Object { "$($_.Result)" -ne 'OK' -and -not ("$($_.Result)" -eq 'MISSING' -and $Advice -contains "$($_.Id)") })
    if ($open.Count -gt 0) { $Step.Data.Gaps = $true }
}

# What opens the catch-up: what it is for, what it changes, its way back, and its tasks in a few words each.
function Write-CatchUpHead {
    param($Entry)
    Write-Title "$($Entry.Title)"
    Write-Explain @($Entry.Lead)
    Write-Line 'INFO' "Runs on: $($Entry.Runs)."
    Write-Line 'INFO' "$($Entry.Kind)"
    Write-ChapterTwoWrapped -Status 'INFO' -Text "Way back: $(@($Entry.Back) -join ' ')"
    Write-Title 'The tasks of the catch-up'
    foreach ($task in @($Entry.Tasks)) { Write-Line 'INFO' "$($task.Id) $($task.Name): $($task.Does)" }
}

# The catch-up, started from the first page. Returns its exit code, as a step does. After a no to its question nothing was taken over, and
# its own list says that this is left: that is 2, stopped by the person, and not done.
function Invoke-CatchUp {
    param($Cfg)
    if (-not (Test-CanAsk)) {
        Write-Line 'WARN' 'This session cannot ask: the clusters are named at the console of this server. Nothing was read or written.'
        return 1
    }
    $entry = Get-CatchUpEntry
    $steps = @($entry.Tasks | ForEach-Object { New-ChapterTwoFlowStep -Data $_ })
    Write-CatchUpHead -Entry $entry
    $ctx = @{ Exit = $null; Restart = $false; Cfg = $Cfg; CatchUp = @{ Own = $null; New = $null; Old = $null; Here = $null; Room = @{}
            Changes = @(); Taken = $false; Asked = $false; LeftOut = ''; Lines = @() } }
    $run = Invoke-ChapterTwoSteps -Steps $steps -Ctx $ctx
    Write-DetailStepRows -Rows $run.Rows
    Write-FlowSummary -Title 'Catch up' -Kind 'no server was changed' -Rows $run.Rows
    $code = [int]$run.Exit
    if ($code -eq 0 -and $ctx.CatchUp.Asked) { $code = 2 }
    return $code
}
