# What an account may do in Active Directory, read through ADSI: the sign-in of another account, what
# an account may write on a computer account, and whether it is an administrator of the domain.
# Everything here only reads. A password is never shown and never part of a message: a failed sign-in
# is said in the wizard's own words, by the code of the error, not by its text.

# The entry a search starts from: the domain or one domain controller. With $Credential the sign-in
# is made as that account, signed and encrypted (never a plain one): the password does not travel
# readable. It is given to a method, not to a command: Windows can be told to write down what a command
# of PowerShell is given. Without $Credential the signed-in account is used, as Windows does by itself.
function New-DirectoryRootEntry {
    param([string]$Root, $Credential = $null)
    if (-not $Credential) { return (New-Object System.DirectoryServices.DirectoryEntry("LDAP://$Root")) }
    if (-not $Root) { throw 'no domain and no domain controller is known for the sign-in of the other account' }
    $how = [System.DirectoryServices.AuthenticationTypes]'Secure, Sealing, Signing'
    $net = $Credential.GetNetworkCredential()
    return ([System.DirectoryServices.DirectoryEntry]::new("LDAP://$Root", "$($Credential.UserName)", $net.Password, $how))
}

# Why a sign-in did not work, by the code of the error. The text of the error is not used.
$script:SignInFaults = @{
    -2147023570 = 'the name or the password is not right'
    -2147022987 = 'that account is locked out'
    -2147023565 = 'that account is disabled'
    -2147023566 = 'the password of that account has expired'
    -2147022989 = 'the password of that account must be changed first'
    -2147016646 = 'the domain controller did not answer'
}

# One sentence for a sign-in that failed ($Problem: the error record).
function Get-DirectorySignInFault {
    param($Problem)
    $code = 0
    for ($e = $Problem.Exception; $e; $e = $e.InnerException) {
        if ($e -is [System.Runtime.InteropServices.COMException]) { $code = [int]$e.ErrorCode }
    }
    if ($script:SignInFaults.ContainsKey($code)) { return $script:SignInFaults[$code] }
    return ('Active Directory did not take the sign-in (error 0x{0:X8})' -f $code)
}

# Signs in to Active Directory as $Credential and reads the entry. Returns '' when it worked, or
# one sentence why not. The read is a method (RefreshCache), never a property: PowerShell hides the
# error of a property that cannot be read, and a wrong password would then look like a sign-in
# that worked (seen on real machines on 9 Dec 2026).
function Test-DirectorySignIn {
    param([string]$Root, $Credential)
    try {
        $entry = New-DirectoryRootEntry -Root $Root -Credential $Credential
        $entry.psbase.RefreshCache()
        return ''
    }
    catch { return (Get-DirectorySignInFault -Problem $_) }
}

# What the account that asks may write on one computer account, as Active Directory itself works it
# out (allowedAttributesEffective): the list "may delegate to", and the account flags that hold the
# setting "use any authentication protocol". $Credential: the account that asks ($null = the
# signed-in one). Returns @{ Known; Targets; Flags; Why }: Known is $false when it could not be read,
# and then neither Targets nor Flags says anything.
function Get-DirectoryWriteRights {
    param([string]$Name, [string]$Domain, [string]$Server, $Credential = $null)
    $out = @{ Known = $false; Targets = $false; Flags = $false; Why = '' }
    $short = ("$Name" -split '\.')[0]
    try {
        $found = (New-DirectoryComputerSearcher -Short $short -Domain $Domain -Server $Server -Credential $Credential).FindOne()
        if (-not $found) { $out.Why = "no computer account named $short was found"; return $out }
        $entry = $found.GetDirectoryEntry()
        $entry.psbase.RefreshCache(@('allowedAttributesEffective'))
        $may = @($entry.psbase.Properties['allowedAttributesEffective'] | ForEach-Object { "$_" })
        $out.Targets = (@($may | Where-Object { $_ -ieq 'msDS-AllowedToDelegateTo' }).Count -gt 0)
        $out.Flags = (@($may | Where-Object { $_ -ieq 'userAccountControl' }).Count -gt 0)
        $out.Known = $true
    }
    catch { $out.Why = "Active Directory could not be asked ($($_.Exception.GetType().Name))" }
    return $out
}

# True for the groups that hold the right "Enable computer and user accounts to be trusted for
# delegation" on the domain controllers by default: the domain's Administrators, Domain Admins and
# Enterprise Admins.
function Test-DelegationAdminSid {
    param([string]$Sid)
    return ($Sid -eq 'S-1-5-32-544' -or $Sid -match '\AS-1-5-21-\d+-\d+-\d+-(512|519)\z')
}

# The groups Active Directory works out for one user account (tokenGroups), as texts. $Account:
# DOMAIN\name, name@domain or the name alone. Returns $null when the account was not found.
function Get-DirectoryAccountGroups {
    param([string]$Account, [string]$Domain, [string]$Server, $Credential = $null)
    $sam = (("$Account" -split '\\')[-1] -split '@')[0]
    $root = $Domain
    if ($Server) { $root = $Server }
    $searcher = New-Object System.DirectoryServices.DirectorySearcher
    if ($root) { $searcher.SearchRoot = New-DirectoryRootEntry -Root $root -Credential $Credential }
    $searcher.Filter = "(&(objectCategory=person)(sAMAccountName=$(ConvertTo-LdapValue $sam)))"
    $found = $searcher.FindOne()
    if (-not $found) { return $null }
    $entry = $found.GetDirectoryEntry()
    $entry.psbase.RefreshCache(@('tokenGroups'))
    return @(foreach ($raw in @($entry.psbase.Properties['tokenGroups'])) {
            (New-Object System.Security.Principal.SecurityIdentifier($raw, 0)).Value
        })
}

# Whether an account is an administrator of the domain: a member, also through other groups, of the
# domain's Administrators, of Domain Admins or of Enterprise Admins. Returns 'yes', 'no' or
# 'unknown'. 'no' does not prove that the right to set delegation is missing: a policy on the domain
# controllers can give it to others, and this does not read that policy.
function Get-DirectoryDelegationAdmin {
    param([string]$Account, [string]$Domain, [string]$Server, $Credential = $null)
    try {
        $groups = Get-DirectoryAccountGroups -Account $Account -Domain $Domain -Server $Server -Credential $Credential
        if ($null -eq $groups) { return 'unknown' }
        if (@($groups | Where-Object { Test-DelegationAdminSid -Sid "$_" }).Count -gt 0) { return 'yes' }
        return 'no'
    }
    catch { return 'unknown' }
}
