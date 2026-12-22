# An OU and a deployment account that are there already, made for the new cluster beforehand, read the way that
# Microsoft's own tool prepares them (module AsHciADArtifactsPreCreationTool, command New-HciAdObjectsPreCreation; its
# code read on a real server, version 10.2402): the OU; the account in it, enabled, its password never expiring; three
# rights of the account on the OU; and the policies from above blocked on the OU. An OU of its own holds no computer
# yet, and no OU (Microsoft wants an OU for each system). Task 9.3 reads all of it here, as lines P-15 to P-17. Nothing
# is changed.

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
# identifier.
function Get-PreparedRules {
    param([string]$Unit)
    $entry = Get-ChapterTwoDirectoryObject -Path $Unit
    return @($entry.psbase.ObjectSecurity.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))
}

# The rights of the three that the account does not hold on the OU, by their names: empty when it holds all three.
# The entries that the OU inherits count too: they give the right as well, and take it away as well. Only the entries
# for the account itself are read: a right that comes through a group is not counted.
function Get-PreparedMissingRights {
    param([string]$Unit, [string]$Sid)
    $mine = @(Get-PreparedRules -Unit $Unit | Where-Object { "$($_.IdentityReference.Value)" -eq $Sid })
    $allow = @($mine | Where-Object { "$($_.AccessControlType)" -eq 'Allow' })
    $deny = @($mine | Where-Object { "$($_.AccessControlType)" -eq 'Deny' })
    $lacks = { param($right) -not (Test-PreparedRightHeld -Entries $allow -Want $right) -or (Test-PreparedRightDenied -Entries $deny -Want $right) }
    return @($script:PreparedRights | Where-Object { & $lacks $_ } | ForEach-Object { $_.Name })
}

# The computer accounts in an OU and below it, by their names.
function Get-ChapterTwoUnitComputers {
    param([string]$Unit)
    $computers = @(Get-ADComputer -Filter * -SearchBase $Unit -SearchScope Subtree -ErrorAction Stop)
    return @($computers | ForEach-Object { "$($_.Name)" } | Sort-Object)
}

# The user accounts directly in an OU, by their sign-in names (SamAccountName).
function Get-ChapterTwoUnitUsers {
    param([string]$Unit)
    $users = @(Get-ADUser -Filter * -SearchBase $Unit -SearchScope OneLevel -ErrorAction Stop)
    return @($users | ForEach-Object { "$($_.SamAccountName)" } | Sort-Object)
}

# True when the password of an account never expires.
function Test-ChapterTwoNeverExpires {
    param([string]$Name)
    return [bool](@(Get-ADUser -Filter "SamAccountName -eq '$Name'" -Properties PasswordNeverExpires -ErrorAction Stop)[0].PasswordNeverExpires)
}

# What the directory holds of an OU and an account that are there already: @{ Unit; Units; Computers; Namesakes;
# Account; Inside; Elsewhere; Enabled; NeverExpires; Blocks; Missing }, read as step 15 reads it (Get-FormDirectoryNow).
# The rights are read only for an account in the OU.
function Get-PreparedState {
    param([string]$Unit, [string]$Account)
    $now = @{ Unit = [bool](Test-ChapterTwoDirectoryPath -Path $Unit); Units = @(); Computers = @(); Account = $false; Inside = $false; Elsewhere = ''
        Enabled = $false; NeverExpires = $false; Blocks = $false; Missing = @(); Namesakes = @() }
    if ($now.Unit) {
        $now.Namesakes = @(Get-ChapterTwoUnitNamesakes -Path $Unit)
        $now.Units = @(Get-ChapterTwoUnitsBelow -Place $Unit)
        $now.Computers = @(Get-ChapterTwoUnitComputers -Unit $Unit)
        $now.Blocks = [bool](Test-FormUnitBlocks -Unit $Unit)
    }
    $user = Get-FormDirectoryAccount -Name $Account
    if (-not $user) { return $now }
    $now.Account = $true; $now.Enabled = [bool]$user.Enabled; $now.NeverExpires = [bool](Test-ChapterTwoNeverExpires -Name $Account)
    $now.Inside = (Test-ChapterTwoPathIn -Path "$($user.Place)" -Unit $Unit)
    if (-not $now.Inside) { $now.Elsewhere = "$($user.Place)" }
    if ($now.Unit -and $now.Inside) { $now.Missing = @(Get-PreparedMissingRights -Unit $Unit -Sid "$($user.Sid)") }
    return $now
}

# P-15: the OU that is there already: it is there, and holds no computer account and no OU. The same reads refuse an OU
# in task 7.2 and stop step 15. $Again: where another OU is chosen (Get-ChapterTwoUnitAgain).
function Get-CheckPreparedUnitLine {
    param([string]$Unit, $Now, [string]$Again)
    if (-not $Now.Unit) { return (Get-CheckLine -Id 'P-15' -Result 'MISSING' -Found "the OU $Unit is not there" -Do "$Again.") }
    $wrong = @((Get-ChapterTwoBelowDoubt -Units $Now.Units), (Get-ChapterTwoComputersDoubt -Computers $Now.Computers) | Where-Object { $_ })
    $good = "the OU $Unit is there, and holds no computer account and no OU"
    if ($wrong.Count -eq 0) { return (Get-CheckLine -Id 'P-15' -Result 'OK' -Found $good) }
    $do = "Microsoft wants an OU for each system: move them out, or: $Again."
    return (Get-CheckLine -Id 'P-15' -Result 'MISSING' -Found "the OU $Unit cannot be used: $($wrong -join '; ')" -Do $do)
}

# P-16: the deployment account that is there already: it is in the OU, enabled, and its password never expires.
function Get-CheckPreparedAccountLine {
    param([string]$Unit, [string]$Account, $Now)
    $wrong = @()
    if (-not $Now.Account) { $wrong += "Active Directory has no account $Account" }
    elseif (-not $Now.Inside) { $wrong += "$Account lies in $($Now.Elsewhere), not in the OU: move it into the OU" }
    if ($Now.Account -and -not $Now.Enabled) { $wrong += "$Account is disabled" }
    if ($Now.Account -and -not $Now.NeverExpires) { $wrong += "the password of $Account expires: Microsoft's tool sets it to never expire" }
    $do = 'Set it right in Active Directory, or choose the account again in task 9.2.'
    if ($wrong.Count -gt 0) { return (Get-CheckLine -Id 'P-16' -Result 'MISSING' -Found ($wrong -join '; ') -Do $do) }
    return (Get-CheckLine -Id 'P-16' -Result 'OK' -Found "$Account is in the OU, enabled, and its password never expires")
}

# P-17 when Microsoft's tool still has something to do on the OU and could take another one for it, or $null: another OU
# of that name lies deeper in the same place. Step 15 then makes nothing.
function Get-CheckPreparedNamesakeLine {
    param($Now)
    $same = Get-ChapterTwoNamesakeDoubt -Namesakes $Now.Namesakes
    if (-not $same) { return $null }
    $do = 'Give the other OU another name in Active Directory, or choose another OU for the cluster (task 7.2 or task 9.2).'
    return (Get-CheckLine -Id 'P-17' -Result 'MISSING' -Found "step 15 cannot prepare the OU: $same" -Do $do)
}

# P-17: the OU as Microsoft's tool prepares it: the three rights of the account, and the policies from above
# blocked. What is missing, step 15 adds with Microsoft's tool, after its question: the OU and the account stay.
function Get-CheckPreparedRightsLine {
    param([string]$Account, $Now)
    $none = 'the OU or the account in it is not there (P-15, P-16)'
    if (-not ($Now.Unit -and $Now.Inside)) { return (Get-CheckLine -Id 'P-17' -Result 'NOT CHECKED' -Found $none) }
    $missing = @($Now.Missing | ForEach-Object { "$Account may not $_" })
    if (-not $Now.Blocks) { $missing += 'the OU does not block the policies from above' }
    $good = 'the three rights of the account are there, and the OU blocks the policies from above'
    if ($missing.Count -eq 0) { return (Get-CheckLine -Id 'P-17' -Result 'OK' -Found $good) }
    $same = Get-CheckPreparedNamesakeLine -Now $Now
    if ($same) { return $same }
    $do = 'Step 15 adds it with Microsoft''s tool, after its question, run by a domain administrator or by an account with the rights on the OU ' +
        '(its owner); the OU and the account stay as they are.'
    return (Get-CheckLine -Id 'P-17' -Result 'MISSING' -Found ($missing -join '; ') -Do $do)
}

# P-7 and P-17 for a new deployment account in an OU that is there already: its name must be free in the whole
# directory (an account of that name in the OU is chosen from the list of task 9.2, not typed as new); the rights and
# the block of the policies from above are what step 15 gives it with Microsoft's tool.
function Get-CheckPreparedNewLines {
    param([string]$Unit, [string]$Account, $Now)
    $do = 'Choose another name in task 9.2; an account that lies in the OU is chosen from its list.'
    $where = "$($Now.Elsewhere)"
    if ($Now.Inside) { $where = 'the OU' }
    if ($Now.Account) { Get-CheckLine -Id 'P-7' -Result 'MISSING' -Found "Active Directory has an account $Account already, in $where" -Do $do }
    else { Get-CheckLine -Id 'P-7' -Result 'OK' -Found "Active Directory has no account $Account" }
    Get-CheckPreparedNewRightsLine -Unit $Unit -Account $Account -Now $Now
}

# P-17 for a new account in an OU that is there already: NOT CHECKED while the OU or the name is not right (P-15,
# P-7); MISSING when the account of this window may not complete such an OU (step 15 judges it by the same read, and
# writes its commands for a domain administrator then); OK otherwise: step 15 makes the account and gives it its rights.
function Get-CheckPreparedNewRightsLine {
    param([string]$Unit, [string]$Account, $Now)
    $busy = @(@($Now.Computers) + @($Now.Units) | Where-Object { $_ }).Count -gt 0
    if (-not $Now.Unit -or $busy -or $Now.Account) {
        return (Get-CheckLine -Id 'P-17' -Result 'NOT CHECKED' -Found 'the OU or the name of the account is not right yet (P-15, P-7)')
    }
    $same = Get-CheckPreparedNamesakeLine -Now $Now
    if ($same) { return $same }
    try { $may = Test-FormUnitMayComplete -Unit $Unit -Now $Now }
    catch { return (New-ChapterTwoLineUnread -Id 'P-17' -Text $script:CheckTexts['P-17'] -Problem $_) }
    if (-not $may) {
        $found = "the account $Account is new, and the account of this window holds no rights to make it in an OU that was there already"
        $do = 'Run step 15 as a domain administrator or as the owner of the OU, or hand its commands to a domain administrator.'
        return (Get-CheckLine -Id 'P-17' -Result 'MISSING' -Found $found -Do $do)
    }
    $new = "the account $Account is new: step 15 makes it in the OU with Microsoft's tool, which gives it its three rights and blocks the policies from above"
    return (Get-CheckLine -Id 'P-17' -Result 'OK' -Found $new)
}

# Lines P-15 to P-17 for an OU that was there already (task 9.2); with a new account in it, P-15, P-7 and P-17. A read
# that fails makes all of them NOT CHECKED. A path that the deployment does not take is said before anything is read.
function Get-CheckPreparedLines {
    param($File)
    $unit = "$($File.cluster.unitPath)"
    $account = "$($File.cluster.deploymentAccount)"
    $ids = @('P-15', 'P-16', 'P-17')
    if (-not $File.cluster.accountExisting) { $ids = @('P-15', 'P-7', 'P-17') }
    $again = Get-ChapterTwoUnitAgain -MadeBefore ([bool]$File.directory.unitThere)
    $doubt = Get-ChapterTwoUnitPathDoubt -Path $unit
    if ($doubt) {
        Get-CheckLine -Id 'P-15' -Result 'MISSING' -Found "the OU $unit cannot be used: $doubt" -Do "$again."
        return @($ids | Select-Object -Skip 1 | ForEach-Object { Get-CheckLine -Id $_ -Result 'NOT CHECKED' -Found 'the OU cannot be used (P-15)' })
    }
    try { $now = Get-PreparedState -Unit $unit -Account $account }
    catch {
        $problem = $_
        return @($ids | ForEach-Object { New-ChapterTwoLineUnread -Id $_ -Text $script:CheckTexts[$_] -Problem $problem })
    }
    Get-CheckPreparedUnitLine -Unit $unit -Now $now -Again $again
    if (-not $File.cluster.accountExisting) { Get-CheckPreparedNewLines -Unit $unit -Account $account -Now $now; return }
    Get-CheckPreparedAccountLine -Unit $unit -Account $account -Now $now
    Get-CheckPreparedRightsLine -Account $account -Now $now
}
