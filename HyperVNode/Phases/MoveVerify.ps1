# The verify steps of phase 5 (I.5, O.4; the test VM has its own, T.7): where the VM is now, its MAC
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
    if (-not $arrived) { throw "$($Ctx.Name) is not on $(Get-MoveSideText -Plan $Ctx.Plan -Side 'to'): it is $(Get-MovePlacesText -Places $places)" }
}

# The MAC addresses of a VM, sorted, as one text.
function Get-MoveMacText {
    param([object[]]$Cards)
    return (@($Cards | Where-Object { $_ } | ForEach-Object { ConvertTo-MoveMac "$($_.Mac)" } | Sort-Object) -join ', ')
}

# The cards of the VM at the destination have the MAC addresses it had at the check. Throws otherwise.
function Assert-MoveMacs {
    param($Ctx, [string]$Fqdn, [object[]]$Before)
    $vm = Get-MoveVM -Id $Ctx.Id -Fqdn $Fqdn
    $now = Get-MoveMacText -Cards @(Get-MoveCards -Vm $vm)
    $then = Get-MoveMacText -Cards $Before
    if ($now -ne $then) { throw "the MAC addresses of $($Ctx.Name) are $now now; they were $then before the move" }
}

# The ping after the move: where the VM answered at the check (Ctx.Answer), it must answer now (else
# it throws with the likely cause: the VLAN); where it did not, its network is not checked (WARN).
# Sets Ctx.Net.
function Assert-MoveGuestNow {
    param($Ctx, [string]$Id)
    if (-not $Ctx.Answer) {
        $Ctx.Net = 'not checked'
        Write-Line 'WARN' "$($Ctx.Name) did not answer a ping before the move: its network was not checked"
        return
    }
    if (Test-MoveGuest -Ip $Ctx.Answer) { $Ctx.Net = 'answered'; return }
    $Ctx.Net = 'no answer after the move'
    $vlans = (@($Ctx.Row.cards | Where-Object { $_ -and "$($_.Switch)" } | ForEach-Object { Format-MoveVlan "$($_.Vlan)" } | Select-Object -Unique) -join ', ')
    $ports = 'the switch ports of this server'
    $back = 'Move VMs from this server to the cluster'
    if ($Id -eq 'O.4') { $ports = "the switch ports of $($Ctx.Node.Name)"; $back = 'Move VMs from the cluster to this server' }
    throw ("$($Ctx.Name) answered a ping at $($Ctx.Answer) before the move and does not now. Most likely $ports do not carry its VLAN ($vlans): " +
        "the physical switch must allow it tagged. To move it back: choose '$back' and mark it.")
}

# The folder a VM left at the source, looked at (through the administrative share of a node): what is
# still in it is named. The wizard deletes nothing.
function Write-MoveLeftFolder {
    param([string]$Fqdn, [string]$Path, [string]$Where)
    if (-not $Path) { return }
    $left = Get-NodeFolderFiles -Fqdn $Fqdn -Path $Path -Max 5
    $text = "the folder $Path on $Where could not be looked at"
    if ($left.State -eq 'files') { $text = "left in $Path on ${Where}: $(@($left.Files) -join ', ') (the wizard deletes nothing)" }
    if ($left.State -eq 'empty') { $text = "the folder $Path on $Where holds no file now (the wizard deletes nothing)" }
    if ($left.State -eq 'none') { $text = "the folder $Path on $Where is gone" }
    Write-Line 'INFO' $text
}

# Step I.5 or O.4: where the VM is, its MAC addresses, the ping, the WARN lines of what it does not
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
    # The WARN lines and the folder come before the ping: a lost network fails the step, and they still matter then.
    foreach ($line in @(Get-MoveVerifyWarnings -Row $Ctx.Row -Plan $Ctx.Plan -Way $Ctx.Way)) { Write-Line 'WARN' $line }
    Write-MoveLeftFolder -Fqdn $from -Path "$($Ctx.Row.path)" -Where $fromText
    Assert-MoveGuestNow -Ctx $Ctx -Id $Id
    $ping = 'its network was not checked'
    if ($Ctx.Net -eq 'answered') { $ping = "it answers a ping at $($Ctx.Answer)" }
    $others = Get-MoveOthersText -Others $Ctx.Run.Others
    $to = Get-MoveSideText -Plan $Ctx.Plan -Side 'to'
    $Ctx.VerifyText = "$($Ctx.Name) is on $to and on no other server that was asked$others, with its MAC addresses; $ping"
}
