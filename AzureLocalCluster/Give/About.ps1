# Task 8.3 for real: what you are about to give. Before a right is given, the reads of step 7 are made again for
# the two accounts of the person who does the work: the providers and the resource group of the subscription, the
# eight roles of a deployment on that resource group, and the right in Active Directory. What they find missing is
# what this step gives, and no more than that. Every right is shown with where it holds, what it lets the account
# do and which step needs it, and what is NOT given is said; all of it is written to HyperV-Node.rights-to-give.html
# next to the script, for the people who must agree before a right is given. The task changes nothing: each right
# is given by its own task (8.4, 8.5, 8.6), after its own question. A right that could not be read is NOT CHECKED:
# the task then never says that there is nothing to give, and the step ends there, because no right is given on a
# list that is not whole. For one account that gives the rights and does the work, a right in Active Directory
# that is missing is named, and counted as what this step does not give.

# The name of the page.
$script:GiveAboutPageName = 'HyperV-Node.rights-to-give.html'

# What this step never gives, in plain words.
function Get-GiveAboutNot {
    return @('A role on the subscription, or on any other resource group', 'The roles Owner and User Access Administrator',
        'A right to change or delete a unit, an account or a record that is in Active Directory today',
        'Membership of a group, in Azure or in Active Directory')
}

# What this step gives on the servers, in plain words: task 8.7 reads it, lists it and asks for it on its own, after
# this page. For one account that gives the rights and does the work, it gives nothing there.
function Get-GiveAboutServers {
    param($Give)
    if ($Give.Both) { return 'Nothing: one account gives the rights and does the work, and task 8.7 is left out for it.' }
    $old = "$((Read-ChapterTwoParameters).oldCluster.name)"
    if (-not $old) { return 'Nothing yet: task 7.6 has not named the old cluster, and task 8.7 is left out until it does.' }
    return "Task 8.7 makes $($Give.Worker.Directory.Name) an administrator of this server and of each node of the old cluster $old where " +
        'it is not one yet, and gives it full control of that cluster where no entry gives that. It reads and lists them on its own, before its question.'
}

# The task, from its texts in the data file. It asks nothing.
function New-ChapterTwoRealStep8x3 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @(); Page = '' }; Again = $true }
    $step.Ready = { param($c, $s) Get-GiveAboutLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-GiveAboutStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-GiveAboutStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': it reads with the sign-in and the accounts of task 8.1 of this run.
function Get-GiveAboutLeftOut {
    param($Ctx)
    if ($Ctx.Give) { return '' }
    return 'task 8.1 did not run this time: it signs in to Azure and reads the two accounts'
}

# The two lines about the subscription: the providers that Azure Local needs, and the resource group. Returns
# @{ Known; There; Why; Lines }. Known is $false when the subscription could not be read: both lines are then NOT
# CHECKED with the reason, and nothing is said about the roles of the group either. There: the group is there.
function Get-GiveAboutSubscription {
    param($Azure)
    $texts = @{ 'Y-1' = "The $($script:ChapterTwoProviders.Count) resource providers of Azure Local are registered"
        'Y-2' = 'The resource group of the new cluster is there' }
    try { $plan = Get-GiveSubscriptionPlan -Azure $Azure }
    catch {
        $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
        $open = @{ Result = 'NOT CHECKED'; Found = $why; Do = 'Read it again; task 7.2 chooses the subscription and the group when they are not right.' }
        return @{ Known = $false; There = $false; Why = $why; Lines = @('Y-1', 'Y-2' | ForEach-Object { New-ChapterTwoLine -Id $_ -Text $texts[$_] @open }) }
    }
    $all = "all $($script:ChapterTwoProviders.Count) are registered in $($Azure.subscriptionName)"
    $first = @{ Id = 'Y-1'; Text = $texts['Y-1']; Result = 'OK'; Found = $all }
    $second = @{ Id = 'Y-2'; Text = $texts['Y-2']; Result = 'OK'; Found = "$($Azure.resourceGroup) is there, in $($Azure.regionText)" }
    $task = 'Task 8.4 does it, after its question.'
    if (@($plan.Providers).Count -gt 0) { $first += @{ Do = $task }; $first.Result = 'MISSING'; $first.Found = "not registered: $($plan.Providers -join ', ')" }
    if ($plan.Group) { $second += @{ Do = $task }; $second.Result = 'MISSING'; $second.Found = "$($Azure.resourceGroup) is not there yet" }
    return @{ Known = $true; There = (-not $plan.Group); Why = ''; Lines = @((New-ChapterTwoLine @first), (New-ChapterTwoLine @second)) }
}

# The roles and the right in Active Directory as rows: where each holds, what it lets the account do, and which
# step of the work needs it.
function Get-GiveAboutRows {
    param($Give)
    $where = "the resource group $($Give.Azure.resourceGroup)"
    $rows = @($script:ChapterTwoRoles | ForEach-Object {
            [pscustomobject][ordered]@{ Right = "$($_.Name)"; Where = $where; 'Lets the account' = "$($_.Lets)"; 'Needed by' = "$($_.Need)" }
        })
    $rows += @(Get-GiveDirectoryRights -Give $Give | ForEach-Object {
            [pscustomobject][ordered]@{ Right = "$($_.Text)"; Where = "$($_.On)"; 'Lets the account' = "$($_.Lets)"; 'Needed by' = "$($_.Need)" }
        })
    return $rows
}

# The lines of the eight roles. They are read where task 8.5 gives them: on the resource group, or at the
# subscription while the group is not made yet. When the subscription could not be read, no role is judged: a role
# that is given on the group would read as missing from anywhere else.
function Get-GiveAboutRoleLines {
    param($Give, $Subscription)
    if (-not $Subscription.Known) { return @(Get-RightsUnreadLines -Why "the subscription could not be read ($($Subscription.Why))") }
    return @(Get-RightsAzureLines -Azure $Give.Azure -ObjectId "$($Give.Worker.Azure.Id)" -There ([bool]$Subscription.There))
}

# The lines of the right in Active Directory. Task 8.6 gives it to another account only: when one account gives
# the rights and does the work, a right that is missing is not given by this step, and the line says who gives it.
function Get-GiveAboutDirectoryLines {
    param($Give)
    $task = 'Task 8.6 gives it, after the sign-in name of the account was typed.'
    if ($Give.Both) { $task = 'This step gives no right to the account that gives them: an administrator of the domain gives it.' }
    $none = @{ Result = 'NOT CHECKED'; Found = 'the parameters name no place in Active Directory'; Do = 'Task 7.2 names the place.' }
    $rights = @(Get-GiveDirectoryRights -Give $Give)
    if (-not "$($Give.Directory.unitPlace)") { return @($rights | ForEach-Object { New-ChapterTwoLine -Id $_.Id -Text $_.Text @none }) }
    $worker = $Give.Worker.Directory
    return @(Get-RightsDirectoryLines -Directory $Give.Directory -Name "$($worker.Name)" -Sid "$($worker.Sid)" -Do $task)
}

# The parts of the page: the subscription, the roles, the right in Active Directory, the servers, and what is not given.
function Get-GiveAboutParts {
    param($Give)
    $azure = $Give.Azure
    $subscription = Get-GiveAboutSubscription -Azure $azure
    $rows = @(Get-GiveAboutRows -Give $Give)
    $count = @($script:ChapterTwoRoles).Count
    $to = "For $($Give.Worker.Azure.Name), on the resource group $($azure.resourceGroup) and nowhere else. Task 8.5 gives a role that is missing."
    $one = "For $($Give.Worker.Directory.Name). One entry for one place, not handed down to the units below it."
    if ($Give.Directory.unitThere) { $one = "The OU $($Give.Directory.unit) was made for the new cluster beforehand: no right is given here." }
    return @(@{ Title = 'In Azure: the subscription'; Note = "The subscription $($azure.subscriptionName)."; Lines = $subscription.Lines; Rows = @() },
        @{ Title = 'In Azure: the roles of a deployment'; Note = $to; Rows = @($rows | Select-Object -First $count)
            Lines = @(Get-GiveAboutRoleLines -Give $Give -Subscription $subscription) },
        @{ Title = 'In Active Directory'; Note = $one; Lines = @(Get-GiveAboutDirectoryLines -Give $Give); Rows = @($rows | Select-Object -Skip $count) },
        @{ Title = 'On the servers'; Note = (Get-GiveAboutServers -Give $Give); Lines = @(); Rows = @() },
        @{ Title = 'What this step does not give'; Note = ''; Lines = @()
            Rows = @(Get-GiveAboutNot | ForEach-Object { [pscustomobject]@{ 'Not given' = "$_" } }) })
}

# The line under the title of the page: when, who gives, who receives.
function Get-GiveAboutMeta {
    param($Give)
    $meta = "Read on $((Get-Date).ToString('yyyy-MM-dd HH:mm')) by Setup-HyperVNode $script:ScriptVersion. "
    $meta += "Gives the rights: $($Give.Administrator.DirectoryAccount); in Azure $($Give.Administrator.AzureAccount). "
    $meta += "Receives them: $($Give.Worker.Directory.Name); in Azure $($Give.Worker.Azure.Name). "
    return $meta + 'Nothing was changed by this page: each right is given by its own task, after its own question, and is read back.'
}

# The work of the task: the reads, the lines on the console, and the page.
function Invoke-GiveAboutStep {
    param($Ctx, $Step)
    $who = $Ctx.Give
    Write-Line 'INFO' "The rights of $($who.Worker.Directory.Name) (in Azure $($who.Worker.Azure.Name)) are read again. Nothing is changed."
    $parts = @(Get-GiveAboutParts -Give $who)
    $Step.Data.Both = [bool]$who.Both
    $Step.Data.Lines = @($parts | ForEach-Object { @($_.Lines) } | Where-Object { $_ })
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    Write-ChapterTwoWrapped -Status 'INFO' -Text "On the servers: $(Get-GiveAboutServers -Give $who)"
    Write-Line 'INFO' 'Not given by this step:'
    foreach ($not in @(Get-GiveAboutNot)) { Write-Line '' "- $not" }
    $head = @{ Kind = 'RIGHTS TO GIVE'; Title = 'What step 8 gives, and what it does not'; Meta = (Get-GiveAboutMeta -Give $who) }
    $Step.Data.Page = Write-ReportPage -Name $script:GiveAboutPageName -Html (Get-ReportPageHtml -Page $head -Parts $parts)
    Write-Line 'OK' "The list is in $($Step.Data.Page)"
    Write-Line 'INFO' 'Read it, or hand it to your security people, before you go on.'
    Show-ReportPages -Paths @($Step.Data.Page)
}

# Reads the task back: the page is there, and how much there is to give. "Nothing to give" is said only when every
# line was read and none is missing. A right that could not be read ends the step here: the tasks after this one
# would read again and could give what the list does not name, and no right is given on a list that is not whole.
# What this step gives is counted apart from what is missing and not given by it: for one account that gives the
# rights and does the work, that is a right in Active Directory, and the row then reads GAPS.
function Test-GiveAboutStep {
    param($Step)
    if (-not "$($Step.Data.Page)" -or -not [System.IO.File]::Exists("$($Step.Data.Page)")) { return (New-StepCheck -Ok $false -Bad 'the page is not there') }
    $lines = @($Step.Data.Lines)
    $held = @($lines | Where-Object { $_.Result -eq 'OK' }).Count
    $missing = @($lines | Where-Object { $_.Result -eq 'MISSING' })
    $outside = @($missing | Where-Object { $Step.Data.Both -and "$($_.Id)" -like 'R-*' }).Count
    $unread = $lines.Count - $held - $missing.Count
    $list = "the list is in $script:GiveAboutPageName"
    $whole = 'the list is not whole, and no right is given on a list that is not whole. The lines above say what sets each right'
    if ($unread -gt 0) { return (New-StepCheck -Ok $true -Good "$unread of $($lines.Count) could not be read: $whole; $list" -Stops) }
    $text = "$($missing.Count - $outside) to give, $held of $($lines.Count) there already"
    if ($missing.Count -eq 0) { $text = "nothing to give: all $held of $($lines.Count) are there already" }
    $both = 'missing in Active Directory that this step does not give (one account gives the rights and does the work)'
    if ($outside -gt 0) { $text += "; $outside $both" }
    return (New-StepCheck -Ok $true -Good "$text; $list" -Gaps:($outside -gt 0))
}
