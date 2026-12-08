# Computer accounts in Active Directory through ADSI: reading and adding delegation.

# A value as it may stand inside a search filter of Active Directory (RFC 4515).
function ConvertTo-LdapValue {
    param([string]$Text)
    $out = $Text.Replace('\', '\5c').Replace('*', '\2a').Replace('(', '\28').Replace(')', '\29')
    return $out.Replace([string][char]0, '\00')
}

# A search for one computer account in Active Directory through ADSI (no ActiveDirectory module is
# needed). $Domain: the DNS name of the domain ('' = the domain of the signed-in account).
# $Server: one domain controller to ask, so that what was written there is read back from there.
function New-DirectoryComputerSearcher {
    param([string]$Short, [string]$Domain, [string]$Server)
    $searcher = New-Object System.DirectoryServices.DirectorySearcher
    $root = $Domain
    if ($Server) { $root = $Server }
    if ($root) { $searcher.SearchRoot = New-Object System.DirectoryServices.DirectoryEntry("LDAP://$root") }
    $searcher.Filter = "(&(objectCategory=computer)(sAMAccountName=$(ConvertTo-LdapValue $Short)`$))"
    foreach ($p in 'distinguishedname', 'dnshostname', 'useraccountcontrol', 'msds-allowedtodelegateto') { $null = $searcher.PropertiesToLoad.Add($p) }
    return $searcher
}

# One computer account: its full name, its delegation targets and its account flags.
# Returns @{ Found; Error; Name; Dns; Dn; Uac; Targets }.
function Get-DirectoryComputer {
    param([string]$Name, [string]$Domain, [string]$Server)
    $short = ("$Name" -split '\.')[0]
    $out = @{ Found = $false; Error = ''; Name = $short.ToUpperInvariant(); Dns = ''; Dn = ''; Uac = [int64]0; Targets = @() }
    try {
        $found = (New-DirectoryComputerSearcher -Short $short -Domain $Domain -Server $Server).FindOne()
        if (-not $found) { $out.Error = "no computer account named $($out.Name) was found in Active Directory"; return $out }
        $out.Found = $true
        $out.Dn = "$(@($found.Properties['distinguishedname'])[0])"
        $out.Dns = "$(@($found.Properties['dnshostname'])[0])".ToLowerInvariant()
        $uac = @($found.Properties['useraccountcontrol'])[0]
        if ($null -ne $uac) { $out.Uac = [int64]$uac }
        $out.Targets = @($found.Properties['msds-allowedtodelegateto'] | ForEach-Object { "$_" })
    }
    catch { $out.Error = "Active Directory could not be read for $($out.Name): $(("$($_.Exception.Message)" -split "`r?`n")[0])" }
    return $out
}

# Adds what is missing to one computer account: the delegation targets, and the setting "use any
# authentication protocol". Throws with Active Directory's reason when it refuses.
# Returns @{ Added; FlagSet }: the names this write really added (a name that was there by now is
# not counted) and whether it switched the setting on (it was off until now). The record for the
# undo is made from this, not from what was planned.
function Add-DirectoryDelegation {
    param([string]$Name, [string]$Domain, [string[]]$Spns, [bool]$Flag, [string]$Server)
    $short = ("$Name" -split '\.')[0]
    $found = (New-DirectoryComputerSearcher -Short $short -Domain $Domain -Server $Server).FindOne()
    if (-not $found) { throw "no computer account named $short was found in Active Directory" }
    $entry = $found.GetDirectoryEntry()
    $have = @($entry.psbase.Properties['msDS-AllowedToDelegateTo'] | ForEach-Object { "$_" })
    $added = @($Spns | Where-Object { $spn = $_; @($have | Where-Object { $_ -ieq $spn }).Count -eq 0 })
    foreach ($spn in $added) { $null = $entry.psbase.Properties['msDS-AllowedToDelegateTo'].Add($spn) }
    $flagSet = $false
    if ($Flag) {
        $uac = [int]$entry.psbase.Properties['userAccountControl'].Value
        $flagSet = (($uac -band $script:UacAnyProtocol) -eq 0)
        $entry.psbase.Properties['userAccountControl'].Value = ($uac -bor $script:UacAnyProtocol)
    }
    $entry.psbase.CommitChanges()
    return @{ Added = @($added); FlagSet = $flagSet }
}

# The names a computer is delegated to for a shared-nothing move: the migration service and the file
# service (the VM's storage travels over SMB), each by short name and by full name.
function Get-MoveSpns {
    param([string]$Short, [string]$Fqdn)
    $names = @($Short.ToUpperInvariant())
    if ($Fqdn -and $Fqdn -ine $Short) { $names += $Fqdn.ToLowerInvariant() }
    return @(foreach ($service in 'Microsoft Virtual System Migration Service', 'cifs') { foreach ($n in $names) { "$service/$n" } })
}

function Get-MissingSpns {
    param([string[]]$Have, [string[]]$Need)
    return @(@($Need) | Where-Object { $n = $_; @(@($Have) | Where-Object { $_ -ieq $n }).Count -eq 0 })
}

# One change to a computer account, with the sentence the plan shows for it.
function New-DelegationChange {
    param($Ad, [string[]]$Add, [bool]$HasFlag, [string]$To)
    $what = @()
    if (@($Add).Count -gt 0) { $what += "gets constrained delegation to $To (cifs and Microsoft Virtual System Migration Service)" }
    $widens = ((-not $HasFlag) -and @($Ad.Targets).Count -gt 0)
    if ($widens) {
        $what += "changes from 'Kerberos only' to 'any authentication protocol' (also for the $(@($Ad.Targets).Count) service(s) it is trusted for today)"
    }
    elseif (-not $HasFlag) { $what += "with 'any authentication protocol'" }
    return [pscustomobject]@{ Account = $Ad.Name; Add = @($Add); Flag = (-not $HasFlag); What = ($what -join ', '); Widens = $widens }
}
