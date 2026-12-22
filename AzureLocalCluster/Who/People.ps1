# The people of the work, asked in task 7.2: an administrator, who gives the rights for it, and the person who does
# the work. The rule is two accounts, and the one that does the work is no administrator. The person at this console
# says who they are: an administrator names the two accounts of the other person, and each is read where it lives; the
# person who does the work is taken from this window; and a person who is both, with this one account, says so: the
# account that gives is then the account that receives. Each function returns the answer, or throws with a plain
# sentence when no usable answer came: the task then stops, and nothing is written.

# The account in Active Directory of the person who does the work, named by the administrator: the directory has it, it
# is enabled, and it is not the account that runs the wizard, however its name is typed.
function Read-WhoWorkerDirectory {
    Write-Explain @('An account of Active Directory is typed like worker, CORP\worker or worker@corp.example.')
    $typed = "$(Read-Answer '  The account in Active Directory of the person who does the work (Enter cancels)')".Trim()
    if (-not $typed) { throw 'the account in Active Directory of the person who does the work was not named' }
    $user = Get-ChapterTwoDirectoryUser -SignIn $typed
    if (-not $user) { throw "Active Directory has no account $typed" }
    if (-not $user.Enabled) { throw "the account $typed is disabled in Active Directory" }
    if ($user.Sid -and $user.Sid -eq (Get-ChapterTwoRunningSid)) {
        throw "$typed is the account that runs this wizard, your own: the person who does the work has another account"
    }
    return $typed
}

# The account in Azure of the person who does the work, named by the administrator: a sign-in name that the tenant has,
# enabled, and that is not the account that signed in here, under whichever of its names it is typed (the id in the
# tenant is compared: a mail address of the own account is the own account). A guest is found by its mail address.
# Returns @{ Name; Id }. When the tenant cannot be asked, the name is taken as typed and that is said: the id stays
# empty.
function Read-WhoWorkerAzure {
    param([string]$SignedIn)
    Write-Explain @('An account of Azure is typed as its sign-in name, like worker@partner.example.')
    $typed = "$(Read-Answer '  The account in Azure of the person who does the work (Enter cancels)')".Trim()
    if (-not $typed) { throw 'the account in Azure of the person who does the work was not named' }
    if ($typed -notmatch '\A[^@\s]+@[^@\s]+\.[^@\s]+\z') { throw "'$typed' is no sign-in name of Azure: a name like consultant@partner.example" }
    $own = "$typed is the account that signed in here, your own: the person who does the work has another account"
    if ($typed -eq $SignedIn) { throw $own }
    $found = Get-ChapterTwoAzureUser -SignIn $typed
    if ($found.State -eq 'there' -and $found.Id -and $found.Id -eq (Get-ChapterTwoAzureOwnId)) { throw $own }
    if ($found.State -eq 'none') { throw "the tenant has no account $($typed): a guest is invited first, a new account is made first" }
    if ($found.State -eq 'unread') {
        Write-Line 'INFO' "The tenant could not be asked for $typed ($($found.Reason)): the name is taken as typed."
        return @{ Name = $typed; Id = '' }
    }
    if (-not $found.Enabled) { throw "the account $typed is disabled in the tenant" }
    return @{ Name = $typed; Id = "$($found.Id)" }
}

# Who sits at this console, and who does the work. Returns @{ Role; Worker = @{ DirectoryAccount; AzureAccount;
# AzureId }; Administrator = @{ DirectoryAccount; AzureAccount } }. Role is 'administrator', 'worker' or 'both'. The
# administrator is empty when the person who does the work answers, for their own account. For a person who is both,
# the accounts of this window are the administrator's and the worker's.
function Read-WhoPeople {
    param([string]$SignedIn)
    $own = Get-ChapterTwoRunningAccount
    Write-Explain @('Two people take part in the work: an administrator, who gives the rights for it, and the person',
        'who does the work, on an account of their own that is no administrator. Step 8 is the',
        'administrator''s: it gives the rights and validates them. One person can be both: with two',
        'accounts, the safer way (answer 1 at the administrator''s account), or with this one account',
        '(answer 3).', "This window runs as $own.", "It is signed in to Azure as $SignedIn.")
    $pick = Read-Choice -Question 'Who are you in this work?' -Options @(
        'The administrator: I give the rights, and another account does the work',
        'The person who does the work: this is my account, and an administrator gives it the rights',
        'Both: I give the rights and I do the work, with this one account')
    if ($pick -lt 0) { throw 'it was not said who sits at this console' }
    $mine = @{ DirectoryAccount = $own; AzureAccount = $SignedIn; AzureId = '' }
    if ($pick -eq 1) { return @{ Role = 'worker'; Worker = $mine; Administrator = @{ DirectoryAccount = ''; AzureAccount = '' } } }
    if ($pick -eq 2) { return @{ Role = 'both'; Worker = $mine; Administrator = @{ DirectoryAccount = $own; AzureAccount = $SignedIn } } }
    $directory = Read-WhoWorkerDirectory
    $azure = Read-WhoWorkerAzure -SignedIn $SignedIn
    return @{ Role = 'administrator'; Worker = @{ DirectoryAccount = $directory; AzureAccount = $azure.Name; AzureId = $azure.Id }
        Administrator = @{ DirectoryAccount = $own; AzureAccount = $SignedIn } }
}

# The people as the first rows of the list that the task shows when it has written the file: who gives the rights
# (when an administrator answered, or a person who is both) and who does the work.
function Get-WhoPeopleRows {
    param($People)
    $rows = @()
    $own = $People.Administrator
    if ("$($People.Role)" -ne 'worker') {
        $rows += [pscustomobject]@{ Answer = 'Gives the rights'; Value = "$($own.DirectoryAccount); in Azure $($own.AzureAccount)" }
    }
    $does = 'Does the work'
    if ("$($People.Role)" -eq 'worker') { $does = 'Does the work (this account)' }
    if ("$($People.Role)" -eq 'both') { $does = 'Does the work (the same account)' }
    $rows += [pscustomobject]@{ Answer = $does; Value = "$($People.Worker.DirectoryAccount); in Azure $($People.Worker.AzureAccount)" }
    return $rows
}
