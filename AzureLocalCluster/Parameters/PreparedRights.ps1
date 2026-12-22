# The three rights that Microsoft's tool gives the deployment account on the OU of a cluster, read from the access list of
# that OU. Task 9.3 (line P-17) and step 15 read them here, so both say the same of one OU. What allows counts for the
# account itself alone: a right that comes through a group is not counted, for Microsoft's tool gives the account its
# own. What denies counts for the account, for everyone, for every account that signed in and for its groups, as the
# directory applies it. Nothing is changed.

# The three rights that Microsoft's tool gives the deployment account on its OU: create and delete computer objects;
# read every property; full control of the BitLocker recovery information below. Object: the kind of object that the
# right holds for ('' = every kind); Below: the kind of object below that inherits it ('' = every kind). Reach: how
# the entry may be handed down (its InheritanceType) for the right to hold where Azure Local needs it. The tool writes
# All, to the OU and everything in it; the recovery information lies two levels below the OU, in a computer account,
# so an entry for the objects below alone (Descendents) gives that right too. On and Deny are for an entry that denies:
# On is the kind of object on which the right is used ('' = every kind), Deny how far an entry must be handed down to
# touch it there (none named = any). The entry that protects an OU from being deleted by accident (everyone may not
# delete it; the usual tools set it, Microsoft's own among them) holds for the OU alone: it touches none of the three.
$script:PreparedRights = @(
    @{ Name = 'create and delete computer objects'; Rights = 'CreateChild, DeleteChild'; Object = 'bf967a86-0de6-11d0-a285-00aa003049e2'; Below = ''
        Reach = @('All'); On = $script:ChapterTwoUnitClass }
    @{ Name = 'read every property'; Rights = 'ReadProperty'; Object = ''; Below = ''; Reach = @('All') }
    @{ Name = 'full control of the BitLocker recovery information'; Rights = 'GenericAll'; Object = ''; Below = 'ea715d30-8f53-40d0-bd1e-6109186d782c'
        Reach = @('All', 'Descendents'); On = 'ea715d30-8f53-40d0-bd1e-6109186d782c'; Deny = @('All', 'Descendents') })

# True when the kind of object of an entry of the access list covers the kind that is wanted: an entry for every kind
# (the empty id) covers each; an entry for one kind covers that kind alone, and never every kind.
function Test-PreparedKindCovers {
    param([string]$Entry, [string]$Want)
    if (-not $Entry -or $Entry -eq [guid]::Empty.ToString()) { return $true }
    return ([bool]$Want -and $Entry -eq $Want)
}

# True when one of the entries of the access list (each allows something to the account) gives the right that is
# wanted: its rights hold the wanted ones (full control holds every right), its kinds of object cover the wanted
# ones, and it is handed down as far as the right needs (Reach).
function Test-PreparedRightHeld {
    param([object[]]$Entries, $Want)
    $wanted = [System.DirectoryServices.ActiveDirectoryRights]"$($Want.Rights)"
    $all = [System.DirectoryServices.ActiveDirectoryRights]::GenericAll
    foreach ($entry in @($Entries | Where-Object { $_ })) {
        $rights = [System.DirectoryServices.ActiveDirectoryRights]$entry.ActiveDirectoryRights
        if (($rights -band $all) -ne $all -and ($rights -band $wanted) -ne $wanted) { continue }
        if (-not (Test-PreparedKindCovers -Entry "$($entry.ObjectType)" -Want "$($Want.Object)")) { continue }
        if (-not (Test-PreparedKindCovers -Entry "$($entry.InheritedObjectType)" -Want "$($Want.Below)")) { continue }
        if (@($Want.Reach) -notcontains "$($entry.InheritanceType)") { continue }
        return $true
    }
    return $false
}

# True when an entry that denies something to the account takes a part of the right away: it denies one of its rights
# about every kind of object, or about a kind that the right is about, and it reaches the objects on which the right is
# used (On, Deny). Read on the safe side: a right with any such entry counts as missing.
function Test-PreparedRightDenied {
    param([object[]]$Entries, $Want)
    $wanted = [System.DirectoryServices.ActiveDirectoryRights]"$($Want.Rights)"
    foreach ($entry in @($Entries | Where-Object { $_ })) {
        if (([System.DirectoryServices.ActiveDirectoryRights]$entry.ActiveDirectoryRights -band $wanted) -eq 0) { continue }
        if ($Want.Deny -and @($Want.Deny) -notcontains "$($entry.InheritanceType)") { continue }
        if ("$($Want.On)" -and -not (Test-PreparedKindCovers -Entry "$($entry.InheritedObjectType)" -Want "$($Want.On)")) { continue }
        $kind = "$($entry.ObjectType)"
        $every = (-not $kind -or $kind -eq [guid]::Empty.ToString())
        if (-not $every -and "$($Want.Object)" -and $kind -ne "$($Want.Object)") { continue }
        return $true
    }
    return $false
}

# The entries of the access list of an OU, its own and the ones it inherits, each naming its account by its security
# identifier. Throws when the directory does not give the list: an account may see an OU without it.
function Get-PreparedRules {
    param([string]$Unit)
    $list = (Get-ChapterTwoDirectoryObject -Path $Unit).psbase.ObjectSecurity
    if (-not $list) { throw "your account may not read the access list of $Unit" }
    return @($list.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))
}

# The rights of the three that the account does not hold, from the entries that count for it, in the order in which the
# directory reads them (Test-ChapterTwoRightGiven): what the OU itself gives comes before what is denied from above.
# $Deniers: the identifiers whose entries that deny something hold for the account.
function Get-PreparedLacking {
    param([object[]]$Rules, [string]$Sid, [string[]]$Deniers)
    $counts = { param($entry) if ("$($entry.AccessControlType)" -eq 'Deny') { $Deniers -contains "$($entry.IdentityReference.Value)" }
        else { "$($entry.IdentityReference.Value)" -eq $Sid } }
    $mine = @($Rules | Where-Object { $_ -and (& $counts $_) })
    $all = @($mine | ForEach-Object { "$($_.IdentityReference.Value)" })
    return @($script:PreparedRights | Where-Object { -not (Test-ChapterTwoRightGiven -Rules $mine -Sids $all -Want $_) })
}

# The entries that deny a part of one of the three rights, for whomever.
function Get-PreparedDenies {
    param([object[]]$Rules)
    $deny = @($Rules | Where-Object { $_ -and "$($_.AccessControlType)" -eq 'Deny' })
    $touches = { param($entry) @($script:PreparedRights | Where-Object { Test-PreparedRightDenied -Entries @($entry) -Want $_ }).Count -gt 0 }
    return @($deny | Where-Object { & $touches $_ })
}

# How an account is called in a sentence: its name as Windows writes it, or its identifier when nobody knows its name.
function Get-PreparedWho {
    param([string]$Sid)
    try { return (Get-ChapterTwoAccountName -Sid $Sid) } catch { return $Sid }
}

# The identifiers whose entries that deny something hold for the deployment account: its own, everyone, every account that
# signed in, and its groups. Its groups are asked of the directory only when they decide: an entry on the OU itself denies
# something to somebody else, or one from above does and the right comes from above too. An account that is no administrator
# may not read the groups of another in every domain: this throws then, and says whose entry it is. For an account that is
# still to be made ($Sid is '') the users of the domain count (-513, and the built-in Users, S-1-5-32-545, that hold
# them): every new account is one of them.
function Get-PreparedDeniers {
    param([object[]]$Rules, [string]$Sid, [string]$Account)
    $sure = @($Sid, 'S-1-1-0', 'S-1-5-11' | Where-Object { $_ })
    $others = @(Get-PreparedDenies -Rules $Rules | Where-Object { $sure -notcontains "$($_.IdentityReference.Value)" })
    $named = @($others | ForEach-Object { "$($_.IdentityReference.Value)" } | Select-Object -Unique)
    if (-not $Sid) { return @($sure + @($named | Where-Object { $_ -match '-513\z' -or $_ -eq 'S-1-5-32-545' })) }
    $least = @(Get-PreparedLacking -Rules $Rules -Sid $Sid -Deniers $sure).Count
    $most = @(Get-PreparedLacking -Rules $Rules -Sid $Sid -Deniers ($sure + $named)).Count
    if ($least -eq $most -and @($others | Where-Object { -not $_.IsInherited }).Count -eq 0) { return $sure }
    try { return @($sure + @(Get-ChapterTwoGroupSids -Path $Account)) }
    catch {
        $who = @($named | ForEach-Object { Get-PreparedWho -Sid $_ }) -join ', '
        throw "the access list of the OU denies a right to $who, and whether that counts for the account could not be read " +
            "($(Get-PlanWhy -Problem $_)): an administrator of the domain can read it"
    }
}

# The rights of the three that the account does not hold on the OU, by their names: empty when it holds all three.
# $Account: its path in the directory, by which its groups are read when they decide.
function Get-PreparedMissingRights {
    param([string]$Unit, [string]$Sid, [string]$Account)
    $rules = @(Get-PreparedRules -Unit $Unit)
    $deniers = @(Get-PreparedDeniers -Rules $rules -Sid $Sid -Account $Account)
    return @(Get-PreparedLacking -Rules $rules -Sid $Sid -Deniers $deniers | ForEach-Object { $_.Name })
}

# What the OU itself denies the deployment account of the three rights, each as "'<right>' to <whom>". What comes from
# above is left out: Microsoft's tool writes what it gives on the OU itself, and that comes before it. It never comes
# before an entry on the OU itself that denies, and the tool takes no such entry out. The entry that protects an OU from
# being deleted by accident is none of these (On and Deny of the table above).
function Get-PreparedDenials {
    param([string]$Unit, [string]$Sid, [string]$Account)
    $here = @(Get-PreparedDenies -Rules @(Get-PreparedRules -Unit $Unit | Where-Object { -not $_.IsInherited }))
    if ($here.Count -eq 0) { return @() }
    $deniers = @(Get-PreparedDeniers -Rules $here -Sid $Sid -Account $Account)
    $mine = @($here | Where-Object { $deniers -contains "$($_.IdentityReference.Value)" })
    $said = foreach ($right in $script:PreparedRights) {
        $by = @($mine | Where-Object { Test-PreparedRightDenied -Entries @($_) -Want $right } | ForEach-Object { "$($_.IdentityReference.Value)" })
        foreach ($who in @($by | Select-Object -Unique)) { "'$($right.Name)' to $(Get-PreparedWho -Sid $who)" }
    }
    return @($said)
}

# What is said of an OU that denies the deployment account a right itself, or ''.
function Get-PreparedDeniedDoubt {
    param([string[]]$Denied)
    $all = @($Denied | Where-Object { $_ })
    if ($all.Count -eq 0) { return '' }
    return "the access list of the OU itself denies $($all -join ', and '): Microsoft's tool cannot give what is denied there"
}

# How such an entry is taken out: by a person, in Active Directory. The wizard takes no entry out of an access list. The
# usual cause of one for everyone is named: the tools of Active Directory, when they protect an object from being deleted
# by accident, deny everyone to delete what lies in the OU above it.
function Get-PreparedDeniedRemedy {
    return 'Take that entry out in Active Directory (the OU, its properties, Security, Advanced); one for everyone can come from an object ' +
        'in the OU that is protected from accidental deletion.'
}
