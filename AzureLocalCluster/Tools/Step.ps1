# Task 7.1 for real: the tools of this server. The first task of chapter 2 that does its work: it reads which tools for
# Azure and for Active Directory are on this server and, when one is missing, asks once and installs the missing ones.
# Its texts stand in the data file of step 7, like those of every task; what is missing now is added to them, so
# that the question is asked about exactly what will be installed.

# The missing tools of a state, as their names.
function Get-ToolsStepMissing {
    param([object[]]$State)
    return @($State | Where-Object { $_.State -ne 'there' } | ForEach-Object { $_.Tool.Name })
}

# The command line of the task for what is missing now, as the task will run it.
function Get-ToolsStepCommand {
    param([object[]]$State)
    $missing = @($State | Where-Object { $_.State -ne 'there' })
    $modules = @($missing | Where-Object { $_.Tool.Kind -eq 'gallery' } | ForEach-Object { $_.Tool.Name })
    $features = @($missing | Where-Object { $_.Tool.Kind -eq 'feature' } | ForEach-Object { $_.Tool.Name })
    $parts = @()
    if ($modules.Count -gt 0) { $parts += "Install-PackageProvider NuGet; Install-Module $($modules -join ', ') -Repository PSGallery -Scope AllUsers" }
    if ($features.Count -gt 0) { $parts += "Install-WindowsFeature $($features -join ', ')" }
    if ($parts.Count -eq 0) { return 'Get-Module -ListAvailable; Get-WindowsFeature (reads only)' }
    return ($parts -join '; ')
}

# The task, from its texts in the data file and from what is on this server now. With nothing missing it only reads.
function New-ChapterTwoRealStep7x1 {
    param($Data)
    $state = @(Get-ChapterTwoToolState)
    $missing = @(Get-ToolsStepMissing -State $state)
    $now = "On this server now: $($state.Count - $missing.Count) of $($state.Count) are there."
    if ($missing.Count -gt 0) { $now += " Missing: $($missing -join ', ')." }
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; What = @($Data.What) + @($now); Why = @($Data.Why); Risk = @($Data.Risk)
        Command = (Get-ToolsStepCommand -State $state); Data = @{ Reads = "$($Data.Reads)"; State = $state }; Again = $true }
    if ($missing.Count -gt 0) {
        $step.Changes = 'server'
        $step.Ask = "Install the $($missing.Count) missing tool(s) on this server?"
        $step.OnNo = 'skip'
    }
    $step.Ready = { param($c, $s) Get-ToolsStepLeftOut -Step $s }
    $step.Action = { param($c, $s) Invoke-ToolsStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-ToolsStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': tools are missing and this session cannot ask. Nothing is installed then.
function Get-ToolsStepLeftOut {
    param($Step)
    $missing = @(Get-ToolsStepMissing -State @($Step.Data.State))
    if ($missing.Count -eq 0 -or (Test-CanAsk)) { return '' }
    return "this session cannot ask: $($missing.Count) tool(s) are missing ($($missing -join ', ')), and nothing was installed"
}

# The work of the task: installs what is missing, reads the tools again, and shows the list.
function Invoke-ToolsStep {
    param($Ctx, $Step)
    $Ctx.Restart = [bool](Install-ChapterTwoTools -State @($Step.Data.State))
    $Step.Data.State = @(Get-ChapterTwoToolState)
    Write-Table (Get-ChapterTwoToolRows -State @($Step.Data.State))
    $line = Get-ToolsResultLine -State @($Step.Data.State)
    Add-ResultPart -Ctx $Ctx -Key 'tools' -Lines @($line) -Rows (Get-ChapterTwoToolRows -State @($Step.Data.State))
}

# The line of the result page of step 7 about the tools: every tool is on this server, or which are not.
function Get-ToolsResultLine {
    param([object[]]$State)
    $text = 'The tools of Microsoft that the work needs are on this server'
    $missing = @(Get-ToolsStepMissing -State $State)
    if ($missing.Count -eq 0) { return (New-ChapterTwoLine -Id 'TL-1' -Text $text -Result 'OK' -Found "$($State.Count) of $($State.Count) are there") }
    $do = 'Task 7.1 installs them, after your yes.'
    return (New-ChapterTwoLine -Id 'TL-1' -Text $text -Result 'MISSING' -Found "not on this server: $($missing -join ', ')" -Do $do)
}

# Reads the task back: every tool is there, Windows asks for no restart, and every module is signed by Microsoft.
function Test-ToolsStep {
    param($Ctx, $Step)
    $state = @($Step.Data.State)
    $modules = @($state | Where-Object { $_.Tool.Kind -eq 'gallery' })
    $good = "the $($modules.Count) modules (each signed by Microsoft) and the $($state.Count - $modules.Count) Windows features are on this server"
    $restart = 'Windows asks for a restart after the features: restart this server, then choose step 7 again'
    if ($Ctx.Restart) { return (New-StepCheck -Ok $false -Good $good -Bad $restart) }
    $missing = @(Get-ToolsStepMissing -State $state)
    if ($missing.Count -gt 0) { return (New-StepCheck -Ok $false -Good $good -Bad "still not on this server: $($missing -join ', ')") }
    $doubt = @($modules | ForEach-Object { Get-ChapterTwoModuleDoubt -Name $_.Tool.Name } | Where-Object { $_ })
    return (New-StepCheck -Ok ($doubt.Count -eq 0) -Good $good -Bad ($doubt -join '; '))
}
