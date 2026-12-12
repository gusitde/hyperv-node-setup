# A card whose switch the destination lacks, when its switch at the source is private or internal:
# a private switch reaches only the VMs of its server, an internal one its server and its VMs. An
# external switch at the destination would put the card on the physical network there, so the
# wizard never decides that alone: it says why in a WARN line and asks, and "leave the cards not
# connected" is the answer that Enter takes. The rule is the same both ways: flow O (the switch of
# this server, Select-MoveSwitches) and flow I (the switch of a node, from the facts of the link,
# Confirm-MoveInSwitchKinds). A card on an external switch keeps the way of before; one whose switch
# type at the source cannot be read keeps it too, with a WARN line. The end of a run names what was
# done with each card whose switch name the destination lacked.

# The type of switch $Name in a table name -> type (a hashtable, or the object a JSON file gives);
# '' when it is not known.
function Get-MoveSwitchType {
    param($Types, [string]$Name)
    if (-not $Types -or -not $Name) { return '' }
    if ($Types -is [System.Collections.IDictionary]) { return "$($Types[$Name])" }
    $p = $Types.PSObject.Properties[$Name]
    if ($p) { return "$($p.Value)" }
    return ''
}

# The type of the switch $Name of this server, read now; '' when it cannot be read.
function Get-MoveHostSwitchType {
    param([string]$Name)
    try { $sw = @(Get-VMSwitch -ErrorAction Stop | Where-Object { "$($_.Name)" -eq $Name }) } catch { return '' }
    if ($sw.Count -eq 0) { return '' }
    return "$($sw[0].SwitchType)"
}

# What a switch of each type reaches ({0}: the server it is on).
$script:MoveSwitchReach = @{ Private = 'a private switch on {0}: a card on it reaches only the VMs of {0}'
    Internal = 'an internal switch on {0}: a card on it reaches only {0} and its VMs' }

# The WARN line before the question: what the switch at the source reaches, and what the one at the
# destination does.
function Get-MoveSwitchKindWarn {
    param([string]$Name, [string]$Kind, [string]$To, [string]$ToKind, [string]$From, [string]$Dest)
    $far = 'an external switch: a card on it reaches the physical network there'
    if ($ToKind -ne 'External') { $far = 'a switch whose type could not be read: a card on it may reach the physical network there' }
    return ("'$Name' is $($script:MoveSwitchReach[$Kind] -f $From). '$To' on $Dest is $far. The wizard does not decide this alone: the cards " +
        'stay not connected unless you choose to connect them.')
}

# True when the cards on a switch of the type $Kind at the source, put on a switch of the type $ToKind
# at the destination, are asked about (Confirm-MoveSwitchKindAt): a private or internal switch onto
# one that is not known as private or internal.
function Test-MoveSwitchKindAsks {
    param([string]$Kind, [string]$ToKind)
    return ((@('Private', 'Internal') -contains $Kind) -and (@('Private', 'Internal') -notcontains $ToKind))
}

# For a switch name $Name of the source ($From; its type $Kind) that the destination ($Dest) lacks,
# and the switch $To taken for it there (its type $ToKind). Returns @{ Code; Value }: Value is $To,
# or '' for "leave the cards not connected". Asked only when $Kind is private or internal and $To is
# not known as private or internal; a $Kind that could not be read is a WARN line and no question;
# Code 2 when no choice was made.
function Confirm-MoveSwitchKindAt {
    param([string]$Name, [string]$Kind, [string]$To, [string]$ToKind, [string]$From, [string]$Dest)
    if (@('Private', 'Internal') -contains $ToKind) { return @{ Code = 0; Value = $To } }
    if (-not $Kind) {
        Write-Line 'WARN' ("The type of the switch '$Name' on $From could not be read, so its cards are placed as before, on '$To' on ${Dest}: " +
            'look at them after the move.')
        return @{ Code = 0; Value = $To }
    }
    if (-not (Test-MoveSwitchKindAsks -Kind $Kind -ToKind $ToKind)) { return @{ Code = 0; Value = $To } }
    Write-Line 'WARN' (Get-MoveSwitchKindWarn -Name $Name -Kind $Kind -To $To -ToKind $ToKind -From $From -Dest $Dest)
    $options = @("connect the cards to '$To' there", 'leave the cards not connected')
    $pick = Read-Choice -Question "What becomes of the cards on '$Name' on ${Dest}?" -Options $options -Default 1
    if ($pick -lt 0) { Write-Line 'INFO' 'No choice was made. Nothing was moved.'; return @{ Code = 2; Value = $null } }
    if ($pick -eq 0) { return @{ Code = 0; Value = $To } }
    return @{ Code = 0; Value = '' }
}

# Flow O: a switch name $Name of this server (its type $Kind, Get-MoveHostSwitchType) that the node
# lacks, and the switch $To taken for it there (Confirm-MoveSwitchKindAt).
function Confirm-MoveSwitchKind {
    param($Node, [string]$Name, [string]$Kind, [string]$To)
    $ask = @{ Kind = $Kind; ToKind = (Get-MoveSwitchType -Types $Node.Facts.SwitchTypes -Name $To) }
    return (Confirm-MoveSwitchKindAt -Name $Name -To $To -From 'this server' -Dest "$($Node.Name)" @ask)
}

# Flow O: the words after the one switch of a node ($Have) that is taken for the switch name $Name of
# this server (its type $Kind): when the question of Confirm-MoveSwitchKind follows for it, that it is
# the only switch there and that the question below decides; else '' (Select-MoveOne's own words).
function Get-MoveOnlySwitchText {
    param($Node, [string]$Name, [string]$Kind, [string[]]$Have)
    if (@($Have).Count -ne 1) { return '' }
    if (-not (Test-MoveSwitchKindAsks -Kind $Kind -ToKind (Get-MoveSwitchType -Types $Node.Facts.SwitchTypes -Name $Have[0]))) { return '' }
    return "the only switch there; the question below decides what becomes of the cards on '$Name'"
}

# Flow I, after the marking: each switch name of the cards of the marked VMs ($Rows) that this server
# lacks goes onto the switch of the settings (Get-HostMoveSwitch); for each node and name the same
# rule as flow O, the other way (Confirm-MoveSwitchKindAt). Returns @{ Code; Value }: Value is a table
# '<node>|<name>' -> switch of this server ('' = the cards stay not connected); Code 2 when no choice
# was made. When this server names no switch for them, nothing is asked: the check refuses such a card.
function Confirm-MoveInSwitchKinds {
    param($Run, [object[]]$Rows)
    $out = @{}
    try { $here = @(Get-VMSwitch -ErrorAction Stop) } catch { return @{ Code = 0; Value = $out } }
    $have = @($here | ForEach-Object { "$($_.Name)" })
    $to = Get-HostMoveSwitch -Cfg $Run.Cfg -Have $have
    if (-not $to) { return @{ Code = 0; Value = $out } }
    $toKind = "$(@($here | Where-Object { "$($_.Name)" -eq $to })[0].SwitchType)"
    foreach ($row in @($Rows | Where-Object { $_ })) {
        $node = @($Run.Nodes | Where-Object { "$($_.Name)" -eq "$($row.computer)" })[0]
        $names = @(@($row.cards) | ForEach-Object { "$($_.Switch)" } |
            Where-Object { $_ -and $have -notcontains $_ -and -not (Test-MovePlatformSwitch -Name $_) })
        foreach ($name in @($names | Select-Object -Unique | Where-Object { -not $out.ContainsKey("$($node.Name)|$_") })) {
            $kind = Get-MoveSwitchType -Types $node.Facts.SwitchTypes -Name $name
            $pick = Confirm-MoveSwitchKindAt -Name $name -Kind $kind -To $to -ToKind $toKind -From "$($node.Name)" -Dest 'this server'
            if ($pick.Code -ne 0) { return @{ Code = $pick.Code; Value = $null } }
            $out["$($node.Name)|$name"] = "$($pick.Value)"
        }
    }
    return @{ Code = 0; Value = $out }
}

# What a card that stays unconnected at the destination is told: on a switch of Azure Local itself,
# that it loses Azure verification for VMs; else that it was chosen so (Confirm-MoveSwitchKindAt).
# A plan that starts on a node ($Plan.From) names it; else the switch is "here".
function Get-MoveUnconnectedText {
    param($Card, $Plan = $null)
    if (Test-MovePlatformSwitch -Name "$($Card.Switch)") { return 'stays unconnected: Azure verification for VMs works only on Azure Local' }
    $where = 'here'
    if ($Plan -and "$($Plan.From)") { $where = "on $($Plan.FromLabel)" }
    return "stays unconnected there, as you chose: '$($Card.Switch)' is a private or internal switch $where"
}

# The lines for the end of a run: each card of the VM of a plan whose switch name the destination
# lacked, with the switch it was connected to there, or that it was left not connected; and each card
# that was not connected at the source and went back on its switch here (flow I, Get-MoveBackSwitch).
function Get-MoveCardFates {
    param($Plan)
    if (-not $Plan) { return @() }
    $there = Get-MoveSideText -Plan $Plan -Side 'to'
    $lines = @()
    foreach ($card in @($Plan.Row.cards | Where-Object { $_ -and -not "$($_.Switch)" })) {
        $back = Get-MoveBackSwitch -Plan $Plan -Card $card
        if (-not $back) { continue }
        $lines += ("$($Plan.Row.name), card '$($card.Name)': back on '$back' on $there (it was there before it left, and not connected on " +
            "$(Get-MoveSideText -Plan $Plan -Side 'from'))")
    }
    foreach ($card in @($Plan.Row.cards | Where-Object { $_ -and "$($_.Switch)" })) {
        $to = Get-MoveCardTarget -Plan $Plan -Card $card
        if ($null -eq $to -or "$to" -eq "$($card.Switch)") { continue }
        $what = "connected to '$to' on $there"
        if ("$to" -eq '') { $what = "left not connected on $there" }
        $lines += "$($Plan.Row.name), card '$($card.Name)': $what (it was on '$($card.Switch)')"
    }
    return $lines
}
