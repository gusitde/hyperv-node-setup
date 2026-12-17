# Step 27.3 for real: the server that is installed is switched off, through its iDRAC. It is the last moment of
# the server's old life: a node that entry 24 paused reads as down in its old cluster from here on, and stays a
# member of it. Before the question the step reads the server once more, under the name it had when entry 26 read
# it. A server that still has VMs, and a node of a running cluster that this wizard has not paused, are never
# switched off from here; a name that reaches another server fails the step. A system that answers is asked to
# shut down, and nothing is forced. A system that does not answer (a server without a system, an installer that
# refused and waits) cannot be read and cannot be asked: the step shows a picture of its screen, says that nobody
# read it, asks it to shut down all the same, and switches it off hard after two minutes.

# The step, from its texts in the data file. Its question names the server, and is answered with its service tag.
function New-ChapterTwoRealStep27x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'new server'; Ask = 'Switch the server off?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Blind = $false }; Again = $true }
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
# today is known, or the system does not answer. @{ Name; Stop; Disk }: Stop is why the server is never taken as
# it is; Disk is the number of its boot mirror, which the install needs (-1 when the system shows no single one).
# A name that reaches a server with another service tag throws: the read worked, and proved the wrong server.
function Get-InstallServerNow {
    param($Ctx)
    $name = "$((Read-ChapterTwoParameters).prepare.namesToday."$($Ctx.Idrac.Index)")"
    if (-not $name) { return $null }
    try { $facts = Get-ChapterTwoServerFacts -Server $name } catch { return $null }
    $tag = "$($Ctx.Idrac.Plan.serviceTag)"
    $other = "the name $name, under which entry 26 read this server, now reaches a server with the service tag $($facts.Tag), not $tag"
    if ("$($facts.Tag)" -ne $tag) { throw "$other. Nothing is switched off" }
    $disk = -1
    try { $disk = Get-ChapterTwoServerBootDisk -Server $name } catch { $disk = -1 }
    return @{ Name = $name; Stop = (Get-ServerStop -Name $name -Facts $facts); Disk = $disk }
}

# The head of the step for a system that was read and carries nothing: it is asked to shut down, and no more.
function Set-InstallShutRead {
    param($Ctx, $Step, $Now)
    $plan = $Ctx.Idrac.Plan
    $Ctx.BootDisk = [int]$Now.Disk
    $Step.Ask = "Shut down the system that runs on $($plan.name) (service tag $($plan.serviceTag)) now?"
    $read = "Now: its system answers as $($Now.Name), has no VM, and is no node that carries workloads."
    if ($Now.Disk -ge 0) { $read = "$read Its boot mirror is disk $($Now.Disk) there: the install goes to that disk." }
    $Step.What = @($Step.What) + @(Split-ChapterTwoText -Text $read -Width 88)
}

# The head of the step for a system that does not answer: a picture of the screen is taken and named, and the
# question says what the typed service tag stands for.
function Set-InstallShutBlind {
    param($Ctx, $Step)
    $plan = $Ctx.Idrac.Plan
    $Step.Data.Blind = $true
    $Step.Ask = "Switch off $($plan.name) (service tag $($plan.serviceTag)) now? Nobody could read what runs on it."
    $file = Join-Path (Get-ChapterTwoInstallFolder -Tag "$($plan.serviceTag)") 'screen.png'
    $seen = 'No picture of its screen could be taken.'
    try { if (Save-ChapterTwoScreen -Session $Ctx.Idrac.Session -Path $file) { $seen = "A picture of its screen, taken now: $file" } } catch { $null = $_ }
    $read = 'Now: its system does not answer, so nobody read whether it still carries workloads. It is asked to shut down;'
    $read = "$read when it has not done so after two minutes, it is switched off hard. The service tag that you type is your"
    $Step.What = @($Step.What) + @(Split-ChapterTwoText -Text "$read word that it carries nothing." -Width 88) + @($seen)
}

# Prepares the step before its head is shown. Returns why it is left out, or ''. A server that still carries
# workloads, and a name that reaches another server, throw: the step fails, and the entry ends there.
function Set-InstallShutPlan {
    param($Ctx, $Step)
    $leftOut = Get-InstallStepLeftOut -Ctx $Ctx
    if ($leftOut) { return $leftOut }
    $plan = $Ctx.Idrac.Plan
    if ((Get-ChapterTwoServerPower -Session $Ctx.Idrac.Session) -eq 'Off') { return "$($plan.name) is switched off already" }
    $now = Get-InstallServerNow -Ctx $Ctx
    if ($now -and $now.Stop) { throw "$($now.Stop). It is not shut down" }
    $Ctx.ServerRead = $now
    $Step.Word = "$($plan.serviceTag)"
    $Step.Hint = "the service tag of the server ($($plan.serviceTag))"
    if ($now) { Set-InstallShutRead -Ctx $Ctx -Step $Step -Now $now } else { Set-InstallShutBlind -Ctx $Ctx -Step $Step }
    return ''
}

# The work of the step. A system that was read is asked to shut down, and the step waits, ten minutes at most.
# A system that nobody could read is asked too, and is switched off hard when it is still on after two minutes.
function Invoke-InstallShutStep {
    param($Ctx, $Step)
    $session = $Ctx.Idrac.Session
    $name = "$($Ctx.Idrac.Plan.name)"
    $read = $Ctx.ServerRead
    if ($read) { try { Save-InstallServerRead -Index "$($Ctx.Idrac.Index)" -Name "$($read.Name)" -Disk ([int]$read.Disk) } catch { $null = $_ } }
    Write-Line 'INFO' "The system of $name is asked to shut down. The step waits until the server is off."
    Set-ChapterTwoServerPower -Session $session -Kind 'GracefulShutdown'
    if (-not $Step.Data.Blind) { $null = Wait-ChapterTwoServerPower -Session $session -Want 'Off'; return }
    if ((Wait-ChapterTwoServerPower -Session $session -Want 'Off' -Tries 12) -eq 'Off') { return }
    Write-Line 'WARN' "$name has not shut down in two minutes. It is switched off hard now."
    Set-ChapterTwoServerPower -Session $session -Kind 'ForceOff'
    $null = Wait-ChapterTwoServerPower -Session $session -Want 'Off' -Tries 12
}

# Reads the step back: the server is off. A system that was read and did not shut down is not forced.
function Test-InstallShutStep {
    param($Ctx, $Step)
    $name = "$($Ctx.Idrac.Plan.name)"
    $power = Get-ChapterTwoServerPower -Session $Ctx.Idrac.Session
    if ($power -eq 'Off') { return (New-StepCheck -Ok $true -Good "$name is switched off") }
    if ($Step.Data.Blind) { return (New-StepCheck -Ok $false -Bad "$name is still $power, although its iDRAC was told to switch it off: look at its iDRAC") }
    return (New-StepCheck -Ok $false -Bad "$name did not switch off within ten minutes (it is $power): look at its screen. Nothing was forced")
}
