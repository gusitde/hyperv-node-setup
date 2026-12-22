# Where the VMs go on the cluster that takes them: one node and one workload volume, chosen once for a run, by
# number and never typed, with the lists and the rules of step 5 of chapter 1 (Move/Place.ps1): a volume that Azure
# Local keeps for itself is never offered, and one choice only is taken without a question. Then the place as
# the move engine judges it (its target), the folder of each VM there, and the switch for each switch name that
# the cards of the marked VMs are on and the node lacks.

# The node that takes the VMs: chosen from the nodes that take part; an INFO line names every other node with
# its reason. Throws when there is none, or when no choice was made.
function Select-AcrossNode {
    param($Cluster)
    foreach ($node in @($Cluster.Nodes | Where-Object { "$($_.Why)" })) {
        Write-Line 'INFO' "$($node.Name) is not offered as the destination: $($node.Why)."
    }
    $open = @(Get-AcrossUsable -Cluster $Cluster)
    $texts = @($open | ForEach-Object { "$($_.Name) ($($_.Fqdn))" })
    $pick = Select-MoveOne -What 'The node' -Question "Which node of $($Cluster.Name) takes the VMs?" -Values $open -Texts $texts
    if ($pick.Code -eq 1) { throw "no node of $($Cluster.Name) can take a VM: none is up, read, and reached on TCP 445 from this server" }
    if ($pick.Code -ne 0) { throw 'no node was chosen' }
    return $pick.Value
}

# The workload volume that takes the VMs, chosen from the volumes of the cluster that are online and not Azure
# Local's own, each shown with its free space and the room of its pool. Returns @{ Volume; All }: All is every
# volume that the cluster listed. Throws when there is none, or when no choice was made.
function Select-AcrossVolume {
    param($Cluster, $Node)
    $pick = Select-MoveVolume -Fqdn "$($Node.Fqdn)" -Cluster "$($Cluster.Address)" -Nodes @($Cluster.Nodes).Count
    if ($pick.Code -eq 1) { throw "$($Cluster.Name) offers no workload volume that a VM can go to: the lines above say why" }
    if ($pick.Code -ne 0) { throw 'no volume was chosen' }
    return @{ Volume = $pick.Value; All = @($pick.All) }
}

# The place as the move engine judges a VM against it, read now: the volume and the pool under it, the free memory
# of the node, the VMs that the node holds, the versions it runs, its switches, and the health of the storage.
# $Chosen: switch name of the source -> the switch chosen for it on the node ('' = not connected).
function Get-AcrossTarget {
    param($Scan, [hashtable]$Chosen = @{})
    $target = Get-NodeMoveTarget -Node $Scan.Node -Volume $Scan.Volume -Nodes @($Scan.To.Nodes).Count
    $target.Chosen = $Chosen
    return $target
}

# The other nodes of the cluster that takes the VMs, as one side: the VMs that every node which takes part holds,
# but for the chosen node (the place reads its own node). A VM of the same id, name or fixed MAC address there
# stops a move as it does on the chosen node, and is named with the cluster. A node whose VMs cannot be read is
# kept as unread: a twin cannot be ruled out there.
function Get-AcrossSide {
    param($Scan)
    $side = New-MoveTarget -Side 'cluster' -Label "$($Scan.To.Name)" -Fqdn '' -Versions @() -FreeGB $null -FreeMemoryGB $null -Rows @()
    foreach ($node in @(Get-AcrossUsable -Cluster $Scan.To | Where-Object { "$($_.Name)" -ne "$($Scan.Node.Name)" })) {
        $fqdn = "$($node.Fqdn)"
        $side.Rows = @($side.Rows) + @(Invoke-MoveRead -Target $side -What "the list of the VMs of $($node.Name)" -Read { Get-MoveNames -Fqdn $fqdn })
    }
    return $side
}

# What the other nodes of the cluster that takes the VMs hold against the move of one VM, as sentences.
function Get-AcrossSideReasons {
    param($Side, $Row)
    $found = @(Get-MoveTwinBlockers -Row $Row -Target $Side -Where $null)
    $unread = @($Side.Unread | Where-Object { $_ } | ForEach-Object { "$($_.What) could not be read: a VM of its id or name cannot be ruled out there" })
    return @($found) + @($unread)
}

# The folder of a VM on the volume: <the volume>\<the folder name of the VM>, as step 5 names it. '' when none can
# be named.
function Get-AcrossFolder {
    param($Scan, $Row)
    return "$((Get-MoveFolder -Volume $Scan.Volume -Volumes @($Scan.Volumes) -Row $Row -Origin $null -Fqdn "$($Scan.Node.Fqdn)").Folder)"
}

# The type of a switch of the node on which a VM of the list is (Private, Internal, External); '' when not read.
function Get-AcrossSwitchType {
    param($Scan, $Row, [string]$Name)
    $node = Get-AcrossRowNode -Scan $Scan -Row $Row
    if (-not $node) { return '' }
    return (Get-MoveSwitchType -Types $node.Facts.SwitchTypes -Name $Name)
}

# The switch names that the cards of some VMs are on and the node that takes them lacks, each with the first VM
# that has a card on it. A switch of Azure Local itself is left out: such a card stays not connected.
function Get-AcrossLostSwitches {
    param($Scan, [object[]]$Rows)
    $have = @($Scan.Node.Facts.Switches | Where-Object { $_ } | ForEach-Object { "$_" })
    $lost = [ordered]@{}
    foreach ($row in @($Rows | Where-Object { $_ })) {
        foreach ($card in @($row.cards | Where-Object { $_ -and "$($_.Switch)" })) {
            $name = "$($card.Switch)"
            if ($have -contains $name -or (Test-MovePlatformSwitch -Name $name) -or $lost.Contains($name)) { continue }
            $lost[$name] = $row
        }
    }
    return $lost
}

# The switch of the node for one switch name that it lacks: chosen by number from its switches; then the rule of
# chapter 1 for a private or internal switch that would go onto an external one (Confirm-MoveSwitchKindAt: the
# wizard never decides that alone). Returns the switch, or '' for cards that are left not connected.
function Select-AcrossSwitch {
    param($Scan, [string]$Name, $Row)
    $node = $Scan.Node
    $have = @($node.Facts.Switches | Where-Object { $_ } | ForEach-Object { "$_" })
    Write-Line 'INFO' "$($node.Name) has no switch named '$Name': a card on it needs another switch there."
    $ask = @{ What = "The switch on $($node.Name) for '$Name'"; Question = "Which switch of $($node.Name) for the cards on '$Name'?" }
    $pick = Select-MoveOne @ask -Values $have -Texts $have
    if ($pick.Code -eq 1) { throw "$($node.Name) shows no virtual switch: a card that needs one cannot be connected there" }
    if ($pick.Code -ne 0) { throw 'no switch was chosen' }
    $kinds = @{ Kind = (Get-AcrossSwitchType -Scan $Scan -Row $Row -Name $Name)
        ToKind = (Get-MoveSwitchType -Types $node.Facts.SwitchTypes -Name "$($pick.Value)") }
    $kind = Confirm-MoveSwitchKindAt -Name $Name -To "$($pick.Value)" -From "$($Row.computer)" -Dest "$($node.Name)" @kinds
    if ($kind.Code -ne 0) { throw 'no choice was made for the cards' }
    return "$($kind.Value)"
}

# The switches for the marked VMs: switch name at the source -> switch of the node ('' = the cards on it are left
# not connected). Empty when the node has every switch name that the cards are on.
function Select-AcrossSwitches {
    param($Scan, [object[]]$Rows)
    $chosen = @{}
    $lost = Get-AcrossLostSwitches -Scan $Scan -Rows $Rows
    foreach ($name in @($lost.Keys)) { $chosen["$name"] = Select-AcrossSwitch -Scan $Scan -Name "$name" -Row $lost[$name] }
    return $chosen
}
