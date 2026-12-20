# Task 8.8 for real: record and verify. It shows the record of what this step made and gave, as the tasks before it
# wrote it at once, and then reads every right of the person who does the work again, in Azure and in Active
# Directory: the giving is validated once more, from the systems themselves and not from the record. It changes
# nothing and asks nothing. A right that does not read as held makes the row of the task read GAPS.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep8x8 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @(); Noted = 0 }; Again = $true }
    $step.Ready = { param($c, $s) Get-GiveVerifyLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-GiveVerifyStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-GiveVerifyStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': it reads with the sign-in and the accounts of task 8.1 of this run.
function Get-GiveVerifyLeftOut {
    param($Ctx)
    if ($Ctx.Give) { return '' }
    return 'task 8.1 did not run this time: it signs in to Azure and reads the two accounts'
}

# Shows the record: the things that were made or given, in the order they were noted, under where each holds and to
# whom it went. Returns how many the record names. A record that is not there shows as empty.
function Write-GiveRecord {
    $rows = @(Read-ChapterTwoGiven)
    if ($rows.Count -eq 0) { Write-Line 'INFO' "The record $(Get-ChapterTwoGivenPath) names nothing: this wizard has given nothing here."; return 0 }
    Write-Line 'INFO' "The record names $($rows.Count) thing(s) that this wizard made or gave:"
    $place = ''
    foreach ($row in $rows) {
        $at = "$($row.where)"
        if ("$($row.to)") { $at += ", to $($row.to)" }
        if ($at -ne $place) { foreach ($line in @(Split-ChapterTwoText -Text "${at}:" -Width 88)) { Write-Line '' $line } }
        $place = $at
        Write-Line '' "  $("$($row.at)".PadRight(16).Substring(0, 16))  $($row.what): $($row.name)"
    }
    return $rows.Count
}

# The lines of the rights in Azure of the person who does the work, read again on the resource group when it is
# there, else on the subscription.
function Get-GiveVerifyAzureLines {
    param($Give)
    $group = Get-SubscriptionLineGroup -Azure $Give.Azure
    if ("$($group.Line.Result)" -eq 'NOT CHECKED') { return (Get-RightsUnreadLines -Why "the resource group could not be read ($($group.Line.Found))") }
    return (Get-RightsAzureLines -Azure $Give.Azure -ObjectId "$($Give.Worker.Azure.Id)" -There ([bool]$group.There))
}

# The work of the task: the record, then every right in Azure and in Active Directory read again. The lines about Active Directory say that step 8
# gives what is missing, at its task 8.6; for one account that gives the rights and does the work, that task is
# left out, and the line says who gives it.
function Invoke-GiveVerifyStep {
    param($Ctx, $Step)
    $give = $Ctx.Give
    $Step.Data.Noted = Write-GiveRecord
    $again = "Every right of $($give.Worker.Azure.Name) in Azure and of $($give.Worker.Directory.Name) in Active Directory is read again."
    Write-ChapterTwoWrapped -Status 'INFO' -Text $again
    $lines = @(Get-GiveVerifyAzureLines -Give $give)
    $do = 'Task 8.6 of this step gives it.'
    if ($give.Both) { $do = 'This step gives no right to the account that gives them: an administrator of the domain gives it.' }
    $lines += @(Get-RightsDirectoryLines -Directory $give.Directory -Name "$($give.Worker.Directory.Name)" -Sid "$($give.Worker.Directory.Sid)" -Do $do)
    $Step.Data.Lines = $lines
    Write-ChapterTwoLines -Lines $lines
}

# Reads the task back: every right reads as held, or the task has gaps and says which lines.
function Test-GiveVerifyStep {
    param($Step)
    $lines = @($Step.Data.Lines)
    if ($lines.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'no line was read') }
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    $text = "$(Get-ChapterTwoLinesText -Lines $lines); the record names $($Step.Data.Noted) thing(s)"
    return (New-StepCheck -Ok $true -Good $text -Gaps:($open -gt 0))
}
