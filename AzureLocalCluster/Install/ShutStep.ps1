# Step 27.3 for real: the old system of the server is shut down, through its iDRAC. It is the last moment of the
# server's old life: a node that entry 24 paused reads as down in its old cluster from here on, and stays a member
# of it. Before the question, the step reads the server once more under its name of today: a server that still
# has VMs, and a node of a running cluster that this wizard has not paused, are never shut down from here. The
# shutdown is asked of the system itself; nothing is forced. A server that is off already is left as it is.

# The step, from its texts in the data file. Its question names the server, and is answered with its service tag.
function New-ChapterTwoRealStep27x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'new server'; Ask = 'Shut down the system that runs on the server?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Power = '' }; Again = $true }
    $step.Ready = { param($c, $s) Set-InstallShutPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-InstallShutStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-InstallShutStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why a step of the install is left out, or '': step 27.1 has not signed in to the iDRAC in this run.
function Get-InstallStepLeftOut {
    param($Ctx)
    if ($Ctx -and $Ctx.Idrac -and $Ctx.Idrac.Session) { return '' }
    return 'step 27.1 has not signed in to the iDRAC in this run: this step works through that sign-in'
}

# What the system that runs on the server says of itself, read under its name of today; $null when no name of
# today is known, or the system does not answer. @{ Name; Stop }: Stop is why the server is never taken as it is.
function Get-InstallServerNow {
    param($Ctx)
    $name = "$((Read-ChapterTwoParameters).prepare.namesToday."$($Ctx.Idrac.Index)")"
    if (-not $name) { return $null }
    try { $facts = Get-ChapterTwoServerFacts -Server $name } catch { return $null }
    if ("$($facts.Tag)" -ne "$($Ctx.Idrac.Plan.serviceTag)") { return $null }
    return @{ Name = $name; Stop = (Get-ServerStop -Name $name -Facts $facts) }
}

# Prepares the step before its head is shown. Returns why it is left out, or ''. A server that still carries
# workloads throws: the step fails, and the entry ends there.
function Set-InstallShutPlan {
    param($Ctx, $Step)
    $leftOut = Get-InstallStepLeftOut -Ctx $Ctx
    if ($leftOut) { return $leftOut }
    $plan = $Ctx.Idrac.Plan
    if ((Get-ChapterTwoServerPower -Session $Ctx.Idrac.Session) -eq 'Off') { return "$($plan.name) is switched off already" }
    $now = Get-InstallServerNow -Ctx $Ctx
    if ($now -and $now.Stop) { throw "$($now.Stop). It is not shut down" }
    $tag = "$($plan.serviceTag)"
    $Step.Ask = "Shut down the system that runs on $($plan.name) (service tag $tag) now?"
    $Step.Word = $tag
    $Step.Hint = "the service tag of the server ($tag)"
    $read = "Now: its system answers as $($now.Name), has no VM, and is no node that carries workloads."
    $blind = 'Now: its system did not answer, so nobody read whether it still carries workloads.'
    if (-not $now) { $read = "$blind The service tag that you type is your word that it does not." }
    $Step.What = @($Step.What) + @(Split-ChapterTwoText -Text $read -Width 88)
    return ''
}

# The work of the step: the system is asked to shut down, and the step waits, ten minutes at most.
function Invoke-InstallShutStep {
    param($Ctx, $Step)
    $session = $Ctx.Idrac.Session
    Write-Line 'INFO' "The system of $($Ctx.Idrac.Plan.name) is asked to shut down. The step waits until the server is off."
    Set-ChapterTwoServerPower -Session $session -Kind 'GracefulShutdown'
    $Step.Data.Power = Wait-ChapterTwoServerPower -Session $session -Want 'Off'
}

# Reads the step back: the server is off. A system that did not shut down is not forced.
function Test-InstallShutStep {
    param($Ctx, $Step)
    $name = "$($Ctx.Idrac.Plan.name)"
    $power = Get-ChapterTwoServerPower -Session $Ctx.Idrac.Session
    if ($power -eq 'Off') { return (New-StepCheck -Ok $true -Good "$name is switched off") }
    return (New-StepCheck -Ok $false -Bad "$name did not switch off within ten minutes (it is $power): look at its screen. Nothing was forced")
}
