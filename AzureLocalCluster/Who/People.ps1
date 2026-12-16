# The two people of the work, asked in step 20.2: an administrator, who gives the rights for it, and the person who
# does the work, on an account of their own that is no administrator. They are never one account. The person at this
# console says which of the two they are: an administrator names the two accounts of the other person, and each is read
# where it lives; the person who does the work is taken from this window. Each function returns the answer, or throws
# with a plain sentence when no usable answer came: the step then stops, and nothing is written.

# The account in Active Directory of the person who does the work, named by the administrator: the directory has it, it
# is enabled, and it is not the account that runs the wizard, however its name is typed.
function Read-WhoWorkerDirectory {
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
# AzureId }; Administrator = @{ DirectoryAccount; AzureAccount } }. Role is 'administrator' or 'worker'; the
# administrator is empty when the person who does the work answers, for their own account.
function Read-WhoPeople {
    param([string]$SignedIn)
    $own = Get-ChapterTwoRunningAccount
    Write-Explain @('Two people take part in the work: an administrator, who gives the rights for it, and the person',
        'who does the work, on an account of their own that is no administrator. Entry 21 is the',
        'administrator''s: it gives the rights and validates them.',
        "This window runs as $own.", "It is signed in to Azure as $SignedIn.")
    $pick = Read-Choice -Question 'Who are you in this work?' -Options @(
        'The administrator: I give the rights, and another account does the work',
        'The person who does the work: this is my account, and an administrator gives it the rights')
    if ($pick -lt 0) { throw 'it was not said who sits at this console' }
    if ($pick -eq 1) {
        return @{ Role = 'worker'; Worker = @{ DirectoryAccount = $own; AzureAccount = $SignedIn; AzureId = '' }
            Administrator = @{ DirectoryAccount = ''; AzureAccount = '' } }
    }
    $directory = Read-WhoWorkerDirectory
    $azure = Read-WhoWorkerAzure -SignedIn $SignedIn
    return @{ Role = 'administrator'; Worker = @{ DirectoryAccount = $directory; AzureAccount = $azure.Name; AzureId = $azure.Id }
        Administrator = @{ DirectoryAccount = $own; AzureAccount = $SignedIn } }
}

# The people as the first rows of the list that the step shows when it has written the file: who gives the rights
# (when an administrator answered) and who does the work.
function Get-WhoPeopleRows {
    param($People)
    $rows = @()
    $own = $People.Administrator
    if ("$($People.Role)" -eq 'administrator') {
        $rows += [pscustomobject]@{ Answer = 'Gives the rights'; Value = "$($own.DirectoryAccount); in Azure $($own.AzureAccount)" }
    }
    $does = 'Does the work'
    if ("$($People.Role)" -ne 'administrator') { $does = 'Does the work (this account)' }
    $rows += [pscustomobject]@{ Answer = $does; Value = "$($People.Worker.DirectoryAccount); in Azure $($People.Worker.AzureAccount)" }
    return $rows
}
