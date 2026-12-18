# Task 7.8 for real: the result. What the tasks of step 7 read in this run is written as one page next to the
# script, HyperV-Node.rights.html: every right and requirement as one line, OK, MISSING or NOT CHECKED, and a line
# that is not OK says what sets it right. It is the page for the administrator who gives the rights (step 8), and
# for the people who must agree to them. A part that no task read in this run stands in the page as NOT CHECKED:
# the page never reads as ready on the half that was read. The task reads no server and changes none.

# The parts of the page with lines that are judged, in their order: the key of the part, the task that reads it,
# and its title.
$script:ResultParts = @(@{ Key = 'subscription'; Task = '7.3'; Title = 'The Azure subscription' }
    @{ Key = 'azure'; Task = '7.4'; Title = 'The rights of the Azure account' }
    @{ Key = 'directory'; Task = '7.5'; Title = 'The rights of the Active Directory account' })

# The name of the page.
$script:ResultPageName = 'HyperV-Node.rights.html'

# The task, from its texts in the data file. It asks nothing.
function New-ChapterTwoRealStep7x8 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Page = ''; Lines = @(); Open = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-ResultLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-ResultStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-ResultStep -Step $s }
    return (New-FlowStep @step)
}

# Keeps the lines that a task of step 7 read, for the page of the same run.
function Add-ResultPart {
    param($Ctx, [string]$Key, $Lines, [string]$Note = '')
    $part = @($script:ResultParts | Where-Object { $_.Key -eq $Key })[0]
    Add-ServerReportPart -Ctx $Ctx -Key $Key -Title "$($part.Title)" -Lines $Lines -Note $Note
}

# Why the task is left out, or '': the page needs something that was read in this run.
function Get-ResultLeftOut {
    param($Ctx)
    if ($Ctx.Report -and @($script:ResultParts | Where-Object { $Ctx.Report.ContainsKey($_.Key) }).Count -gt 0) { return '' }
    return 'no task of this step read a right or a requirement in this run: there is nothing to write. Choose the step again, with its tasks'
}

# A part that no task read in this run, as one line that reads NOT CHECKED.
function Get-ResultOpenPart {
    param($Part)
    $found = 'no task read this part in this run: the task was left out, or it stopped before its read'
    $line = New-ChapterTwoLine -Id "T-$($Part.Task)" -Text "Task $($Part.Task) has read it" -Result 'NOT CHECKED' -Found $found `
        -Do "Choose step 7 again, with task $($Part.Task)."
    return @{ Title = "$($Part.Title)"; Note = ''; Lines = @($line); Rows = @() }
}

# The parts of the page: the answers of task 7.2 and the tools of task 7.1 as they were shown, when they were read,
# then every part with lines, read or not.
function Get-ResultPageParts {
    param($Ctx)
    $parts = @('who', 'tools' | Where-Object { $Ctx.Report.ContainsKey($_) } | ForEach-Object { $Ctx.Report[$_] })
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
    return $meta + "Directory $($file.directory.unitPlace). Nothing was changed: step 8 gives what is missing, each right after its own question."
}

# The work of the task: the page is written, named, and opened on a desktop.
function Invoke-ResultStep {
    param($Ctx, $Step)
    $parts = @(Get-ResultPageParts -Ctx $Ctx)
    $head = @{ Kind = 'RIGHTS AND REQUIREMENTS'; Title = 'May the work on the new cluster begin?'; Meta = (Get-ResultMeta) }
    $Step.Data.Lines = @($parts | ForEach-Object { @($_.Lines) } | Where-Object { $_ })
    $Step.Data.Open = @($script:ResultParts | Where-Object { -not $Ctx.Report.ContainsKey($_.Key) } | ForEach-Object { "$($_.Task)" })
    $Step.Data.Page = Write-ReportPage -Name $script:ResultPageName -Html (Get-ReportPageHtml -Page $head -Parts $parts)
    Write-Line 'OK' "The page of the rights and requirements is in $($Step.Data.Page)"
    Show-ReportPages -Paths @($Step.Data.Page)
}

# Reads the task back: the page is there, with its lines counted. A part that no task read makes the row read GAPS.
function Test-ResultStep {
    param($Step)
    if (-not "$($Step.Data.Page)" -or -not [System.IO.File]::Exists("$($Step.Data.Page)")) { return (New-StepCheck -Ok $false -Bad 'the page is not there') }
    $lines = @($Step.Data.Lines)
    $ok = @($lines | Where-Object { $_.Result -eq 'OK' }).Count
    $missing = @($lines | Where-Object { $_.Result -eq 'MISSING' }).Count
    $text = "the page is there: $($lines.Count) lines, $ok OK, $missing MISSING"
    if ($lines.Count - $ok - $missing -gt 0) { $text += ", $($lines.Count - $ok - $missing) NOT CHECKED" }
    $open = @($Step.Data.Open)
    if ($open.Count -gt 0) { $text += "; not read in this run: task $($open -join ', ')" }
    return (New-StepCheck -Ok $true -Good $text -Gaps:($open.Count -gt 0))
}
