# The link between this host and the cluster, read only: nodes, accounts, ports, settings.

# What one cluster node says about itself for a move. Read only (remote CIM and Hyper-V reads).
function Get-NodeFacts {
    param([string]$Fqdn)
    $f = @{ Known = $false; Error = ''; Os = ''; Build = ''; MigEnabled = $false; Auth = ''; AnyNet = $false; Nets = @(); Versions = @(); Switches = @() }
    try {
        $os = Get-CimInstance -ComputerName $Fqdn -ClassName Win32_OperatingSystem -ErrorAction Stop
        $f.Os = "$($os.Caption)".Trim()
        $f.Build = "$($os.BuildNumber)"
        $h = Get-VMHost -ComputerName $Fqdn -ErrorAction Stop
        $f.MigEnabled = [bool]$h.VirtualMachineMigrationEnabled
        $f.Auth = "$($h.VirtualMachineMigrationAuthenticationType)"
        $f.AnyNet = [bool]$h.UseAnyNetworkForMigration
        $f.Nets = @(Get-VMMigrationNetwork -ComputerName $Fqdn -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Subnet)" })
        $f.Versions = @(Get-VMHostSupportedVersion -ComputerName $Fqdn -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Version)" })
        $f.Switches = @(Get-VMSwitch -ComputerName $Fqdn -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Name)" })
        $f.Known = $true
    }
    catch { $f.Error = ("$($_.Exception.Message)" -split "`r?`n")[0] }
    return $f
}

# This host's side of a link: its domain, and why it cannot be linked at all (it is in no domain, or
# a local account is signed in). Returns @{ Error; Domain }.
function Get-ClusterLinkHostDomain {
    $out = @{ Error = ''; Domain = '' }
    $cs = Get-CimInstance -ClassName Win32_ComputerSystem
    if (-not $cs.PartOfDomain) {
        $out.Error = 'this host is not in a domain: constrained delegation needs this host and the cluster in Active Directory'
        return $out
    }
    $out.Domain = "$($cs.Domain)".ToLowerInvariant()
    $account = Get-CurrentAccount
    if ($account -and $account -like "$env:COMPUTERNAME\*") {
        $out.Error = "you are signed in with the local account $account. Sign in with a domain account that is an administrator " +
            'of this server and of the cluster nodes, then choose phase 2 again'
    }
    return $out
}

# What stands between this host and the cluster that was found: the host is one of its nodes, or
# the cluster's computers are not known to be in the Active Directory domain of this host. In
# another domain the nodes have no computer account here, and an account of the same short name in
# this host's domain would be ANOTHER computer. So the domain of the cluster must be read and be
# this host's: when it is another one, or could not be read, nothing is looked up or written.
# Returns the reason, or '' when they can be linked.
function Get-ClusterLinkObstacle {
    param($Link)
    $cluster = $Link.Cluster
    if (@($cluster.Nodes | Where-Object { $_.Name -ieq $Link.HostName }).Count -gt 0) {
        return "this host is itself a node of the cluster $($cluster.Name): there is nothing to link"
    }
    if (-not $cluster.AdDomain) {
        return "the Active Directory domain of the cluster $($cluster.Name) could not be read (its computers did not say which domain " +
            "they are in). The link is made only when it is the domain of this host ($($Link.Domain)): nothing was looked up or written. " +
            'Choose phase 2 again; when it stays so, check that your account may read WMI on the cluster nodes'
    }
    if ("$($cluster.AdDomain)" -ine "$($Link.Domain)") {
        return "the cluster $($cluster.Name) is in the domain $($cluster.AdDomain), this host in $($Link.Domain): " +
            'this kind of constrained delegation works only inside one domain'
    }
    return ''
}

# The computer account of one node in this host's domain. The cluster is in that domain: the link
# was refused before otherwise (Get-ClusterLinkObstacle). Returns @{ Error; Ad; Fqdn }.
function Get-ClusterNodeAccount {
    param($Node, $Link)
    $out = @{ Error = ''; Ad = $null; Fqdn = "$($Node.Fqdn)" }
    $ad = Get-DirectoryComputer -Name $Node.Name -Domain $Link.Domain -Server $Link.Server
    if (-not $ad.Found) {
        $out.Error = "the node $($Node.Name): $($ad.Error). This kind of constrained delegation works only when the node's computer " +
            "account is in the domain of this host ($($Link.Domain))"
        return $out
    }
    $out.Ad = $ad
    if ($ad.Dns) { $out.Fqdn = "$($ad.Dns)" }
    return $out
}

# One node for the link: its computer account, the delegation missing on both sides, its ports and
# facts. Returns @{ Error; Row; Changes }: Changes holds the change to the node's own account, if any.
function Get-ClusterLinkNode {
    param($Node, $Link, $HostAd, $HostSpns, [bool]$Running)
    $out = @{ Error = ''; Row = $null; Changes = @() }
    $account = Get-ClusterNodeAccount -Node $Node -Link $Link
    if ($account.Error) { $out.Error = $account.Error; return $out }
    $ad = $account.Ad
    $fqdn = $account.Fqdn
    $toNode = @(Get-MissingSpns -Have $HostAd.Targets -Need (Get-MoveSpns -Short $Node.Name -Fqdn $fqdn))
    $fromNode = @(Get-MissingSpns -Have $ad.Targets -Need $HostSpns)
    $nodeFlag = (([int64]$ad.Uac -band $script:UacAnyProtocol) -ne 0)
    if ($fromNode.Count -gt 0 -or -not $nodeFlag) {
        $out.Changes += New-DelegationChange -Ad $ad -Add $fromNode -HasFlag $nodeFlag -To $Link.HostName
    }
    $up = ($Node.State -eq 'Up')
    $p6600 = $false; $p445 = $false
    $facts = @{ Known = $false; Error = 'not read' }
    if ($up) {
        $p6600 = Test-TcpPort -ComputerName $fqdn -Port 6600
        $p445 = Test-TcpPort -ComputerName $fqdn -Port 445
        if ($Running) { $facts = Get-NodeFacts -Fqdn $fqdn }
    }
    $out.Row = [pscustomobject]@{ Name = $Node.Name; Fqdn = $fqdn; State = $Node.State; Port6600 = $p6600; Port445 = $p445
        ToNodeMissing = $toNode; FromNodeMissing = $fromNode; NodeFlag = $nodeFlag; Uac = [int64]$ad.Uac; Facts = $facts }
    return $out
}

# Reads every node into the link: the rows, then the changes (this host's account first). A node
# without a computer account ends the reading: the link then carries the error, no row, no change.
function Add-ClusterLinkNodes {
    param($Link, $HostAd, [bool]$Running)
    $hostSpns = Get-MoveSpns -Short $Link.HostName -Fqdn $Link.HostFqdn
    $hostAdd = @()
    $hostTo = @()
    $nodeChanges = @()
    $rows = @()
    foreach ($n in $Link.Cluster.Nodes) {
        $read = Get-ClusterLinkNode -Node $n -Link $Link -HostAd $HostAd -HostSpns $hostSpns -Running $Running
        if ($read.Error) { $Link.Error = $read.Error; return }
        if ($read.Row.ToNodeMissing.Count -gt 0) { $hostAdd += $read.Row.ToNodeMissing; $hostTo += $n.Name }
        $nodeChanges += $read.Changes
        $rows += $read.Row
    }
    $Link.Nodes = $rows
    if ($hostAdd.Count -gt 0 -or -not $Link.HostFlag) {
        $Link.Changes += New-DelegationChange -Ad $HostAd -Add $hostAdd -HasFlag $Link.HostFlag -To ($hostTo -join ', ')
    }
    $Link.Changes += $nodeChanges
}

# Everything the link between this host and the cluster needs, read only: the cluster and its nodes,
# the computer accounts in Active Directory, the ports, and each node's live-migration settings.
# Returns @{ Error; Cluster; HostName; HostFqdn; HostFlag; Domain; Nodes; Changes }.
function Get-ClusterLink {
    param($Cfg, [bool]$Running)
    $link = @{ Error = ''; Cluster = $null; HostName = "$env:COMPUTERNAME".ToUpperInvariant(); HostFqdn = ''; HostFlag = $false
        HostUac = [int64]0; Domain = ''; Server = ''; Nodes = @(); Changes = @() }
    $here = Get-ClusterLinkHostDomain
    $link.Domain = $here.Domain
    if ($here.Error) { $link.Error = $here.Error; return $link }
    $cluster = Find-Cluster -Name $Cfg.ClusterName
    if ($cluster.Error) { $link.Error = $cluster.Error; return $link }
    $link.Cluster = $cluster
    $obstacle = Get-ClusterLinkObstacle -Link $link
    if ($obstacle) { $link.Error = $obstacle; return $link }
    $link.Server = Get-WritableDomainController
    $hostAd = Get-DirectoryComputer -Name $link.HostName -Domain $link.Domain -Server $link.Server
    if (-not $hostAd.Found) { $link.Error = $hostAd.Error; return $link }
    $link.HostFqdn = $hostAd.Dns
    if (-not $link.HostFqdn) { $link.HostFqdn = ("$env:COMPUTERNAME.$($link.Domain)").ToLowerInvariant() }
    $link.HostFlag = (([int64]$hostAd.Uac -band $script:UacAnyProtocol) -ne 0)
    $link.HostUac = [int64]$hostAd.Uac
    Add-ClusterLinkNodes -Link $link -HostAd $hostAd -Running $Running
    return $link
}

# One node of the link as its line in the CLUSTER section.
function ConvertTo-ClusterLinkTableRow {
    param($Node, $HostFlag)
    $up = ($Node.State -eq 'Up')
    $lm = '-'
    if ($up -and $Node.Facts.Known) { $lm = $(if ($Node.Facts.MigEnabled) { 'on' } else { 'OFF' }) + ", $($Node.Facts.Auth)" }
    elseif ($up) { $lm = 'not read' }
    $os = ''
    if ($Node.Facts.Known) { $os = "$($Node.Facts.Os) ($($Node.Facts.Build))" }
    return [pscustomobject]@{ Node = $Node.Name; State = $Node.State
        'TCP 6600' = $(if (-not $up) { '-' } elseif ($Node.Port6600) { 'open' } else { 'CLOSED' })
        'TCP 445' = $(if (-not $up) { '-' } elseif ($Node.Port445) { 'open' } else { 'CLOSED' })
        'Live migration' = $lm
        'This host to node' = $(if ($Node.ToNodeMissing.Count -eq 0 -and $HostFlag) { 'set' } else { 'to set' })
        'Node to this host' = $(if ($Node.FromNodeMissing.Count -eq 0 -and $Node.NodeFlag) { 'set' } else { 'to set' })
        System = $os }
}

# The CLUSTER section: one line per node.
function Show-ClusterLink {
    param($Link)
    Write-Table (@($Link.Nodes) | ForEach-Object { ConvertTo-ClusterLinkTableRow -Node $_ -HostFlag $Link.HostFlag })
}
