# Finding the Azure Local cluster and its nodes (read only).

# TRUSTED_TO_AUTH_FOR_DELEGATION in userAccountControl: "use any authentication protocol". Live
# migration needs it on Windows Server 2016 and later ("Kerberos only" is not enough there).
$script:UacAnyProtocol = 0x1000000

# Why the cluster did not answer, in words an administrator can act on. $ErrorId is the error's
# FullyQualifiedErrorId: it carries the error number, which is the same in every language of
# Windows; the message text is not.
function Get-ClusterReadError {
    param([string]$Name, [string]$Message, [string]$ErrorId = '')
    $m = ("$Message" -split "`r?`n")[0]
    if ($m.Length -gt 300) { $m = $m.Substring(0, 300) }
    $all = "$ErrorId $m"
    $give = "Give the cluster's network name (the one Failover Cluster Manager and Get-Cluster show, not its name in Azure), or the name of one of its nodes."
    if ($Name -match '^[\d.]+$') { return "'$Name' is an address: Windows Remote Management signs in by name only. $give" }
    if ($all -match 'cannot be resolved|could not be resolved|No such host|Cannot find the computer|0x803381B9|0x80070035') {
        return "'$Name' was not found in DNS or Active Directory. $give"
    }
    if ($all -match 'Access is denied|0x80070005') {
        return "'$Name' refuses the account $(Get-CurrentAccount): it must be an administrator on the cluster nodes."
    }
    if ($all -match 'Invalid namespace|0x8004100E') { return "'$Name' answers, but it is not a failover cluster (no cluster service there)." }
    if ($all -match '0x80090322') {
        return "'$Name' could not be asked with Kerberos (0x80090322): the computer that answers under that name signs in under another " +
            "account. The network name of a failover cluster belongs to the cluster's own account, and not every cluster answers " +
            'under it: give the name of one of its nodes.'
    }
    if ($all -match 'TrustedHosts|not joined to a domain') {
        return "This host cannot sign in to '$Name' with Kerberos: is this host in the domain, and are you signed in with a domain account? ($m)"
    }
    if ($all -match 'WinRM|WS-Management|0x80338126|firewall') {
        return "'$Name' does not answer on Windows Remote Management (TCP 5985): check the name, the network path and the firewall. ($m)"
    }
    return "'$Name' could not be read: $m"
}

# The Azure Local machines that Active Directory knows (their computer accounts name the operating
# system), at most twelve names: a hint when a typed cluster name is not found.
function Get-DirectoryClusterMachines {
    try {
        $searcher = New-Object System.DirectoryServices.DirectorySearcher
        $searcher.Filter = '(&(objectCategory=computer)(|(operatingSystem=Azure Stack HCI*)(operatingSystem=Azure Local*)))'
        $searcher.SizeLimit = 12
        $null = $searcher.PropertiesToLoad.Add('name')
        return @($searcher.FindAll() | ForEach-Object { "$(@($_.Properties['name'])[0])" } | Where-Object { $_ } | Sort-Object)
    }
    catch { return @() }
}

# One node the way Find-Cluster hands it on: its name in upper case, its full name in the cluster's
# domain ('' = no domain known: the short name), and its state as a word (the cluster counts: 0 = Up).
function ConvertTo-ClusterNode {
    param($Node, [string]$Domain)
    $states = @{ '0' = 'Up'; '1' = 'Down'; '2' = 'Paused'; '3' = 'Joining' }
    $state = 'Unknown'
    if ($states.ContainsKey("$($Node.State)")) { $state = $states["$($Node.State)"] }
    $fqdn = "$($Node.Name)".ToLowerInvariant()
    if ($Domain) { $fqdn = "$fqdn.$Domain" }
    return [pscustomobject]@{ Name = "$($Node.Name)".ToUpperInvariant(); Fqdn = $fqdn; State = $state }
}

# The Active Directory domain of the computer that answers under a name ('' when it cannot be read,
# 'workgroup' names for a computer in no domain). For a cluster name this is the domain of its nodes.
# An answer that is no domain name counts as not read.
function Get-ComputerAdDomain {
    param([string]$Name)
    try {
        $cs = Get-CimInstance -ComputerName $Name -ClassName Win32_ComputerSystem -ErrorAction Stop
        $domain = "$($cs.Domain)".ToLowerInvariant()
        if ((Test-ComputerFqdn $domain) -or (Test-ComputerName $domain)) { return $domain }
        return ''
    }
    catch { return '' }
}

# Why a cluster's answer is not taken: the first name in it that is not a computer name, in a
# sentence; '' when every name is one: the cluster's own name, its full name (it may be empty) and
# each node's name. The names are used to find computer accounts and to write delegation, so
# nothing else may pass. $Asked is the name the cluster was asked under.
function Get-ClusterNameError {
    param([string]$Asked, $Cluster, [object[]]$Nodes)
    $bad = $null
    $full = "$($Cluster.Fqdn)"
    if ($full -and -not (Test-ComputerFqdn $full) -and -not (Test-ComputerName $full)) { $bad = $full }
    foreach ($name in (@($Nodes | ForEach-Object { "$($_.Name)" }) + @("$($Cluster.Name)"))) {
        if (-not (Test-ComputerName $name)) { $bad = $name }
    }
    if ($null -eq $bad) { return '' }
    return "'$Asked' answers with a name that is not a computer name ('$(Get-RefusedNameText $bad)'). " +
        'Nothing more is read from it, and nothing is written.'
}

# Asks the failover cluster for itself and its nodes (CIM, root\MSCluster: no cluster tools are
# needed on this host). $Name is the cluster's network name or one of its nodes. When the name is not known, or
# refuses Kerberos, the error names the Azure Local machines of the directory: one of them is the name to type.
# Returns @{ Error; Name; Fqdn; Domain; AdDomain; Nodes = @(Name, Fqdn, State) }: Domain is the DNS
# domain of the cluster's name, AdDomain the Active Directory domain its computers are in.
function Find-Cluster {
    param([string]$Name)
    $out = @{ Error = ''; Name = ''; Fqdn = ''; Domain = ''; AdDomain = ''; Nodes = @() }
    try {
        $c = @(Get-CimInstance -ComputerName $Name -Namespace 'root\MSCluster' -ClassName 'MSCluster_Cluster' -ErrorAction Stop) | Select-Object -First 1
        $n = @(Get-CimInstance -ComputerName $Name -Namespace 'root\MSCluster' -ClassName 'MSCluster_Node' -ErrorAction Stop)
    }
    catch {
        $out.Error = Get-ClusterReadError -Name $Name -Message $_.Exception.Message -ErrorId "$($_.FullyQualifiedErrorId)"
        if ($out.Error -match 'was not found in DNS|could not be asked with Kerberos') {
            $known = @(Get-DirectoryClusterMachines)
            if ($known.Count -gt 0) { $out.Error += " Azure Local machines that Active Directory knows: $($known -join ', ')." }
        }
        return $out
    }
    if (-not $c -or $n.Count -eq 0) { $out.Error = "'$Name' answers, but named no cluster nodes."; return $out }
    $out.Error = Get-ClusterNameError -Asked $Name -Cluster $c -Nodes $n
    if ($out.Error) { return $out }
    $out.Name = "$($c.Name)".ToUpperInvariant()
    $out.Fqdn = "$($c.Fqdn)".ToLowerInvariant()
    $domain = ''
    if ($out.Fqdn -match '^[^.]+\.(.+)$') { $domain = $Matches[1] }
    $out.Domain = $domain
    $out.AdDomain = Get-ComputerAdDomain -Name $Name
    $out.Nodes = @($n | Sort-Object Name | ForEach-Object { ConvertTo-ClusterNode -Node $_ -Domain $domain })
    return $out
}
