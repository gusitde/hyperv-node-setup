# The sign-in to Azure of chapter 2. It is a sign-in of this PowerShell window only: nothing of it is written to the
# profile of the account on this server, so closing the window ends it. The person signs in with a code: the command
# of Microsoft names a page and a code, and waits until somebody has signed in there, on any device.

# The regions this version of the wizard works in. With one region it is told, not asked.
$script:ChapterTwoRegions = @(@{ Name = 'eastus'; Text = 'East US' })

# Sets this window up for the sign-in: nothing is saved, and the commands of Microsoft ask no question of their own
# (their own list of subscriptions is off: the wizard shows its list).
function Initialize-ChapterTwoAzure {
    $null = Disable-AzContextAutosave -Scope Process -ErrorAction Stop
    $null = Update-AzConfig -LoginExperienceV2 Off -DisplaySurveyMessage $false -CheckForUpgrade $false -Scope Process -ErrorAction Stop
}

# The account that is signed in to Azure in this window, or '' when none is.
function Get-ChapterTwoAzureAccount {
    $context = Get-AzContext -ErrorAction SilentlyContinue
    if (-not $context -or -not $context.Account) { return '' }
    return "$($context.Account.Id)"
}

# Signs in with a code, for this window. $Tenant: the tenant to sign in to (its domain name or its id), or '' for the
# home tenant of the account. Returns the account that signed in; throws when nobody did. The window is set up by
# the caller before (Initialize-ChapterTwoAzure); it is set up here once more, so that no sign-in is ever made
# without it.
function Connect-ChapterTwoAzure {
    param([string]$Tenant = '')
    Initialize-ChapterTwoAzure
    $with = @{ UseDeviceAuthentication = $true; SkipContextPopulation = $true; Scope = 'Process'; ErrorAction = 'Stop' }
    if ($Tenant) { $with.Tenant = $Tenant }
    Write-Line 'INFO' 'A page and a code follow: open the page on any device, type the code and sign in there.'
    Write-Line 'INFO' 'This window waits until somebody has signed in.'
    $null = Connect-AzAccount @with
    $account = Get-ChapterTwoAzureAccount
    if (-not $account) { throw 'nobody signed in to Azure' }
    return $account
}

# The enabled subscriptions that the signed-in account can see, by name.
function Get-ChapterTwoSubscriptions {
    return @(Get-AzSubscription -ErrorAction Stop | Where-Object { "$($_.State)" -eq 'Enabled' } | Sort-Object Name)
}

# The resource groups of the chosen subscription that lie in one region, by name.
function Get-ChapterTwoGroups {
    param([string]$Region)
    return @(Get-AzResourceGroup -Location $Region -ErrorAction Stop | Sort-Object ResourceGroupName)
}

# An account of the tenant by its sign-in name, or by its mail address (a guest signs in with the address of its own
# organization): @{ State = 'there'; Id; Enabled; Kind }, @{ State = 'none' } when the tenant has no such account,
# or @{ State = 'unread'; Reason } when the tenant could not be asked (the signed-in account may not read its users).
function Get-ChapterTwoAzureUser {
    param([string]$SignIn)
    $name = "$SignIn".Replace("'", "''")
    $with = @{ Filter = "userPrincipalName eq '$name' or mail eq '$name'"; Select = @('AccountEnabled', 'UserType'); AppendSelected = $true }
    try { $users = @(Get-AzADUser @with -ErrorAction Stop) }
    catch { return @{ State = 'unread'; Reason = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim() } }
    if ($users.Count -eq 0) { return @{ State = 'none' } }
    return @{ State = 'there'; Id = "$($users[0].Id)"; Enabled = ($users[0].AccountEnabled -ne $false); Kind = "$($users[0].UserType)" }
}

# The id in the tenant of the account that signed in here, or '' when the tenant cannot be asked for it. One account has
# one id, under whichever of its names it is found: its sign-in name, or a mail address.
function Get-ChapterTwoAzureOwnId {
    try { return "$(@(Get-AzADUser -SignedIn -ErrorAction Stop)[0].Id)" } catch { return '' }
}

# Why a name cannot be the name of a resource group, or '': 1 to 90 characters; letters, digits, underscore, hyphen,
# period and parentheses; no period at the end.
function Get-ChapterTwoGroupNameDoubt {
    param([string]$Name)
    if ($Name -notmatch '\A[-\w\.\(\)]{1,90}\z' -or $Name.EndsWith('.')) {
        return 'a name of 1 to 90 letters, digits, underscores, hyphens, periods or parentheses, not ending in a period'
    }
    return ''
}
