# Flow I: a card that left this server on a switch and was left not connected at the node (a private
# or internal switch the node lacks, for which the person chose "leave the cards not connected"). The
# entry of its way to the cluster (Get-MoveHomeEntry) knows the switch it was on here (was) and that
# it was left not connected there (now empty). When this server still has that switch, flow I offers
# to put the card back on it, as the default; else nothing is asked and the card stays not connected.
# A move by copy connects it before the import (Connect-MoveCopyCards), a live move right after it.

# The card of an entry of the record with a card key that was on a switch here and was left not
# connected at the node, or $null.
function Get-MoveEntryLeftCard {
    param($Entry, [string]$Key)
    $left = @($Entry.cards | Where-Object { $_ -and "$($_.was)" -and -not "$($_.now)" })
    return (@($left | Where-Object { (Get-MoveCopyCardKey -Name "$($_.name)" -Mac "$($_.mac)") -eq $Key }) | Select-Object -First 1)
}

# The cards of a row that can go back on their switch here, as @{ Key; Name; Switch }: each card that
# is not connected now whose card of the entry (the same name and MAC address) was on a switch here
# and was left not connected there, while this server has that switch ($Have).
function Get-MoveBackCards {
    param($Row, $Entry, [string[]]$Have)
    $out = @()
    foreach ($card in @($Row.cards | Where-Object { $_ -and -not "$($_.Switch)" })) {
        $key = Get-MoveCopyCardKey -Name "$($card.Name)" -Mac "$($card.Mac)"
        $was = Get-MoveEntryLeftCard -Entry $Entry -Key $key
        if ($was -and @($Have) -contains "$($was.was)") { $out += @{ Key = $key; Name = "$($card.Name)"; Switch = "$($was.was)" } }
    }
    return $out
}

# The question for one such card: put it back on its switch here (the default), or leave it not
# connected. Returns the switch, '' for "leave it not connected", or $null when no choice was made.
function Read-MoveCardBack {
    param($Row, $Card)
    Write-Line 'INFO' ("Card '$($Card.Name)' of $($Row.name) is not connected on $($Row.computer): it left this server on the switch " +
        "'$($Card.Switch)' and was left not connected there.")
    $options = @("put it back on '$($Card.Switch)' (it was there before it left)", 'leave it not connected')
    $pick = Read-Choice -Question "What becomes of card '$($Card.Name)' of $($Row.name) on this server?" -Options $options -Default 0
    if ($pick -lt 0) { return $null }
    if ($pick -eq 0) { return "$($Card.Switch)" }
    return ''
}

# Flow I, after the marking: for each such card of the marked VMs ($Rows), whether it goes back on its
# switch here (the default) or stays not connected. Returns @{ Code; Value }: Value is '<id>|<card
# key>' -> the switch, or '' for "leave it not connected"; Code 2 when no choice was made.
function Confirm-MoveInCardsBack {
    param($Run, [object[]]$Rows)
    $out = @{}
    try { $have = @(Get-VMSwitch -ErrorAction Stop | ForEach-Object { "$($_.Name)" }) } catch { return @{ Code = 0; Value = $out } }
    foreach ($row in @($Rows | Where-Object { $_ })) {
        $entry = Get-MoveHomeEntry -Record $Run.Record -Id "$($row.id)"
        foreach ($card in @(Get-MoveBackCards -Row $row -Entry $entry -Have $have)) {
            $to = Read-MoveCardBack -Row $row -Card $card
            if ($null -eq $to) { Write-Line 'INFO' 'No choice was made. Nothing was moved.'; return @{ Code = 2; Value = $null } }
            $out["$(ConvertTo-MoveId -Id "$($row.id)")|$($card.Key)"] = $to
        }
    }
    return @{ Code = 0; Value = $out }
}

# The choices of the run for the cards of one VM (Run.InBack): card key -> the switch here, or ''.
function Get-MoveInBack {
    param($Run, [string]$Id)
    $out = @{}
    $lead = "$(ConvertTo-MoveId -Id $Id)|"
    foreach ($key in @($Run.InBack.Keys | Where-Object { "$_".StartsWith($lead) })) { $out["$key".Substring($lead.Length)] = "$($Run.InBack[$key])" }
    return $out
}

# The switch that a card that is not connected goes back on at the destination of a plan (Plan.Back),
# or '' when it stays not connected.
function Get-MoveBackSwitch {
    param($Plan, $Card)
    if ("$($Card.Switch)" -or -not $Plan.Back) { return '' }
    return "$($Plan.Back[(Get-MoveCopyCardKey -Name "$($Card.Name)" -Mac "$($Card.Mac)")])"
}

# What a move says of a card that is not connected: that it stays so ($Stays), or that it goes back
# on its switch here.
function Get-MoveNotConnectedText {
    param($Card, $Plan, [string]$Stays = 'not connected to a switch, and it stays so')
    $back = Get-MoveBackSwitch -Plan $Plan -Card $Card
    if ($back) { return "not connected now; it goes back on '$back' here (it was there before it left)" }
    return $Stays
}

# Connects one card of the VM of a plan, now on this server, to the switch $To: an OK line; a WARN
# line with the command when it cannot be.
function Connect-MoveBackCard {
    param($Plan, $Card, [string]$To)
    $mac = ConvertTo-MoveMac "$($Card.Mac)"
    $said = "card '$($Card.Name)' of $($Plan.Row.name)"
    try {
        $nics = @(Get-VMNetworkAdapter -VM (Get-MoveVM -Id "$($Plan.Row.id)" -Fqdn '') -ErrorAction Stop)
        $nic = @($nics | Where-Object { "$($_.Name)" -eq "$($Card.Name)" -and (ConvertTo-MoveMac "$($_.MacAddress)") -eq $mac }) | Select-Object -First 1
        $null = Connect-VMNetworkAdapter -VMNetworkAdapter $nic -SwitchName $To -ErrorAction Stop
        Write-Line 'OK' "$said is on the switch '$To' here again (it was there before it left)."
        return
    }
    catch { $why = (Get-MoveErrorLine $_).TrimEnd('.') }
    Write-Line 'WARN' ("$said could not be put back on '$To' ($why): it is not connected. The command: Get-VM -Id '$($Plan.Row.id)' | " +
        "Get-VMNetworkAdapter -Name $(ConvertTo-QuotedLiteral "$($Card.Name)") | Connect-VMNetworkAdapter -SwitchName $(ConvertTo-QuotedLiteral $To)")
}

# After a live move to this server: each card that goes back on its switch here is connected to it
# (Connect-MoveBackCard). A move by copy connected them before its import.
function Connect-MoveBackCards {
    param($Plan)
    if ("$($Plan.Method)" -eq 'copy') { return }
    foreach ($card in @($Plan.Row.cards | Where-Object { $_ -and (Get-MoveBackSwitch -Plan $Plan -Card $_) })) {
        Connect-MoveBackCard -Plan $Plan -Card $card -To (Get-MoveBackSwitch -Plan $Plan -Card $card)
    }
}
