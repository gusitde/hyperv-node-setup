# The findings of the Checks tab about the path between the cluster and this host.
# A move from the cluster to this host connects to THIS HOST (TCP 6600 for the live migration,
# TCP 445 for the VM's storage). The nodes' own ports matter only for a move back to the cluster.

# What a move into this host needs of this host: live migration on, and the two ports let in.
function Add-ReportInboundCheck {
    param($Checks, $Data)
    $in = $Data.host.inbound
    if (-not $in) { return }
    $shut = @()
    if ("$($in.port6600)" -ne 'open') { $shut += "TCP 6600 ($($in.port6600))" }
    if ("$($in.port445)" -ne 'open') { $shut += "TCP 445 ($($in.port445))" }
    if (-not $in.migrationOn) {
        $detail = 'A move into this host cannot start. Step 1 turns it on (task 1.5).'
        Add-ReportCheck -Checks $Checks -Level 'FAIL' -Area 'Path' -Title 'Live migration is off on this host' -Detail $detail -Vms @()
    }
    if ($shut.Count -gt 0) {
        $detail = 'A move from the cluster connects to this host on TCP 6600 (the live migration) and TCP 445 (the storage of the VM).' +
            ' Step 1 adds the two rules (task 1.3); a domain policy can still close them.'
        Add-ReportCheck -Checks $Checks -Level 'FAIL' -Area 'Path' -Title "This host's firewall does not let in $($shut -join ' and ')" -Detail $detail -Vms @()
    }
    if (-not $in.migrationOn -or $shut.Count -gt 0) { return }
    $nets = 'any network'
    if (-not $in.anyNetwork) { $nets = "the network(s) $(@($in.networks) -join ', ')" }
    $title = 'This host accepts a move: live migration is on, TCP 6600 and 445 are let in'
    Add-ReportCheck -Checks $Checks -Level 'PASS' -Area 'Path' -Title $title -Detail "It takes live migrations on $nets." -Vms @()
}

# The findings about the nodes: live migration off on a node, its own ports, its sign-in method. That method counts for a
# move that Hyper-V makes itself, not for the copy between two editions of Windows (twoEditions).
function Add-ReportNodeChecks {
    param($Checks, $Data)
    Add-ReportNetworkCheck -Checks $Checks -Data $Data
    $read = @($Data.nodes | Where-Object { $_.scanned -and $_.auth })
    $off = @($read | Where-Object { -not $_.migrationOn } | ForEach-Object { $_.name })
    if ($off.Count -gt 0) {
        $detail = "A node with live migration off does not send its VMs. The cluster's administrator turns it on (on Azure Local: Network ATC)."
        Add-ReportCheck -Checks $Checks -Level 'FAIL' -Area 'Path' -Title "Live migration is off on $($off -join ', ')" -Detail $detail -Vms @()
    }
    $closed = @($Data.nodes | Where-Object { $_.state -eq 'Up' -and (-not $_.port6600 -or -not $_.port445) } | ForEach-Object { $_.name })
    if ($closed.Count -gt 0) {
        $detail = 'This matters only for a move from this host back to the cluster: such a move connects to the node.' +
            " A move from the cluster to this host does not use the node's ports." +
            ' On Azure Local the cluster takes live migrations on its own networks only (Network ATC decides which).'
        $title = "TCP 6600 or 445 does not answer on $($closed -join ', ') from this host"
        Add-ReportCheck -Checks $Checks -Level 'WARN' -Area 'Path' -Title $title -Detail $detail -Vms @()
    }
    $credssp = @($read | Where-Object { $_.auth -ne 'Kerberos' -and -not $_.twoEditions } | ForEach-Object { $_.name })
    if ($credssp.Count -eq 0) { return }
    $detail = 'With CredSSP a move from such a node works only when it is started while signed in on that node itself.' +
        " For a move started from elsewhere the node must sign in with Kerberos: the cluster's administrator sets it."
    $title = "Live migration signs in with CredSSP on $($credssp -join ', ')"
    Add-ReportCheck -Checks $Checks -Level 'WARN' -Area 'Path' -Title $title -Detail $detail -Vms @()
}

# The finding about constrained delegation between this host and every node. The nodes of a cluster run one edition of
# Windows: when one of them runs another edition than this host, VMs move by copy, and no delegation is needed.
function Add-ReportDelegationCheck {
    param($Checks, $Data)
    if (@($Data.nodes).Count -eq 0) { return }
    if (@($Data.nodes | Where-Object { $_.twoEditions }).Count -gt 0) {
        $title = 'Constrained delegation is not needed: VMs move by copy'
        Add-ReportCheck -Checks $Checks -Level 'PASS' -Area 'Path' -Title $title -Detail $script:MoveEditionsLinkLine -Vms @()
        return
    }
    $open = @($Data.nodes | Where-Object { -not $_.delegationTo -or -not $_.delegationFrom } | ForEach-Object { $_.name })
    if ($open.Count -gt 0) {
        $detail = 'On the first page choose step 2: it sets it both ways, one computer account at a time.'
        $title = "Constrained delegation is not complete for $($open -join ', ')"
        Add-ReportCheck -Checks $Checks -Level 'FAIL' -Area 'Path' -Title $title -Detail $detail -Vms @()
        return
    }
    $detail = 'Kerberos, any authentication protocol, for cifs and the Microsoft Virtual System Migration Service.'
    Add-ReportCheck -Checks $Checks -Level 'PASS' -Area 'Path' -Title 'Constrained delegation is set both ways for every node' -Detail $detail -Vms @()
    if (-not $Data.meta.accountBlock) { return }
    $detail = 'Active Directory never lets a server act for such an account: a move that it starts from a third computer fails to sign in,' +
        ' although the delegation is right. Start the moves while signed in on the source node, or with another administrator account.'
    $title = "The account that scanned ($($Data.meta.account)) $($Data.meta.accountBlock)"
    Add-ReportCheck -Checks $Checks -Level 'WARN' -Area 'Path' -Title $title -Detail $detail -Vms @()
}

# A node that sends live migrations only on networks this host does not listen on. It is said only
# when both sides name their networks: a side that takes any network cannot be judged from here.
function Add-ReportNetworkCheck {
    param($Checks, $Data)
    $in = $Data.host.inbound
    if (-not $in -or $in.anyNetwork -or @($in.networks).Count -eq 0) { return }
    $mine = @($in.networks)
    $named = @($Data.nodes | Where-Object { $_.scanned -and $_.auth -and -not $_.anyNetwork -and @($_.networks).Count -gt 0 })
    $apart = @($named | Where-Object { $own = @($_.networks); @($mine | Where-Object { $own -contains $_ }).Count -eq 0 } | ForEach-Object { $_.name })
    if ($apart.Count -eq 0) { return }
    $detail = "This host takes live migrations on $($mine -join ', ') only, and these nodes send theirs on other networks." +
        ' A move works only when the node reaches this host there: check the routing, or give this host a network in common (the setting MigrationNetwork).'
    Add-ReportCheck -Checks $Checks -Level 'WARN' -Area 'Path' -Title "No migration network in common with $($apart -join ', ')" -Detail $detail -Vms @()
}

# The finding about a transfer rate that was measured: what it is, and how far it can be trusted.
function Add-ReportMeasuredCheck {
    param($Checks, $Path)
    $noWrite = ([double]$Path.diskWriteMBps -le 0)
    $volume = "this host's data volume takes $(Format-Number $Path.diskWriteMBps) MB/s"
    if ($noWrite) { $volume = "the write rate of this host's data volume could not be measured" }
    $rates = @($Path.node, (Format-Number $Path.downloadMBps), (Format-Number $Path.uploadMBps), $volume)
    $title = 'Transfer measured with {0}: {1} MB/s from the node, {2} MB/s to it; {3}' -f $rates
    $detail = "A test file of $($Path.sizeMB) MB, written to and read from the node's system drive under its management name (SMB)." +
        " A real move reads the VMs from the cluster's storage and may use other network cards: take the figure as a floor, not as a promise."
    $level = 'PASS'
    if (-not $Path.direct) { $level = 'WARN'; $detail += ' On one pass the file cache could not be left out: that figure may be too high.' }
    if ($Path.capped) { $detail += ' A figure above what the link can carry was cut to the link speed.' }
    if ($noWrite) { $level = 'WARN'; $detail += ' The move time rests on the network rate alone.' }
    Add-ReportCheck -Checks $Checks -Level $level -Area 'Path' -Title $title -Detail $detail -Vms @()
    if ([double]$Path.diskWriteMBps -le 0 -or [double]$Path.diskWriteMBps -ge [double]$Path.downloadMBps) { return }
    $slow = @((Format-Number $Path.diskWriteMBps), (Format-Number $Path.downloadMBps))
    $title = "This host's data volume is the slowest stage: {0} MB/s against {1} MB/s from the network" -f $slow
    $detail = 'The move takes as long as the volume needs to write. A parity volume (RAID 5) writes slowly: that also slows the VMs later.'
    Add-ReportCheck -Checks $Checks -Level 'WARN' -Area 'Path' -Title $title -Detail $detail -Vms @()
}

# The finding about the transfer rate: measured, tried without success, or not measured.
function Add-ReportTransferChecks {
    param($Checks, $Data)
    $path = $Data.path
    if ($path.measured) { Add-ReportMeasuredCheck -Checks $Checks -Path $path; return }
    $assumed = "The move time rests on an assumption: $($Data.policy.assumedLinkPercent) % of the link speed ($(Format-Number $path.linkGbps 1) Gbps," +
        ' the fastest connected card of the slower side, which need not be the card a move uses).'
    if ($path.error) {
        Add-ReportCheck -Checks $Checks -Level 'WARN' -Area 'Path' -Title 'The transfer test did not work' -Detail "$($path.error). $assumed" -Vms @()
        return
    }
    $detail = "$assumed For a measured rate choose step 3 again and say yes to the transfer test."
    Add-ReportCheck -Checks $Checks -Level 'INFO' -Area 'Path' -Title 'The transfer rate was not measured' -Detail $detail -Vms @()
}

# The findings about the path: this host's own readiness, the nodes, the delegation, the rate.
function Add-ReportPathChecks {
    param($Checks, $Data)
    Add-ReportInboundCheck -Checks $Checks -Data $Data
    Add-ReportNodeChecks -Checks $Checks -Data $Data
    Add-ReportDelegationCheck -Checks $Checks -Data $Data
    Add-ReportTransferChecks -Checks $Checks -Data $Data
}
