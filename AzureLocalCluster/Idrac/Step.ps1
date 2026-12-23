# Task 14.1 for real: the iDRAC of the server that is installed. It asks which server of the parameters is meant, and then
# the guard (Guard/Guard.ps1): for a node of the new cluster, and for an old node that nobody has freed, the step ends here,
# before its iDRAC is asked anything. It takes the address of the iDRAC from the parameters file, shows the certificate
# that the iDRAC carries and asks,
# proves by the service tag that it is the iDRAC of that server, and only then asks for the user name and the
# password. The password is typed at the console: it is not shown, not written to a log and not saved. The task
# changes nothing on the server. The tasks after it read through this sign-in; the step signs out at its end.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep14x1 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Idrac = $null; Stop = '' }; Again = $true }
    $step.Ready = { param($c, $s) Get-IdracStepLeftOut }
    $step.Action = { param($c, $s) Invoke-IdracStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-IdracStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out, or '': nobody can be asked, or the parameters name no server yet.
function Get-IdracStepLeftOut {
    if (-not (Test-CanAsk)) { return 'this session cannot ask: the questions of this task are asked at the console of the server' }
    if (@((Read-ChapterTwoParameters).servers | Where-Object { $_ }).Count -gt 0) { return '' }
    return 'task 9.2 has not named the servers of the new cluster yet: one of them is what this step installs'
}

# What the task shows of the iDRAC and of the server behind it.
function Get-IdracRows {
    param($Idrac)
    $s = $Idrac.Session.System
    return @([pscustomobject]@{ Read = 'iDRAC'; Value = "$($Idrac.Session.Address), firmware $($Idrac.Session.Manager.FirmwareVersion)" },
        [pscustomobject]@{ Read = 'Server'; Value = "$($s.Manufacturer) $($s.Model), service tag $($s.SKU)" },
        [pscustomobject]@{ Read = 'In the new cluster'; Value = "$($Idrac.Plan.name) (server $($Idrac.Index) of the parameters)" },
        [pscustomobject]@{ Read = 'Health and power'; Value = "health $($s.Status.Health), power $($s.PowerState)" })
}

# The work of the task: the server of the plan, the place of its iDRAC, the connection. A task that is tried again
# in place gives the key of its first try back first.
function Invoke-IdracStep {
    param($Ctx, $Step)
    Close-ChapterTwoIdrac -Ctx $Ctx
    $servers = @((Read-ChapterTwoParameters).servers | Where-Object { $_ })
    $index = Read-ServerChoice -Servers $servers -Question 'Which server of the parameters is installed now?'
    $plan = $servers[$index - 1]
    $Step.Data.Stop = (Get-ServerGuard -Tag "$($plan.serviceTag)" -Name "$($plan.name)").Stop
    if ($Step.Data.Stop) { return }
    $place = ConvertTo-IdracPlace -Text "$($plan.idrac)"
    if (-not $place) { throw "the parameters name no iDRAC address that can be used for $($plan.name) ('$($plan.idrac)'): task 9.2 asks it" }
    Write-Line 'INFO' "The iDRAC of $($plan.name) is asked at $($place.Address), the address of the parameters."
    $session = Open-ChapterTwoIdrac -Place $place -Plan $plan
    $Ctx.Idrac = @{ Session = $session; Index = $index; Plan = $plan }
    $Step.Data.Idrac = $Ctx.Idrac
    Write-Line 'OK' 'Signed in to the iDRAC.'
    Write-Table (Get-IdracRows -Idrac $Ctx.Idrac)
}

# The number under which the parameters file holds the server of this run now, or '' when the plan does not hold it any
# more. What is noted of a server stands in the file under that number and belongs to the server with its service tag:
# task 9.2 can give its place to another server, in a second window, while step 13 or 14 works on it. $File: the sections
# that the caller has read and goes on with.
function Get-IdracServerNumber {
    param($Ctx, $File = (Read-ChapterTwoParameters))
    $tag = "$($Ctx.Idrac.Plan.serviceTag)"
    $servers = @($File.servers | Where-Object { $_ })
    for ($i = 0; $i -lt $servers.Count; $i++) { if ($tag -and "$($servers[$i].serviceTag)" -eq $tag) { return "$($i + 1)" } }
    return ''
}

# Reads the task back: a proven iDRAC is signed in to, or the guard refused the server and the step ends. A health that is
# not OK does not stop the step: the row reads GAPS, and the task says where the reason stands.
function Test-IdracStep {
    param($Step)
    if ($Step.Data.Stop) { return (New-StepCheck -Ok $true -Good "$($Step.Data.Stop)" -Stops) }
    $idrac = $Step.Data.Idrac
    if (-not $idrac -or -not $idrac.Session) { return (New-StepCheck -Ok $false -Bad 'no iDRAC is signed in to') }
    $s = $idrac.Session.System
    $good = "the iDRAC at $($idrac.Session.Address) is that of server $($idrac.Index): tag $($s.SKU), power $($s.PowerState)"
    if ("$($s.Status.Health)" -eq 'OK') { return (New-StepCheck -Ok $true -Good "$good, health OK") }
    Write-Line 'WARN' "The iDRAC reads the health of the server as $($s.Status.Health): its own page (System, Overview) names the part."
    return (New-StepCheck -Ok $true -Good "$good, health $($s.Status.Health)" -Gaps)
}
