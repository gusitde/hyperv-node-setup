# The rights on objects of Active Directory that entry 21 reads and gives. A right is one entry of the access list
# of one object: this account may do this, on this object. The reads go through the directory's own interface. A
# right is given with dsacls, the command that a domain administrator would type: it is shown before it runs.

# The class of a unit (organizationalUnit), as the schema of the directory names it. It is the same in every forest.
$script:ChapterTwoUnitClass = 'bf967aa5-0de6-11d0-a285-00aa003049e2'

# The entries of the access list of one object that allow something to one account: each @{ Rights; Class; Inherited }.
# Rights: the names of the rights as the directory writes them (CreateChild, GenericAll ...). Class: the class of
# object that the entry is about, '' when it is about every class. Only entries for the account itself are read: a
# right that comes through a group is not counted. An entry that is only handed down to the objects below, and does
# not hold for the object itself, is not counted either. Throws when the object cannot be read.
function Get-ChapterTwoDirectoryAllows {
    param([string]$Path, [string]$Sid)
    $entry = New-Object System.DirectoryServices.DirectoryEntry("LDAP://$($Path.Replace('/', '\/'))")
    $rules = $entry.ObjectSecurity.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier])
    $here = @($rules | Where-Object { "$($_.PropagationFlags)" -notmatch 'InheritOnly' })
    $mine = @($here | Where-Object { "$($_.IdentityReference.Value)" -eq $Sid -and "$($_.AccessControlType)" -eq 'Allow' })
    $none = '00000000-0000-0000-0000-000000000000'
    $class = { param($rule) "$($rule.ObjectType)" -replace "\A$none\z", '' }
    return @($mine | ForEach-Object { @{ Rights = "$($_.ActiveDirectoryRights)"; Class = (& $class $_); Inherited = [bool]$_.IsInherited } })
}

# The name of an account as Windows writes it (DOMAIN\name), from its security identifier.
function Get-ChapterTwoAccountName {
    param([string]$Sid)
    return "$((New-Object System.Security.Principal.SecurityIdentifier($Sid)).Translate([System.Security.Principal.NTAccount]).Value)"
}

# Runs dsacls with the arguments it is given: @{ Code; Text }. Text: the lines it wrote, for the reason when it fails.
# This is the one place of chapter 2 that changes an access list of the directory.
function Invoke-ChapterTwoDsacls {
    param([string[]]$Arguments)
    $text = @(& dsacls.exe @Arguments 2>&1 | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
    return @{ Code = [int]$LASTEXITCODE; Text = $text }
}
