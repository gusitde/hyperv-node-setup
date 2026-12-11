# The link between this host and the cluster, read only: nodes, accounts, ports, settings.

# What one cluster node says about itself for a move. Read only (remote CIM and Hyper-V reads).
# The port of Windows Remote Management is tried first: a node that does not answer there cannot be
# read, and each of the reads below would wait for its own time-out before saying so. $Open is what
# that port said when the node was asked before (Get-NodeClusterAnswer): it is then not tried again.
# Sku is the edition number of its Windows (406: Azure Local), read with its name (Move/Pair.ps1).
function Get-NodeFacts {
    param([string]$Fqdn, $Open = $null)
    $f = @{ Known = $false; Reachable = $true; Error = ''; Os = ''; Build = ''; MigEnabled = $false; Auth = ''; AnyNet = $false; Nets = @()
        Versions = @(); Switches = @(); SwitchTypes = @{}; Sku = '' }
    if ($null -eq $Open) { $Open = Test-TcpPort -ComputerName $Fqdn -Port 5985 }
    if (-not $Open) {
        $f.Reachable = $false
        $f.Error = 'it does not answer on Windows Remote Management (TCP 5985)'
        return $f
    }
    try {
        $os = Get-CimInstance -ComputerName $Fqdn -ClassName Win32_OperatingSystem -ErrorAction Stop
        $f.Os = "$($os.Caption)".Trim()
        $f.Build = "$($os.BuildNumber)"
        $f.Sku = "$($os.OperatingSystemSKU)"
        $h = Get-VMHost -ComputerName $Fqdn -ErrorAction Stop
        $f.MigEnabled = [bool]$h.VirtualMachineMigrationEnabled
        $f.Auth = "$($h.VirtualMachineMigrationAuthenticationType)"
        $f.AnyNet = [bool]$h.UseAnyNetworkForMigration
        $f.Nets = @(Get-VMMigrationNetwork -ComputerName $Fqdn -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Subnet)" })
        $f.Versions = @(Get-VMHostSupportedVersion -ComputerName $Fqdn -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Version)" })
        $sw = @(Get-VMSwitch -ComputerName $Fqdn -ErrorAction SilentlyContinue)
        $f.Switches = @($sw | ForEach-Object { "$($_.Name)" })
        foreach ($one in $sw) { $f.SwitchTypes["$($one.Name)"] = "$($one.SwitchType)" }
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

# The row of one node in the link: its state, its ports and facts, what is missing on both sides,
# its account flags, and what the node said itself. Unasked is why it could not be asked ('' when
# it confirmed that it is a node of the cluster); LeftOut is set when all nodes are read. The ports
# of a move and the facts are read from a node that is up. The port of Windows Remote Management
# was tried when the node was asked ($Said.Open): the facts are read with that answer.
# Only a yes counts as confirmed. Anything else is a node that was not asked, and it never goes
# without a reason: the reason is what keeps its account and its names out of the changes. Retry
# says what must happen before it can be asked again (see Get-NodeClusterAnswer, Get-LinkAgainText).
# TwoEditions is set once every node is read: the node and this server make a pair of two editions
# (Set-ClusterLinkEditions).
function New-ClusterLinkRow {
    param($Node, [string]$Fqdn, $Ad, $Said, [bool]$Running, [string[]]$ToNode, [string[]]$FromNode)
    $p6600 = $false; $p445 = $false
    $facts = @{ Known = $false; Error = 'not read' }
    if ($Node.State -eq 'Up') {
        $p6600 = Test-TcpPort -ComputerName $Fqdn -Port 6600
        $p445 = Test-TcpPort -ComputerName $Fqdn -Port 445
        if ($Running) { $facts = Get-NodeFacts -Fqdn $Fqdn -Open $Said.Open }
    }
    $unasked = ''
    if ($Said.Said -ne 'yes') { $unasked = "$($Said.Why)".Trim() }
    if ($Said.Said -ne 'yes' -and -not $unasked) { $unasked = 'it gave no answer' }
    return [pscustomobject]@{ Name = $Node.Name; Fqdn = $Fqdn; State = $Node.State; Port6600 = $p6600; Port445 = $p445
        ToNodeMissing = @($ToNode); FromNodeMissing = @($FromNode); NodeFlag = (([int64]$Ad.Uac -band $script:UacAnyProtocol) -ne 0)
        Uac = [int64]$Ad.Uac; AdminCount = [int]$Ad.AdminCount; Facts = $facts; Unasked = $unasked; LeftOut = $false; TwoEditions = $false
        Retry = $(if ($Said.Said -eq 'yes') { '' } else { "$($Said.Retry)" }) }
}

# One node for the link: its computer account, what the node says itself, the delegation missing on
# both sides, its ports and facts. Returns @{ Error; Denied; Row; Changes }: Changes holds the change
# to the node's own account, if any. A node that the cluster shows as Up and that answers without
# naming this cluster, or as a computer of another name, is the error of the whole link (Denied: the
# node's own answer refused it). A node in any other state that does so is taken as
# a node that could not be asked, with its answer as the reason (ConvertTo-NodeNotUpAnswer). For a
# node that could not be asked there is no change: nothing is written for a node until it has said
# itself that it belongs to the cluster. The node is asked under the full name of its account in
# Active Directory ($ad.Dns), never under a name that the cluster gave.
function Get-ClusterLinkNode {
    param($Node, $Link, $HostAd, $HostSpns, [bool]$Running)
    $out = @{ Error = ''; Denied = $false; Row = $null; Changes = @() }
    $account = Get-ClusterNodeAccount -Node $Node -Link $Link
    if ($account.Error) { $out.Error = $account.Error; return $out }
    $ad = $account.Ad
    $fqdn = $account.Fqdn
    $said = Get-NodeClusterAnswer -Fqdn "$($ad.Dns)" -Cluster $Link.Cluster.Name -Node $Node.Name
    if ($said.Said -eq 'no' -and $Node.State -eq 'Up') {
        $out.Error = Get-NodeDenialError -Node $Node.Name -Fqdn $fqdn -Cluster $Link.Cluster.Name -Why $said.Why
        $out.Denied = $true
        return $out
    }
    if ($said.Said -eq 'no') { $said = ConvertTo-NodeNotUpAnswer -Said $said -State $Node.State }
    $toNode = @(Get-MissingSpns -Have $HostAd.Targets -Need (Get-MoveSpns -Short $Node.Name -Fqdn $fqdn))
    $fromNode = @(Get-MissingSpns -Have $ad.Targets -Need $HostSpns)
    $nodeFlag = (([int64]$ad.Uac -band $script:UacAnyProtocol) -ne 0)
    if ($said.Said -eq 'yes' -and ($fromNode.Count -gt 0 -or -not $nodeFlag)) {
        $out.Changes += New-DelegationChange -Ad $ad -Add $fromNode -HasFlag $nodeFlag -To $Link.HostName
    }
    $out.Row = New-ClusterLinkRow -Node $Node -Fqdn $fqdn -Ad $ad -Said $said -Running $Running -ToNode $toNode -FromNode $fromNode
    return $out
}

# Reads every node into the link: the rows, then the changes (this host's account first). A node
# without a computer account, or one that is Up and says itself that it does not belong to the
# cluster, ends the reading: the link then carries the error, no row, no change (and Refused, when
# the node's own answer refused it). The names of a node that could
# not be asked do not go onto this host's account, and this host's account is not changed at all
# while no node has confirmed.
function Add-ClusterLinkNodes {
    param($Link, $HostAd, [bool]$Running)
    $hostSpns = Get-MoveSpns -Short $Link.HostName -Fqdn $Link.HostFqdn
    $hostAdd = @()
    $hostTo = @()
    $nodeChanges = @()
    $rows = @()
    foreach ($n in $Link.Cluster.Nodes) {
        $read = Get-ClusterLinkNode -Node $n -Link $Link -HostAd $HostAd -HostSpns $hostSpns -Running $Running
        if ($read.Error) { $Link.Error = $read.Error; $Link.Refused = [bool]$read.Denied; return }
        if (-not $read.Row.Unasked -and $read.Row.ToNodeMissing.Count -gt 0) { $hostAdd += $read.Row.ToNodeMissing; $hostTo += $n.Name }
        $nodeChanges += $read.Changes
        $rows += $read.Row
    }
    $Link.Nodes = $rows
    $confirmed = (@($rows | Where-Object { -not $_.Unasked }).Count -gt 0)
    if ($confirmed -and ($hostAdd.Count -gt 0 -or -not $Link.HostFlag)) {
        $Link.Changes += New-DelegationChange -Ad $HostAd -Add $hostAdd -HasFlag $Link.HostFlag -To ($hostTo -join ', ')
    }
    $Link.Changes += $nodeChanges
    Set-ClusterLinkLeftOut -Link $Link -HostWaits (-not $Link.HostFlag -and -not $confirmed)
}

# This host's own computer account into the link: its full name, its setting "any authentication
# protocol", its flags and adminCount. Returns the account, or $null when it was not found (the link
# then carries the error).
function Add-ClusterLinkHost {
    param($Link)
    $hostAd = Get-DirectoryComputer -Name $Link.HostName -Domain $Link.Domain -Server $Link.Server
    if (-not $hostAd.Found) { $Link.Error = $hostAd.Error; return $null }
    $Link.HostFqdn = $hostAd.Dns
    if (-not $Link.HostFqdn) { $Link.HostFqdn = ("$env:COMPUTERNAME.$($Link.Domain)").ToLowerInvariant() }
    $Link.HostFlag = (([int64]$hostAd.Uac -band $script:UacAnyProtocol) -ne 0)
    $Link.HostUac = [int64]$hostAd.Uac
    $Link.HostAdminCount = [int]$hostAd.AdminCount
    return $hostAd
}

# Everything the link between this host and the cluster needs, read only: the cluster and its nodes,
# the computer accounts in Active Directory, what the cluster and each node say themselves, the
# ports, and each node's live-migration settings. The cluster that answered is confirmed before any
# node is looked up (Confirm-ClusterAnswer): from there on the cluster and its nodes are what the
# cluster said itself, and this host must not be one of those nodes either. $ForWrite: the reading
# of phase 2 before its steps. A cluster whose own account is a domain controller or protected then
# ends the reading right there (Stop, see Get-ClusterLinkStop), before this host or any node is
# looked up or asked; the stops of phase 2 say so.
# Returns @{ Error; Refused; Stop; Cluster; HostName; HostFqdn; HostFlag; HostUac; HostAdminCount; ClusterUac; ClusterAdminCount;
# Domain; Server; Nodes; Changes; HostSku }. Refused: the error is a refusal of the identity check (the cluster
# did not confirm itself, or a node that is Up refused it). HostSku: the edition number of this
# server's Windows, read once the facts of a node were (Set-ClusterLinkEditions marks the nodes).
function Get-ClusterLink {
    param($Cfg, [bool]$Running, [bool]$ForWrite = $false)
    $link = @{ Error = ''; Refused = $false; Stop = ''; Cluster = $null; HostName = "$env:COMPUTERNAME".ToUpperInvariant(); HostFqdn = ''
        HostFlag = $false; HostUac = [int64]0; HostAdminCount = 0; ClusterUac = [int64]0; ClusterAdminCount = 0; Domain = ''; Server = ''
        Nodes = @(); Changes = @(); HostSku = '' }
    $here = Get-ClusterLinkHostDomain
    $link.Domain = $here.Domain
    if ($here.Error) { $link.Error = $here.Error; return $link }
    $cluster = Find-Cluster -Name $Cfg.ClusterName
    if ($cluster.Error) { $link.Error = $cluster.Error; return $link }
    $link.Cluster = $cluster
    $obstacle = Get-ClusterLinkObstacle -Link $link
    if ($obstacle) { $link.Error = $obstacle; return $link }
    $link.Server = Get-WritableDomainController
    $link.Error = Confirm-ClusterAnswer -Link $link -Asked "$($Cfg.ClusterName)"
    $link.Refused = [bool]$link.Error
    if (-not $link.Error -and $ForWrite) { $link.Stop = Get-ClusterLinkStop -Link $link }
    if (-not $link.Error -and -not $link.Stop) { $link.Error = Get-ClusterLinkObstacle -Link $link }
    if ($link.Error -or $link.Stop) { return $link }
    $hostAd = Add-ClusterLinkHost -Link $link
    if ($hostAd) { Add-ClusterLinkNodes -Link $link -HostAd $hostAd -Running $Running }
    Set-ClusterLinkEditions -Link $link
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
