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
# $Credential: another account to ask as ($null = the signed-in account); it needs a domain or a
# domain controller to sign in to (New-DirectoryRootEntry).
function New-DirectoryComputerSearcher {
    param([string]$Short, [string]$Domain, [string]$Server, $Credential = $null)
    $searcher = New-Object System.DirectoryServices.DirectorySearcher
    $root = $Domain
    if ($Server) { $root = $Server }
    if ($root -or $Credential) { $searcher.SearchRoot = New-DirectoryRootEntry -Root $root -Credential $Credential }
    $searcher.Filter = "(&(objectCategory=computer)(sAMAccountName=$(ConvertTo-LdapValue $Short)`$))"
    $read = 'distinguishedname', 'dnshostname', 'useraccountcontrol', 'msds-allowedtodelegateto', 'admincount'
    foreach ($p in $read) { $null = $searcher.PropertiesToLoad.Add($p) }
    return $searcher
}

# True when a full name fits the computer account it was read from: it is a full computer name, and
# its first part is the short name of the account. Windows cuts the short name of a computer at 15
# characters, and the full name keeps all of them: so for a short name of exactly 15 characters the
# first part may go on after it. The delegation names are built from the full name, so a full name
# that points somewhere else is not taken.
function Test-AccountFullName {
    param([string]$Short, [string]$Dns)
    if (-not (Test-ComputerFqdn $Dns)) { return $false }
    $first = ("$Dns" -split '\.')[0]
    if ($first -ieq $Short) { return $true }
    return ($Short.Length -eq 15 -and $first.Length -gt 15 -and $first.Substring(0, 15) -ieq $Short)
}

# One computer account: its full name, its delegation targets, its account flags, and adminCount
# (1 on an account that Active Directory protects: a member of a group like Domain Admins).
# Returns @{ Found; Error; Name; Dns; Dn; Uac; AdminCount; Targets }. A name that is not a computer name
# is not looked up, and an account whose full name in Active Directory does not fit it counts as not found.
# Found is set last: an account whose flags or adminCount could not be read is not taken either.
function Get-DirectoryComputer {
    param([string]$Name, [string]$Domain, [string]$Server)
    $short = ("$Name" -split '\.')[0]
    $out = @{ Found = $false; Error = ''; Name = $short.ToUpperInvariant(); Dns = ''; Dn = ''; Uac = [int64]0; AdminCount = 0; Targets = @() }
    if (-not (Test-ComputerName $short)) {
        $out.Name = ''
        $out.Error = "'$(Get-RefusedNameText $Name)' is not a computer name: it was not looked up in Active Directory"
        return $out
    }
    try {
        $found = (New-DirectoryComputerSearcher -Short $short -Domain $Domain -Server $Server).FindOne()
        if (-not $found) { $out.Error = "no computer account named $($out.Name) was found in Active Directory"; return $out }
        $dns = "$(@($found.Properties['dnshostname'])[0])".ToLowerInvariant()
        if ($dns -and -not (Test-AccountFullName -Short $short -Dns $dns)) {
            $out.Error = "the computer account $($out.Name) carries a full name in Active Directory that does not fit it ('$(Get-RefusedNameText $dns)')"
            return $out
        }
        $out.Dn = "$(@($found.Properties['distinguishedname'])[0])"
        $out.Dns = $dns
        $uac = @($found.Properties['useraccountcontrol'])[0]
        if ($null -ne $uac) { $out.Uac = [int64]$uac }
        $out.AdminCount = [int](@($found.Properties['admincount'])[0])
        $out.Targets = @($found.Properties['msds-allowedtodelegateto'] | ForEach-Object { "$_" })
        $out.Found = $true
    }
    catch { $out.Error = "Active Directory could not be read for $($out.Name): $(("$($_.Exception.Message)" -split "`r?`n")[0])" }
    return $out
}

# The wizard's own refusal to write (the last gate of Add-DirectoryDelegation), as an error that
# carries a mark. By the mark the step that asked for the write tells it from a refusal of Active
# Directory (Test-WriteGateRefusal), and says so.
function New-WriteGateRefusal {
    $text = 'what was to be written is not the file service or the migration service of a computer: nothing was written'
    $refusal = New-Object System.InvalidOperationException $text
    $refusal.Data['HVNodeWriteGate'] = $true
    return $refusal
}

# True when an error is the wizard's own refusal to write, and not one of Active Directory.
function Test-WriteGateRefusal {
    param($Problem)
    for ($e = $Problem.Exception; $e; $e = $e.InnerException) {
        if ($null -ne $e.Data -and $e.Data.Contains('HVNodeWriteGate')) { return $true }
    }
    return $false
}

# Adds what is missing to one computer account: the delegation targets, and the setting "use any
# authentication protocol". Throws with Active Directory's reason when it refuses, and with its own
# marked error (New-WriteGateRefusal) when what it was asked to write does not pass its gate.
# Returns @{ Added; FlagSet }: the names this write really added (a name that was there by now is
# not counted) and whether it switched the setting on (it was off until now). The record for the
# undo is made from this, not from what was planned. $Credential: the account that writes ($null =
# the signed-in account).
function Add-DirectoryDelegation {
    param([string]$Name, [string]$Domain, [string[]]$Spns, [bool]$Flag, [string]$Server, $Credential = $null)
    $short = ("$Name" -split '\.')[0]
    # The last gate before the write: only the two services of a computer, on a computer account.
    $odd = @($Spns | Where-Object { -not (Test-MoveSpn "$_") })
    if ($odd.Count -gt 0 -or -not (Test-ComputerName $short)) { throw (New-WriteGateRefusal) }
    $found = (New-DirectoryComputerSearcher -Short $short -Domain $Domain -Server $Server -Credential $Credential).FindOne()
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

# The two services a computer is delegated to for a shared-nothing move: the migration service and
# the file service (the VM's storage travels over SMB).
$script:MoveServices = @('Microsoft Virtual System Migration Service', 'cifs')

# The names a computer is delegated to for a move: the two services, each by short name and by full name.
function Get-MoveSpns {
    param([string]$Short, [string]$Fqdn)
    $names = @($Short.ToUpperInvariant())
    if ($Fqdn -and $Fqdn -ine $Short) { $names += $Fqdn.ToLowerInvariant() }
    return @(foreach ($service in $script:MoveServices) { foreach ($n in $names) { "$service/$n" } })
}

# True when a name is one the wizard may write: one of the two services, then a slash, then the
# short or the full name of a computer. Nothing else is ever written to a computer account.
function Test-MoveSpn {
    param([string]$Spn)
    $parts = @("$Spn" -split '/', 2)
    if ($parts.Count -ne 2 -or $script:MoveServices -cnotcontains $parts[0]) { return $false }
    return ((Test-ComputerName $parts[1]) -or (Test-ComputerFqdn $parts[1]))
}

function Get-MissingSpns {
    param([string[]]$Have, [string[]]$Need)
    return @(@($Need) | Where-Object { $n = $_; @(@($Have) | Where-Object { $_ -ieq $n }).Count -eq 0 })
}

# One change to a computer account, with the sentence the plan shows for it. To names the computers
# whose names it adds (joined by commas); the step of the change names the same (Get-LinkWhat).
function New-DelegationChange {
    param($Ad, [string[]]$Add, [bool]$HasFlag, [string]$To)
    $what = @()
    if (@($Add).Count -gt 0) { $what += "gets constrained delegation to $To (cifs and Microsoft Virtual System Migration Service)" }
    $widens = ((-not $HasFlag) -and @($Ad.Targets).Count -gt 0)
    if ($widens) {
        $what += "changes from 'Kerberos only' to 'any authentication protocol' (also for the $(@($Ad.Targets).Count) service(s) it is trusted for today)"
    }
    elseif (-not $HasFlag) { $what += "with 'any authentication protocol'" }
    return [pscustomobject]@{ Account = $Ad.Name; Add = @($Add); Flag = (-not $HasFlag); What = ($what -join ', '); Widens = $widens; To = $To }
}
