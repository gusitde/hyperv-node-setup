# The move by copy: the cards of the copied VM, repaired before the import (Move/CopyRun.ps1,
# Import-MoveCopy). Hyper-V registers the copied configuration as a planned VM, and its report holds
# an entry 33012 ("Could not find Ethernet switch") for each card whose switch the destination lacks.
# A card is known by its name and its MAC address. Two cards can share both: a VM that never started
# has the dynamic MAC address 000000000000 on every card, and two cards of the default name
# ("Network Adapter") are then one key. Such cards are taken in their order, one for one, as the live
# move takes the entries of its report by their Index; the plan gives them all one switch, since a VM
# whose cards of one key go to different switches does not move by copy (Get-MoveCopyCardBlockers).

# The cards for which Hyper-V's report holds an entry 33012: the card key -> the report's own card
# objects, the Sources of those entries, in the order of the report.
function Get-MoveCopyMissingCards {
    param($Report)
    $out = @{}
    foreach ($e in @($Report.Incompatibilities | Where-Object { $_ -and "$($_.MessageId)" -eq '33012' -and $null -ne $_.Source })) {
        $key = Get-MoveCopyCardKey -Name "$($e.Source.Name)" -Mac "$($e.Source.MacAddress)"
        if (-not $out.ContainsKey($key)) { $out[$key] = @() }
        $out[$key] += @($e.Source)
    }
    return $out
}

# The cards to act on, in order, each as @{ Key; Index; Own; Missing; Switch }: every card of the planned VM,
# where the report holds an entry 33012 of its key the Source of that entry in its place (the n-th card of a key
# takes the n-th entry of that key), then the entries whose card the planned VM did not list. Index is the place
# of the card among the cards of its key.
function Get-MoveCopyCardList {
    param($Nics, $Missing)
    $out = @(); $count = @{}
    foreach ($nic in @($Nics)) {
        $key = Get-MoveCopyCardKey -Name "$($nic.Name)" -Mac "$($nic.MacAddress)"
        $n = [int]$count[$key]; $count[$key] = $n + 1
        $from = @(); if ($Missing.ContainsKey($key)) { $from = @($Missing[$key]) }
        $item = @{ Key = $key; Index = $n; Own = $nic; Missing = $false; Switch = "$($nic.SwitchName)" }
        if ($n -lt $from.Count) { $item.Own = $from[$n]; $item.Missing = $true }
        $out += $item
    }
    foreach ($key in @($Missing.Keys)) {
        $from = @($Missing[$key])
        for ($i = [int]$count[$key]; $i -lt $from.Count; $i++) {
            $out += @{ Key = $key; Index = $i; Own = $from[$i]; Missing = $true; Switch = "$($from[$i].SwitchName)" }
        }
    }
    return $out
}

# The card of the plan for a card of the copy: the card of its key at its place among them, or the last of
# that key when the plan holds fewer; $null when the check saw no card of that key.
function Get-MoveCopyPlanCard {
    param($Plan, $Item)
    $mine = @($Plan.Row.cards | Where-Object { $_ -and (Get-MoveCopyCardKey -Name "$($_.Name)" -Mac "$($_.Mac)") -eq $Item.Key })
    if ($mine.Count -eq 0) { return $null }
    return $mine[[math]::Min([int]$Item.Index, $mine.Count - 1)]
}

# Connects every card of Hyper-V's report to the switch the plan gives it, and disconnects every card
# that the plan leaves not connected. On the planned VM of Compare-VM -Path -Register a card whose
# switch is missing there reads no switch name while the report holds an entry 33012 for it: such a
# card is acted on through the Source of that entry, whatever its switch name reads (as the live
# move does, Connect-MoveCards); a card without one is disconnected only when it names a switch. A
# card that the check did not see stops the import.
function Connect-MoveCopyCards {
    param($Plan, $Report)
    $missing = Get-MoveCopyMissingCards -Report $Report
    $nics = @(Get-VMNetworkAdapter -VM $Report.VM -ErrorAction Stop)
    foreach ($item in @(Get-MoveCopyCardList -Nics $nics -Missing $missing)) {
        $card = Get-MoveCopyPlanCard -Plan $Plan -Item $item
        if (-not $card) { throw "the card '$($item.Own.Name)' of the copied VM is not a card the check saw" }
        $to = Get-MoveCardTarget -Plan $Plan -Card $card
        if ("$to") { $null = Connect-VMNetworkAdapter -VMNetworkAdapter $item.Own -SwitchName "$to" -ErrorAction Stop }
        elseif ($item.Missing -or $item.Switch) { $null = Disconnect-VMNetworkAdapter -VMNetworkAdapter $item.Own -ErrorAction Stop }
    }
}
