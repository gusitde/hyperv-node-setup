# Task 8.6 for real: rights in Active Directory. It gives the account in Active Directory of the person who does the
# work the rights of the work that it does not hold yet, each on the one object it names, and nothing else. In this
# version that is one right: to make units in the place that task 7.2 named, so that the account can make the unit of
# the new cluster there. The rights are read first; the ones to give are listed in the head of the task, each with its
# object and what it lets the account do, and what is added to the access list is shown. The sign-in name of the
# account is typed to do it. Each right is one entry for its object only: it is not handed down to the objects below.
# It is noted in the record at once. Then every right is read back from the access list of its object.

# The task, from its texts in the data file. Its question, its word and its command are set when it is prepared.
function New-ChapterTwoRealStep8x6 {
    param($Data)
    $own = @{ Reads = "$($Data.Reads)"; Plan = @(); Given = @(); Lines = @(); Account = '' }
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @(); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Changes = 'directory'; Ask = 'Give the rights that are missing?'; Command = 'one entry in an access list'; Data = $own; Again = $true }
    $step.Ready = { param($c, $s) Set-GiveDirectoryPlan -Ctx $c -Step $s }
    $step.Action = { param($c, $s) Invoke-GiveDirectoryStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-GiveDirectoryStep -Ctx $c -Step $s }
    return (New-FlowStep @step)
}

# The rights in Active Directory of the work, in this version: each @{ Id; Text; On (the object); Lets; Need; Right
# and Class (what the access list then holds); Does (the entry in plain words, for the command line); Entry (the entry
# as the directory names it, for the record) }. The rights on the old cluster are not given in this version. For an
# OU that was made for the new cluster beforehand (task 7.2) the work needs no right here: the list is empty.
function Get-GiveDirectoryRights {
    param($Give)
    if ($Give.Directory.unitThere) { return @() }
    $lets = 'make the unit of the new cluster there. That is not enough for the deployment account in the unit: step 15 reads whether ' +
        'the place hands down the rights for it, and else writes the commands for a domain administrator'
    return @(@{ Id = 'R-1'; Text = 'Make units in the place that was named'; On = "$($Give.Directory.unitPlace)"; Lets = $lets
            Need = 'step 15'; Right = 'CreateChild'; Class = $script:ChapterTwoUnitClass; Does = 'to create units'
            Entry = 'CreateChild organizationalUnit, this object only' })
}

# True when an entry of an access list holds a right: by that right or by full control, about every class or about
# the class of the right. An entry about another class of object does not hold it.
function Test-GiveDirectoryAllow {
    param($Allow, $Right)
    return ($Allow.Rights -match "\b(GenericAll|$($Right.Right))\b" -and $Allow.Class -in '', $Right.Class)
}

# One line per right: OK when the access list of its object allows it to the account itself, MISSING when not, NOT
# CHECKED when the access list could not be read. $Do: what gives a right that is missing.
function Get-GiveDirectoryLines {
    param($Give, [string]$Do = 'This task gives it.')
    $sid = "$($Give.Worker.Directory.Sid)"
    $lines = @()
    foreach ($right in @(Get-GiveDirectoryRights -Give $Give)) {
        $line = @{ Id = $right.Id; Text = $right.Text }
        try { $allows = @(Get-ChapterTwoDirectoryAllows -Path $right.On -Sid $sid) }
        catch { $lines += New-ChapterTwoLineUnread @line -Problem $_; continue }
        $held = @($allows | Where-Object { Test-GiveDirectoryAllow -Allow $_ -Right $right }).Count
        if ($held -gt 0) { $lines += New-ChapterTwoLine @line -Result 'OK' -Found "the access list of $($right.On) allows it"; continue }
        $lines += New-ChapterTwoLine @line -Result 'MISSING' -Found "the access list of $($right.On) does not allow it to the account" -Do $Do
    }
    return $lines
}

# Why the task is left out this time, or '': it gives with the accounts of task 8.1 of this run, to another account
# than the one that gives.
function Get-GiveDirectoryLeftOut {
    param($Ctx)
    if (-not $Ctx.Give) { return 'task 8.1 did not run this time: it signs in to Azure and reads the two accounts' }
    if ($Ctx.Give.Directory.unitThere) { return "the OU $($Ctx.Give.Directory.unit) was made for the new cluster beforehand: no right to make one is given" }
    if ($Ctx.Give.Both) { return 'one account gives the rights and does the work: this step gives that account no right in Active Directory' }
    return ''
}

# The rights to give, for the head of the task: one entry each, with its object, what it lets the account do and which
# step needs it; then how far each reaches, and what is not given.
function Get-GiveDirectoryList {
    param([object[]]$Rights, [string]$Account)
    $lines = @("To give now, in Active Directory, to $Account, and nothing else:")
    foreach ($right in @($Rights)) {
        $lines += @(Split-ChapterTwoText -Text "- $($right.Text), $($right.On): $($right.Lets) ($($right.Need))." -Width 88)
    }
    $not = 'Each is one entry for that object only: it is not handed down to the units below. Not given: a right on any ' +
        'unit, account or record that is there today, and no membership of a group.'
    return @($lines) + @(Split-ChapterTwoText -Text $not -Width 88)
}

# Prepares the task from what the account holds now, before its head is shown. With nothing to give the task changes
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
    $Step.Command = "access list of the place: allow $account $($rights[0].Does), this object only"
    if ($Step.Command.Length -gt 89) { $Step.Command = "access list of the place: allow the account $($rights[0].Does), this object only" }
    $Step.What = @($Step.What) + @(Get-GiveDirectoryList -Rights $rights -Account $account)
    return ''
}

# Gives one right, as one entry for its object only, and notes it in the record at once. Throws, with the right and
# the reason that the directory gave, when the directory refuses.
function Add-GiveDirectoryRight {
    param($Give, $Right, [string]$Account)
    $entry = @{ Path = "$($Right.On)"; Sid = "$($Give.Worker.Directory.Sid)"; Right = "$($Right.Right)"; Class = "$($Right.Class)" }
    try { Add-ChapterTwoDirectoryAllow @entry }
    catch { throw "the right '$($Right.Text)' was not given: $((("$($_.Exception.Message)" -split "`r?`n")[0]).Trim())" }
    $note = @{ What = 'directory right'; Name = "$($Right.Text)"; Where = "$($Right.On)"; To = $Account; Id = "$($Right.Entry)" }
    Add-ChapterTwoGiven @note -By "$($Give.Administrator.DirectoryAccount)"
    Write-Line 'OK' "given: $($Right.Text)"
}

# The work of the task. The rights are read once more right before the giving, so that a second try gives only what is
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

# The rights of the list that the record names as given to the account by this wizard, as their ids. How far such a
# right reaches is checked in every run, not only in the run that gave it: a second run must not pass over an entry
# that is too wide. A right that somebody else gave is not in the record, and is not this task's to judge.
function Get-GiveDirectoryNoted {
    param($Give)
    try { $account = Get-ChapterTwoAccountName -Sid "$($Give.Worker.Directory.Sid)" } catch { return @() }
    $rows = @(Read-ChapterTwoGiven | Where-Object { "$($_.what)" -eq 'directory right' -and "$($_.to)" -eq $account })
    $noted = { param($right) @($rows | Where-Object { "$($_.name)" -eq $right.Text -and "$($_.where)" -eq $right.On }).Count -gt 0 }
    return @(Get-GiveDirectoryRights -Give $Give | Where-Object { & $noted $_ } | ForEach-Object { "$($_.Id)" })
}

# The rights that this wizard gave and that read wider than they were given: an entry of the account itself, set on the
# object (not come from above), that is handed down to the objects below. Each as its text and its object.
function Get-GiveDirectoryWide {
    param($Give, [string[]]$Given)
    $sid = "$($Give.Worker.Directory.Sid)"
    $wide = @()
    foreach ($right in @(Get-GiveDirectoryRights -Give $Give | Where-Object { $Given -contains $_.Id })) {
        $own = @(Get-ChapterTwoDirectoryAllows -Path $right.On -Sid $sid | Where-Object { -not $_.Inherited -and $_.Down })
        if (@($own | Where-Object { Test-GiveDirectoryAllow -Allow $_ -Right $right }).Count -gt 0) { $wide += "'$($right.Text)' on $($right.On)" }
    }
    return $wide
}

# Reads the task back: every right of the list reads as held, from the access list of its object, and a right that
# this wizard gave (in this run, or by the record in an earlier one) holds for its object only. The directory has more
# than one server, and the one that is asked can be a moment behind: the read is made again, up to four times.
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
    $ours = @($Step.Data.Given) + @(Get-GiveDirectoryNoted -Give $Ctx.Give)
    $wide = @(Get-GiveDirectoryWide -Give $Ctx.Give -Given $ours)
    $bad = "a right reads as handed down to the objects below, and it was to hold for its object only: $($wide -join '; ')"
    if ($wide.Count -gt 0) { return (New-StepCheck -Ok $false -Bad "$bad. Remove that entry and send the log") }
    $did = "$(@($Step.Data.Given).Count) right(s) given, each for its object only"
    if (@($Step.Data.Plan).Count -eq 0) { $did = 'nothing to give' }
    return (New-StepCheck -Ok $true -Good "$did; all are held: $text")
}
