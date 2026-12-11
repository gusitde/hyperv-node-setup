# A card whose switch the node lacks, when its switch on this server is private or internal
# (Select-MoveSwitches): a private switch reaches only the VMs of this server, an internal one this
# server and its VMs. An external switch on the node would put the card on the physical network
# there, so the wizard never decides that alone: it says why in a WARN line and asks, and "leave the
# cards not connected" is the answer that Enter takes. A card on an external switch here keeps the
# way of before. The end of a run names what was done with each card whose switch name the
# destination lacked.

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

# What a switch of this server of each type reaches.
$script:MoveSwitchReach = @{ Private = 'a private switch on this server: a card on it reaches only the VMs of this server'
    Internal = 'an internal switch on this server: a card on it reaches only this server and its VMs' }

# The WARN line before the question: what the switch here reaches, and what the one there does.
function Get-MoveSwitchKindWarn {
    param([string]$Name, [string]$Here, [string]$To, [string]$There, [string]$Node)
    $far = 'an external switch: a card on it reaches the physical network there'
    if ($There -ne 'External') { $far = 'a switch whose type could not be read: a card on it may reach the physical network there' }
    return ("'$Name' is $($script:MoveSwitchReach[$Here]). '$To' on $Node is $far. The wizard does not decide this alone: the cards " +
        'stay not connected unless you choose to connect them.')
}

# For a switch name $Name that the node lacks and the switch $To taken for it there. Returns
# @{ Code; Value }: Value is $To, or '' for "leave the cards not connected". Asked only when the
# switch here is private or internal and $To is not known as private or internal there; Code 2 when
# no choice was made.
function Confirm-MoveSwitchKind {
    param($Node, [string]$Name, [string]$To)
    $here = Get-MoveHostSwitchType -Name $Name
    if (@('Private', 'Internal') -notcontains $here) { return @{ Code = 0; Value = $To } }
    $there = Get-MoveSwitchType -Types $Node.Facts.SwitchTypes -Name $To
    if (@('Private', 'Internal') -contains $there) { return @{ Code = 0; Value = $To } }
    Write-Line 'WARN' (Get-MoveSwitchKindWarn -Name $Name -Here $here -To $To -There $there -Node "$($Node.Name)")
    $options = @("connect the cards to '$To' there", 'leave the cards not connected')
    $pick = Read-Choice -Question "What becomes of the cards on '$Name' on $($Node.Name)?" -Options $options -Default 1
    if ($pick -lt 0) { Write-Line 'INFO' 'No choice was made. Nothing was moved.'; return @{ Code = 2; Value = $null } }
    if ($pick -eq 0) { return @{ Code = 0; Value = $To } }
    return @{ Code = 0; Value = '' }
}

# What a card that stays unconnected at the destination is told: on a switch of Azure Local itself,
# that it loses Azure verification for VMs; else that it was chosen so (Confirm-MoveSwitchKind).
function Get-MoveUnconnectedText {
    param($Card)
    if (Test-MovePlatformSwitch -Name "$($Card.Switch)") { return 'stays unconnected: Azure verification for VMs works only on Azure Local' }
    return "stays unconnected there, as you chose: '$($Card.Switch)' is a private or internal switch here"
}

# The lines for the end of a run: each card of the VM of a plan whose switch name the destination
# lacked, with the switch it was connected to there, or that it was left not connected.
function Get-MoveCardFates {
    param($Plan)
    if (-not $Plan) { return @() }
    $there = Get-MoveSideText -Plan $Plan -Side 'to'
    $lines = @()
    foreach ($card in @($Plan.Row.cards | Where-Object { $_ -and "$($_.Switch)" })) {
        $to = Get-MoveCardTarget -Plan $Plan -Card $card
        if ($null -eq $to -or "$to" -eq "$($card.Switch)") { continue }
        $what = "connected to '$to' on $there"
        if ("$to" -eq '') { $what = "left not connected on $there" }
        $lines += "$($Plan.Row.name), card '$($card.Name)': $what (it was on '$($card.Switch)')"
    }
    return $lines
}
