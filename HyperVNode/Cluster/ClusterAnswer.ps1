# The cluster asked itself. Find-Cluster asks under the name that was given, and whatever answers
# there says which cluster it is and which nodes it has. That first answer must not decide alone
# whose nodes may confirm: a node of any failover cluster truthfully says that it is a node of its
# own cluster, so a first answer that named another cluster and some of its nodes would get those
# nodes the two-way delegation. So the identity of the cluster is anchored in Active Directory:
#  1. the cluster that the first answer names has its own computer account in the domain of this
#     host, and that account carries a full name;
#  2. the cluster is confirmed by its own nodes: each node that the first answer names is asked,
#     over a session that demands Kerberos, under the full name of its own computer account
#     (Read-ClusterNodeOwnAnswer), which computer it is, which cluster it is a node of and which nodes
#     that cluster has. Kerberos proves the computer that answers owns that account. Every node that
#     answers must be that computer, name the cluster, and give the same list of nodes; at least one
#     must answer. The cluster's network name itself cannot be asked this way: it belongs to the
#     cluster's account, and the node that answers under it signs in under its own (0x80090322, on
#     every failover cluster). The list must hold computer names, not the cluster's own name;
#  3. the name that was given (its short form) is that cluster or one of the nodes it lists itself;
#  4. every node that the first answer named is one that the cluster lists itself.
# The nodes of the link are then the nodes that the cluster lists itself; each of them still says
# itself which computer it is and which cluster it belongs to (Get-NodeClusterAnswer). Until the
# cluster has confirmed itself, no node is looked up or asked, and nothing is written. Names are compared without regard to case
# (ordinal: a sign that only looks like a letter does not pass).

# True when $Name is one of $Names, compared without regard to case.
function Test-ClusterNameIn {
    param([string]$Name, [string[]]$Names)
    foreach ($n in @($Names)) {
        if ([string]::Equals("$n", $Name, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

# The computer account of the cluster that the first answer names, in the domain of this host.
# Returns @{ Error; Ad }. No account, an account whose full name does not fit it (Get-DirectoryComputer
# does not take it), and an account without a full name are the error of the link.
function Get-ClusterOwnAccount {
    param($Link)
    $name = "$($Link.Cluster.Name)"
    $ad = Get-DirectoryComputer -Name $name -Domain $Link.Domain -Server $Link.Server
    $only = 'The wizard links only a cluster that Active Directory knows under its name: nothing is written.'
    if (-not $ad.Found) { return @{ Error = "the cluster $name`: $($ad.Error). $only"; Ad = $null } }
    if (-not $ad.Dns) {
        $why = 'its computer account carries no full name in Active Directory, and the cluster is asked only under that name'
        return @{ Error = "the cluster $name`: $why. $only"; Ad = $null }
    }
    return @{ Error = ''; Ad = $ad }
}

# One node that the first answer names, asked itself: the full name of its computer account in Active
# Directory, and over a session to that name that demands Kerberos which computer it is, which cluster
# it is a node of and which nodes that cluster has. Returns @{ Fault; Kerberos; Node; Own; Cluster;
# Nodes }: Fault says why it could not be asked ('' when it answered), Own is @{ Computer; Dns }.
function Read-ClusterNodeOwnAnswer {
    param($Link, [string]$Node)
    $out = @{ Fault = ''; Kerberos = $false; Node = $Node; Own = $null; Cluster = $null; Nodes = @() }
    $ad = Get-DirectoryComputer -Name $Node -Domain $Link.Domain -Server $Link.Server
    if (-not $ad.Found) { $out.Fault = "$Node`: $($ad.Error)"; return $out }
    if (-not $ad.Dns) { $out.Fault = "$Node`: its computer account carries no full name"; return $out }
    try {
        $read = Read-KerberosCluster -Fqdn "$($ad.Dns)" -ClassName 'MSCluster_Cluster', 'MSCluster_Node', 'Win32_ComputerSystem'
        $cs = @($read['Win32_ComputerSystem']) | Select-Object -First 1
        $out.Own = @{ Computer = "$($cs.Name)"; Dns = "$($cs.DNSHostName)" }
        $out.Cluster = @($read['MSCluster_Cluster']) | Select-Object -First 1
        $out.Nodes = @($read['MSCluster_Node'])
    }
    catch {
        $out.Fault = "$Node ($($ad.Dns)): $(Get-NodeAskFault -Problem $_)"
        $out.Kerberos = Test-NodeKerberosFault -Problem $_
    }
    return $out
}

# The node names of a list of nodes, upper case, sorted, as one text: two lists are the same when
# their texts are.
function Get-ClusterNodeListText {
    param([object[]]$Nodes)
    return (@(@($Nodes) | ForEach-Object { "$($_.Name)".ToUpperInvariant() } | Sort-Object) -join ', ')
}

# What one node said itself ($Said, from Read-ClusterNodeOwnAnswer), against the cluster that the first
# answer names ($Name) and the nodes that an earlier node gave ($Seen; none for the first node that
# answered). Returns the error of the link, or ''.
function Get-ClusterNodeOwnError {
    param($Said, [string]$Name, [object[]]$Seen)
    $node = "$($Said.Node)"
    $tail = 'nothing is written. Have the cluster looked at before anything else.'
    if (-not $Said.Own -or -not (Test-NodeOwnComputer -Own $Said.Own -Node $node)) {
        return "the computer that answers under the account of the node $node is '$(Get-RefusedNameText "$($Said.Own.Computer)")', not $node`: $tail"
    }
    $itsCluster = "$($Said.Cluster.Name)"
    if (-not [string]::Equals($itsCluster, $Name, [System.StringComparison]::OrdinalIgnoreCase)) {
        return "the node $node, asked itself under its own account, is a node of the cluster '$(Get-RefusedNameText $itsCluster)', not of $Name`: $tail"
    }
    if (@($Seen).Count -eq 0) { return '' }
    $before = Get-ClusterNodeListText -Nodes $Seen
    $now = Get-ClusterNodeListText -Nodes $Said.Nodes
    if ($before -eq $now) { return '' }
    return "the nodes of the cluster $Name do not agree on its nodes: one names $before, the node $node names $now`: $tail"
}

# The error of a cluster that none of its nodes confirmed: which node could not be asked and why.
# Never a reason to go on without their answer.
function Get-ClusterNoNodeError {
    param([string]$Name, [string[]]$Faults, [bool]$Kerberos)
    $text = "none of the nodes that the cluster $Name names could be asked itself under its own account ($(@($Faults) -join '; ')). " +
        'The wizard links only a cluster that its own nodes confirm, with Kerberos: nothing is written.'
    if ($Kerberos) {
        $text += ' For each node, check that its full name resolves to it, that the clocks of this host and the node agree, and that ' +
            'no other account holds the name HTTP/<its full name> (setspn -Q).'
    }
    return $text
}

# The cluster as its own nodes say it (see the head of this file): every node that the first answer
# names is asked itself; one that cannot be asked is passed over, one that answers must confirm the
# cluster and agree on its nodes. Returns @{ Error; Cluster; Nodes }: the cluster as the first node
# that answered gave it, and its list of nodes.
function Read-ClusterOwnAnswer {
    param($Link)
    $out = @{ Error = ''; Cluster = $null; Nodes = @() }
    $faults = @()
    $kerberos = $false
    foreach ($n in @($Link.Cluster.Nodes)) {
        $said = Read-ClusterNodeOwnAnswer -Link $Link -Node "$($n.Name)"
        if ($said.Fault) { $faults += $said.Fault; $kerberos = $kerberos -or $said.Kerberos; continue }
        $out.Error = Get-ClusterNodeOwnError -Said $said -Name "$($Link.Cluster.Name)" -Seen $out.Nodes
        if ($out.Error) { return $out }
        if (-not $out.Cluster) { $out.Cluster = $said.Cluster; $out.Nodes = @($said.Nodes) }
    }
    if (-not $out.Cluster) { $out.Error = Get-ClusterNoNodeError -Name "$($Link.Cluster.Name)" -Faults $faults -Kerberos $kerberos }
    return $out
}

# What the cluster said itself, checked: it names itself and at least one node, every name in it is
# a computer name, it gives the name $Name that the first answer gave, and its list of nodes holds
# node computers only: not its own name (a node of the link gets the two-way delegation, and the
# name of the cluster belongs to no node). $Asked is the name that was given. Returns the error of
# the link, or ''.
function Get-ClusterOwnAnswerError {
    param([string]$Asked, [string]$Name, [string]$Fqdn, $Own)
    $self = "the cluster $Name ($Fqdn), as its own nodes say it,"
    if (-not $Own.Cluster -or @($Own.Nodes).Count -eq 0) { return "$self names no cluster nodes: nothing is written." }
    $bad = Get-ClusterNameError -Asked $Fqdn -Cluster $Own.Cluster -Nodes $Own.Nodes
    if ($bad) { return $bad }
    $said = "$($Own.Cluster.Name)"
    if (-not [string]::Equals($said, $Name, [System.StringComparison]::OrdinalIgnoreCase)) {
        $asked = Get-RefusedNameText $Asked
        return "'$asked' answers as the cluster $Name, but $self answers as the cluster '$said'. The wizard links only a cluster that " +
            "answers under its own account: nothing is written. Have the computer that answers under '$asked' looked at before anything else."
    }
    if (-not (Test-ClusterNameIn -Name $Name -Names @($Own.Nodes | ForEach-Object { "$($_.Name)" }))) { return '' }
    return "$self names itself among its nodes. The name of a cluster is no node, and the wizard writes delegation only for the " +
        'computers that are its nodes: nothing is written. Have the cluster looked at before anything else.'
}

# What the name that was given ($Asked) and the first answer must fit, now that the cluster has said
# itself which nodes it has ($Own). Returns the error of the link, or ''.
function Get-ClusterAnswerFitError {
    param($Link, [string]$Asked, [string]$Fqdn, $Own)
    $name = "$($Link.Cluster.Name)"
    $asked = Get-RefusedNameText $Asked
    $short = ("$Asked" -split '\.')[0]
    $own = @($Own.Nodes | ForEach-Object { "$($_.Name)".ToUpperInvariant() })
    $tail = "nothing is written. Have the computer that answers under '$asked' looked at before anything else."
    if (-not (Test-ClusterNameIn -Name $short -Names (@($name) + $own))) {
        return "'$asked' was asked, and the cluster $name answered: as its own nodes say it ($Fqdn), $name has " +
            "the nodes $($own -join ', '), and '$asked' is neither that cluster nor one of its nodes. " +
            "The wizard links only the cluster that was named: $tail"
    }
    $extra = @(@($Link.Cluster.Nodes) | Where-Object { -not (Test-ClusterNameIn -Name "$($_.Name)" -Names $own) })
    if ($extra.Count -eq 0) { return '' }
    $them = 'it'
    if ($extra.Count -gt 1) { $them = 'them' }
    return "'$asked' names $(@($extra | ForEach-Object { Get-RefusedNameText "$($_.Name)" }) -join ', ') among the nodes of the cluster $name, " +
        "but $name, as its own nodes say it ($Fqdn), does not have $them (its nodes: $($own -join ', ')). " +
        "So that answer named a computer that does not belong to the cluster: $tail"
}

# The cluster as the link uses it once it has confirmed itself: its name, the full name of its
# account in Active Directory and the domain of that name, and the nodes it lists itself (sorted by
# name, in the form Find-Cluster gives them).
function New-ConfirmedCluster {
    param($Cluster, [string]$Fqdn, [object[]]$Nodes)
    $domain = ''
    if ($Fqdn -match '^[^.]+\.(.+)$') { $domain = $Matches[1] }
    $rows = @($Nodes | Sort-Object Name | ForEach-Object { ConvertTo-ClusterNode -Node $_ -Domain $domain })
    return @{ Error = ''; Name = "$($Cluster.Name)"; Fqdn = $Fqdn; Domain = $domain; AdDomain = "$($Cluster.AdDomain)"; Nodes = $rows }
}

# Confirms the cluster that the first answer names (see the head of this file) and puts it into the
# link: the cluster with the nodes it lists itself, and the flags and adminCount of its account (the
# stops at a domain controller and at a protected account look at that account too). $Asked is the
# name that was given. Returns the error of the link, or '' when the cluster is confirmed.
function Confirm-ClusterAnswer {
    param($Link, [string]$Asked)
    $account = Get-ClusterOwnAccount -Link $Link
    if ($account.Error) { return $account.Error }
    $fqdn = "$($account.Ad.Dns)"
    $own = Read-ClusterOwnAnswer -Link $Link
    if (-not $own.Error) { $own.Error = Get-ClusterOwnAnswerError -Asked $Asked -Name $Link.Cluster.Name -Fqdn $fqdn -Own $own }
    if (-not $own.Error) { $own.Error = Get-ClusterAnswerFitError -Link $Link -Asked $Asked -Fqdn $fqdn -Own $own }
    if ($own.Error) { return $own.Error }
    $Link.ClusterUac = [int64]$account.Ad.Uac
    $Link.ClusterAdminCount = [int]$account.Ad.AdminCount
    $Link.Cluster = New-ConfirmedCluster -Cluster $Link.Cluster -Fqdn $fqdn -Nodes $own.Nodes
    return ''
}

# The stop of phase 2 at the cluster's own account, right after the cluster confirmed itself: an
# account that is a domain controller (0x2000, or 0x4000000 for a read-only one) or protected
# (adminCount 1) ends the link before this host or any node is looked up or asked. Returns
# 'DomainController', 'Protected' or ''. Phase 2 then says so with the lines of its stops
# (Stop-LinkAtDomainController, Stop-LinkAtProtectedAccount), which read the same flags.
function Get-ClusterLinkStop {
    param($Link)
    if (([int64]$Link.ClusterUac -band 0x4002000) -ne 0) { return 'DomainController' }
    if ([int]$Link.ClusterAdminCount -eq 1) { return 'Protected' }
    return ''
}
