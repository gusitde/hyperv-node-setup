# Task 9.4 for real: the parameters page. Every value of the new cluster that the parameters file holds, and what task
# 9.3 checked of it in this run, are written as one page next to the script, HyperV-Node.newcluster.html: for the
# people who own the addresses and the names, to agree on before a server is erased. The values are the rows that task
# 9.2 shows; the checks are the lines of task 9.3, each OK, MISSING or NOT CHECKED with what sets it right. When task
# 9.3 did not check in this run, the page says so in a line that reads NOT CHECKED: it never reads as ready on values
# that were not checked. A line is judged in the row of task 9.3 alone, as task 7.8 leaves the lines of step 7 to the
# tasks that read them. The task reads no server and changes none.

# The name of the page.
$script:NewClusterPageName = 'HyperV-Node.newcluster.html'

# The task, from its texts in the data file. It asks nothing.
function New-ChapterTwoRealStep9x4 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Page = ''; Lines = @(); Values = 0 }; Again = $true }
    $step.Ready = { param($c, $s) Get-NewClusterPageLeftOut }
    $step.Action = { param($c, $s) Invoke-NewClusterPageStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-NewClusterPageStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out, or '': the page shows the parameters that task 9.2 wrote.
function Get-NewClusterPageLeftOut {
    if ("$((Read-ChapterTwoParameters).cluster.name)") { return '' }
    return 'task 9.2 has not written the parameters of the new cluster yet: they are what this page shows'
}

# The lines of the page: those that task 9.3 read in this run, or one line NOT CHECKED that says that it did not.
function Get-NewClusterPageLines {
    param($Ctx)
    $checked = @($Ctx.Checked | Where-Object { $_ })
    if ($checked.Count -gt 0) { return $checked }
    $found = 'task 9.3 did not check the values in this run: it was left out, or it stopped before its reads'
    return @(New-ChapterTwoLine -Id 'P-0' -Text 'Task 9.3 has checked the values' -Result 'NOT CHECKED' -Found $found -Do 'Choose step 9 again, with task 9.3.')
}

# The line under the title of the page: when, by which version, and that the page changed nothing.
function Get-NewClusterPageMeta {
    $meta = "Read on $((Get-Date).ToString('yyyy-MM-dd HH:mm')) by Setup-HyperVNode $script:ScriptVersion, from the parameters file "
    return $meta + "$(Get-ChapterTwoParametersPath). Nothing was changed by this page: it shows what step 9 wrote and read."
}

# The work of the task: the values and the lines, as one page, written and shown.
function Invoke-NewClusterPageStep {
    param($Ctx, $Step)
    $file = Read-ChapterTwoParameters
    $rows = @(Get-ParametersRows -Sections $file)
    $lines = @(Get-NewClusterPageLines -Ctx $Ctx)
    $parts = @(@{ Title = 'The values'; Note = 'As task 9.2 wrote them into the parameters file.'; Lines = @(); Rows = $rows },
        @{ Title = 'What was checked'; Note = 'What task 9.3 read in this run, against what is there today.'; Lines = $lines; Rows = @() })
    $head = @{ Kind = 'PARAMETERS OF THE NEW CLUSTER'; Title = "The new cluster $($file.cluster.name): every value, and what was checked"
        Meta = (Get-NewClusterPageMeta) }
    $Step.Data.Page = Write-ReportPage -Name $script:NewClusterPageName -Html (Get-ReportPageHtml -Page $head -Parts $parts)
    $Step.Data.Lines = $lines
    $Step.Data.Values = $rows.Count
    Write-Line 'OK' "The page is in $($Step.Data.Page)"
    Write-Line 'INFO' 'Hand it to the people who own the addresses and the names: they agree on it before a server is erased.'
    Show-ReportPages -Paths @($Step.Data.Page)
}

# Reads the task back: the page is there, with its rows and lines counted. As task 7.8 does, the row says whether the
# page was written: a line that is MISSING or NOT CHECKED is judged in the row of task 9.3, which read it, and is not
# judged a second time here. When task 9.3 did not check in this run, no row says so: the line P-0 then makes the row
# of this task read GAPS.
function Test-NewClusterPageStep {
    param($Step)
    if (-not "$($Step.Data.Page)" -or -not (Test-Path -LiteralPath "$($Step.Data.Page)")) { return (New-StepCheck -Ok $false -Bad 'the page was not written') }
    $lines = @($Step.Data.Lines)
    $ok = @($lines | Where-Object { $_.Result -eq 'OK' }).Count
    $missing = @($lines | Where-Object { $_.Result -eq 'MISSING' }).Count
    $text = "the page is there: $($Step.Data.Values) rows of values; $($lines.Count) lines, $ok OK, $missing MISSING, " +
        "$($lines.Count - $ok - $missing) NOT CHECKED"
    $unread = (@($lines | Where-Object { "$($_.Id)" -eq 'P-0' }).Count -gt 0)
    if ($unread) { $text += '; not read in this run: task 9.3' }
    return (New-StepCheck -Ok $true -Good $text -Gaps:$unread)
}
