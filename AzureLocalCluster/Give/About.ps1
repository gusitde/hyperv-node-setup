# Task 8.3 for real: what you are about to give. Before a right is given, the reads of step 7 are made again for
# the two accounts of the person who does the work: the providers and the resource group of the subscription, the
# eight roles of a deployment on that resource group, and the right in Active Directory. What they find missing is
# what this step gives, and no more than that. Every right is shown with where it holds, what it lets the account
# do and which step needs it, and what is NOT given is said; all of it is written to HyperV-Node.rights-to-give.html
# next to the script, for the people who must agree before a right is given. The task changes nothing: each right
# is given by its own task (8.4, 8.5, 8.6), after its own question.

# The name of the page.
$script:GiveAboutPageName = 'HyperV-Node.rights-to-give.html'

# What this step never gives, in plain words.
$script:GiveAboutNot = @('A role on the subscription, or on any other resource group',
    'Owner or User Access Administrator: the account cannot hand rights on to others',
    'A right on a unit, an account or a record that is in Active Directory today',
    'Membership of a group, in Azure or in Active Directory',
    'Administrator of a server: task 8.7 asks for that on its own')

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

# The two lines about the subscription, and whether the resource group is there: the providers that Azure Local
# needs, and the group. A read that fails leaves both NOT CHECKED. Returns @{ Lines; There }.
function Get-GiveAboutSubscription {
    param($Azure)
    $texts = @{ 'Y-1' = "The $($script:ChapterTwoProviders.Count) resource providers of Azure Local are registered"
        'Y-2' = 'The resource group of the new cluster is there' }
    try { $plan = Get-GiveSubscriptionPlan -Azure $Azure }
    catch {
        $problem = $_
        return @{ There = $false; Lines = @('Y-1', 'Y-2' | ForEach-Object { New-ChapterTwoLineUnread -Id $_ -Text $texts[$_] -Problem $problem }) }
    }
    $all = "all $($script:ChapterTwoProviders.Count) are registered in $($Azure.subscriptionName)"
    $first = @{ Id = 'Y-1'; Text = $texts['Y-1']; Result = 'OK'; Found = $all }
    $second = @{ Id = 'Y-2'; Text = $texts['Y-2']; Result = 'OK'; Found = "$($Azure.resourceGroup) is there, in $($Azure.regionText)" }
    $task = 'Task 8.4 does it, after its question.'
    if (@($plan.Providers).Count -gt 0) { $first += @{ Do = $task }; $first.Result = 'MISSING'; $first.Found = "not registered: $($plan.Providers -join ', ')" }
    if ($plan.Group) { $second += @{ Do = $task }; $second.Result = 'MISSING'; $second.Found = "$($Azure.resourceGroup) is not there yet" }
    return @{ There = (-not $plan.Group); Lines = @((New-ChapterTwoLine @first), (New-ChapterTwoLine @second)) }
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

# The parts of the page: the subscription, the roles, the right in Active Directory, and what is not given.
function Get-GiveAboutParts {
    param($Give)
    $azure = $Give.Azure
    $subscription = Get-GiveAboutSubscription -Azure $azure
    $roles = @(Get-RightsAzureLines -Azure $azure -ObjectId "$($Give.Worker.Azure.Id)" -There ([bool]$subscription.There))
    $worker = $Give.Worker.Directory
    $task = 'Task 8.6 gives it, after the sign-in name of the account was typed.'
    $directory = @(Get-RightsDirectoryLines -Directory $Give.Directory -Name "$($worker.Name)" -Sid "$($worker.Sid)" -Do $task)
    $rows = @(Get-GiveAboutRows -Give $Give)
    $count = @($script:ChapterTwoRoles).Count
    $to = "For $($Give.Worker.Azure.Name), on the resource group $($azure.resourceGroup) and nowhere else. Task 8.5 gives a role that is missing."
    return @(@{ Title = 'In Azure: the subscription'; Note = "The subscription $($azure.subscriptionName)."; Lines = $subscription.Lines; Rows = @() },
        @{ Title = 'In Azure: the roles of a deployment'; Note = $to; Lines = $roles; Rows = @($rows | Select-Object -First $count) },
        @{ Title = 'In Active Directory'; Note = "For $($worker.Name). One entry for one place, not handed down to the units below it.";
            Lines = $directory; Rows = @($rows | Select-Object -Skip $count) },
        @{ Title = 'What this step does not give'; Note = ''; Lines = @()
            Rows = @($script:GiveAboutNot | ForEach-Object { [pscustomobject]@{ 'Not given' = "$_" } }) })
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
    $Step.Data.Lines = @($parts | ForEach-Object { @($_.Lines) } | Where-Object { $_ })
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    Write-Line 'INFO' 'Not given by this step:'
    foreach ($not in $script:GiveAboutNot) { Write-Line '' "- $not" }
    $head = @{ Kind = 'RIGHTS TO GIVE'; Title = 'What step 8 gives, and what it does not'; Meta = (Get-GiveAboutMeta -Give $who) }
    $Step.Data.Page = Write-ReportPage -Name $script:GiveAboutPageName -Html (Get-ReportPageHtml -Page $head -Parts $parts)
    Write-Line 'OK' "The list is in $($Step.Data.Page)"
    Write-Line 'INFO' 'Read it, or hand it to your security people, before you go on.'
    Show-ReportPages -Paths @($Step.Data.Page)
}

# Reads the task back: the page is there, and how much there is to give. A right that could not be read makes the
# row read GAPS: nothing is given on a guess, and the task of that right says so again.
function Test-GiveAboutStep {
    param($Step)
    if (-not "$($Step.Data.Page)" -or -not [System.IO.File]::Exists("$($Step.Data.Page)")) { return (New-StepCheck -Ok $false -Bad 'the page is not there') }
    $lines = @($Step.Data.Lines)
    $held = @($lines | Where-Object { $_.Result -eq 'OK' }).Count
    $give = @($lines | Where-Object { $_.Result -eq 'MISSING' }).Count
    $unread = $lines.Count - $held - $give
    $text = "$give to give, $held of $($lines.Count) there already"
    if ($give -eq 0) { $text = "nothing to give: all $held of $($lines.Count) are there already" }
    if ($unread -gt 0) { $text += "; $unread could not be read" }
    return (New-StepCheck -Ok $true -Good "$text; the list is in $script:GiveAboutPageName" -Gaps:($unread -gt 0))
}
