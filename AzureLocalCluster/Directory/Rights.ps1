# The rights on objects of Active Directory that step 8 reads and gives. A right is one entry of the access list
# of one object: this account may do this, on this object. Reads and the one change go through the directory's own
# interface, and the change says in so many words that the entry holds for this object only. No command-line tool is
# used for it: dsacls hands a right down to the objects below unless it is told otherwise.

# The class of a unit (organizationalUnit), as the schema of the directory names it. It is the same in every forest.
$script:ChapterTwoUnitClass = 'bf967aa5-0de6-11d0-a285-00aa003049e2'

# The object of the directory at a path, bound for its access list alone: the owner and the audit settings of the
# object are neither read nor written.
function Get-ChapterTwoDirectoryObject {
    param([string]$Path)
    $entry = New-Object System.DirectoryServices.DirectoryEntry("LDAP://$($Path.Replace('/', '\/'))")
    $entry.psbase.Options.SecurityMasks = [System.DirectoryServices.SecurityMasks]::Dacl
    return $entry
}

# The entries of the access list of one object that allow something to one account: each @{ Rights; Class; Inherited;
# Down }. Rights: the names of the rights as the directory writes them (CreateChild, GenericAll ...). Class: the class
# of object that the entry is about, '' when it is about every class. Inherited: the entry comes from above. Down: it
# is handed down to the objects below. Only entries for the account itself are read: a right that comes through a
# group is not counted. An entry that is only handed down, and does not hold for the object itself, is not counted
# either. Throws when the object cannot be read.
function Get-ChapterTwoDirectoryAllows {
    param([string]$Path, [string]$Sid)
    $entry = Get-ChapterTwoDirectoryObject -Path $Path
    $rules = $entry.psbase.ObjectSecurity.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier])
    $here = @($rules | Where-Object { "$($_.PropagationFlags)" -notmatch 'InheritOnly' })
    $mine = @($here | Where-Object { "$($_.IdentityReference.Value)" -eq $Sid -and "$($_.AccessControlType)" -eq 'Allow' })
    $none = '00000000-0000-0000-0000-000000000000'
    $class = { param($rule) "$($rule.ObjectType)" -replace "\A$none\z", '' }
    $one = { param($rule) @{ Rights = "$($rule.ActiveDirectoryRights)"; Class = (& $class $rule); Inherited = [bool]$rule.IsInherited
            Down = ("$($rule.InheritanceType)" -ne 'None') } }
    return @($mine | ForEach-Object { & $one $_ })
}

# The security identifier of the owner of an object of the directory: whoever made it (for one of the domain's
# administrators, their group), or whoever took it over. The owner may change the access list of the object without an
# entry for it, and nothing more by that alone (Get-FormUnitLacks).
function Get-ChapterTwoOwner {
    param([string]$Path)
    $entry = Get-ChapterTwoDirectoryObject -Path $Path
    $entry.psbase.Options.SecurityMasks = [System.DirectoryServices.SecurityMasks]::Owner
    return "$($entry.psbase.ObjectSecurity.GetOwner([System.Security.Principal.SecurityIdentifier]).Value)"
}

# The security identifiers of the groups that an account of the directory is in, directly or through other groups, as the
# directory works them out (tokenGroups; the users of the domain among them). $Path: the path of the account. Throws when
# the directory does not give them: in many domains only an administrator may read them for another account.
function Get-ChapterTwoGroupSids {
    param([string]$Path)
    $entry = Get-ChapterTwoDirectoryObject -Path $Path
    $entry.psbase.RefreshCache([string[]]@('tokenGroups'))
    $text = { param($bytes) "$((New-Object System.Security.Principal.SecurityIdentifier([byte[]]$bytes, 0)).Value)" }
    $sids = @(foreach ($one in $entry.psbase.Properties['tokenGroups']) { & $text $one })
    if ($sids.Count -eq 0) { throw "the directory does not give your account the groups of $Path" }
    return $sids
}

# True when the entries of an access list give a right to an account, read in the order in which the directory reads
# them: what is set on the object itself before what comes from above, and in each of the two what denies before what
# allows. $Sids: every identifier by which the directory knows the account. $Want: the right, as the table of
# Parameters/PreparedRights.ps1 writes one.
function Test-ChapterTwoRightGiven {
    param([object[]]$Rules, [string[]]$Sids, $Want)
    $mine = @($Rules | Where-Object { $_ -and $Sids -contains "$($_.IdentityReference.Value)" })
    foreach ($above in $false, $true) {
        $part = @($mine | Where-Object { [bool]$_.IsInherited -eq $above })
        if (Test-PreparedRightDenied -Entries @($part | Where-Object { "$($_.AccessControlType)" -eq 'Deny' }) -Want $Want) { return $false }
        if (Test-PreparedRightHeld -Entries @($part | Where-Object { "$($_.AccessControlType)" -eq 'Allow' }) -Want $Want) { return $true }
    }
    return $false
}

# The name of an account as Windows writes it (DOMAIN\name), from its security identifier.
function Get-ChapterTwoAccountName {
    param([string]$Sid)
    return "$((New-Object System.Security.Principal.SecurityIdentifier($Sid)).Translate([System.Security.Principal.NTAccount]).Value)"
}

# Adds one entry to the access list of one object: the account may do $Right there, about objects of the class $Class,
# on this object only. The entry is not handed down to the objects below: the inheritance is set to none in so many
# words, not left to a default. This is the one place of chapter 2 that changes an access list of the directory.
# Throws when the directory refuses.
function Add-ChapterTwoDirectoryAllow {
    param([string]$Path, [string]$Sid, [string]$Right, [string]$Class)
    $entry = Get-ChapterTwoDirectoryObject -Path $Path
    $who = New-Object System.Security.Principal.SecurityIdentifier($Sid)
    $what = [System.DirectoryServices.ActiveDirectoryRights]$Right
    $allow = [System.Security.AccessControl.AccessControlType]::Allow
    $only = [System.DirectoryServices.ActiveDirectorySecurityInheritance]::None
    $rule = New-Object System.DirectoryServices.ActiveDirectoryAccessRule($who, $what, $allow, ([guid]$Class), $only)
    $entry.psbase.ObjectSecurity.AddAccessRule($rule)
    $entry.psbase.CommitChanges()
}
