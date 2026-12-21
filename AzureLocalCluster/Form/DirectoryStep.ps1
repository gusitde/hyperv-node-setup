# Task 15.1 for real: the unit of the new cluster and its deployment account in Active Directory. Azure Local joins
# its servers to the domain in a unit of its own, under an account that may do that and nothing else. The task reads
# what is there, makes what is missing with Microsoft's own tool after a yes, and reads it back: the unit, that it
# blocks what it would inherit, the account in it, the rights of the account, and that the directory takes the
# password that was typed. The password is kept for this run alone: task 15.2 puts it into the vault.

# The task, from its texts in the data file. Its question and its command are set when it is prepared: they name
# the real unit and the real account, not the examples of the data file.
function New-ChapterTwoRealStep15x1 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'directory'; Ask = 'Make the unit and the deployment account?'; Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Plan = $null; Make = $false }; Again = $true }
    $step.Ready = { param($c, $s) Set-FormDirectoryPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-FormDirectoryStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FormDirectoryStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': a tool for it is not on this server (Microsoft's tool, and the
# commands for Active Directory and for Group Policy that it needs), or the parameters do not name the unit and
# the account yet.
function Get-FormDirectoryLeftOut {
    param($Plan)
    $need = 'RSAT-AD-PowerShell', 'GPMC', 'AsHciADArtifactsPreCreationTool'
    $gone = @(Get-ChapterTwoToolState | Where-Object { $need -contains $_.Tool.Name -and $_.State -ne 'there' } | ForEach-Object { "$($_.Tool.Name)" })
    if ($gone.Count -gt 0) { return "a tool for it is not on this server ($($gone -join ', ')): task 7.1 installs it" }
    if (@('Unit', 'Account', 'Place', 'Domain' | Where-Object { -not $Plan[$_] }).Count -gt 0) {
        return 'task 9.2 has not named the unit and the deployment account of the new cluster yet'
    }
    return ''
}

# True when the account that runs the wizard may make what is missing. A new unit: the right that task 8.6 gives,
# read from the access list of the place as task 7.5 reads it; a domain administrator may. A unit that was there
# already belongs to whoever made it: only a domain administrator completes it here, else the commands are written.
function Test-FormDirectoryMayMake {
    param($Plan)
    if ($Plan.UnitThere) { return (Test-ChapterTwoRunningAdmin) }
    $file = Read-ChapterTwoParameters
    $who = @{ Directory = $file.directory; Name = (Get-ChapterTwoRunningAccount); Sid = (Get-ChapterTwoRunningSid); Do = '' }
    $lines = @(Get-RightsDirectoryLines @who)
    return ($lines.Count -gt 0 -and @($lines | Where-Object { $_.Result -ne 'OK' }).Count -eq 0)
}

# Throws, with the commands for a domain administrator written next to the script, when the account that runs the
# wizard may not make what is missing.
function Assert-FormDirectoryMayMake {
    param($Plan)
    if (Test-FormDirectoryMayMake -Plan $Plan) { return }
    $file = Save-FormDirectoryCommands -Plan $Plan
    $other = "Or a domain administrator runs the commands of $file. Nothing is made"
    if ($Plan.UnitThere) { throw "the unit $($Plan.Unit) was made beforehand and is not whole yet: a domain administrator completes it. $other" }
    throw "your account may not make units in $($Plan.Place): task 8.6 gives that right. $other"
}

# What the head says of the directory as it is now, and of what is made. What is there stays as it is: Microsoft's
# tool keeps a unit and an account that are there, and does not touch the password of the account.
function Get-FormDirectoryLines {
    param($Plan, $Now)
    $unit = 'is not there yet'
    if ($Now.Unit -and $Now.Blocks) { $unit = 'is there' }
    elseif ($Now.Unit) { $unit = 'is there, and does not block the policies from above' }
    $account = 'is not there yet'
    if ($Now.Account) { $account = 'is there' }
    if ($Now.Account -and @($Now.Missing).Count -gt 0) { $account = "is there, and may not $(@($Now.Missing) -join ', nor ') on the unit" }
    $said = "Now: the unit $($Plan.Unit) $unit; the account $($Plan.Account) $account. Microsoft's tool makes what is missing:"
    $said = "$said the unit, which blocks the policies from above, the account in it, and the rights of the account on the unit."
    if ($Now.Unit -or $Now.Account) { $said = "$said What is there stays, and the password of an account that is there is not changed." }
    return @(Split-ChapterTwoText -Text $said -Width 88)
}

# Prepares the task before its head is shown. Returns why it is left out, or ''. With everything there the task
# makes nothing and asks no question: it asks the password of the account alone, which task 15.2 needs.
function Set-FormDirectoryPlan {
    param($Ctx, $Step)
    $plan = Get-FormDirectoryPlan
    $leftOut = Get-FormDirectoryLeftOut -Plan $plan
    if ($leftOut) { return $leftOut }
    $doubt = Get-FormAccountDoubt -Name "$($plan.Account)"
    if ($doubt) { throw "the deployment account $($plan.Account) cannot be used ($doubt): task 9.2 names another" }
    $now = Get-FormDirectoryNow -Plan $plan
    $stop = Get-FormDirectoryStop -Plan $plan -Now $now
    if ($stop) { throw "$stop. Nothing is made" }
    $Step.Data.Plan = $plan
    $Step.Data.AccountThere = [bool]$now.Account
    $Step.Data.Make = (-not (Test-FormDirectoryWhole -Now $now))
    if (-not $Step.Data.Make) {
        $Step.Changes = ''; $Step.Marks = @(); $Step.Command = '(nothing to make)'
        $there = "Now: the unit $($plan.Unit) and the account $($plan.Account) are there, with the rights of the account. Nothing is made."
        $Step.What = @($Step.What) + @(Split-ChapterTwoText -Text "$there The password of the account is asked once: task 15.2 needs it." -Width 88)
        return ''
    }
    Assert-FormDirectoryMayMake -Plan $plan
    $verb = 'Make'
    if ($now.Unit -or $now.Account) { $verb = 'Complete' }
    $Step.Ask = "$verb the unit $($plan.Unit) and its deployment account $($plan.Account)?"
    if ($Step.Ask.Length -gt 96) { $Step.Ask = "$verb the unit of $($plan.Cluster) and its deployment account $($plan.Account)?" }
    $Step.Command = 'New-HciAdObjectsPreCreation -AzureStackLCMUserCredential <typed> -AsHciOUName <the unit>'
    $Step.What = @($Step.What) + @(Get-FormDirectoryLines -Plan $plan -Now $now)
    return ''
}

# The password of the deployment account. When the account is made now, it is typed twice and must be one that
# Azure Local takes (14 characters or more, of four kinds); when the account is there already, it is typed once.
# It is not shown, not logged and not saved. Throws when none is given.
function Read-FormDeploySecret {
    param($Plan, [bool]$New)
    if ($New) {
        Write-Explain @("The deployment account $($Plan.Account) gets a password. It is typed twice. It is not shown, not logged",
            'and not saved here: task 15.2 puts it into the vault of the new cluster, where Azure reads it.',
            'Azure Local wants 14 characters or more, with a capital letter, a small letter, a digit and another sign.')
    }
    else {
        Write-Explain @("The password of the deployment account $($Plan.Account) is typed once. It is not shown, not logged and",
            'not saved here: task 15.2 puts it into the vault of the new cluster, where Azure reads it.')
    }
    for ($try = 1; $try -le 3; $try++) {
        $one = Read-GuestSecret -Prompt "  Password of $($Plan.Account) (it is not shown)"
        if (-not $one -or $one.Length -eq 0) { break }
        if (-not $New) { return $one }
        $why = Get-InstallSecretProblem -Secret $one
        if ($why) { Write-Line 'WARN' "Azure Local would refuse this password: $why."; continue }
        $two = Read-GuestSecret -Prompt '  The same password again'
        if ($two -and (Test-GuestSecretSame -One $one -Other $two)) { return $one }
        Write-Line 'WARN' 'The two passwords are not the same.'
    }
    throw 'no password was given for the deployment account. Nothing was made'
}

# The work of the task: the password is asked, and Microsoft's tool makes what is missing.
function Invoke-FormDirectoryStep {
    param($Ctx, $Step)
    $plan = $Step.Data.Plan
    $secret = Read-FormDeploySecret -Plan $plan -New (-not $Step.Data.AccountThere)
    if (-not $Ctx.Form) { $Ctx.Form = @{} }
    $Ctx.Form.Deploy = $secret
    if (-not $Step.Data.Make) { return }
    $who = New-Object System.Management.Automation.PSCredential -ArgumentList "$($plan.Account)", $secret
    Write-Line 'INFO' "Microsoft's tool makes the unit and the account. Its lines follow as it writes them."
    $null = @(New-FormDirectoryObjects -Unit "$($plan.Unit)" -Credential $who)
}

# What the directory holds after the task. What was made a moment ago may not show on every domain controller at
# once: the read is made again, up to six times, ten seconds apart, until all of it is there.
function Get-FormDirectoryAfter {
    param($Plan, [bool]$Made)
    $now = Get-FormDirectoryNow -Plan $Plan
    foreach ($try in 1..5) {
        if (-not $Made -or (Test-FormDirectoryWhole -Now $now)) { break }
        Start-Sleep -Seconds 10
        $now = Get-FormDirectoryNow -Plan $Plan
    }
    return $now
}

# True when the directory takes the password for the account. For an account that was made a moment ago the
# question is asked again, up to six times, ten seconds apart: not every domain controller knows it at once.
function Test-FormDirectorySecret {
    param($Plan, [System.Security.SecureString]$Secret, [bool]$Made)
    foreach ($try in 1..6) {
        if (Test-FormAccountSecret -Plan $Plan -Secret $Secret) { return $true }
        if (-not $Made -or $try -eq 6) { break }
        Start-Sleep -Seconds 10
    }
    return $false
}

# Reads the task back: the unit is there and blocks what it would inherit, the account is in it and enabled, it
# holds the three rights on the unit (read as line P-17 reads them), and the directory takes the password that was
# typed.
function Test-FormDirectoryStep {
    param($Ctx, $Step)
    $plan = $Step.Data.Plan
    $now = Get-FormDirectoryAfter -Plan $plan -Made ([bool]$Step.Data.Make)
    $bad = @()
    if (-not $now.Unit) { $bad += "the unit $($plan.Unit) is not there" }
    elseif (-not $now.Blocks) { $bad += 'the unit does not block the policies from above' }
    if (-not $now.Account) { $bad += "the account $($plan.Account) is not there" }
    elseif (-not $now.Inside) { $bad += "the account $($plan.Account) is not in the unit" }
    elseif (-not $now.Enabled) { $bad += "the account $($plan.Account) is disabled" }
    elseif (@($now.Missing).Count -gt 0) { $bad += "the account $($plan.Account) may not $(@($now.Missing) -join ', nor ') on the unit" }
    if ($bad.Count -gt 0) { return (New-StepCheck -Ok $false -Bad ($bad -join '; ')) }
    if (-not (Test-FormDirectorySecret -Plan $plan -Secret $Ctx.Form.Deploy -Made ([bool]$Step.Data.Make))) {
        $Ctx.Form.Deploy = $null
        return (New-StepCheck -Ok $false -Bad "Active Directory does not take the password that was typed for $($plan.Account)")
    }
    $made = 'not changed'
    if ($Step.Data.Make) { $made = 'made now' }
    if ($Step.Data.Make -and $Step.Data.AccountThere) { $made = 'completed now' }
    Write-Line 'INFO' "Read back: $($plan.Unit), and in it $($plan.Account)."
    return (New-StepCheck -Ok $true -Good "the unit and the account are there ($made); the three rights on the unit; password taken")
}
