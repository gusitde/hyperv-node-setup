# Task 13.6 for real: the reports of the assessment. What the tasks of this step read in this run is written as
# pages next to the script, for the people who must act on it: the readiness of the server (its hardware and
# Microsoft's own checker), the way to Azure (for the people of the firewall), and the cables and the switch (for
# the people of the network). A page is written for what was read: the part about the switch is not mandatory, and
# a run that left it out gets no page about it. The task reads nothing from any server and changes none: it writes
# the pages, and opens them where this server has a desktop. The pages are built in Report/Pages.ps1.

# The pages, and the parts of the run that each one holds. {0} is the name of the server in the new cluster. Keys:
# the parts with lines that are judged, each from a task of its own. More: further parts of the same tasks, which
# are shown when they are there (the rules for the firewall, and its table of every address).
$script:ServerReportPages = @(
    @{ File = 'readiness'; Kind = 'READINESS REPORT'; Title = 'Is {0} ready for Azure Local?'; Keys = @('hardware', 'checker') }
    @{ File = 'firewall'; Kind = 'FIREWALL REPORT'; Title = 'The way from {0} to Azure'; Keys = @('firewall'); More = @('rules', 'addresses') }
    @{ File = 'switch'; Kind = 'SWITCH AND CABLES REPORT'; Title = 'What the network ports of {0} hear'; Keys = @('cables') })

# The task of this step behind each part, and the name of the part: a page says which of its parts no task read.
$script:ServerReportTasks = @{ hardware = @('13.2', 'Hardware'); checker = @('13.3', "Microsoft's readiness checker")
    firewall = @('13.4', 'The way to Azure'); cables = @('13.5', 'Cables and switch') }

# The task, from its texts in the data file. It asks nothing.
function New-ChapterTwoRealStep13x6 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Pages = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-ServerReportLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-ServerReportStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-ServerReportStep -Step $s }
    return (New-FlowStep @step)
}

# What a task of this step read, kept for the reports of the same run. $Rows: what the task showed as a table. The
# parts live as long as one run of the step, and task 13.1 empties them when it names the server (Server/Step.ps1):
# a page never holds what was read in another run, or on another server.
function Add-ServerReportPart {
    param($Ctx, [string]$Key, [string]$Title, $Lines, $Rows = @(), [string]$Note = '')
    if (-not $Ctx.Report) { $Ctx.Report = @{} }
    $Ctx.Report[$Key] = @{ Title = $Title; Note = $Note; Lines = @($Lines | Where-Object { $_ }); Rows = @($Rows | Where-Object { $_ }) }
}

# Why the task is left out, or '': a report needs something that was read in this run.
function Get-ServerReportLeftOut {
    param($Ctx)
    if ($Ctx.Report -and @($Ctx.Report.Keys).Count -gt 0) { return '' }
    return 'no task of this step read the server in this run: there is nothing to report. Choose the step again, with its tasks'
}

# The name of a page: one per server of the plan, so that the report of one server never replaces another's.
# $Names: the name in the new cluster, then the service tag, then the name of today; the first that gives a file
# name is taken, so that a name with no usable character never makes two servers share a page.
function Get-ServerReportName {
    param([string]$File, [string[]]$Names)
    $safe = @($Names | ForEach-Object { ("$_" -replace '[^A-Za-z0-9\-]', '').ToUpperInvariant() } | Where-Object { $_ })
    if ($safe.Count -eq 0) { $safe = @('SERVER') }
    return "HyperV-Node.$File-$($safe[0]).html"
}

# A part of a page that no task read in this run, as one line that reads NOT CHECKED: a page never reads as ready
# on the half of it that was read.
function Get-ServerReportOpenPart {
    param([string]$Key)
    $task = @($script:ServerReportTasks[$Key])
    $found = 'no task read this part in this run: the task was left out, or it stopped before its read'
    $line = New-ChapterTwoLine -Id "T-$($task[0])" -Text "Task $($task[0]) has read the server" -Result 'NOT CHECKED' -Found $found `
        -Do "Choose this step again, with task $($task[0])."
    return @{ Title = "$($task[1])"; Note = ''; Lines = @($line); Rows = @() }
}

# One page, when one of its parts was read: written, and its path returned. '' when none of its parts was read. A
# part of the page that was not read stands in it as a line that reads NOT CHECKED.
function Write-ServerReportPage {
    param($Ctx, $Page)
    if (@($Page.Keys | Where-Object { $Ctx.Report.ContainsKey($_) }).Count -eq 0) { return '' }
    $parts = @($Page.Keys | ForEach-Object { if ($Ctx.Report.ContainsKey($_)) { $Ctx.Report[$_] } else { Get-ServerReportOpenPart -Key $_ } })
    $parts += @($Page.More | Where-Object { $_ -and $Ctx.Report.ContainsKey($_) } | ForEach-Object { $Ctx.Report[$_] })
    $plan = "$($Ctx.Server.Plan.name)"
    $today = "$($Ctx.Server.Name)"
    $meta = "Read on $((Get-Date).ToString('yyyy-MM-dd HH:mm')) by Setup-HyperVNode $script:ScriptVersion, as $(Get-CurrentAccount). "
    $meta += "The server: $plan in the new cluster, reached today as $today, service tag $($Ctx.Server.Plan.serviceTag). Nothing was changed."
    $head = @{ Kind = "$($Page.Kind)"; Title = ("$($Page.Title)" -f $plan); Meta = $meta }
    $name = Get-ServerReportName -File "$($Page.File)" -Names @($plan, "$($Ctx.Server.Plan.serviceTag)", $today)
    return (Write-ReportPage -Name $name -Html (Get-ReportPageHtml -Page $head -Parts $parts))
}

# The work of the task: each page that has something to say is written, named, and opened on a desktop.
function Invoke-ServerReportStep {
    param($Ctx, $Step)
    $written = @()
    foreach ($page in $script:ServerReportPages) {
        $path = Write-ServerReportPage -Ctx $Ctx -Page $page
        if (-not $path) { Write-Line 'INFO' "No $("$($page.Kind)".ToLower()): its part of the step was not read in this run."; continue }
        $written += $path
        Write-Line 'OK' "The $("$($page.Kind)".ToLower()) is in $path"
    }
    $Step.Data.Pages = $written
    if (-not ((Test-CanAsk) -and (Test-DesktopDialog))) { return }
    foreach ($path in $written) {
        try { Start-Process -FilePath (Join-Path "$env:SystemRoot" 'explorer.exe') -ArgumentList "`"$path`"" } catch { $null = $_ }
    }
}

# Reads the task back: every page that was written is there.
function Test-ServerReportStep {
    param($Step)
    $pages = @($Step.Data.Pages)
    $gone = @($pages | Where-Object { -not [System.IO.File]::Exists("$_") })
    if ($pages.Count -eq 0 -or $gone.Count -gt 0) { return (New-StepCheck -Ok $false -Bad "a report page is not there: $($gone -join ', ')") }
    $names = @($pages | ForEach-Object { [System.IO.Path]::GetFileName("$_") })
    return (New-StepCheck -Ok $true -Good "$($pages.Count) report page(s) written: $($names -join ', ')")
}
