# Which domain controller the link works with. Everything is read from and written to ONE domain
# controller that takes changes, so that what was written is read back from the same place.

# The name of a domain controller of this computer's domain that takes changes. '' when none can
# be named: Active Directory then picks one for every call.
function Get-WritableDomainController {
    try {
        $domain = [System.DirectoryServices.ActiveDirectory.Domain]::GetComputerDomain()
        $writable = [System.DirectoryServices.ActiveDirectory.LocatorOptions]::WriteableRequired
        return "$($domain.FindDomainController($writable).Name)".ToLowerInvariant()
    }
    catch { return '' }
}

# Another domain controller of the domain, to see whether a change has reached it. '' when there
# is none, or when the domain cannot be asked.
function Get-OtherDomainController {
    param([string]$Not)
    try {
        $domain = [System.DirectoryServices.ActiveDirectory.Domain]::GetComputerDomain()
        foreach ($dc in $domain.DomainControllers) {
            if ("$($dc.Name)" -ine $Not) { return "$($dc.Name)".ToLowerInvariant() }
        }
    }
    catch { $null = $_ }
    return ''
}

# Why Active Directory will never let a server act for the signed-in account: the account is
# marked "sensitive and cannot be delegated", or it is in the group Protected Users. '' when
# neither holds or it cannot be read. Such an account can make the link, but a move it starts
# from a third computer fails to sign in.
function Get-AccountDelegationBlock {
    try {
        $name = ("$(Get-CurrentAccount)" -split '\\')[-1]
        $searcher = New-Object System.DirectoryServices.DirectorySearcher
        $searcher.Filter = "(&(objectCategory=person)(sAMAccountName=$(ConvertTo-LdapValue $name)))"
        foreach ($p in 'useraccountcontrol', 'memberof') { $null = $searcher.PropertiesToLoad.Add($p) }
        $found = $searcher.FindOne()
        if (-not $found) { return '' }
        $uac = [int64]@($found.Properties['useraccountcontrol'])[0]
        if (($uac -band 0x100000) -ne 0) { return "is marked 'sensitive and cannot be delegated'" }
        $groups = @($found.Properties['memberof'] | ForEach-Object { "$_" })
        if (@($groups | Where-Object { $_ -like 'CN=Protected Users,*' }).Count -gt 0) { return 'is a member of the group Protected Users' }
    }
    catch { $null = $_ }
    return ''
}
