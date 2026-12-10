# What a cluster node still needs on its own side before a move, and how ready it is. The needs of
# a node are made in one place and used three times: the dry run of phase 2 (its sentences), step
# 2.6 and the readiness list (its short words). So the three cannot say different things.
# The wizard never changes a cluster node: each need names who changes it.

# One need of a node. Level: FAIL stops a move with that node, WARN is worth a look. Short: the
# words for a row of a list. Long: the sentence of the dry run.
function New-NodeNeed {
    param([string]$Level, [string]$Short, [string]$Long)
    return @{ Level = $Level; Short = $Short; Long = $Long }
}

# The delegation that is missing between this host and one node (phase 2 sets it).
function Get-NodeLinkNeeds {
    param($Node, [bool]$HostFlag)
    $missing = 'constrained delegation from {0} to {1} is missing (phase 2)'
    $needs = @()
    if ($Node.ToNodeMissing.Count -gt 0 -or -not $HostFlag) {
        $text = $missing -f 'this host', $Node.Name
        $needs += New-NodeNeed -Level 'FAIL' -Short $text -Long $text
    }
    if ($Node.FromNodeMissing.Count -gt 0 -or -not $Node.NodeFlag) {
        $text = $missing -f $Node.Name, 'this host'
        $needs += New-NodeNeed -Level 'FAIL' -Short $text -Long $text
    }
    return $needs
}

# The ports of one node that do not answer from this host. They matter for a move from this host
# back to the cluster; a move from the cluster to this host does not use them.
function Get-NodePortNeeds {
    param($Node)
    $back = 'a move from this host back to the cluster would not connect (a move from the cluster to this host does not need it)'
    $short = 'TCP {0} does not answer from this host (matters for a move back to the cluster)'
    $atc = 'On Azure Local the cluster takes live migrations on its own networks only (Network ATC decides which)'
    $needs = @()
    if (-not $Node.Port6600) {
        $needs += New-NodeNeed -Level 'WARN' -Short ($short -f 6600) -Long "$($Node.Name) does not answer on TCP 6600 from this host: $back. $atc"
    }
    if (-not $Node.Port445) {
        $needs += New-NodeNeed -Level 'WARN' -Short ($short -f 445) -Long "$($Node.Name) does not answer on TCP 445 (SMB) from this host: $back"
    }
    return $needs
}

# What a node that could be read lacks for the test VM: its configuration version, and a switch of
# the same name.
function Get-NodeVMNeeds {
    param($Cfg, $Node)
    $name = "$($Node.Name)"
    $needs = @()
    $versions = @($Node.Facts.Versions)
    if ($versions.Count -gt 0 -and $versions -notcontains "$($Cfg.TargetVersion)") {
        $long = "$name does not run VMs of configuration version $($Cfg.TargetVersion) (it runs $($versions -join ', '))"
        $needs += New-NodeNeed -Level 'WARN' -Short "version $($Cfg.TargetVersion) is not supported there" -Long $long
    }
    if ($Cfg.SwitchName -and @($Node.Facts.Switches) -notcontains "$($Cfg.SwitchName)") {
        $long = "$name has no virtual switch named '$($Cfg.SwitchName)' (it has: $(@($Node.Facts.Switches) -join ', ')): " +
            'Hyper-V refuses a move to it until a switch of that name is there, or the VM gets another switch as part of the move'
        $needs += New-NodeNeed -Level 'WARN' -Short "no switch named '$($Cfg.SwitchName)' there" -Long $long
    }
    return $needs
}

# What the live-migration settings of one node still need. A node whose settings could not be read
# is named for that only. Live migration switched off is the one need that stops a move: the node
# then sends no VM.
function Get-NodeSettingNeeds {
    param($Cfg, $Node)
    $name = "$($Node.Name)"
    $facts = $Node.Facts
    if (-not $facts.Known) {
        $long = "$name could not be read ($($facts.Error)): its live-migration settings are not checked"
        return @(New-NodeNeed -Level 'WARN' -Short "its settings could not be read ($($facts.Error))" -Long $long)
    }
    $needs = @()
    if (-not $facts.MigEnabled) {
        $long = "live migration is off on $($name): it does not send its VMs until the cluster's administrator turns it on"
        $needs += New-NodeNeed -Level 'FAIL' -Short 'live migration is off there' -Long $long
    }
    $auth = "$($facts.Auth)"
    if ($auth -and $auth -ne 'Kerberos') {
        $long = "$name signs in to live migration with $($auth): a move from it works only when started while signed in on " +
            "$name itself; for a move started from elsewhere the cluster's administrator sets Kerberos there"
        $needs += New-NodeNeed -Level 'WARN' -Short "sign-in $auth there (a move started from elsewhere needs Kerberos)" -Long $long
    }
    return @($needs) + @(Get-NodeVMNeeds -Cfg $Cfg -Node $Node)
}

# What the nodes of a link still need on their own side, node by node: the list of the dry run of
# phase 2. On Azure Local the live-migration settings belong to the cluster (Network ATC), so each
# sentence names who changes it. The delegation is not in this list: phase 2 itself sets it. A node
# that is left out is not linked until it answers (its account line of the dry run says so), so its
# sentence here does not say that it can be linked.
function Get-ClusterNeeds {
    param($Cfg, $Link)
    $needs = @()
    foreach ($n in @($Link.Nodes)) {
        if ($n.State -ne 'Up') {
            $long = "$($n.Name) is $($n.State): it can be linked in Active Directory, but it could not be checked"
            if ($n.LeftOut) { $long = "$($n.Name) is $($n.State): it could not be checked" }
            $needs += New-NodeNeed -Level 'WARN' -Short "$($n.State): not checked" -Long $long
            continue
        }
        $needs += @(Get-NodePortNeeds -Node $n)
        $needs += @(Get-NodeSettingNeeds -Cfg $Cfg -Node $n)
    }
    return $needs
}

# What the readiness list says about one node: Result (PASS, WARN or FAIL) and the sentence of its
# row. FAIL is what stops a move; WARN is a node that is not up, or something to look at.
function Get-ClusterNodeReadiness {
    param($Cfg, $Node, [bool]$HostFlag = $true)
    if ($Node.State -ne 'Up') { return @{ Result = 'WARN'; Detail = "$($Node.State): not checked" } }
    $needs = @(Get-NodeLinkNeeds -Node $Node -HostFlag $HostFlag) + @(Get-NodePortNeeds -Node $Node) + @(Get-NodeSettingNeeds -Cfg $Cfg -Node $Node)
    $fail = @($needs | Where-Object { $_.Level -eq 'FAIL' } | ForEach-Object { $_.Short })
    $warn = @($needs | Where-Object { $_.Level -eq 'WARN' } | ForEach-Object { $_.Short })
    if ($fail.Count -gt 0) { return @{ Result = 'FAIL'; Detail = ((@($fail) + @($warn)) -join '; ') } }
    if ($warn.Count -gt 0) { return @{ Result = 'WARN'; Detail = ($warn -join '; ') } }
    $ok = 'up, TCP 6600 and 445 open, delegation both ways, live migration on with Kerberos, ' +
        "switch and version $($Cfg.TargetVersion) present"
    return @{ Result = 'PASS'; Detail = $ok }
}

# What the readiness list says about a node that makes a pair of two editions with this server
# (Move/Pair.ps1): VMs move there by copy, which needs neither the delegation nor live migration. A
# copy does need the node up and read (it is, or it would be no such pair), its TCP 445 (its
# administrators' share), and the configuration version and the switch of the test VM there.
function Get-ClusterNodeCopyReadiness {
    param($Cfg, $Node)
    $warn = @(Get-NodeVMNeeds -Cfg $Cfg -Node $Node | ForEach-Object { $_.Short })
    if (-not $Node.Port445) { $warn = @('TCP 445 does not answer from this host (a move by copy needs it)') + $warn }
    if ($warn.Count -gt 0) { return @{ Result = 'WARN'; Detail = ((@($warn) + @($script:MoveEditionsNoLink)) -join '; ') } }
    return @{ Result = 'PASS'; Detail = "up, TCP 445 open, switch and version $($Cfg.TargetVersion) present; $($script:MoveEditionsNoLink)" }
}

# The readiness rows of a linked cluster: one per node. $Add is the row writer of the report.
function Add-ClusterReadiness {
    param($Cfg, $Link, [scriptblock]$Add)
    foreach ($n in @($Link.Nodes)) {
        if ($n.TwoEditions) { $verdict = Get-ClusterNodeCopyReadiness -Cfg $Cfg -Node $n }
        else { $verdict = Get-ClusterNodeReadiness -Cfg $Cfg -Node $n -HostFlag ([bool]$Link.HostFlag) }
        & $Add "Node $($n.Name)" $verdict.Result $verdict.Detail
    }
}
