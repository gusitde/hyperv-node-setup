# Step 21.6 for real: rights in Active Directory. It gives the account in Active Directory of the person who does the
# work the rights of the work that it does not hold yet, each on the one object it names, and nothing else. In this
# version that is one right: to make units in the place that step 20.2 named, so that the account can make the unit of
# the new cluster there. The rights are read first; the ones to give are listed in the head of the step, each with its
# object and what it lets the account do, and the command is shown. The sign-in name of the account is typed to do it.
# Each right is noted in the record at once. Then every right is read back from the access list of its object.

# The step, from its texts in the data file. Its question, its word and its command are set when it is prepared.
function New-ChapterTwoRealStep21x6 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @(); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'directory'; Ask = 'Give the rights that are missing?'
        Command = 'dsacls'; Data = @{ Reads = "$($Data.Reads)"; Plan = @(); Given = @(); Lines = @(); Account = '' }; Again = $true }
    $step.Ready = { param($c, $s) Set-GiveDirectoryPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-GiveDirectoryStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-GiveDirectoryStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# The rights in Active Directory of the work, in this version: each @{ Id; Text; On (the object); Lets; Need; Grant
# (what dsacls is told); Right and Class (what the access list then holds) }. The rights on the old cluster follow
# once entry 22 has named it.
function Get-GiveDirectoryRights {
    param($Give)
    $lets = 'make the unit of the new cluster there. The account owns the unit that it makes: it can make the deployment account in it'
    return @(@{ Id = 'R-1'; Text = 'Make units in the place that was named'; On = "$($Give.Directory.unitPlace)"; Lets = $lets
            Need = 'entry 28'; Grant = 'CC;organizationalUnit'; Right = 'CreateChild'; Class = $script:ChapterTwoUnitClass })
}

# One line per right: OK when the access list of its object allows it to the account itself, MISSING when not, NOT
# CHECKED when the access list could not be read.
function Get-GiveDirectoryLines {
    param($Give)
    $sid = "$($Give.Worker.Directory.Sid)"
    $lines = @()
    foreach ($right in @(Get-GiveDirectoryRights -Give $Give)) {
        $line = @{ Id = $right.Id; Text = $right.Text }
        try { $allows = @(Get-ChapterTwoDirectoryAllows -Path $right.On -Sid $sid) }
        catch { $lines += New-ChapterTwoLineUnread @line -Problem $_; continue }
        $full = @($allows | Where-Object { $_.Rights -match '\bGenericAll\b' }).Count
        $held = @($allows | Where-Object { $_.Rights -match "\b$($right.Right)\b" -and $_.Class -in '', $right.Class }).Count
        if ($full + $held -gt 0) { $lines += New-ChapterTwoLine @line -Result 'OK' -Found "the access list of $($right.On) allows it"; continue }
        $do = 'This step gives it.'
        $lines += New-ChapterTwoLine @line -Result 'MISSING' -Found "the access list of $($right.On) does not allow it to the account" -Do $do
    }
    return $lines
}

# Why the step is left out this time, or '': it gives with the accounts of step 21.1 of this run, to another account
# than the one that gives.
function Get-GiveDirectoryLeftOut {
    param($Ctx)
    if (-not $Ctx.Give) { return 'step 21.1 did not run this time: it signs in to Azure and reads the two accounts' }
    if ($Ctx.Give.Both) { return 'one account gives the rights and does the work: an administrator of the domain needs no right given here' }
    return ''
}

# The rights to give, for the head of the step: one entry each, with its object, what it lets the account do and which
# entry needs it; then what is not given.
function Get-GiveDirectoryList {
    param([object[]]$Rights, [string]$Account)
    $lines = @("To give now, in Active Directory, to $Account, and nothing else:")
    foreach ($right in @($Rights)) {
        $lines += @(Split-ChapterTwoText -Text "- $($right.Text), $($right.On): $($right.Lets) ($($right.Need))." -Width 88)
    }
    $not = 'Not given: a right on any unit, account or record that is there today, and no membership of a group.'
    return @($lines) + @(Split-ChapterTwoText -Text $not -Width 88)
}

# Prepares the step from what the account holds now, before its head is shown. With nothing to give the step changes
# nothing and asks nothing. Returns why it is left out, or ''.
function Set-GiveDirectoryPlan {
    param($Ctx, $Step)
    $leftOut = Get-GiveDirectoryLeftOut -Ctx $Ctx
    if ($leftOut) { return $leftOut }
    $name = "$($Ctx.Give.Worker.Directory.Name)"
    $lines = @(Get-GiveDirectoryLines -Give $Ctx.Give)
    $unread = @($lines | Where-Object { $_.Result -eq 'NOT CHECKED' })
    if ($unread.Count -gt 0) { throw "the rights of $name in Active Directory could not be read ($($unread[0].Found))" }
    $missing = @($lines | Where-Object { $_.Result -eq 'MISSING' } | ForEach-Object { "$($_.Id)" })
    $Step.Data.Plan = $missing
    if ($missing.Count -eq 0) {
        $Step.Changes = ''; $Step.Command = '(nothing to give)'
        $Step.What = @($Step.What) + @(Split-ChapterTwoText -Text "Now: $name holds every right of the list. Nothing to give." -Width 88)
        return ''
    }
    $account = Get-ChapterTwoAccountName -Sid "$($Ctx.Give.Worker.Directory.Sid)"
    $Step.Data.Account = $account
    $rights = @(Get-GiveDirectoryRights -Give $Ctx.Give | Where-Object { $missing -contains $_.Id })
    $Step.Ask = "Give these $($missing.Count) right(s) in Active Directory to $($name)?"
    $Step.Word = $name
    $Step.Hint = "the account's sign-in name"
    $Step.Command = "dsacls `"$($rights[0].On)`" /G `"$($account):$($rights[0].Grant)`""
    if ($Step.Command.Length -gt 89) { $Step.Command = "dsacls `"<the place>`" /G `"$($account):$($rights[0].Grant)`"" }
    $Step.What = @($Step.What) + @(Get-GiveDirectoryList -Rights $rights -Account $account)
    return ''
}

# Gives one right with dsacls and notes it in the record at once. Throws, with the right and the reason that dsacls
# gave, when the directory refuses.
function Add-GiveDirectoryRight {
    param($Give, $Right, [string]$Account)
    $done = Invoke-ChapterTwoDsacls -Arguments @("$($Right.On)", '/G', "$($Account):$($Right.Grant)")
    $why = @(@($done.Text) | Where-Object { $_ -notmatch 'The command (failed|completed)' })[-1]
    if (-not $why) { $why = "dsacls ended with the code $($done.Code)" }
    if ($done.Code -ne 0) { throw "the right '$($Right.Text)' was not given: $why" }
    $note = @{ What = 'directory right'; Name = "$($Right.Text)"; Where = "$($Right.On)"; To = $Account; Id = "$($Right.Grant)" }
    Add-ChapterTwoGiven @note -By "$($Give.Administrator.DirectoryAccount)"
    Write-Line 'OK' "given: $($Right.Text)"
}

# The work of the step. The rights are read once more right before the giving, so that a second try gives only what is
# still missing, and never more than the question named.
function Invoke-GiveDirectoryStep {
    param($Ctx, $Step)
    if (@($Step.Data.Plan).Count -eq 0) { return }
    Assert-ChapterTwoGivenWritable
    $now = @(Get-GiveDirectoryLines -Give $Ctx.Give | Where-Object { $_.Result -ne 'OK' } | ForEach-Object { "$($_.Id)" })
    foreach ($right in @(Get-GiveDirectoryRights -Give $Ctx.Give | Where-Object { $Step.Data.Plan -contains $_.Id -and $now -contains $_.Id })) {
        Add-GiveDirectoryRight -Give $Ctx.Give -Right $right -Account "$($Step.Data.Account)"
        $Step.Data.Given = @($Step.Data.Given) + @("$($right.Id)")
    }
}

# Reads the step back: every right of the list reads as held, from the access list of its object. The directory has
# more than one server, and the one that is asked can be a moment behind: the read is made again, up to four times.
function Test-GiveDirectoryStep {
    param($Ctx, $Step)
    $lines = @()
    foreach ($try in 1..4) {
        $lines = @(Get-GiveDirectoryLines -Give $Ctx.Give)
        if (@($lines | Where-Object { $_.Result -ne 'OK' }).Count -eq 0) { break }
        if ($try -lt 4) { Start-Sleep -Seconds 5 }
    }
    $Step.Data.Lines = $lines
    Write-ChapterTwoLines -Lines $lines
    $text = Get-ChapterTwoLinesText -Lines $lines
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    if ($open -gt 0) { return (New-StepCheck -Ok $false -Bad "after the giving, not every right reads as held: $text") }
    $did = "$(@($Step.Data.Given).Count) right(s) given now"
    if (@($Step.Data.Plan).Count -eq 0) { $did = 'nothing to give' }
    return (New-StepCheck -Ok $true -Good "$did; the account holds every right: $text")
}
