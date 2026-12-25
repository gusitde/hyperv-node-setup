# What step 16 reads: two clusters, the one that the VMs leave and the one that takes them. Everything here only
# reads, and reads from this server: a cluster and its nodes are asked themselves (CIM, and the commands of
# Hyper-V and of the cluster with -ComputerName or -Cluster), as step 5 of chapter 1 asks them. No remote session is
# opened. A read that fails is kept with its reason: nothing is taken as read.

# The settings of the move engine that a move by copy uses, at their defaults: how long a VM may take to shut
# down, how often a wait reads, how long Hyper-V is given to settle after an order, and how a copy is compared (by
# its SHA-256). A VM of a cluster is a server at work: it gets an hour to shut down (StopMinutes), for its updates.
function Get-AcrossSettings {
    $cfg = @{}
    foreach ($key in 'GuestStopMinutes', 'PollSeconds', 'SettleSeconds') { $cfg[$key] = [int](Get-SettingSpec -Key $key).Default }
    $cfg.CopyVerify = "$((Get-SettingSpec -Key 'CopyVerify').Default)"
    $cfg.StopMinutes = 60
    return $cfg
}

# Why a node takes no part in a move, or '': it is a server of the other cluster by now (Across/Names.ps1), its cluster
# lists it no more, or does not show it as up, it could not be read, or this server does not reach its files (TCP 445: the
# files of a VM travel through the administrative share of a node).
function Get-AcrossNodeWhy {
    param($Node)
    if ("$($Node.Now)") { return "it is $($Node.Now) by now: both clusters name the service tag $($Node.Tag) for it" }
    if ($Node.Gone) { return 'its cluster lists it no more' }
    if ("$($Node.State)" -ne 'Up') { return "its cluster shows it as $("$($Node.State)".ToLowerInvariant())" }
    if (-not $Node.Facts.Known) { return "it could not be read ($($Node.Facts.Error))" }
    if (-not $Node.Port445) { return 'it does not answer on TCP 445 from this server, so its files cannot be reached' }
    return ''
}

# One node as step 16 keeps it: its name, its full name, its state in its cluster, what it says about itself (the
# facts of a node as chapter 1 reads them: its Windows and its edition number, the configuration versions it runs,
# its switches), whether its file port answers, and Why: the reason it takes no part, '' when it does. Own, Twin,
# Now, Tag, Gone and Joined: Across/Names.ps1.
function New-AcrossNode {
    param($Found)
    $node = @{ Name = "$($Found.Name)"; Own = "$($Found.Name)"; Twin = $false; Now = ''; Tag = ''
        Fqdn = "$($Found.Fqdn)"; State = "$($Found.State)"; Port445 = $false; Why = ''; Gone = [bool]$Found.Gone; Joined = $false
        Facts = @{ Known = $false; Error = 'it is not up'; Versions = @(); Switches = @(); SwitchTypes = @{}; Sku = ''; Os = ''; Build = '' } }
    if ($node.State -eq 'Up') {
        $node.Facts = Get-NodeFacts -Fqdn $node.Fqdn
        $node.Port445 = [bool](Test-TcpPort -ComputerName $node.Fqdn -Port 445)
    }
    $node.Why = Get-AcrossNodeWhy -Node $node
    return $node
}

# The nodes of a cluster that take part in a move.
function Get-AcrossUsable {
    param($Cluster)
    return @($Cluster.Nodes | Where-Object { $_ -and -not "$($_.Why)" })
}

# The state of every node of both clusters, read again: a node that was down at the scan may be up by now, and run a VM. A node
# whose state has changed is read anew, and one that has joined its cluster since the scan is read and asked from now on. One that its
# cluster lists no more counts as down (Gone): its full name can lead to the same server with another system, as a node of the other
# cluster, and what that one answers is not what is meant. A cluster that does not say it now leaves what was read before. Each node is
# found by the name that its cluster gives it, and keeps the one that this step gave it (Across/Names.ps1); a node that is up again is no
# server of the other cluster.
function Read-AcrossStates {
    param($Scan)
    foreach ($cluster in @($Scan.From, $Scan.To)) {
        try { $now = @(Get-ClusterNode -Cluster "$($cluster.Address)" -ErrorAction Stop) } catch { continue }
        foreach ($node in @($cluster.Nodes | Where-Object { $_ })) {
            $own = Get-AcrossOwn -Node $node
            $is = @($now | Where-Object { "$($_.Name)" -eq $own })[0]
            $state = "$($is.State)"
            $gone = (-not $is -and $now.Count -gt 0)
            if ($gone) { $state = 'Down' }
            if (-not $state -or ($gone -and "$($node.Now)") -or ($state -eq "$($node.State)" -and $gone -eq [bool]$node.Gone)) { continue }
            $new = New-AcrossNode -Found @{ Name = $own; Fqdn = "$($node.Fqdn)"; State = $state; Gone = $gone }
            foreach ($key in @($new.Keys | Where-Object { @('Name', 'Own', 'Twin') -notcontains $_ })) { $node[$key] = $new[$key] }
        }
        $cluster.Nodes = @($cluster.Nodes) + @(Read-AcrossJoined -Cluster $cluster -Now $now)
    }
    Set-AcrossNames -Scan $Scan
}

# The nodes that a cluster names now ($Now) and the scan does not know: they joined since then (Joined). Their full name is made from
# their name and the domain of the nodes that are known.
function Read-AcrossJoined {
    param($Cluster, [object[]]$Now)
    $known = @($Cluster.Nodes | Where-Object { $_ } | ForEach-Object { Get-AcrossOwn -Node $_ })
    $domain = "$(@($Cluster.Nodes)[0].Fqdn)" -replace '\A[^.]+', ''
    foreach ($node in @($Now | Where-Object { "$($_.Name)" -and $known -notcontains "$($_.Name)" })) {
        $new = New-AcrossNode -Found @{ Name = "$($node.Name)"; Fqdn = "$("$($node.Name)".ToLowerInvariant())$domain"; State = "$($node.State)" }
        $new.Joined = $true
        $new
    }
}

# Where a VM is now (Find-MoveVM), asked on this server and on the nodes of both clusters. The nodes that take no part in a
# move are asked too: on a node that its cluster shows as paused, or whose files this server does not reach, a VM can lie, and
# run, all the same, and one VM must never run twice. A node that its cluster shows as down is not asked, nor one that is up
# and could not be read; the state that counts is the one of now (Read-AcrossStates). Unread names who takes part and did not
# answer; Unasked (@{ Name; Why } each) holds every other node that was not asked or did not answer: whoever reads the result
# says so. A node that is a server of the other cluster by now is asked there, and nobody waits for it here.
function Find-AcrossVm {
    param($Scan, [string]$Id)
    Read-AcrossStates -Scan $Scan
    $nodes = @(@($Scan.From.Nodes) + @($Scan.To.Nodes) | Where-Object { $_ -and -not "$($_.Now)" })
    $silent = { param($node) "$($node.State)" -eq 'Down' -or ("$($node.State)" -eq 'Up' -and -not $node.Facts.Known) }
    $mute = @($nodes | Where-Object { & $silent $_ } | ForEach-Object { "$($_.Name)" })
    $where = Find-MoveVM -Id $Id -Nodes @($nodes | Where-Object { $mute -notcontains "$($_.Name)" })
    $mute += @($where.Unread | Where-Object { $_ })
    $aside = @($nodes | Where-Object { "$($_.Why)" -and $mute -contains "$($_.Name)" })
    $names = @($aside | ForEach-Object { "$($_.Name)" })
    $where.Unasked = @($aside | ForEach-Object { @{ Name = "$($_.Name)"; Why = "$($_.Why)" } })
    $where.Unread = @($where.Unread | Where-Object { $_ -and $names -notcontains "$_" })
    return $where
}

# The nodes that were not asked for a VM (Unasked of Find-AcrossVm), each as a sentence without its full stop.
function Get-AcrossUnaskedSaid {
    param([object[]]$Unasked)
    foreach ($node in @($Unasked | Where-Object { $_ })) { "whether it is on $($node.Name) is not known ($($node.Why))" }
}

# The clusters that have a role for a VM which none of their nodes shows (@{ Cluster; Name; Why; State; Owner; Asked; Stopped }
# each; $Where: Find-AcrossVm). A role that was stopped as a whole (Stopped) takes its VM out of Hyper-V (measured on a real Azure
# Local system): its files are there, no node names it, and it is there again, and can run, once the role is started. Any other
# role is on its Owner, a node that was not asked (Asked), or that does not show the VM: it may run there. Why: the cluster could
# not be asked for a role of the VM.
function Get-AcrossHeld {
    param($Scan, [string]$Id, $Where)
    $mute = @(@($Where.Unread) + @($Where.Unasked | Where-Object { $_ } | ForEach-Object { "$($_.Name)" }) | Where-Object { $_ })
    foreach ($cluster in @($Scan.From, $Scan.To)) {
        if (@($cluster.Nodes | Where-Object { $_ -and @($Where.Nodes) -contains "$($_.Name)" }).Count -gt 0) { continue }
        $role = Get-MoveRoleState -Cluster "$($cluster.Address)" -Id $Id -Vm $null
        if ("$($role.State)" -eq 'none') { continue }
        $owner = Get-AcrossNameOf -Cluster $cluster -Own "$($role.Group.Owner)"
        $asked = ($mute -notcontains $owner)
        @{ Cluster = "$($cluster.Name)"; Name = "$($role.Group.Name)"; Why = "$($role.Why)"; State = "$($role.Group.State)"
            Owner = $owner; Asked = $asked; Stopped = ($asked -and "$($role.Group.State)" -eq 'Offline') }
    }
}

# These clusters, each as a sentence without its full stop.
function Get-AcrossHeldSaid {
    param([object[]]$Held)
    foreach ($one in @($Held | Where-Object { $_ })) {
        if ("$($one.Why)") { "whether $($one.Cluster) has a cluster role for it could not be read ($("$($one.Why)".TrimEnd('.')))"; continue }
        $said = "$($one.Cluster) has a cluster role for it ('$($one.Name)')"
        if ($one.Stopped) { "$said and shows it on no node: that role is stopped"; continue }
        $how = 'and that node does not show it'
        if (-not $one.Asked) { $how = 'and that node was not asked' }
        "$said, which is $("$($one.State)".ToLowerInvariant()) on $($one.Owner), $how"
    }
}

# Who could not be asked for a VM, as the end of a sentence that says where it is, or ''.
function Get-AcrossMuteEnd {
    param($Where)
    $end = ''
    $unread = @($Where.Unread | Where-Object { $_ })
    if ($unread.Count -gt 0) { $end = "; not asked: $($unread -join ', ') (no answer)" }
    return "$end$(Get-MoveOthersText -Others $Where.Unasked)"
}

# The risk of whatever puts a VM to work again while a node could not be asked for it, or nothing.
function Get-AcrossTwiceRisk {
    param($Where)
    $blind = @(Get-AcrossUnaskedSaid -Unasked $Where.Unasked)
    if ($blind.Count -gt 0) { "$($blind -join '; '): one VM must never run twice." }
}

# A node of a cluster that answers for it: found among the computers that lie where the name of the cluster lies in
# the directory ($Place); a computer that takes no connection on TCP 5985 within a second and a half is passed.
# Returns @{ Node; Found } with the answer of the cluster through that node; $null when the cluster was typed (no
# place), or when none of them answers as a node of it.
function Find-AcrossClusterNode {
    param([string]$Name, [string]$Place)
    if (-not $Place) { return $null }
    $want = ("$Name" -split '\.')[0].ToUpperInvariant()
    try { $guesses = @(Get-ChapterTwoClusterNodeGuesses -Place $Place) } catch { return $null }
    foreach ($guess in $guesses) {
        if (-not (Test-ChapterTwoRemotePort -Server $guess)) { continue }
        $found = Find-Cluster -Name $guess
        if ("$($found.Name)" -eq $want) { return @{ Node = $guess; Found = $found } }
    }
    return $null
}

# A cluster as Find-Cluster answers, asked under its own name first. When that name does not answer (the network
# name of a cluster belongs to the cluster's own account, and Kerberos refuses it with 0x80090322: seen on a real
# Azure Local system), the cluster is asked through one of its nodes: one found next to its name in the directory,
# else one that is typed. That answer counts only when the node names the cluster that was meant.
function Find-AcrossCluster {
    param([string]$Name, [string]$Place = '')
    $found = Find-Cluster -Name $Name
    if (-not "$($found.Error)") { return $found }
    Write-Line 'INFO' "$Name does not answer under its own name ($($found.Error)); it is asked through one of its nodes."
    $hit = Find-AcrossClusterNode -Name $Name -Place $Place
    if ($hit) { Write-Line 'INFO' "$Name is read through its node $($hit.Node)."; return $hit.Found }
    Write-Explain @("Was $Name chosen by mistake? Then press Enter until the scan ends: r starts it again, with the question for the cluster.")
    $node = Read-ClusterTypedName -Ask "The name of one node of $Name"
    $again = Find-Cluster -Name $node
    if ("$($again.Error)") { return $again }
    if ("$($again.Name)" -ne ("$Name" -split '\.')[0].ToUpperInvariant()) {
        return @{ Error = "$node is a node of the cluster $($again.Name), not of ${Name}: nothing more was read"; Name = ''; Fqdn = ''; Nodes = @() }
    }
    Write-Line 'INFO' "$Name is read through its node $node."
    return $again
}

# A cluster, asked for itself and its nodes under the name that was chosen or typed (Find-AcrossCluster: through
# one of its nodes when its own name does not answer). Returns @{ Name; Fqdn; Address; Nodes }: Address is the name
# that its cluster commands are sent to (its own full name, or one of its nodes when its management does not answer
# under its name: seen on a real Azure Local system). Throws with a plain sentence when the cluster does not answer.
function Get-AcrossCluster {
    param([string]$Name, [string]$Place = '')
    $found = Find-AcrossCluster -Name $Name -Place $Place
    if ("$($found.Error)") { throw "$($found.Error)" }
    $cluster = @{ Name = "$($found.Name)"; Fqdn = "$($found.Fqdn)"; Address = "$($found.Name)"
        Nodes = @($found.Nodes | ForEach-Object { New-AcrossNode -Found $_ }) }
    if (Test-ClusterTools) {
        $link = @{ Cluster = @{ Name = $cluster.Name; Fqdn = $cluster.Fqdn } }
        $cluster.Address = Get-MoveClusterAddress -Link $link -Nodes @(Get-AcrossUsable -Cluster $cluster)
    }
    return $cluster
}

# Asks which cluster is meant (from the clusters that the directory knows, or a typed name) and reads it. One that cannot be
# read ends the task. The moves that an earlier run left open for it are asked about first: a cluster that was taken down
# never answers again, and nobody could close them any more (Across/LeftEnd.ps1).
function Read-AcrossCluster {
    param([string]$Question, [string]$Ask)
    $choice = Read-ClusterChoice -Question $Question -Ask $Ask
    try { return (Get-AcrossCluster -Name "$($choice.Name)" -Place "$($choice.Place)") }
    catch {
        $why = $_
        Confirm-AcrossLeftUnread -Name "$($choice.Name)"
        throw $why
    }
}

# The nodes of a cluster that take part and do not run Azure Local, each as "<name> runs <its Windows>": the
# edition is told by its number, as chapter 1 tells it (Move/Pair.ps1), never by its name.
function Get-AcrossOtherEditions {
    param($Cluster)
    $other = @(Get-AcrossUsable -Cluster $Cluster | Where-Object { "$($_.Facts.Sku)" -ne $script:AzureLocalSku })
    return @($other | ForEach-Object { "$($_.Name) runs $($_.Facts.Os)" })
}

# The VMs of every node that takes part, as the move engine of chapter 1 reads them (Get-MoveRows: the facts of
# the report's list, the cards, the disk files). A node whose VMs cannot be read is kept in $Problems with the
# reason: its VMs are then not listed, and the scan says so.
function Get-AcrossRows {
    param($Cluster, [hashtable]$Problems)
    $rows = @()
    foreach ($node in @(Get-AcrossUsable -Cluster $Cluster)) {
        try { $rows += @(Get-MoveRows -Fqdn "$($node.Fqdn)" -Side 'cluster' -Label "$($node.Name)") }
        catch { $Problems["$($node.Name)"] = "its VMs could not be read: $(Get-MoveErrorLine $_)" }
    }
    return $rows
}

# Whether Azure Local's cloud layer (MOC) runs on a cluster: yes when the service wssdagent is on a node that takes
# part, and also when a node could not be asked (any VM may then have been made in Azure); no when every such
# node was asked and has none.
function Get-AcrossCloud {
    param($Cluster)
    $state = 'no'
    foreach ($node in @(Get-AcrossUsable -Cluster $Cluster)) {
        if ("$((Get-NodeArcAgent -Fqdn "$($node.Fqdn)").State)" -ne 'no') { $state = 'yes' }
    }
    return $state
}

# The node on which a VM of the list is: the node of the cluster that the VMs leave whose name the row carries.
function Get-AcrossRowNode {
    param($Scan, $Row)
    return @($Scan.From.Nodes | Where-Object { "$($_.Name)" -eq "$($Row.computer)" })[0]
}
