# The questions of step 20.2, who and where. Wherever a list can be read, the answer is chosen from it by its number:
# the subscriptions, the resource groups, the places in Active Directory. A name is typed only where nothing can be
# listed: a new resource group, another account, another place. Each function returns the answer, or throws with a
# plain sentence when no usable answer came: the step then stops, and nothing is written.

# The sign-in: an account that the Azure commands of this server are signed in with already is offered; else the tenant
# is asked and the person signs in with a code. The window is set up first, before any sign-in is offered or used:
# from then on nothing of a sign-in is written to the profile of the account on this server. Returns the account.
function Read-WhoAzureAccount {
    Initialize-ChapterTwoAzure
    $account = Get-ChapterTwoAzureAccount
    if ($account -and (Read-YesNo -Question "The Azure commands on this server are signed in as $account. Go on with this account?")) { return $account }
    Write-Explain @('The sign-in is for this PowerShell window only: nothing of it is kept on this server, and closing the window ends it.',
        'A consultant with a guest account names the tenant of the customer here, by its domain name or its id.')
    $tenant = "$(Read-Answer '  The tenant of the subscription (Enter = the home tenant of the account that signs in)')".Trim()
    return (Connect-ChapterTwoAzure -Tenant $tenant)
}

# The subscription, chosen from the enabled ones that the account can see. It becomes the subscription of this window.
function Read-WhoSubscription {
    $all = @(Get-ChapterTwoSubscriptions)
    if ($all.Count -eq 0) { throw 'the account sees no enabled subscription: sign in with an account of the subscription, or name its tenant' }
    $pick = Read-Choice -Question 'Which subscription holds the new cluster?' -Options @($all | ForEach-Object { "$($_.Name)  ($($_.Id))" })
    if ($pick -lt 0) { throw 'no subscription was chosen' }
    $null = Set-AzContext -Subscription "$($all[$pick].Id)" -Tenant "$($all[$pick].TenantId)" -Scope Process -ErrorAction Stop
    return $all[$pick]
}

# The region: this version works in the regions of the list. One region is told, several are offered.
function Read-WhoRegion {
    $regions = @($script:ChapterTwoRegions)
    if ($regions.Count -eq 1) {
        Write-Line 'INFO' "This version of the wizard works in one region of Azure: $($regions[0].Text). It is not asked."
        return $regions[0]
    }
    $pick = Read-Choice -Question 'In which region does the new cluster live in Azure?' -Options @($regions | ForEach-Object { $_.Text })
    if ($pick -lt 0) { throw 'no region was chosen' }
    return $regions[$pick]
}

# The name of a new resource group, typed. A group of that name that is there already in the region is taken as it is.
function Read-WhoNewGroup {
    param($Region)
    $name = "$(Read-Answer '  The name of the new resource group (Enter cancels)')".Trim()
    if (-not $name) { throw 'no resource group was named' }
    $doubt = Get-ChapterTwoGroupNameDoubt -Name $name
    if ($doubt) { throw "'$name' cannot be the name of a resource group: $doubt" }
    $there = @(Get-AzResourceGroup -Name $name -ErrorAction SilentlyContinue)[0]
    if (-not $there) { return @{ Name = $name; IsNew = $true } }
    $elsewhere = "the resource group $name is there already, in $($there.Location): this version works in $($Region.Text)"
    if ("$($there.Location)" -ne "$($Region.Name)") { throw $elsewhere }
    Write-Line 'INFO' "The resource group $name is there already, in $($Region.Text): it is taken as it is."
    return @{ Name = $name; IsNew = $false }
}

# The resource group: one of the groups of the subscription in the region, or a new one. Returns @{ Name; IsNew }.
function Read-WhoGroup {
    param($Region)
    $groups = @(Get-ChapterTwoGroups -Region "$($Region.Name)" | ForEach-Object { "$($_.ResourceGroupName)" })
    $new = 'A new resource group, for this cluster alone (entry 21 makes it, after its own question)'
    $pick = Read-Choice -Question "Which resource group in $($Region.Text) holds the new cluster?" -Options (@($groups) + @($new))
    if ($pick -lt 0) { throw 'no resource group was chosen' }
    if ($pick -lt $groups.Count) { return @{ Name = $groups[$pick]; IsNew = $false } }
    return (Read-WhoNewGroup -Region $Region)
}

# The account in Active Directory of the person who does the work: Enter takes the account that runs the wizard.
function Read-WhoDirectoryAccount {
    $own = Get-ChapterTwoRunningAccount
    $typed = "$(Read-Answer "  The account in Active Directory of the person who does the work (Enter = $own)")".Trim()
    if (-not $typed) { $typed = $own }
    $user = Get-ChapterTwoDirectoryUser -SignIn $typed
    if (-not $user) { throw "Active Directory has no account $typed" }
    if (-not $user.Enabled) { throw "the account $typed is disabled in Active Directory" }
    return $typed
}

# The account in Azure of the person who does the work: Enter takes the account that signed in.
function Read-WhoAzurePerson {
    param([string]$SignedIn)
    $typed = "$(Read-Answer "  The account in Azure of the person who does the work (Enter = $SignedIn)")".Trim()
    if (-not $typed) { return $SignedIn }
    if ($typed -notmatch '\A[^@\s]+@[^@\s]+\.[^@\s]+\z') { throw "'$typed' is no sign-in name of Azure: a name like consultant@partner.example" }
    return $typed
}

# Goes down from a place of the directory for as long as a unit below it is chosen. Returns the place that was chosen:
# no path has to be typed to reach a unit that lies deeper.
function Read-WhoUnitBelow {
    param([string]$Place)
    while ($true) {
        $below = @(Get-ChapterTwoUnitsBelow -Place $Place)
        if ($below.Count -eq 0) { return $Place }
        $pick = Read-Choice -Question "In $Place itself, or in a unit below it?" -Options (@("In $Place itself") + @($below))
        if ($pick -lt 0) { throw 'no place was chosen' }
        if ($pick -eq 0) { return $Place }
        $Place = $below[$pick - 1]
    }
}

# The place in Active Directory where the unit of the new cluster will be made: chosen from the list, with the units
# below a chosen place offered next, or typed.
function Read-WhoUnitPlace {
    $places = @(Get-ChapterTwoUnitPlaces)
    $other = 'Another place: its path is typed'
    $pick = Read-Choice -Question 'In which place of Active Directory will the unit of the new cluster be made?' -Options (@($places) + @($other))
    if ($pick -lt 0) { throw 'no place was chosen' }
    if ($pick -lt $places.Count) { return (Read-WhoUnitBelow -Place $places[$pick]) }
    $path = "$(Read-Answer '  The path of the place, like OU=Servers,DC=corp,DC=example (Enter cancels)')".Trim()
    if (-not $path) { throw 'no place was named' }
    $doubt = Get-ChapterTwoUnitPlaceDoubt -Path $path
    if ($doubt) { throw "'$path' cannot be the place: $doubt" }
    return $path
}
