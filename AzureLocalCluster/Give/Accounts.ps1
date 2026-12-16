# Step 21.1 for real: the two accounts. Entry 21 is the administrator's: it gives the rights to the person who does the
# work, as a rule another account. This step takes the accounts of that person from the parameters file, as step 20.2
# wrote them, signs in to Azure for this window (or goes on with the sign-in that is there), and reads both accounts
# again: each is there, is enabled, is not the administrator's own, and the one in Active Directory is no
# administrator of the directory. When step 20.2 said that one account gives the rights and does the work, the step
# reads instead that this window runs, and is signed in, as that account. It shows who gives and who receives, changes
# nothing, and hands the accounts to the steps after it.

# The step, from its texts in the data file. Its questions are its own: it asks no yes before them.
function New-ChapterTwoRealStep21x1 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Text = '' }; Again = $true }
    $step.Ready = { param($c, $s) Get-GiveAccountsLeftOut -Step $s }
    $step.Action = { param($c, $s) Invoke-GiveAccountsStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) New-StepCheck -Ok ([bool]$s.Data.Text) -Good $s.Data.Text -Bad 'the two accounts were not read' }
    return (New-FlowStep @step)
}

# Why the step is left out this time, or '': a tool for it is missing, or this session cannot ask.
function Get-GiveAccountsLeftOut {
    param($Step)
    return (Get-WhoStepLeftOut -Step $Step)
}

# The answers of step 20.2 that this entry needs, from the parameters file. Throws, with what to do, when step 20.2 has
# not been answered, or was answered by the person who does the work.
function Get-GiveAnswers {
    $file = Read-ChapterTwoParameters
    if (-not $file.who -or -not "$($file.who.worker.directoryAccount)" -or -not "$($file.azure.subscriptionId)") {
        throw 'step 20.2 has not said yet who does the work and where: choose entry 20 first'
    }
    if ("$($file.who.answeredBy)" -notin 'administrator', 'both') {
        throw 'step 20.2 was answered by the person who does the work. This entry is the administrator''s: an administrator chooses entry 20, then this entry'
    }
    return $file
}

# What to do when step 20.2 said "both" and this window is not that one account any more.
$script:GiveBothAgain = 'Start the wizard as that account and sign in as it, or answer step 20.2 again'

# The account in Active Directory of the person who does the work, read again: @{ Name; Sid }. Throws when it cannot
# receive the rights: it is gone, disabled, the administrator's own, or an administrator of the directory. $Both: step
# 20.2 said that one account gives and does the work: it must be the account that runs this wizard, and nothing else
# is asked of it.
function Get-GiveDirectoryWorker {
    param([string]$Account, [switch]$Both)
    $user = Get-ChapterTwoDirectoryUser -SignIn $Account
    if (-not $user) { throw "Active Directory has no account $Account any more" }
    if (-not $user.Enabled) { throw "the account $Account is disabled in Active Directory" }
    $same = ($user.Sid -and $user.Sid -eq (Get-ChapterTwoRunningSid))
    $other = "step 20.2 named $Account as the one account of the work, and this window runs as another"
    if ($Both -and -not $same) { throw "$other. $script:GiveBothAgain" }
    if ($Both) { return @{ Name = $Account; Sid = "$($user.Sid)" } }
    $own = "$Account is the account that runs this wizard, your own: rights are given to another account"
    if ($same) { throw $own }
    $guarded = "$Account is an administrator of the directory (a protected account): the person who does the work is no administrator"
    if ($user.Protected) { throw $guarded }
    return @{ Name = $Account; Sid = "$($user.Sid)" }
}

# The account in Azure of the person who does the work, read again: @{ Name; Id }. Throws when it cannot receive the
# rights: the tenant does not have it, it is disabled, it is the account that signed in here, or it cannot be read.
# $Both: step 20.2 said that one account gives and does the work: it must be the account that signed in here.
function Get-GiveAzureWorker {
    param([string]$Account, [switch]$Both)
    $found = Get-ChapterTwoAzureUser -SignIn $Account
    if ($found.State -eq 'unread') { throw "the tenant could not be asked for $Account ($($found.Reason)): a role is given to an account that was read" }
    if ($found.State -eq 'none') { throw "the tenant has no account $($Account)" }
    if (-not $found.Enabled) { throw "the account $Account is disabled in the tenant" }
    $same = ("$($found.Id)" -eq (Get-ChapterTwoAzureOwnId))
    $other = "step 20.2 named $Account as the one account of the work, and this window is signed in as another"
    if ($Both -and -not $same) { throw "$other. $script:GiveBothAgain" }
    if ($same -and -not $Both) { throw "$Account is the account that signed in here, your own: rights are given to another account" }
    return @{ Name = $Account; Id = "$($found.Id)" }
}

# The work of the step: the answers of step 20.2, the sign-in, the subscription, then both accounts read again.
function Invoke-GiveAccountsStep {
    param($Ctx, $Step)
    $file = Get-GiveAnswers
    $signedIn = Read-WhoAzureAccount
    $null = Set-AzContext -Subscription "$($file.azure.subscriptionId)" -Tenant "$($file.azure.tenantId)" -Scope Process -ErrorAction Stop
    $both = ("$($file.who.answeredBy)" -eq 'both')
    $directory = Get-GiveDirectoryWorker -Account "$($file.who.worker.directoryAccount)" -Both:$both
    $azure = Get-GiveAzureWorker -Account "$($file.who.worker.azureAccount)" -Both:$both
    $Ctx.Give = @{ Azure = $file.azure; Directory = $file.directory; Worker = @{ Directory = $directory; Azure = $azure }; Both = $both
        Administrator = @{ DirectoryAccount = (Get-ChapterTwoRunningAccount); AzureAccount = $signedIn } }
    $receives = "$($directory.Name); in Azure $($azure.Name)"
    $Step.Data.Text = 'both accounts of the person who does the work are there, enabled, and no administrators'
    if ($both) { $receives = 'the same account: you do the work yourself' }
    if ($both) { $Step.Data.Text = 'one account gives the rights and does the work: it is there, enabled, and the account of this window' }
    Write-Table @(
        [pscustomobject]@{ Who = 'Gives the rights (you)'; Account = "$($Ctx.Give.Administrator.DirectoryAccount); in Azure $signedIn" },
        [pscustomobject]@{ Who = 'Receives the rights'; Account = $receives })
}
