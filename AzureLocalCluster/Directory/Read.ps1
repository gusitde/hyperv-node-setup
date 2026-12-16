# What chapter 2 reads in Active Directory for the questions of entry 20. It only reads.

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

# The units directly below a place of the directory, as distinguished names, by name.
function Get-ChapterTwoUnitsBelow {
    param([string]$Place)
    $units = @(Get-ADOrganizationalUnit -Filter * -SearchBase $Place -SearchScope OneLevel -ErrorAction Stop)
    return @($units | ForEach-Object { "$($_.DistinguishedName)" } | Sort-Object)
}

# The places where the unit of the new cluster can be made, as distinguished names: first the unit that holds this
# server (when it lies in one), then the units at the top of the domain.
function Get-ChapterTwoUnitPlaces {
    $domain = "$((Get-ADDomain -ErrorAction Stop).DistinguishedName)"
    $places = @()
    try {
        $own = "$((Get-ADComputer -Identity $env:COMPUTERNAME -ErrorAction Stop).DistinguishedName)"
        $parent = $own.Substring($own.IndexOf(',') + 1)
        if ($parent -like 'OU=*') { $places += $parent }
    }
    catch { $null = $_ }
    $top = @(Get-ChapterTwoUnitsBelow -Place $domain)
    return @($places + @($top | Where-Object { $places -notcontains $_ }))
}

# Why a typed path cannot be the place of the unit, or '': it is a distinguished name, without the characters that the
# deployment of Azure Local refuses in it, and the directory has it.
function Get-ChapterTwoUnitPlaceDoubt {
    param([string]$Path)
    if ($Path -notmatch '\A(OU|CN|DC)=[^=]+(,(OU|CN|DC)=[^=,]+)+\z') { return 'a path like OU=Servers,DC=corp,DC=example' }
    if ($Path -match '[&"''<>]') { return 'the path holds one of & " '' < > , which the deployment of Azure Local does not take' }
    try { $null = Get-ADObject -Identity $Path -ErrorAction Stop } catch { return 'Active Directory has no such place' }
    return ''
}
