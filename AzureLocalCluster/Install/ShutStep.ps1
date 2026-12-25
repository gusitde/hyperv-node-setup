# Task 14.3 for real: the server that is installed is switched off, through its iDRAC. It is the last moment of
# the server's old life: a node that step 11 paused reads as down in its old cluster from here on, and stays a
# member of it. Before the question the task reads the server once more, under the name it had when step 13 read
# it, or else under the name that its iDRAC gives the system that runs there (Install/ShutWho.ps1). A server that the guard refuses
# (Guard/Guard.ps1) or that still has VMs, and a node of a running cluster that this wizard
# has neither paused nor released, are never switched off from here; a name that reaches another server fails the task. A system is asked to shut down, and
# is never cut off: not when it was read, and not when it does not answer, because a server that cannot be read
# may still carry VMs that need their time. A system that was read and carries nothing, and that has not shut
# down in ten minutes (a person signed in to it can hold the request), is shut down from inside after its service
# tag is typed again: Windows closes its programs, signs out who is signed in and shuts down, as from its own
# menu; that is no power cut. One case alone ends in a hard switch-off: within the last day an
# install of this wizard began on the server, got as far as Windows Setup reading the system image (so its old
# system was cleaned from the boot mirror), and has not ended. What runs there then is the installer or a system
# that is half installed, and neither can be asked. A system that does not answer is shown by a picture of its screen.

# The task, from its texts in the data file. Its question names the server, and is answered with its service tag.
function New-ChapterTwoRealStep14x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'new server'; Ask = 'Switch the server off?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Blind = $false; Force = $false; Off = $false; Inside = $false; Lost = '' }; Again = $true }
    $step.Ready = { param($c, $s) Set-InstallShutPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-InstallShutStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-InstallShutStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why a task of the install is left out, or '': task 14.1 has not signed in to the iDRAC in this run.
function Get-InstallStepLeftOut {
    param($Ctx)
    if ($Ctx -and $Ctx.Idrac -and $Ctx.Idrac.Session) { return '' }
    return 'task 14.1 has not signed in to the iDRAC in this run: this task works through that sign-in'
}

# The head of the task for a system that was read and carries nothing: it is asked to shut down, and no more.
function Set-InstallShutRead {
    param($Ctx, $Step, $Now)
    $plan = $Ctx.Idrac.Plan
    $lost = "The old note that an install began on $($plan.name) could not be taken away. Its system answers now. Should it not answer later"
    $lost = "$lost today, task 14.3 would switch the server off hard: do not choose the task then"
    Save-ChapterTwoNote -Work { Reset-InstallServerStarted -Index (Get-IdracServerNumber -Ctx $Ctx) } -Lost $lost
    $Ctx.BootDisk = [int]$Now.Disk
    $Step.Ask = "Shut down the system that runs on $($plan.name) (service tag $($plan.serviceTag)) now?"
    $read = "Now: its system answers as $($Now.Name), has no VM, and is no node that carries workloads."
    if ($Now.Disk -ge 0) { $read = "$read Its boot mirror is disk $($Now.Disk) there: the install goes to that disk." }
    $Step.What = @($Step.What) + @(Split-ChapterTwoText -Text $read -Width 88)
}

# The head of the task for a system that does not answer: a picture of the screen is taken and named, and the
# question says what the typed service tag stands for. The server is switched off hard only when an install of
# this wizard began on it within the last day and has not ended: the note of that is written when Windows Setup
# reads the system image, which is the proof that the old system is gone and that nothing there carries a workload.
# $Noted: the name under which step 13 read the server.
function Set-InstallShutBlind {
    param($Ctx, $Step, [string]$Noted)
    $plan = $Ctx.Idrac.Plan
    $began = Invoke-ChapterTwoAlone { Get-InstallServerStarted -Index (Get-IdracServerNumber -Ctx $Ctx) }
    $started = ''
    if ($began) { $started = "$($began.ToString('yyyy-MM-dd HH:mm')) UTC" }
    $Step.Data.Blind = $true
    $Step.Data.Force = [bool]$began
    $file = Join-Path (Get-ChapterTwoInstallFolder -Tag "$($plan.serviceTag)") 'screen.png'
    $seen = 'No picture of its screen could be taken.'
    try { if (Save-ChapterTwoScreen -Session $Ctx.Idrac.Session -Path $file) { $seen = "A picture of its screen, taken now: $file" } } catch { $null = $_ }
    $Step.Ask = "Shut down $($plan.name) (service tag $($plan.serviceTag)) now? Nobody could read what runs on it."
    $read = 'Now: its system does not answer, so nobody read whether it still carries workloads. It is asked to shut down, and'
    $read = "$read nothing is forced. The service tag that you type is your word that it carries nothing."
    if (Get-InstallSaidName -Ctx $Ctx) { $read = "$read Its iDRAC calls the system $(Get-InstallSaidName -Ctx $Ctx)." }
    if (Get-InstallOtherName -Ctx $Ctx -Noted $Noted) {
        if ($Noted) { $read = "$read Step 13 read it as ${Noted}: another system may run there since, and it can be a node of the new cluster." }
        else { $read = "$read Step 13 never read this server: nobody knows what this system carries, and it can be a node of the new cluster." }
    }
    if ($started) {
        $Step.Ask = "Switch off $($plan.name) (service tag $($plan.serviceTag)) now? An install of this wizard has not ended there."
        $read = "Now: its system does not answer. An install of this wizard began on this server ($started) and has not ended:"
        $read = "$read Windows Setup had read the system image, so its old system was cleaned from the boot mirror. What runs there"
        $read = "$read is the installer, or a system that is half installed. It is asked to shut down; when it has not done so"
        $read = "$read after two minutes, it is switched off hard."
    }
    $Step.What = @($Step.What) + @(Split-ChapterTwoText -Text $read -Width 88) + @($seen)
}

# The head of the task for a server that is off while its iDRAC names another system than step 13 read. Nothing is switched: the typed service
# tag is the word of the person that nobody needs that system, for the tasks after this one erase it.
function Set-InstallShutOff {
    param($Ctx, $Step, [string]$Noted, [string]$Other)
    $plan = $Ctx.Idrac.Plan
    $Ctx.ServerRead = $null
    $Step.Data.Off = $true
    $Step.Ask = "Go on with $($plan.name) (service tag $($plan.serviceTag)), which is switched off? The tasks after this one erase its system $Other."
    $knew = 'step 13 never read this server'
    if ($Noted) { $knew = "step 13 read it as ${Noted}: another system was put on it since" }
    $read = "Now: the server is off. Its iDRAC calls the system that ran there last ${Other}, and $knew."
    $read = "$read It can be a node of the new cluster, and nobody read what it carries. The service tag that you type is"
    $read = "$read your word that nobody needs it. To have it read, switch the server on and choose step 14 again."
    $Step.What = @($Step.What) + @(Split-ChapterTwoText -Text $read -Width 88)
}

# Prepares the task before its head is shown. Returns why it is left out, or ''. A server that the guard refuses or that still
# carries workloads, and a name that reaches another server, throw: the task fails, and the step ends there. The guard is
# asked before the power is read: a server that is off is refused as well. A server that is off has nothing to be switched, but when
# another system than the noted one ran there last (and no install of this wizard began there), the service tag is asked all the same.
function Set-InstallShutPlan {
    param($Ctx, $Step)
    $leftOut = Get-InstallStepLeftOut -Ctx $Ctx
    if (-not $leftOut) { $leftOut = Get-InstallDoneReason -Ctx $Ctx }
    if ($leftOut) { return $leftOut }
    $plan = $Ctx.Idrac.Plan
    $guard = Assert-ServerGuard -Ctx $Ctx
    $noted = Get-InstallNotedName -Ctx $Ctx -Guard $guard
    $Step.Word = "$($plan.serviceTag)"
    $Step.Hint = "the service tag of the server ($($plan.serviceTag))"
    if ((Get-ChapterTwoServerPower -Session $Ctx.Idrac.Session) -eq 'Off') {
        $other = Get-InstallOtherName -Ctx $Ctx -Noted $noted
        $began = Invoke-ChapterTwoAlone { Get-InstallServerStarted -Index (Get-IdracServerNumber -Ctx $Ctx) }
        if (-not $other -or $began) { return "$($plan.name) is switched off already" }
        Set-InstallShutOff -Ctx $Ctx -Step $Step -Noted $noted -Other $other
        return ''
    }
    $now = Get-InstallServerNow -Ctx $Ctx -Guard $guard -Noted $noted
    if ($now -and $now.Stop) { throw "$($now.Stop). It is not shut down" }
    $Ctx.ServerRead = $now
    if ($now) { Set-InstallShutRead -Ctx $Ctx -Step $Step -Now $now } else { Set-InstallShutBlind -Ctx $Ctx -Step $Step -Noted $noted }
    return ''
}

# Windows on a server, told from inside through a remote session to close its programs without saving what is open
# in them, sign out who is signed in and shut down in ten seconds (shutdown /s /f): the system shuts down as from
# its own menu, and its disks are written as it does so. Ten minutes went by since the server was read, so it first
# proves once more that it has the service tag that was typed and no VM. Returns why nothing was done, or '' when
# Windows was told to shut down or was going down already (1115, 1190). It returns before the system goes down.
# A VM is an entry of Hyper-V whose name is a GUID: the entry of the server itself has its computer name, and the
# caption of an entry is in the language of Windows.
$script:InstallShutInsideScript = {
    param([string]$Tag)
    $seen = "$((Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop).SerialNumber)".Trim()
    if ($seen -ne $Tag) { return "the server that answers has the service tag $seen, not $Tag" }
    $vms = 0
    $guid = '\A[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\z'
    $list = @{ Namespace = 'root\virtualization\v2'; ClassName = 'Msvm_ComputerSystem' }
    try { $vms = @(Get-CimInstance @list -ErrorAction Stop | Where-Object { "$($_.Name)" -match $guid }).Count }
    catch { if ("$($_.Exception.NativeErrorCode)" -ne 'InvalidNamespace') { throw } }
    if ($vms -gt 0) { return "it has $vms VM(s) now" }
    $said = @(& shutdown.exe /s /f /t 10 /d p:4:1 /c 'HyperV-Node-Setup, task 14.3: the server is installed anew' 2>&1)
    if ($LASTEXITCODE -in 0, 1115, 1190) { return '' }
    return "shutdown.exe ended with $LASTEXITCODE ($($said -join ' '))"
}

# Tells Windows on the server to shut down from inside. Returns why the server did not do it, or ''. An error of
# the remote session goes to the caller.
function Stop-ChapterTwoServerInside {
    param([string]$Server, [string]$Tag)
    return "$(Invoke-ChapterTwoOnServer -Server $Server -Script $script:InstallShutInsideScript -Arguments @($Tag))"
}

# Sends the shutdown from inside. A server that refuses (another service tag, a VM) fails the task: nothing was shut
# down. An error of the remote session is said and kept, and the power of the server decides: a session can break
# as Windows goes down.
function Send-InstallShutInside {
    param($Ctx, $Step)
    $plan = $Ctx.Idrac.Plan
    try { $refused = Stop-ChapterTwoServerInside -Server "$($Ctx.ServerRead.Name)" -Tag "$($plan.serviceTag)" }
    catch {
        $Step.Data.Lost = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
        Write-Line 'WARN' "The remote session ended with an error ($($Step.Data.Lost)). The power of the server decides."
        return
    }
    if ($refused) { throw "Windows on $($plan.name) was not told to shut down: $refused" }
}

# A system that was read, carries nothing and has not shut down in ten minutes: after its service tag is typed
# again, Windows is told from inside to shut down, and the task waits once more. Without the tag nothing more is
# done, and the row says so.
function Invoke-InstallShutInside {
    param($Ctx, $Step)
    $plan = $Ctx.Idrac.Plan
    Write-Line 'WARN' "$($plan.name) has not shut down in ten minutes. A person signed in to it can hold the request."
    $question = "Shut Windows down on $($plan.name) from inside, closing its programs and signing out who is signed in?"
    if (-not (Read-TypedWord -Question $question -Hint "the service tag of the server ($($plan.serviceTag))" -Word "$($plan.serviceTag)")) { return }
    Write-Line 'INFO' "Windows on $($plan.name) proves its service tag and that it has no VM, and is told to shut down from inside."
    Send-InstallShutInside -Ctx $Ctx -Step $Step
    $Step.Data.Inside = -not $Step.Data.Lost
    $null = Wait-ChapterTwoServerPower -Session $Ctx.Idrac.Session -Want 'Off'
}

# The work of the task. The system is asked to shut down, and the task waits, ten minutes at most; a system that
# was read is then shut down from inside after the typed service tag. Only a server on which this wizard's own
# install has not ended is switched off hard, when it is still on after two minutes. What was read of the system is
# kept first, for task 14.5. A server that went off meanwhile (during the question, or before a second try of the
# task) gets no request: its iDRAC would refuse it. One that was off at the question and is on now gets none either: the typed
# service tag was no word about a system that runs.
function Invoke-InstallShutStep {
    param($Ctx, $Step)
    $session = $Ctx.Idrac.Session
    $name = "$($Ctx.Idrac.Plan.name)"
    $read = $Ctx.ServerRead
    $Step.Data.Inside = $false
    $Step.Data.Lost = ''
    $keep = @{ Name = "$($read.Name)"; Disk = [int]$read.Disk }
    $lost = "It could not be noted what was read of $name before it was shut down: a later run asks for the number of its boot mirror"
    if ($read) { Save-ChapterTwoNote -Work { Save-InstallServerRead -Index (Get-IdracServerNumber -Ctx $Ctx) @keep } -Lost $lost }
    if ((Get-ChapterTwoServerPower -Session $session) -eq 'Off') { return }
    if ($Step.Data.Off) { throw "$name was off when its service tag was asked, and it is on now. Nothing was done: choose step 14 again" }
    Write-Line 'INFO' "The system of $name is asked to shut down. The task waits until the server is off."
    Set-ChapterTwoServerPower -Session $session -Kind 'GracefulShutdown'
    if (-not $Step.Data.Force) {
        if ((Wait-ChapterTwoServerPower -Session $session -Want 'Off') -ne 'Off' -and $read) { Invoke-InstallShutInside -Ctx $Ctx -Step $Step }
        return
    }
    if ((Wait-ChapterTwoServerPower -Session $session -Want 'Off' -Tries 12) -eq 'Off') { return }
    Write-Line 'WARN' "$name has not shut down in two minutes. It is switched off hard now."
    Set-ChapterTwoServerPower -Session $session -Kind 'ForceOff'
    $null = Wait-ChapterTwoServerPower -Session $session -Want 'Off' -Tries 12
}

# Reads the task back: the server is off. A system that did not shut down is not cut off, and the row says what
# is left to do: look at its screen, or switch it off at its iDRAC when nobody could read it.
function Test-InstallShutStep {
    param($Ctx, $Step)
    $name = "$($Ctx.Idrac.Plan.name)"
    $power = Get-ChapterTwoServerPower -Session $Ctx.Idrac.Session
    $lost = ''
    if ($Step.Data.Lost) { $lost = "the remote call to shut its Windows down from inside ended with an error ($($Step.Data.Lost))" }
    $how = ''
    if ($Step.Data.Inside) { $how = ' (Windows was shut down from inside)' }
    if ($lost) { $how = "; $lost" }
    if ($power -eq 'Off') { return (New-StepCheck -Ok $true -Good "$name is switched off$how") }
    if ($lost) { return (New-StepCheck -Ok $false -Bad "$name is still ${power}: $lost. Look at its screen") }
    $told = "$name is still $power after Windows was told to shut down from inside: look at its screen"
    if ($Step.Data.Inside) { return (New-StepCheck -Ok $false -Bad $told) }
    if ($Step.Data.Force) { return (New-StepCheck -Ok $false -Bad "$name is still $power, although its iDRAC was told to switch it off: look at its iDRAC") }
    $bad = "$name did not switch off within ten minutes (it is $power): look at its screen. Nothing was forced"
    if ($Step.Data.Blind) { $bad = "$bad. Nobody could read it: switch it off at its iDRAC once you know that it carries nothing" }
    return (New-StepCheck -Ok $false -Bad $bad)
}
