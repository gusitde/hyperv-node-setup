# Step 27.1 for real: the iDRAC of the server that is installed. It asks which server of the parameters is meant,
# takes the address of its iDRAC from the parameters file, shows the certificate that the iDRAC carries and asks,
# proves by the service tag that it is the iDRAC of that server, and only then asks for the user name and the
# password. The password is typed at the console: it is not shown, not written to a log and not saved. The step
# changes nothing on the server. The steps after it read through this sign-in; the entry signs out at its end.

# The step, from its texts in the data file.
function New-ChapterTwoRealStep27x1 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Idrac = $null }; Again = $true }
    $step.Ready = { param($c, $s) Get-IdracStepLeftOut }
    $step.Action = { param($c, $s) Invoke-IdracStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-IdracStep -Step $s }
    return (New-FlowStep @step)
}

# Why the step is left out, or '': nobody can be asked, or the parameters name no server yet.
function Get-IdracStepLeftOut {
    if (-not (Test-CanAsk)) { return 'this session cannot ask: the questions of this step are asked at the console of the server' }
    if (@((Read-ChapterTwoParameters).servers | Where-Object { $_ }).Count -gt 0) { return '' }
    return 'step 22.2 has not named the servers of the new cluster yet: one of them is what this entry installs'
}

# What the step shows of the iDRAC and of the server behind it.
function Get-IdracRows {
    param($Idrac)
    $s = $Idrac.Session.System
    return @([pscustomobject]@{ Read = 'iDRAC'; Value = "$($Idrac.Session.Address), firmware $($Idrac.Session.Manager.FirmwareVersion)" },
        [pscustomobject]@{ Read = 'Server'; Value = "$($s.Manufacturer) $($s.Model), service tag $($s.SKU)" },
        [pscustomobject]@{ Read = 'In the new cluster'; Value = "$($Idrac.Plan.name) (server $($Idrac.Index) of the parameters)" },
        [pscustomobject]@{ Read = 'Health and power'; Value = "health $($s.Status.Health), power $($s.PowerState)" })
}

# The work of the step: the server of the plan, the place of its iDRAC, the connection. A step that is tried again
# in place gives the key of its first try back first.
function Invoke-IdracStep {
    param($Ctx, $Step)
    Close-ChapterTwoIdrac -Ctx $Ctx
    $servers = @((Read-ChapterTwoParameters).servers | Where-Object { $_ })
    $index = Read-ServerChoice -Servers $servers -Question 'Which server of the parameters is installed now?'
    $plan = $servers[$index - 1]
    $place = ConvertTo-IdracPlace -Text "$($plan.idrac)"
    if (-not $place) { throw "the parameters name no iDRAC address that can be used for $($plan.name) ('$($plan.idrac)'): step 22.2 asks it" }
    Write-Line 'INFO' "The iDRAC of $($plan.name) is asked at $($place.Address), the address of the parameters."
    $session = Open-ChapterTwoIdrac -Place $place -Plan $plan
    $Ctx.Idrac = @{ Session = $session; Index = $index; Plan = $plan }
    $Step.Data.Idrac = $Ctx.Idrac
    Write-Line 'OK' 'Signed in to the iDRAC.'
    Write-Table (Get-IdracRows -Idrac $Ctx.Idrac)
}

# Reads the step back: a proven iDRAC is signed in to. A health that is not OK does not stop the entry: the row
# reads GAPS, and the step says where the reason stands.
function Test-IdracStep {
    param($Step)
    $idrac = $Step.Data.Idrac
    if (-not $idrac -or -not $idrac.Session) { return (New-StepCheck -Ok $false -Bad 'no iDRAC is signed in to') }
    $s = $idrac.Session.System
    $good = "the iDRAC at $($idrac.Session.Address) is that of server $($idrac.Index): tag $($s.SKU), power $($s.PowerState)"
    if ("$($s.Status.Health)" -eq 'OK') { return (New-StepCheck -Ok $true -Good "$good, health OK") }
    Write-Line 'WARN' "The iDRAC reads the health of the server as $($s.Status.Health): its own page (System, Overview) names the part."
    return (New-StepCheck -Ok $true -Good "$good, health $($s.Status.Health)" -Gaps)
}
