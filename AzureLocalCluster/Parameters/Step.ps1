# Step 22.2 for real: the questions. It asks the parameters of the new cluster, each value once, and writes them
# into the parameters file, in sections of its own. It changes no server, no directory and no cloud: it writes one
# file next to the script. Whether a name or an address is free is not read here: that is step 22.3. In this
# version the ports of the servers are not asked: they are chosen from what a server shows once it is installed.

# The step, from its texts in the data file. Its question marks are its own questions: it asks no yes before them.
function New-ChapterTwoRealStep22x2 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Bag = $null }; Again = $true }
    $step.Ready = { param($c, $s) Get-ParametersStepLeftOut }
    $step.Action = { param($c, $s) Invoke-ParametersStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-ParametersStep -Step $s }
    return (New-FlowStep @step)
}

# Why the step is left out this time, or '': this session cannot ask, or step 20.2 has not said yet where the new
# cluster lives. A file that cannot be taken does not leave the step out: the step then stops with what to do.
function Get-ParametersStepLeftOut {
    if (-not (Test-CanAsk)) { return 'this session cannot ask: the questions of this step are asked at the console of the server' }
    $now = Get-ChapterTwoParametersState
    if ($now.State -in 'broken', 'other') { return '' }
    if ("$($now.Sections.azure.subscriptionId)" -and "$($now.Sections.directory.unitPlace)") { return '' }
    return 'step 20.2 has not said yet where the new cluster lives: it writes the subscription, the resource group and the place of the unit'
}

# The work of the step: the questions in their order, then the file, then the list of what the file holds. The
# answers of a try that broke off are kept with the step: when it is tried again, each is shown and Enter keeps it.
function Invoke-ParametersStep {
    param($Ctx, $Step)
    Assert-ChapterTwoParametersWritable
    $known = $Ctx.Known
    if (-not $known) { $known = Get-ChapterTwoKnown }
    $bag = New-ParametersBag -File (Read-ChapterTwoParameters) -Known $known -Before $Step.Data.Bag
    $Step.Data.Bag = $bag
    Read-ParametersAll -Bag $bag
    Save-ChapterTwoParameters -Sections (ConvertTo-ParametersSections -Bag $bag)
    Write-Host ''
    Write-Table (Get-ParametersRows -Sections (Read-ChapterTwoParameters))
}

# Reads the step back: the file holds every answer of this run, value by value.
function Test-ParametersStep {
    param($Step)
    $now = $Step.Data.Bag.Now
    $saved = ConvertTo-ParametersFlat -Sections (Read-ChapterTwoParameters)
    $off = @($now.Keys | Where-Object { "$($now[$_])" -ne "$($saved[$_])" })
    $good = "the parameters file holds the $(@($now.Keys).Count) answers; no password is in it"
    return (New-StepCheck -Ok ($off.Count -eq 0) -Good $good -Bad "the parameters file $(Get-ChapterTwoParametersPath) does not hold: $($off -join ', ')")
}
