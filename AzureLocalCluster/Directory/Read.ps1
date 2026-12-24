# What chapter 2 reads in Active Directory for the questions of step 7. It only reads.

# The name of the account that runs the wizard, as Windows writes it: DOMAIN\name.
function Get-ChapterTwoRunningAccount {
    return "$([System.Security.Principal.WindowsIdentity]::GetCurrent().Name)"
}

# The security identifier of the account that runs the wizard. One account has one, however its name is written
# (DOMAIN\name, name, or name@domain): two names are the same account when it is the same.
function Get-ChapterTwoRunningSid {
    return "$([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value)"
}

# The security identifiers of the groups that the account running the wizard is in, as Windows holds them for this
# session. The group of the domain's administrators ends in -512, that of the forest's in -519.
function Get-ChapterTwoRunningGroups {
    return @([System.Security.Principal.WindowsIdentity]::GetCurrent().Groups | ForEach-Object { "$($_.Value)" })
}

# The security identifiers by which the directory knows the account that runs the wizard: its own, the groups of its
# domain, everyone, and every account that signed in. The groups that are built into each computer (S-1-5-32-...) are
# left out: the ones of this session are this server's own, and in an access list of the directory the same number
# means the group of the domain. An administrator of this server would else be read as one of the domain.
function Get-ChapterTwoRunningSids {
    $groups = @(Get-ChapterTwoRunningGroups | Where-Object { "$_" -match '\AS-1-5-21-' })
    return @(@(Get-ChapterTwoRunningSid) + $groups + @('S-1-1-0', 'S-1-5-11') | Select-Object -Unique)
}

# An account of Active Directory by its sign-in name (DOMAIN\name, name, or name@domain): @{ Name; Enabled; Sid;
# Protected }, or $null when the directory has no such account. Protected: the directory guards the account as one of
# its administrators (it is, or was, in a group like Domain Admins). A name with a character that no sign-in name has
# is not looked up.
function Get-ChapterTwoDirectoryUser {
    param([string]$SignIn)
    $name = ("$SignIn".Trim() -split '\\')[-1]
    if ($name -notmatch '\A[\w.\-@$]{1,256}\z') { return $null }
    $by = 'SamAccountName'
    if ($name -like '*@*') { $by = 'UserPrincipalName' }
    $user = @(Get-ADUser -Filter "$by -eq '$name'" -Properties adminCount -ErrorAction Stop)[0]
    if (-not $user) { return $null }
    return @{ Name = "$($user.SamAccountName)"; Enabled = [bool]$user.Enabled; Sid = "$($user.SID)"; Protected = ("$($user.adminCount)" -eq '1') }
}

# The name of an OU, read from its path as the directory has the name: a sign that a path writes with a backslash
# before it (\, or \#) or as its number (\0A) is that sign alone. So a rule judges the name that is kept.
function Get-ChapterTwoUnitName {
    param([string]$Path)
    $first = [regex]::Match($Path, '\A(?:\\.|[^\\,])*').Value -replace '\AOU=', ''
    $plain = { param($hit) if ($hit.Groups[1].Success) { "$([char][Convert]::ToInt32($hit.Groups[1].Value, 16))" } else { $hit.Groups[2].Value } }
    return [regex]::Replace($first, '\\(?:([0-9A-Fa-f]{2})|(.))', [System.Text.RegularExpressions.MatchEvaluator]$plain)
}

# The place in which an object of the directory lies: its path without the first part.
function Get-ChapterTwoPlaceAbove {
    param([string]$Path)
    return [regex]::Match($Path, '\A(?:\\.|[^\\,])*,(.*)\z').Groups[1].Value
}

# The other OUs with the name of an OU, anywhere below the place in which it lies or will lie, as distinguished names.
# Microsoft's tool looks for the OU of a cluster in just that way, by its name in the place and in everything below it
# (its code, version 10.2402): it would take one of these for the OU of the path that it was given. One that does not
# show to the account that runs the wizard does not show to the tool either, which runs under the same account.
function Get-ChapterTwoUnitNamesakes {
    param([string]$Path)
    $with = @{ Filter = "Name -eq '$(Get-ChapterTwoUnitName -Path $Path)'"; SearchBase = (Get-ChapterTwoPlaceAbove -Path $Path); SearchScope = 'Subtree' }
    $all = @(Get-ADOrganizationalUnit @with -ErrorAction Stop | ForEach-Object { "$($_.DistinguishedName)" })
    return @($all | Where-Object { $_ -ne $Path } | Sort-Object)
}

# What is said of an OU that has such a namesake, or ''.
function Get-ChapterTwoNamesakeDoubt {
    param([string[]]$Namesakes)
    $same = @($Namesakes | Where-Object { $_ })
    if ($same.Count -eq 0) { return '' }
    return "another OU of that name lies deeper in the same place ($($same[0])), and Microsoft's tool looks for the OU by its name: it could write to that one"
}

# What is said of an OU that holds OUs of its own, or ''.
function Get-ChapterTwoBelowDoubt {
    param([string[]]$Units)
    $below = @($Units | Where-Object { $_ })
    if ($below.Count -eq 0) { return '' }
    return "it holds $($below.Count) OU(s) below it: Microsoft's tool would block the policies from above for them too"
}

# What is said of an OU that holds computer accounts, or ''.
function Get-ChapterTwoComputersDoubt {
    param([string[]]$Computers)
    $all = @($Computers | Where-Object { $_ })
    if ($all.Count -eq 0) { return '' }
    return "it holds $($all.Count) computer account(s), like $(@($all | Select-Object -First 3) -join ', ')"
}

# The units directly below a place of the directory that show to the account that runs the wizard, as distinguished names,
# by name. For a list to choose from: the path of one that does not show can still be typed.
function Get-ChapterTwoUnitsSeen {
    param([string]$Place)
    $units = @(Get-ADOrganizationalUnit -Filter * -SearchBase $Place -SearchScope OneLevel -ErrorAction Stop)
    return @($units | ForEach-Object { "$($_.DistinguishedName)" } | Sort-Object)
}

# The units directly below a place of the directory. None is an answer only when the account may list the place: else
# this throws (Seen.ps1), so that an OU that it cannot look into is never read as one that holds no OU.
function Get-ChapterTwoUnitsBelow {
    param([string]$Place)
    $units = @(Get-ChapterTwoUnitsSeen -Place $Place)
    if ($units.Count -eq 0) { Assert-ChapterTwoMayList -Place $Place }
    return $units
}

# The places where the unit of the new cluster can be made, as distinguished names: first the unit that holds this
# server (when it lies in one), then the units at the top of the domain.
function Get-ChapterTwoUnitPlaces {
    $domain = "$((Get-ADDomain -ErrorAction Stop).DistinguishedName)"
    $places = @()
    try {
        $own = "$((Get-ADComputer -Identity $env:COMPUTERNAME -ErrorAction Stop).DistinguishedName)"
        $parent = $own.Substring($own.IndexOf([char]',') + 1)
        if ($parent -like 'OU=*') { $places += $parent }
    }
    catch { $null = $_ }
    $top = @(Get-ChapterTwoUnitsSeen -Place $domain)
    return @($places + @($top | Where-Object { $places -notcontains $_ }))
}

# Why a path cannot be used by the deployment, or '': it is a distinguished name, without the characters that the
# deployment of Azure Local refuses in it. Nothing is read.
function Get-ChapterTwoPathDoubt {
    param([string]$Path)
    if ($Path -notmatch '\A(OU|CN|DC)=[^=]+(,(OU|CN|DC)=[^=,]+)+\z') { return 'a path like OU=Servers,DC=corp,DC=example' }
    if ($Path -match '[&"''<>]') { return 'the path holds one of & " '' < > , which the deployment of Azure Local does not take' }
    return ''
}

# Why the path of an OU cannot be the one of a new cluster, or '': the path itself, or the rule for the name of a unit
# (task 9.2 asks the same rule of a name that is typed). Nothing is read.
function Get-ChapterTwoUnitPathDoubt {
    param([string]$Path)
    $doubt = Get-ChapterTwoPathDoubt -Path $Path
    if ($doubt) { return $doubt }
    return "$((Get-ParametersUnitCheck -Value (Get-ChapterTwoUnitName -Path $Path)).Doubt)"
}

# Why a typed path cannot be the place of the unit, or '': the deployment does not take it, or the directory does not
# have it.
function Get-ChapterTwoUnitPlaceDoubt {
    param([string]$Path)
    $doubt = Get-ChapterTwoPathDoubt -Path $Path
    if ($doubt) { return $doubt }
    try { $null = Get-ADObject -Identity $Path -ErrorAction Stop } catch { return 'Active Directory has no such place' }
    return ''
}
