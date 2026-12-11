# The move itself, and how its result is read back. Hyper-V is asked again right before the move,
# and what it answers must be what was shown before the question: otherwise nothing is moved.

# The cards a plan connects or disconnects, as one text: which card of Hyper-V's report, and what
# becomes of it.
function Get-MoveConnectKey {
    param($Plan)
    $keys = @($Plan.Connect | Where-Object { $_ } | ForEach-Object { "$([int]$_.Index)|$(ConvertTo-MoveMac "$($_.Mac)")|to|$($_.To)" })
    $keys += @($Plan.Disconnect | Where-Object { $_ } | ForEach-Object { "$([int]$_.Index)|$(ConvertTo-MoveMac "$($_.Mac)")|off" })
    return ($keys -join ';')
}

# Repairs Hyper-V's report: connects the cards that get another switch at the destination, then
# disconnects the cards on a switch of Azure Local itself, then has Hyper-V read the report again:
# anything that is left stops the move. Returns the report to move with. Throws, with nothing
# moved, when Hyper-V still objects.
function Connect-MoveCards {
    param($Plan, $Report)
    foreach ($c in @($Plan.Connect | Where-Object { $_ })) {
        $null = Connect-VMNetworkAdapter -VMNetworkAdapter $c.Source -SwitchName "$($c.To)" -ErrorAction Stop
    }
    foreach ($d in @($Plan.Disconnect | Where-Object { $_ })) { $null = Disconnect-VMNetworkAdapter -VMNetworkAdapter $d.Source -ErrorAction Stop }
    $again = Compare-VM -CompatibilityReport $Report -ErrorAction Stop
    $left = @($again.Incompatibilities | Where-Object { $_ } | ForEach-Object { Get-MoveReportText -Entry $_ })
    if ($left.Count -gt 0) { throw "after the repair of its cards Hyper-V still says: $($left -join '; '). Nothing was moved." }
    return $again
}

# The switch of each card of the running source VM (read by its id): MAC address -> switch name ('' for
# a card that is not connected). Throws when it cannot be read.
function Get-MoveLiveSwitches {
    param($Plan)
    $vm = Get-MoveVM -Id "$($Plan.Row.id)" -Fqdn "$($Plan.From)"
    if (-not $vm) { throw "$($Plan.Row.name) was not found on $(Get-MoveSideText -Plan $Plan -Side 'from')" }
    $switches = @{}
    foreach ($nic in @(Get-VMNetworkAdapter -VM $vm -ErrorAction Stop)) { $switches[(ConvertTo-MoveMac "$($nic.MacAddress)")] = "$($nic.SwitchName)" }
    return $switches
}

# Puts every card of the running source VM back on the switch it was on ($Before: what
# Get-MoveLiveSwitches read before the repair): connected again, or disconnected for a card that was
# not connected. Returns the names of the cards it put back. An error goes to the caller.
function Restore-MoveLiveSwitches {
    param($Plan, $Before)
    $vm = Get-MoveVM -Id "$($Plan.Row.id)" -Fqdn "$($Plan.From)"
    if (-not $vm) { throw "$($Plan.Row.name) was not found on $(Get-MoveSideText -Plan $Plan -Side 'from')" }
    $names = @()
    foreach ($nic in @(Get-VMNetworkAdapter -VM $vm -ErrorAction Stop)) {
        $mac = ConvertTo-MoveMac "$($nic.MacAddress)"
        if (-not $Before.ContainsKey($mac) -or "$($Before[$mac])" -eq "$($nic.SwitchName)") { continue }
        if ("$($Before[$mac])") { $null = Connect-VMNetworkAdapter -VMNetworkAdapter $nic -SwitchName "$($Before[$mac])" -ErrorAction Stop }
        else { $null = Disconnect-VMNetworkAdapter -VMNetworkAdapter $nic -ErrorAction Stop }
        $names += "$($nic.Name)"
    }
    return $names
}

# The repair of the report, with the running VM read before and after it: whether the Source of an
# entry is a card of a planned VM or of the running VM is not documented. When the running VM
# changed, it is put back at once, SourceChanged is set and the move does not happen. Returns the
# report to move with.
function Repair-MoveReport {
    param($Plan, $Answer)
    if (@($Plan.Connect).Count + @($Plan.Disconnect).Count -eq 0) { return $Answer }
    $before = Get-MoveLiveSwitches -Plan $Plan
    $fault = $null
    $pass = @{ Plan = $Plan; Report = $Answer }
    try { $repaired = Connect-MoveCards @pass } catch { $fault = $_ }
    try { $after = Get-MoveLiveSwitches -Plan $Plan }
    catch { Stop-MoveRepairUnread -Plan $Plan -Before $before -Why (Get-MoveErrorLine $_) }
    $changed = @($before.Keys | Where-Object { "$($after[$_])" -ne "$($before[$_])" })
    if ($changed.Count -gt 0) {
        $Plan.SourceChanged = $true
        try { $names = @(Restore-MoveLiveSwitches -Plan $Plan -Before $before) }
        catch { throw (Get-MoveRestoreFailText -Plan $Plan -Before $before -Changed $changed -Why (Get-MoveErrorLine $_)) }
        throw "repairing Hyper-V's report changed the running VM (card $($names -join ', ')); it was put back at once. Nothing was moved."
    }
    if ($fault) { throw $fault }
    return $repaired
}

# The cards of the running VM could not be read after the repair ($Why): that the repair changed them
# cannot be ruled out. They are put back where they were ($Before); when that fails, SourceChanged is
# set and each card the repair touched is named with the command that puts it back. When cards were
# put back, SourceChanged is set too. Always throws: nothing was moved.
function Stop-MoveRepairUnread {
    param($Plan, $Before, [string]$Why)
    $lead = "the cards of the running VM could not be read after the repair of Hyper-V's report ($Why)"
    $touched = @(@($Plan.Connect) + @($Plan.Disconnect) | Where-Object { $_ } | ForEach-Object { ConvertTo-MoveMac "$($_.Mac)" } |
            Where-Object { $Before.ContainsKey($_) } | Select-Object -Unique)
    if ($touched.Count -eq 0) { $touched = @($Before.Keys) }
    try { $names = @(Restore-MoveLiveSwitches -Plan $Plan -Before $Before) }
    catch {
        $Plan.SourceChanged = $true
        $first = "$lead, and putting them back failed ($(Get-MoveErrorLine $_)). Nothing was moved."
        throw (Get-MoveRestoreFailText -Plan $Plan -Before $Before -Changed $touched -First $first)
    }
    if ($names.Count -eq 0) { throw "$lead; read again, every card of it is on the switch it was on. Nothing was moved." }
    $Plan.SourceChanged = $true
    throw "$lead, and the repair had changed them (card $($names -join ', ')); they were put back at once. Nothing was moved."
}

# A card of a plan's VM for a sentence: its name and its MAC address ('NIC A' (00155D000001)), or
# the MAC address alone when the row names no card with it.
function Get-MoveCardText {
    param($Plan, [string]$Mac)
    $card = @($Plan.Row.cards | Where-Object { $_ -and (ConvertTo-MoveMac "$($_.Mac)") -eq $Mac }) | Select-Object -First 1
    if ($card -and "$($card.Name)") { return "'$($card.Name)' ($Mac)" }
    return $Mac
}

# The switch of a card in words: on '<switch>', or not connected.
function Get-MoveSwitchWords {
    param([string]$Switch)
    if ($Switch) { return "on '$Switch'" }
    return 'not connected'
}

# The command that puts one card of the source VM of a plan back on the switch it was on ($Switch),
# or disconnects it again ('' : it was not connected). The VM is named by its id, the card by its
# MAC address, and every value is a quoted literal.
function Get-MoveCardBackCommand {
    param($Plan, [string]$Mac, [string]$Switch)
    $vm = "Get-VM -Id $(ConvertTo-QuotedLiteral "$($Plan.Row.id)")"
    if ("$($Plan.From)") { $vm += " -ComputerName $(ConvertTo-QuotedLiteral "$($Plan.From)")" }
    $card = "$vm | Get-VMNetworkAdapter | Where-Object MacAddress -eq $(ConvertTo-QuotedLiteral $Mac)"
    if ($Switch) { return "$card | Connect-VMNetworkAdapter -SwitchName $(ConvertTo-QuotedLiteral $Switch)" }
    return "$card | Disconnect-VMNetworkAdapter"
}

# The sentence when the repair changed the running VM and putting its cards back failed ($Why). The
# cards are read again now: each card the repair changed ($Changed: MAC addresses) that is not on
# the switch it was on ($Before) is named with where it was, where it is now and the command that
# puts it back. When they cannot be read again, every changed card is named that way. $First, when
# given, is the first sentence instead of the one with $Why.
function Get-MoveRestoreFailText {
    param($Plan, $Before, [string[]]$Changed, [string]$Why, [string]$First = '')
    $text = $First
    if (-not $text) { $text = "repairing Hyper-V's report changed the running VM, and putting its cards back failed ($Why). Nothing was moved." }
    $now = $null
    try { $now = Get-MoveLiveSwitches -Plan $Plan } catch { $text += " Where its cards are now could not be read ($(Get-MoveErrorLine $_))." }
    $wrong = @()
    foreach ($mac in @($Changed | Where-Object { $_ })) {
        if ($null -ne $now -and "$($now[$mac])" -eq "$($Before[$mac])") { continue }
        $is = 'where it is now is not known'
        if ($null -ne $now) { $is = "it is $(Get-MoveSwitchWords "$($now[$mac])") now" }
        $back = Get-MoveCardBackCommand -Plan $Plan -Mac $mac -Switch "$($Before[$mac])"
        $wrong += "card $(Get-MoveCardText -Plan $Plan -Mac $mac) was $(Get-MoveSwitchWords "$($Before[$mac])"), $is; to put it back: $back"
    }
    if ($wrong.Count -eq 0) { return "$text Read again now, every card of it is on the switch it was on." }
    return "$text $($Plan.Row.name) may have lost its network: $($wrong -join '; ')."
}

# Right before Move-VM the folder at the destination is looked at again, with every folder of its
# path and below it: a folder or a junction made after the check would take the files of the VM.
# Throws, with nothing moved, the reasons the check would give now. Plan.Root is the root of the
# path that the check used; without it, the folder above the destination folder.
function Assert-MoveFolderNow {
    param($Plan)
    $fqdn = ''
    if (-not "$($Plan.From)") { $fqdn = "$($Plan.To)" }
    $root = "$($Plan.Root)"
    if (-not $root) { $root = Get-MoveParentPath -Path "$($Plan.Folder)" }
    $files = Get-NodeFolderFiles -Fqdn $fqdn -Path "$($Plan.Folder)"
    $trust = @()
    if (@('none', 'empty') -contains $files.State) { $trust = @(Get-MoveFolderTrust -Fqdn $fqdn -Path "$($Plan.Folder)" -Root $root) }
    $target = @{ Side = ''; Label = (Get-MoveSideText -Plan $Plan -Side 'to') }
    $found = @(Get-MoveFolderBlockers -Target $target -FolderState $files.State -FolderFiles $files.Files -Trust $trust)
    if ($found.Count -eq 0) { return }
    $said = $found -join '; '
    throw "the folder at the destination was looked at again right before the move: $said. Nothing was moved."
}

# Moves the VM of a plan with its disks (Move-VM with Hyper-V's report). Before it: Hyper-V is
# asked again (Compare-VM); anything but a card that needs another switch or is disconnected stops
# the move, and so does an answer that differs from what the step showed; the report is repaired
# (Repair-MoveReport); the folder at the destination is looked at again (Assert-MoveFolderNow).
# A copy plan (Method copy) is moved by copy instead (Invoke-VMCopyMove, with the settings in $Cfg).
# Returns the seconds the move took. Throws when it is refused or fails: up to the line that says
# the move starts, nothing was moved. Move-VM can end without an error and not
# have moved: the caller judges the result by where the VM is afterwards.
function Invoke-VMMove {
    param($Plan, $Cfg = $null)
    if (-not (Test-MoveFolderPath -Path "$($Plan.Folder)")) { throw 'no folder at the destination is named for the VM. Nothing was moved.' }
    if ("$($Plan.Method)" -eq 'copy') { return (Invoke-VMCopyMove -Plan $Plan -Cfg $Cfg) }
    $shown = Get-MoveConnectKey -Plan $Plan
    $report = Compare-VM -VM $Plan.Vm -DestinationHost "$($Plan.To)" -IncludeStorage -DestinationStoragePath "$($Plan.Folder)" -ErrorAction Stop
    Set-MovePlanFindings -Plan $Plan -Found @($report.Incompatibilities | Where-Object { $_ })
    if (@($Plan.Refused).Count -gt 0) { throw "Hyper-V refuses the move now: $($Plan.Refused -join '; '). Nothing was moved." }
    if ((Get-MoveConnectKey -Plan $Plan) -cne $shown) {
        throw 'what Hyper-V says about the cards of the VM is not what this step showed. Nothing was moved: choose the move again.'
    }
    $report = Repair-MoveReport -Plan $Plan -Answer $report
    Assert-MoveFolderNow -Plan $Plan
    Write-Line 'INFO' ("The move of $($Plan.Row.name) to $(Get-MoveSideText -Plan $Plan -Side 'to') starts now ($(Format-GB $Plan.Row.usedGB) on disk). " +
        'Hyper-V shows the progress in its own bar. Leave this window open until the move has ended.')
    Write-Line 'INFO' ('If this window closes during a move, Hyper-V may finish or stop it. The next start of phase 5 shows where the VM is and ' +
        'offers what is left.')
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $null = Move-VM -CompatibilityReport $report -ErrorAction Stop
    return [int]$watch.Elapsed.TotalSeconds
}

# Where a VM is, as the end of a sentence: "on this server", "on AZL-N1", "on this server and on
# AZL-N1", or that it was not found; then where a planned VM of its id is ($Planned, Find-MoveVM),
# which is named as such and never as the VM.
function Get-MovePlacesText {
    param([string[]]$Places, [string[]]$Planned = @())
    $at = @($Places | Where-Object { $_ })
    $text = 'found neither on this server nor on a usable node'
    if ($at.Count -gt 0) { $text = 'on ' + ($at -join ' and on ') }
    $held = @($Planned | Where-Object { $_ })
    if ($held.Count -eq 0) { return $text }
    return "$text; a planned VM of its id (a copy read by Hyper-V and never imported: not a VM) is on $($held -join ' and on ')"
}

# Where a VM is, from what Find-MoveVM read, as the end of a sentence (Get-MovePlacesText).
function Get-MoveWhereText {
    param($Where)
    return (Get-MovePlacesText -Places @(Get-MovePlaces -Where $Where) -Planned @($Where.Planned))
}

# The nodes that were not asked (not usable), as the end of a good check text, or ''.
function Get-MoveOthersText {
    param([object[]]$Others)
    $all = @($Others | Where-Object { $_ } | ForEach-Object { "$($_.Name) ($($_.Why))" })
    if ($all.Count -eq 0) { return '' }
    return "; not looked at: $($all -join ', ')"
}

# Reads the result of a move back: the VM is at the destination of the plan, in the state it had
# right before the move ($State), and nowhere else (this server and every usable node are asked;
# $Others: the nodes that are not usable, named in the text). Returns what a check answers
# (New-StepCheck). Found on two servers is a twin; a usable node that could not be asked fails it.
function Test-VMMoved {
    param($Plan, [object[]]$Nodes, [string]$State, [object[]]$Others = @())
    $name = "$($Plan.Row.name)"
    $id = "$($Plan.Row.id)"
    $toHere = [bool]"$($Plan.From)"
    $there = Get-MoveSideText -Plan $Plan -Side 'to'
    $where = Find-MoveVM -Id $id -Nodes $Nodes
    $places = @(Get-MovePlaces -Where $where)
    $unread = @($where.Unread | Where-Object { $_ })
    if ($unread.Count -gt 0) { return (New-StepCheck -Ok $false -Bad "$($unread -join ', ') could not be asked where $name is now") }
    $arrived = ($toHere -and $where.Here) -or (-not $toHere -and @($where.Nodes) -contains "$($Plan.ToLabel)")
    if (-not $arrived) { return (New-StepCheck -Ok $false -Bad "$name is not on ${there}: it is $(Get-MoveWhereText -Where $where)") }
    if ($places.Count -gt 1) {
        return (New-StepCheck -Ok $false -Bad "$name is registered $(Get-MovePlacesText -Places $places): a twin. Two copies of one VM must never run")
    }
    $fqdn = ''
    if (-not $toHere) { $fqdn = "$($Plan.To)" }
    $now = "$((Get-MoveVM -Id $id -Fqdn $fqdn).State)"
    $good = "$name is on $there, $($now.ToLowerInvariant()) as before, and on no other server that was asked$(Get-MoveOthersText -Others $Others)"
    return (New-StepCheck -Ok ($now -eq $State) -Good $good -Bad "$name is on $there, but it is $now now and it was $State right before the move")
}

# True when a text is an IPv4 address whose answer to a ping says something about the VM. The
# address comes from the VM itself, so an address that proves nothing is refused: 0.x (0.0.0.0
# too), 127.x (this server answers it itself), 169.254.x (an address a card gives itself), and 224
# and above (multicast, reserved, and the broadcast 255.255.255.255). Only the digits 0 to 9 count:
# \d would also take the digits of other scripts, which no number can be made of.
function Test-MoveIpv4 {
    param([string]$Ip)
    if ("$Ip" -notmatch '\A([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\z') { return $false }
    $parts = @([int]$Matches[1], [int]$Matches[2], [int]$Matches[3], [int]$Matches[4])
    if (@($parts | Where-Object { $_ -gt 255 }).Count -gt 0) { return $false }
    if ($parts[0] -eq 0 -or $parts[0] -eq 127 -or $parts[0] -ge 224) { return $false }
    return (-not ($parts[0] -eq 169 -and $parts[1] -eq 254))
}

# True when an address answers a ping now (Get-PathLatency: four pings).
function Test-MoveGuest {
    param([string]$Ip)
    if (-not (Test-MoveIpv4 -Ip $Ip)) { return $false }
    return ($null -ne (Get-PathLatency -ComputerName $Ip))
}

# The first IPv4 address of the cards of a VM that answers a ping now, or ''. At most three
# addresses are tried: one that does not answer costs some seconds. The addresses are what the VM
# itself reports; a VM that reports none, or answers on none, is not checked by ping after the move.
function Get-MoveGuestAnswer {
    param($Row)
    $ips = @($Row.cards | Where-Object { $_ } | ForEach-Object { $_.Ips } | Where-Object { Test-MoveIpv4 -Ip "$_" } | Select-Object -First 3)
    foreach ($ip in $ips) {
        if (Test-MoveGuest -Ip "$ip") { return "$ip" }
    }
    return ''
}
