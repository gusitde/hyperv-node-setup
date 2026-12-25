# The verify tasks of step 5 (I.5, O.4; the test VM has its own, T.7): where the VM is now, its MAC
# addresses, the ping where it answered before, what Hyper-V does not carry over, and the folder it
# left. They read only; the wizard deletes nothing.

# Where the VM of a flow is now, by its id on this server and on every usable node. Throws when a
# usable node could not be asked, when it is a twin, or when it is not at the destination of its
# plan.
function Assert-MoveArrived {
    param($Ctx)
    $where = Find-MoveVM -Id $Ctx.Id -Nodes $Ctx.Run.Nodes
    if (@($where.Unread).Count -gt 0) { throw "$(@($where.Unread) -join ', ') could not be asked where $($Ctx.Name) is now" }
    $places = @(Get-MovePlaces -Where $where)
    if ($places.Count -gt 1) {
        throw "$($Ctx.Name) is registered $(Get-MovePlacesText -Places $places): a twin. Two copies of one VM must never run: look at both before anything else"
    }
    $toHere = [bool]"$($Ctx.Plan.From)"
    $arrived = ($toHere -and $where.Here) -or (-not $toHere -and @($where.Nodes) -contains "$($Ctx.Node.Name)")
    if (-not $arrived) { throw "$($Ctx.Name) is not on $(Get-MoveSideText -Plan $Ctx.Plan -Side 'to'): it is $(Get-MoveWhereText -Where $where)" }
}

# The MAC addresses of a VM, sorted, as one text.
function Get-MoveMacText {
    param([object[]]$Cards)
    return (@($Cards | Where-Object { $_ } | ForEach-Object { ConvertTo-MoveMac "$($_.Mac)" } | Sort-Object) -join ', ')
}

# The cards of the VM at the destination have the MAC addresses it had at the check. Throws otherwise.
# After a move by copy only the addresses that were fixed are compared, and each must be there: the VM
# was started anew on another server, and Hyper-V gives a dynamic MAC address anew then. What such a card
# has now does not matter: a person may have given it its old address as a fixed one, as the WARN line of
# this task says (Get-MoveVerifyWarnings), and chosen the task again.
function Assert-MoveMacs {
    param($Ctx, [string]$Fqdn, [object[]]$Before)
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn $Fqdn
    $copy = ("$($Ctx.Plan.Method)" -eq 'copy')
    $now = Get-MoveMacText -Cards @(Get-MoveCards -Vm $vm)
    $then = Get-MoveMacText -Cards @($Before | Where-Object { $_ -and -not ($copy -and $_.DynamicMac) })
    $gone = @($then -split ', ' | Where-Object { $_ -and ($now -split ', ') -notcontains $_ })
    if ($gone.Count -gt 0 -or (-not $copy -and $now -ne $then)) { throw "the MAC addresses of $($Ctx.Name) are $now now; they were $then before the move" }
}

# What the verify task says of the MAC addresses ($Cards: the cards at the check): that the cards
# kept them, where a card had one to compare; and each card that had none to compare, by name: no
# MAC address yet (a VM never turned on), or a dynamic one that a move by copy does not compare.
function Get-MoveMacSaid {
    param($Ctx, [object[]]$Cards)
    $copy = ("$($Ctx.Plan.Method)" -eq 'copy')
    $all = @($Cards | Where-Object { $_ })
    $none = @($all | Where-Object { Test-MoveNoMac "$($_.Mac)" } | ForEach-Object { "'$($_.Name)'" })
    $new = @($all | Where-Object { $copy -and $_.DynamicMac -and -not (Test-MoveNoMac "$($_.Mac)") } | ForEach-Object { "'$($_.Name)'" })
    $said = ''
    if ($all.Count -gt $none.Count + $new.Count) { $said = ', with its MAC addresses' }
    if ($none.Count -gt 0) { $said += "; no MAC address yet on the card $($none -join ', ') (Hyper-V gives one when the VM is first turned on)" }
    if ($new.Count -gt 0) { $said += "; the dynamic MAC address of the card $($new -join ', ') is not compared after a move by copy" }
    return $said
}

# After the move of task I.4 or O.2 (the import, for a move by copy): one INFO line for each card of the
# VM, read back at the destination: the switch it is on there, or that it is not connected. A read that
# fails is one INFO line, and nothing is said when the VM is not there: the task's check says where it is.
function Write-MoveCardsNow {
    param($Plan)
    $there = Get-MoveSideText -Plan $Plan -Side 'to'
    try {
        $vm = Get-MoveVM -Id "$($Plan.Row.id)" -Fqdn (Get-MoveCopyFqdn -Plan $Plan -Side 'to')
        if (-not $vm) { return }
        $nics = @(Get-VMNetworkAdapter -VM $vm -ErrorAction Stop | Where-Object { $_ })
    }
    catch { Write-Line 'INFO' "The cards of $($Plan.Row.name) on $there could not be read now ($((Get-MoveErrorLine $_).TrimEnd('.')))."; return }
    foreach ($nic in $nics) {
        $on = "not connected on $there"
        if ("$($nic.SwitchName)") { $on = "on '$($nic.SwitchName)' on $there" }
        Write-Line 'INFO' "card '$($nic.Name)': $on"
    }
}

# Why a VM that answered before the move is silent now, as far as its own cards tell it. An address that its
# Windows gave itself (169.254...) means that no DHCP service gave it one: a VM that is started anew has a new MAC
# address and takes a new address, and the range of the service may have none left. Else the likely cause is the
# VLAN on the ports ($Ports), which keeps a DHCP service away as well.
function Get-MoveSilentWhy {
    param($Ctx, [string]$Fqdn, [string]$Ports)
    $vlans = (@($Ctx.Row.cards | Where-Object { $_ -and "$($_.Switch)" } | ForEach-Object { Format-MoveVlan "$($_.Vlan)" } | Select-Object -Unique) -join ', ')
    $own = ''
    try { $own = "$(@(Get-MoveCards -Vm (Get-MoveVM -Id $Ctx.Id -Fqdn $Fqdn) | ForEach-Object { $_.Ips } | Where-Object { "$_" -like '169.254.*' })[0])" }
    catch { $own = '' }
    if (-not $own) { return "Most likely $Ports do not carry its VLAN ($vlans): the physical switch must allow it tagged" }
    return ("No DHCP service gave it an address (it gave itself $own). Either the range of the service has no free address, as a VM that is " +
        "started anew takes a new one with its new MAC address, or $Ports do not carry its VLAN ($vlans)")
}

# The ping after the move: where the VM answered at the check (Ctx.Answer), it must answer now (else
# it throws with the likely cause: Get-MoveSilentWhy); where it did not, its network is not checked (WARN).
# Sets Ctx.Net.
function Assert-MoveGuestNow {
    param($Ctx, [string]$Id)
    if (-not $Ctx.Answer) {
        $Ctx.Net = 'not checked'
        Write-Line 'WARN' "$($Ctx.Name) did not answer a ping before the move: its network was not checked"
        return
    }
    if (Test-MoveGuest -Ip $Ctx.Answer) { $Ctx.Net = 'answered'; return }
    if ("$($Ctx.Plan.Method)" -eq 'copy' -and (Find-MoveGuestNow -Ctx $Ctx -Id $Id)) { return }
    $Ctx.Net = 'no answer after the move'
    $why = @{ Ctx = $Ctx; Fqdn = ''; Ports = 'the switch ports of this server' }
    $back = 'Move VMs from this server to the cluster'
    if ($Id -eq 'O.4') {
        $why.Fqdn = "$($Ctx.Node.Fqdn)"; $why.Ports = "the switch ports of $($Ctx.Node.Name)"
        $back = 'Move VMs from the cluster to this server'
    }
    throw ("$($Ctx.Name) answered a ping at $($Ctx.Answer) before the move and does not now. $(Get-MoveSilentWhy @why). " +
        "To move it back: choose '$back' and mark it.")
}

# After a move by copy the VM was started anew, with a new dynamic MAC address, and a DHCP service
# gives another address to another MAC address. So where the old address is silent, the addresses
# the VM reports now are tried, for at most the minutes of the settings; a line says so when none
# answers at once. Returns $true, with Ctx.Answer and Ctx.Net set, when one of them answers.
function Find-MoveGuestNow {
    param($Ctx, [string]$Id)
    $fqdn = ''
    if ($Id -eq 'O.4') { $fqdn = "$($Ctx.Node.Fqdn)" }
    $vmId = $Ctx.Id
    $read = { $vm = Get-MoveVM -Id $vmId -Fqdn $fqdn; if ($vm) { Get-MoveGuestAnswer -Row @{ cards = @(Get-MoveCards -Vm $vm) } } }
    $wait = @{ Read = $read; Done = { param($a) "$($a[0])" }; Seconds = 60 * [int]$Ctx.Run.Cfg.GuestStopMinutes; PollSeconds = [int]$Ctx.Run.Cfg.PollSeconds }
    $now = "$(@(& $read)[0])"
    if (-not $now) {
        Write-Line 'INFO' ("$($Ctx.Name) does not answer at $($Ctx.Answer) now. Started anew, it may get another address: waiting for it, " +
            "for at most $($Ctx.Run.Cfg.GuestStopMinutes) minutes ...")
        $now = "$(@(Wait-ForValue @wait)[0])"
    }
    if (-not $now) { return $false }
    Write-Line 'INFO' "$($Ctx.Name) answers a ping at $now now (before the move: $($Ctx.Answer)). Started anew on another server, it got a new address."
    $Ctx.Answer = $now; $Ctx.Net = 'answered'
    return $true
}

# How to remove by hand the empty folders that a VM left at the source, run on the server that holds
# them (named: $Fqdn '' is this server): each folder with the call that refuses a folder that holds
# anything ([IO.Directory]::Delete, never a removal with its contents), the deepest first, the folder last.
function Get-MoveEmptyFolderHand {
    param([string]$Path, [string]$Where, [string]$Fqdn = '')
    if (-not $Fqdn) { $Where = "this server ($("$env:COMPUTERNAME".ToUpperInvariant()))" }
    $quoted = ConvertTo-QuotedLiteral "$Path".TrimEnd('\')
    return ("its empty folders stay (the wizard does not remove them). To remove them, run on ${Where}: Get-ChildItem -LiteralPath $quoted " +
        "-Recurse -Directory -Force | Sort-Object { `$_.FullName.Length } -Descending | ForEach-Object { [IO.Directory]::Delete(`$_.FullName) }; " +
        "[IO.Directory]::Delete($quoted) (each call fails on a folder that holds anything)")
}

# The folder a VM left at the source, looked at (through the administrative share of a node): what is
# still in it is named. The wizard deletes nothing there; after a move by copy (-Copy) it has
# removed the files of the VM itself, as Hyper-V does after a move, and nothing else; when the run
# kept the old disk files (-Kept), the line says that they stay on purpose, and when some stayed
# although the run was to remove them (-Stayed), that they were not removed; a folder that holds
# no file then (the disks lay elsewhere) says that those files are not in it, and how to remove its
# empty folders by hand (Get-MoveEmptyFolderHand).
function Write-MoveLeftFolder {
    param([string]$Fqdn, [string]$Path, [string]$Where, [switch]$Copy, [switch]$Kept, [switch]$Stayed)
    if (-not $Path) { return }
    $left = Get-NodeFolderFiles -Fqdn $Fqdn -Path $Path -Max 5
    $note = 'the wizard deletes nothing'
    if ($Copy) { $note = 'the wizard removed only the files of the VM itself' }
    $empty = $note
    if ($Copy -and $Kept) {
        $note = 'the old disk files stay there, as no yes was typed to delete them: the record of the moves names them'
        $empty = 'the old disk files that this run kept are not in this folder: the record of the moves names them'
    }
    elseif ($Copy -and $Stayed) {
        $note = 'old disk files of the VM were not removed: the record of the moves names them'
        $empty = 'the old disk files that were not removed are not in this folder: the record of the moves names them'
    }
    $text = "the folder $Path on $Where could not be looked at"
    if ($left.State -eq 'files') { $text = "left in $Path on ${Where}: $(@($left.Files) -join ', ') ($note)" }
    $hand = Get-MoveEmptyFolderHand -Path $Path -Where $Where -Fqdn $Fqdn
    if ($left.State -eq 'empty') { $text = "the folder $Path on $Where holds no file now ($empty); $hand" }
    if ($left.State -eq 'none') { $text = "the folder $Path on $Where is gone" }
    Write-Line 'INFO' $text
}

# Task I.5 or O.4: where the VM is, its MAC addresses, the ping, the WARN lines of what it does not
# keep by itself, and the folder it left. Throws when the VM is not where it should be, is a twin,
# changed its MAC addresses or lost its network.
function Invoke-MoveVerify {
    param($Ctx, [string]$Id)
    Assert-MoveArrived -Ctx $Ctx
    $there = ''
    $from = "$($Ctx.Node.Fqdn)"
    $fromText = "$($Ctx.Node.Name)"
    if ($Id -eq 'O.4') { $there = "$($Ctx.Node.Fqdn)"; $from = ''; $fromText = 'this server' }
    Assert-MoveMacs -Ctx $Ctx -Fqdn $there -Before @($Ctx.Row.cards)
    # The WARN lines and the folder come before the ping: a lost network fails the task, and they still matter then.
    foreach ($line in @(Get-MoveVerifyWarnings -Row $Ctx.Row -Plan $Ctx.Plan -Way $Ctx.Way)) { Write-LineCommand 'WARN' $line }
    if ($Ctx.Way -eq 'to this server') { Write-MoveStartLine -Ctx $Ctx }
    $old = @{ Copy = ("$($Ctx.Plan.Method)" -eq 'copy'); Kept = [bool]$Ctx.Plan.Keep; Stayed = (@($Ctx.Plan.Kept | Where-Object { $_ }).Count -gt 0) }
    Write-MoveLeftFolder -Fqdn $from -Path "$($Ctx.Row.path)" -Where $fromText @old
    Assert-MoveGuestNow -Ctx $Ctx -Id $Id
    $ping = 'its network was not checked'
    if ($Ctx.Net -eq 'answered') { $ping = "it answers a ping at $($Ctx.Answer)" }
    $others = Get-MoveOthersText -Others $Ctx.Run.Others
    $to = Get-MoveSideText -Plan $Ctx.Plan -Side 'to'
    $macs = Get-MoveMacSaid -Ctx $Ctx -Cards @($Ctx.Row.cards)
    $Ctx.VerifyText = "$($Ctx.Name) is on $to and on no other server that was asked$others$macs; $ping"
}
