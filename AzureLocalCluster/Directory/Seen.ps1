# What an empty answer of Active Directory is worth. The directory leaves out, without a word, what an account may not
# see: "there is none" and "there is none that you may see" read the same. So a read whose empty answer is taken as
# "there is none" proves here that it would have seen one: of what lies in a place, by the right of the account to list
# that place; of a name that is looked for in the whole domain, by asking the domain whether it knows the name. Where
# that cannot be proven the read throws: its line reads NOT CHECKED, and nothing is made on it. Nothing is changed here.

# The right to list what lies in a place (List Contents), as the table of Parameters/PreparedRights.ps1 writes a right:
# it is used on the place itself, so an entry for the objects below alone does not give it, and does not take it away.
$script:ChapterTwoListRight = @{ Rights = 'ListChildren'; Object = ''; Below = $script:ChapterTwoUnitClass; Reach = @('None', 'All', 'SelfAndChildren')
    Deny = @('None', 'All', 'SelfAndChildren') }

# Throws when the account that runs the wizard may not list what lies in a place, or the access list of the place cannot
# be read. The right is judged as the directory applies it: for the account, its groups, everyone and every account that
# signed in. A new OU gives it to every account that signed in; whoever hides what lies in an OU takes it away.
function Assert-ChapterTwoMayList {
    param([string]$Place)
    $rules = @(Get-PreparedRules -Unit $Place)
    if (Test-ChapterTwoRightGiven -Rules $rules -Sids @(Get-ChapterTwoRunningSids) -Want $script:ChapterTwoListRight) { return }
    throw "your account may not list what lies in $($Place): what is there does not show; an administrator of the domain sees it"
}

# The security identifier that the domain gives a name (DOMAIN\name), or '' when it knows no such name. The domain
# answers this to whoever asks, whatever that account may see in the directory. Any other failure throws.
function Get-ChapterTwoNameSid {
    param([string]$Name)
    $account = New-Object System.Security.Principal.NTAccount($Name)
    try { return "$($account.Translate([System.Security.Principal.SecurityIdentifier]).Value)" }
    catch [System.Security.Principal.IdentityNotMappedException] { return '' }
}

# Throws when the domain knows a name that a search of the directory did not show, or does not say which names it knows.
# The sign-in names of people, of computers (with a $ at the end) and of groups are one set in a domain: a name that it
# gives an identifier for is not free. krbtgt, an account that every domain has, shows first that the domain answers.
# Windows keeps such answers for some minutes, so a name that was removed just now can still be known.
function Assert-ChapterTwoNameUnknown {
    param([string]$Name)
    $domain = "$((Get-ADDomain -Current LocalComputer -ErrorAction Stop).DNSRoot)"
    if (-not (Get-ChapterTwoNameSid -Name "$domain\krbtgt")) {
        throw "the domain $domain does not say which names it knows: whether $Name is free could not be read"
    }
    if (-not (Get-ChapterTwoNameSid -Name "$domain\$Name")) { return }
    throw "the domain $domain knows the name $Name, but shows your account nothing of it: your account may not see what holds it, a group holds it, " +
        'or it was made or removed a few minutes ago'
}
