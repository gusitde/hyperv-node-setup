# Task 7.8 for real: the result. What the tasks of step 7 read in this run is written as one page next to the
# script, HyperV-Node.rights.html: every right and requirement as one line, OK, MISSING or NOT CHECKED, and a line
# that is not OK says what sets it right. It is the page for the administrator who gives the rights (step 8), and
# for the people who must agree to them. Every task of the step that judges something has its part in the page: a
# part that no task read in this run, and a part whose task is still a dry run in this version, stands in it as
# NOT CHECKED. The page never reads as ready on less than the step. The task reads no server and changes none.

# The parts of the page with lines that are judged, in their order: the key of the part, the task that reads it,
# and its title.
$script:ResultParts = @(@{ Key = 'tools'; Task = '7.1'; Title = 'The tools of this server' }
    @{ Key = 'subscription'; Task = '7.3'; Title = 'The Azure subscription' }
    @{ Key = 'azure'; Task = '7.4'; Title = 'The rights of the Azure account' }
    @{ Key = 'directory'; Task = '7.5'; Title = 'The rights of the Active Directory account' }
    @{ Key = 'servers'; Task = '7.6'; Title = 'The rights of the account on the servers' }
    @{ Key = 'other'; Task = '7.7'; Title = 'Other requirements' })

# The name of the page.
$script:ResultPageName = 'HyperV-Node.rights.html'

# The task, from its texts in the data file. It asks nothing.
function New-ChapterTwoRealStep7x8 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Page = ''; Lines = @(); Open = @(); Dry = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-ResultLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-ResultStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-ResultStep -Step $s }
    return (New-FlowStep @step)
}

# Keeps the lines that a task of step 7 read, for the page of the same run. $Rows: what the task showed as a table.
function Add-ResultPart {
    param($Ctx, [string]$Key, $Lines, [string]$Note = '', $Rows = @())
    $part = @($script:ResultParts | Where-Object { $_.Key -eq $Key })[0]
    Add-ServerReportPart -Ctx $Ctx -Key $Key -Title "$($part.Title)" -Lines $Lines -Rows $Rows -Note $Note
}

# True when the task of a part does its work in this version: a task that is still a dry run reads nothing.
function Test-ResultPartReal {
    param($Part)
    return (Test-Path -LiteralPath "function:New-ChapterTwoRealStep$("$($Part.Task)" -replace '\.', 'x')")
}

# Why the task is left out, or '': the page needs a right or a requirement that a task read in this run. The tools
# of this server alone make no such page: in a session that cannot ask, task 7.1 still reads them.
function Get-ResultLeftOut {
    param($Ctx)
    $read = @($script:ResultParts | Where-Object { $_.Key -ne 'tools' -and $Ctx.Report -and $Ctx.Report.ContainsKey($_.Key) })
    if ($read.Count -gt 0) { return '' }
    return 'no task of this step read a right or a requirement in this run: there is nothing to write. Choose the step again, with its tasks'
}

# A part that was not read, as one line that reads NOT CHECKED: no task read it in this run, or its task is a dry
# run in this version and reads nothing yet.
function Get-ResultOpenPart {
    param($Part)
    $found = 'no task read this part in this run: the task was left out, or it stopped before its read'
    $do = "Choose step 7 again, with task $($Part.Task)."
    if (-not (Test-ResultPartReal -Part $Part)) {
        $found = "this version of the wizard does not read it yet: task $($Part.Task) is a dry run"
        $do = 'Check it yourself before the work begins.'
    }
    $line = New-ChapterTwoLine -Id "T-$($Part.Task)" -Text "Task $($Part.Task) has read it" -Result 'NOT CHECKED' -Found $found -Do $do
    return @{ Title = "$($Part.Title)"; Note = ''; Lines = @($line); Rows = @() }
}

# The parts of the page: the answers of task 7.2 as they were shown, when they were read, then every part with
# lines, read or not.
function Get-ResultPageParts {
    param($Ctx)
    $parts = @('who' | Where-Object { $Ctx.Report.ContainsKey($_) } | ForEach-Object { $Ctx.Report[$_] })
    foreach ($part in $script:ResultParts) {
        if ($Ctx.Report.ContainsKey($part.Key)) { $parts += $Ctx.Report[$part.Key] } else { $parts += Get-ResultOpenPart -Part $part }
    }
    return $parts
}

# The line under the title of the page: when, by whom, whose rights and where.
function Get-ResultMeta {
    $file = Read-ChapterTwoParameters
    $meta = "Read on $((Get-Date).ToString('yyyy-MM-dd HH:mm')) by Setup-HyperVNode $script:ScriptVersion, as $(Get-CurrentAccount). "
    $meta += "Who does the work: $($file.who.worker.directoryAccount); in Azure $($file.who.worker.azureAccount). "
    $meta += "Where: the subscription $($file.azure.subscriptionName), the resource group $($file.azure.resourceGroup); in Active "
    $meta += "Directory $($file.directory.unitPlace). Nothing was changed. A line that is missing says who gives it; "
    return $meta + 'step 8 gives a right only after its own question.'
}

# The work of the task: the page is written, named, and opened on a desktop. Open: the tasks that do their work
# in this version and did not read in this run. Dry: the tasks that are a dry run in this version.
function Invoke-ResultStep {
    param($Ctx, $Step)
    $parts = @(Get-ResultPageParts -Ctx $Ctx)
    $head = @{ Kind = 'RIGHTS AND REQUIREMENTS'; Title = 'May the work on the new cluster begin?'; Meta = (Get-ResultMeta) }
    $unread = @($script:ResultParts | Where-Object { -not $Ctx.Report.ContainsKey($_.Key) })
    $Step.Data.Lines = @($parts | ForEach-Object { @($_.Lines) } | Where-Object { $_ })
    $Step.Data.Open = @($unread | Where-Object { Test-ResultPartReal -Part $_ } | ForEach-Object { "$($_.Task)" })
    $Step.Data.Dry = @($unread | Where-Object { -not (Test-ResultPartReal -Part $_) } | ForEach-Object { "$($_.Task)" })
    $Step.Data.Page = Write-ReportPage -Name $script:ResultPageName -Html (Get-ReportPageHtml -Page $head -Parts $parts)
    Write-Line 'OK' "The page is in $($Step.Data.Page)"
    Show-ReportPages -Paths @($Step.Data.Page)
}

# Reads the task back: the page is there, with its lines counted. The row of this task says whether the page was
# written: a line that is MISSING or NOT CHECKED is judged in the row of the task that read it, which reads GAPS,
# and is not judged a second time here. A task that does its work in this version and did not read in this run
# has no row that says so: that makes the row of this task read GAPS. A task that is a dry run in this version is named: the page
# holds it as NOT CHECKED, and the row of that task itself says that it is a dry run.
function Test-ResultStep {
    param($Step)
    if (-not "$($Step.Data.Page)" -or -not [System.IO.File]::Exists("$($Step.Data.Page)")) { return (New-StepCheck -Ok $false -Bad 'the page is not there') }
    $lines = @($Step.Data.Lines)
    $ok = @($lines | Where-Object { $_.Result -eq 'OK' }).Count
    $missing = @($lines | Where-Object { $_.Result -eq 'MISSING' }).Count
    $text = "the page is there: $($lines.Count) lines, $ok OK, $missing MISSING, $($lines.Count - $ok - $missing) NOT CHECKED"
    $open = @($Step.Data.Open)
    if ($open.Count -gt 0) { $text += "; not read in this run: task $($open -join ', ')" }
    if (@($Step.Data.Dry).Count -gt 0) { $text += "; not read by this version: task $(@($Step.Data.Dry) -join ', ')" }
    return (New-StepCheck -Ok $true -Good $text -Gaps:($open.Count -gt 0))
}
