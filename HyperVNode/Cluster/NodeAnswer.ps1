# What a cluster node says itself. The cluster names its nodes, and those names decide which computer
# accounts get the two-way delegation. So one answer of one computer must not decide that alone:
# every node is asked itself which cluster it belongs to, and nothing is written for a node until it
# has named the same cluster.
# Why the question demands Kerberos: the answer counts only when it surely comes from the computer
# that owns the node's account in Active Directory, and only Kerberos proves that. The session is
# opened with a ticket that only the owner of that account can read, and the answer comes back
# sealed with the key of that ticket. A session that is left to choose how it signs in (Negotiate,
# what Get-CimInstance -ComputerName does) falls back to NTLM when Kerberos fails, and NTLM does not
# prove who answers: on a computer whose WinRM client trusts any name (TrustedHosts, often *),
# whoever answers under the node's name could say yes. So a node is asked over a session that
# demands Kerberos, and no other way. A node that cannot be asked so is not asked at all: it is left
# out, and nothing is written for it.

# True when an error says that Kerberos failed: by the word, which Windows keeps in every language,
# or by one of its error numbers: 0x80090311 (no domain controller could be reached to sign in),
# 0x80090322 (the computer that answers does not own the name in Active Directory), 0x8009030E (no
# Kerberos credentials to sign in with), 0x80090303 (Active Directory knows no account for the name).
function Test-NodeKerberosFault {
    param($Problem)
    return ("$($Problem.FullyQualifiedErrorId) $($Problem.Exception.Message)" -match 'Kerberos|0x80090311|0x80090322|0x8009030E|0x80090303')
}

# Why the question to a node failed, in words. The error number is the same in every language of
# Windows (see Get-ClusterReadError); the message text is not.
function Get-NodeAskFault {
    param($Problem)
    $m = ("$($Problem.Exception.Message)" -split "`r?`n")[0]
    if ($m.Length -gt 200) { $m = $m.Substring(0, 200) }
    if (Test-NodeKerberosFault -Problem $Problem) { return "it could not be asked with Kerberos, and the wizard asks no other way: $m" }
    if ("$($Problem.FullyQualifiedErrorId) $m" -match 'Access is denied|0x80070005') {
        return "it refuses the account $(Get-CurrentAccount), which must be an administrator there"
    }
    return "the question failed: $m"
}

# True when the node was asked and has no failover cluster: the namespace root\MSCluster is not
# there. Told by the error number, as in Get-ClusterReadError. Never for a session that could not be
# made (Read-NodeOwnCluster marks its error), and never for a failure of Kerberos: that node was
# not asked, and its error says nothing that the node said itself.
function Test-NodeHasNoCluster {
    param($Problem)
    $e = $Problem.Exception
    if ($null -ne $e.Data -and $e.Data.Contains('HVNodeNoSession')) { return $false }
    if (Test-NodeKerberosFault -Problem $Problem) { return $false }
    return ("$($Problem.FullyQualifiedErrorId) $($e.Message)" -match 'Invalid namespace|0x8004100E')
}

# The namespace of a class that Read-KerberosCluster reads: the computer's own name (Win32_*) is in
# root\cimv2, everything about the cluster in root\MSCluster.
function Get-KerberosClassSpace {
    param([string]$ClassName)
    if ($ClassName -like 'Win32_*') { return 'root\cimv2' }
    return 'root\MSCluster'
}

# Reads classes from one computer over a session that demands Kerberos and allows no other way to
# sign in: a node (Read-NodeOwnCluster, Read-ClusterNodeOwnAnswer). $Fqdn is the
# full name of the computer's account in Active Directory. Returns a table: for each class in
# $ClassName, the list of what was read (its namespace: Get-KerberosClassSpace). Throws when the
# session cannot be made (that error then carries the mark HVNodeNoSession) or when a read fails.
# The session is always removed again; a failure of the removal is ignored.
function Read-KerberosCluster {
    param([string]$Fqdn, [string[]]$ClassName)
    try {
        $session = New-CimSession -ComputerName $Fqdn -Authentication Kerberos -OperationTimeoutSec 30 -ErrorAction Stop
        if ($null -eq $session) { throw 'no session to it was made' }
        Add-DetailOpenWay -Fqdn $Fqdn
    }
    catch { $_.Exception.Data['HVNodeNoSession'] = $true; throw }
    try {
        $read = @{}
        foreach ($class in $ClassName) {
            $space = Get-KerberosClassSpace -ClassName $class
            $read[$class] = @(Get-CimInstance -CimSession $session -Namespace $space -ClassName $class -ErrorAction Stop)
        }
        return $read
    }
    finally {
        try { Remove-CimSession -CimSession $session -ErrorAction Stop } catch { $null = $_ }
    }
}

# Asks one node over one session (Read-KerberosCluster) which failover cluster it is a node of, and
# which computer it is: a network name of the cluster or of one of its roles is answered by a node
# of another name. Returns @{ Cluster; Computer; Dns }: the name of its cluster ('' when its answer
# names none), its computer name and its host name (Win32_ComputerSystem Name and DNSHostName).
# Throws as Read-KerberosCluster does.
function Read-NodeOwnCluster {
    param([string]$Fqdn)
    $read = Read-KerberosCluster -Fqdn $Fqdn -ClassName 'MSCluster_Cluster', 'Win32_ComputerSystem'
    $own = @($read['MSCluster_Cluster']) | Select-Object -First 1
    $cs = @($read['Win32_ComputerSystem']) | Select-Object -First 1
    return @{ Cluster = "$($own.Name)"; Computer = "$($cs.Name)"; Dns = "$($cs.DNSHostName)" }
}

# True when the computer that answered ($Own, from Read-NodeOwnCluster) carries the name $Node: its
# computer name or its host name, compared without regard to case. An empty name never fits.
function Test-NodeOwnComputer {
    param($Own, [string]$Node)
    $names = @(@("$($Own.Computer)", "$($Own.Dns)") | Where-Object { $_ })
    return (Test-ClusterNameIn -Name $Node -Names $names)
}

# Judges what a node said itself ($Own, from Read-NodeOwnCluster) and puts it into $Out (see
# Get-NodeClusterAnswer). $Node is the name the cluster gave the node: the computer that answers
# must carry it (its computer name or its host name, without regard to case). A computer of another
# name is a "no": the name of the node is then a network name of the cluster or of one of its
# roles, which a node answers. An answer without a cluster or without a computer name confirms nothing.
function Set-NodeOwnVerdict {
    param($Out, $Own, [string]$Cluster, [string]$Node)
    $name = "$($Own.Cluster)"
    if (-not $name) { $Out.Why = 'its answer names no cluster'; return }
    if (-not "$($Own.Computer)") { $Out.Why = 'its answer names no computer'; return }
    if (-not (Test-NodeOwnComputer -Own $Own -Node $Node)) {
        $Out.Said = 'no'
        $Out.Why = "it is the computer '$(Get-RefusedNameText "$($Own.Computer)")', not $Node`: so $Node is a network name of another " +
            'computer (the cluster and its roles have such names), not a node'
        return
    }
    if ([string]::Equals($name, $Cluster, [System.StringComparison]::OrdinalIgnoreCase)) { $Out.Said = 'yes'; return }
    $Out.Said = 'no'
    $Out.Why = "it is a node of the cluster '$(Get-RefusedNameText $name)'"
}

# Asks one node which failover cluster it is a node of, and which computer it is
# (Read-NodeOwnCluster). $Fqdn is the full name that Active Directory gives for the node's computer
# account, and no other name: Kerberos then proves that the computer that answers owns that account.
# $Node is the name the cluster gave the node: the computer that answers must carry it. An account
# without a full name is not asked at all. TCP 5985 is tried first: a node that does not answer
# there cannot be asked, and the question would wait for its own time-out.
# Returns @{ Open; Said; Why; Retry }:
#   Open  what the port of Windows Remote Management said (the facts of the node are read with it);
#         $null when the port was not tried
#   Said  'yes': it is the computer $Node and names $Cluster (both compared without regard to case).
#         'no': it answers and names another cluster, it is a computer of another name, or it has
#         no failover cluster at all.
#         '': it could not be asked (it does not answer, no session with Kerberos could be made, the
#         question failed, or it named nothing).
#   Why   what it answered ('no'), or why it could not be asked ('')
#   Retry 'Kerberos' when it could not be asked because Kerberos failed: then what to check comes
#         before phase 2 is chosen again (Get-LinkAgainText); '' otherwise
function Get-NodeClusterAnswer {
    param([string]$Fqdn, [string]$Cluster, [string]$Node)
    $out = @{ Open = $null; Said = ''; Why = ''; Retry = '' }
    if (-not $Fqdn) {
        $out.Why = 'its computer account carries no full name in Active Directory, and a node is asked only under that name'
        return $out
    }
    $out.Open = [bool](Test-TcpPort -ComputerName $Fqdn -Port 5985)
    if (-not $out.Open) { $out.Why = 'it does not answer on Windows Remote Management (TCP 5985)'; return $out }
    try { Set-NodeOwnVerdict -Out $out -Own (Read-NodeOwnCluster -Fqdn $Fqdn) -Cluster $Cluster -Node $Node }
    catch {
        $out.Why = Get-NodeAskFault -Problem $_
        if (Test-NodeKerberosFault -Problem $_) { $out.Retry = 'Kerberos' }
        if (Test-NodeHasNoCluster -Problem $_) { $out.Said = 'no'; $out.Why = 'it has no failover cluster' }
    }
    return $out
}

# The answer of a node that the cluster does not show as Up and that did not confirm: it is taken as
# a node that could not be asked, with its answer as the reason. A node that is being built again
# (Windows new, the failover cluster not on it yet) or whose cluster provider is not registered
# answers "no failover cluster" while the cluster still lists it. Nothing is written for it; it is
# asked again when the cluster shows it as Up, and a "no" of a node that is Up ends the link.
function ConvertTo-NodeNotUpAnswer {
    param($Said, [string]$State)
    return @{ Open = $Said.Open; Said = ''; Why = "the cluster shows it as $State, and it answers that $($Said.Why)"; Retry = 'Up' }
}

# The error of a link whose cluster named a computer that says itself that it does not belong to
# it. $Why is what the computer answered. With this error the link is read no further: no account
# is changed, and phase 3 does not read the cluster either.
function Get-NodeDenialError {
    param([string]$Node, [string]$Fqdn, [string]$Cluster, [string]$Why)
    return "the cluster $Cluster names $Node as one of its nodes, but that computer ($Fqdn) says itself that $Why. " +
        'So the cluster named a computer that does not belong to it: nothing more is read from this cluster, and nothing is written. ' +
        'Have the cluster looked at before anything else.'
}

# The nodes of a link that are left out of the writing (see Set-ClusterLinkLeftOut).
function Get-LinkLeftOut {
    param($Link)
    return @(@($Link.Nodes) | Where-Object { $_.LeftOut })
}

# Why a node is left out, as a clause: who could not be asked what, and why not.
function Get-LinkLeftOutText {
    param($Link, $Node)
    return "$($Node.Name) could not be asked whether it is a node of $($Link.Cluster.Name) ($($Node.Unasked))"
}

# A clause as a sentence of its own: its first letter in capitals, one full stop at the end (a
# clause that ends with one already, as an error text of Windows does, gets no second one).
function ConvertTo-SentenceText {
    param([string]$Clause)
    $text = "$Clause".TrimEnd('.')
    if (-not $text) { return '' }
    return $text.Substring(0, 1).ToUpperInvariant() + $text.Substring(1) + '.'
}

# What to check when a computer could not be asked with Kerberos, as a clause: its full name must
# lead to the computer itself, the clocks must agree, and the name HTTP/<full name> must belong to
# its own account (WinRM asks for a ticket to that name; when another account holds it, Kerberos
# fails with 0x80090322).
function Get-KerberosChecksText {
    param([string]$Name, [string]$Fqdn)
    return "check that $Fqdn resolves to $Name itself, that the clocks of this host and $Name agree, and that no account other " +
        "than $Name holds the name HTTP/$Fqdn (setspn -Q HTTP/$Fqdn)"
}

# Until when nothing is written for a node that is left out ($Node: its row), as a clause.
function Get-LinkUntilText {
    param($Node)
    if ($Node.Retry -eq 'Kerberos') { return 'it can be asked with Kerberos' }
    if ($Node.Retry -eq 'Up') { return 'the cluster shows it as Up and it confirms' }
    return 'it answers'
}

# What to do before phase 2 is chosen again for nodes that are left out ($Nodes: their rows), as a
# clause: for a node that could not be asked with Kerberos, what to check (waiting does not help it);
# for a node that the cluster does not show as Up and that did not confirm, to wait until the
# cluster shows it as Up or no longer lists it; for the others, to wait until they answer.
function Get-LinkAgainText {
    param([object[]]$Nodes)
    $parts = @(@($Nodes | Where-Object { $_.Retry -eq 'Kerberos' }) | ForEach-Object { Get-KerberosChecksText -Name $_.Name -Fqdn $_.Fqdn })
    $up = @($Nodes | Where-Object { $_.Retry -eq 'Up' } | ForEach-Object { "$($_.Name)" })
    $wait = @($Nodes | Where-Object { $_.Retry -ne 'Kerberos' -and $_.Retry -ne 'Up' } | ForEach-Object { "$($_.Name)" })
    $they = 'it'; $verb = 'answers'; $them = 'it'
    if ($wait.Count -gt 1) { $they = 'they'; $verb = 'answer' }
    if ($up.Count -gt 1) { $them = 'them' }
    if ($parts.Count -eq 0 -and $up.Count -eq 0) { return "choose phase 2 again when $they $verb" }
    if ($up.Count -gt 0) { $parts += "wait until the cluster shows $($up -join ', ') as Up, or no longer lists $them" }
    if ($wait.Count -gt 0) { $parts += "wait until $($wait -join ', ') $verb" }
    return "$($parts -join '; '); then choose phase 2 again"
}

# The nodes that this host's own account waits for: nodes that are left out while this host's
# account still lacks their names, or its setting. Empty when a change of this host's account is
# planned (it is then written for the nodes that confirmed), and when the account lacks nothing.
function Get-LinkHostWaits {
    param($Link)
    if (@($Link.Changes | Where-Object { $_.Account -ieq $Link.HostName }).Count -gt 0) { return @() }
    $waits = @(Get-LinkLeftOut -Link $Link | Where-Object { $_.ToNodeMissing.Count -gt 0 -or -not $Link.HostFlag })
    return @($waits | ForEach-Object { "$($_.Name)" })
}

# Marks the nodes that are left out of the writing: a node that could not be asked and that still
# lacks something. Nothing is written for it: no change of its account, and none of its names goes
# onto this host's account. What a node can lack: its names on this host's account, the delegation
# on its own account, and the setting of this host while that is not written either ($HostWaits:
# no node confirmed). A node that could not be asked and has all it needs is not left out.
function Set-ClusterLinkLeftOut {
    param($Link, [bool]$HostWaits)
    foreach ($row in @($Link.Nodes)) {
        $lacks = ($row.ToNodeMissing.Count -gt 0 -or $row.FromNodeMissing.Count -gt 0 -or -not $row.NodeFlag -or $HostWaits)
        $row.LeftOut = ([bool]$row.Unasked -and $lacks)
    }
}
