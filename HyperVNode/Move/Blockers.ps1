# What stops a move. Every reason is one sentence, and all of them are collected: the operator
# sees the whole list at once. A VM with a reason is not moved, and nothing is changed for it. A
# fact that a blocker needs and that could not be read stops the move as the blocker would.
# Checkpoints do not stop a move (they travel with the VM): they are a line of the plan.

# How a destination stands in a sentence: "this server", or the name of the node.
function Get-MoveTargetText {
    param($Target)
    if ("$($Target.Side)" -eq 'host') { return 'this server' }
    return "$($Target.Label)"
}

# The disk files of a row with every parent, each once.
function Get-MoveRowPaths {
    param($Row)
    $all = @(@($Row.files | Where-Object { $_ }) | ForEach-Object { "$($_.Path)"; @($_.Parents) })
    return @($all | Where-Object { $_ } | Sort-Object -Unique)
}

# Why a VM is treated as a VM of Azure Local itself, or '': by its name (Test-PlatformVMName, in the
# row), or because its folder or a disk file lies on a volume Azure Local keeps for itself.
function Get-MovePlatformWhy {
    param($Row)
    $self = 'it is treated as a VM of Azure Local itself'
    if ($Row.platform) { return "$self (by its name): such a VM is never moved or stopped by hand" }
    $infra = @(@("$($Row.path)") + @(Get-MoveRowPaths -Row $Row) | Where-Object { Test-MoveInfraPath -Path $_ }) | Select-Object -First 1
    if ($infra) { return "its files lie on $infra, Azure Local's own volume: $self, and such a VM is never moved by hand" }
    return ''
}

# Two disk files of one name: with all files in one folder at the destination, one would replace
# the other. Returns the first such name, or ''.
function Get-MoveSameFileName {
    param($Row)
    $leaves = @(Get-MoveRowPaths -Row $Row | ForEach-Object { ("$_" -split '\\')[-1].ToLowerInvariant() })
    $twice = @($leaves | Group-Object | Where-Object { $_.Count -gt 1 }) | Select-Object -First 1
    if ($twice) { return "$($twice.Name)" }
    return ''
}

# What in the VM itself stops a move: its state, what Hyper-V reports, what it is, its version, and
# what does not travel with a VM.
function Get-MoveVMBlockers {
    param($Row, $Target)
    $at = Get-MoveTargetText $Target
    $found = @()
    if (@('Running', 'Off') -notcontains "$($Row.state)") { $found += "its state is $($Row.state): only a VM that is running or off is moved" }
    if (-not $Row.statusOk) { $found += "Hyper-V reports '$($Row.status)' for it, not 'Operating normally': a backup, a merge or a move may be running" }
    $platform = Get-MovePlatformWhy -Row $Row
    if ($platform) { $found += $platform }
    $versions = @($Target.Versions | Where-Object { $_ })
    if ($versions.Count -gt 0 -and $versions -notcontains "$($Row.version)") {
        $found += ("its configuration version $($Row.version) does not run on $at (which runs $($versions -join ', ')): a VM cannot be taken " +
            'to an older configuration version, not even shut down')
    }
    $found += @(Get-MoveDeviceBlockers -Row $Row)
    $same = Get-MoveSameFileName -Row $Row
    if ($same) { $found += "two of its disks have the same file name ($same): one folder cannot hold both" }
    $found += @($Row.factsWhy | Where-Object { $_ })
    $managed = @($Row.cards | Where-Object { $_ -and "$($_.Profile)" }) | Select-Object -First 1
    if ($managed) {
        $found += ("its card '$($managed.Name)' is managed by the cluster's network controller (SDN): its network rules are kept by the " +
            'network controller and do not travel')
    }
    return $found
}

# What a VM carries that does not travel with it: hardware of its server, a shared disk, a TPM
# key, an ISO, a replication, a size that could not be read.
function Get-MoveDeviceBlockers {
    param($Row)
    $found = @()
    if ([int]$Row.passThrough -gt 0) { $found += 'it has a pass-through disk: a physical disk does not travel with a VM' }
    if ([int]$Row.devices -gt 0) { $found += 'it has an assigned device or a GPU partition: hardware of its server does not travel with a VM' }
    if ($Row.sharedDisk) { $found += 'it has a shared virtual disk (a guest cluster): such a disk does not travel with one VM' }
    if ($Row.tpm) { $found += 'it has a virtual TPM: its key protector must be at the destination first, and this wizard does not carry it' }
    if ([int]$Row.iso -gt 0) { $found += 'an ISO is attached: Hyper-V stops the move with error 0xC03A0014: eject it first' }
    if ($Row.replication) { $found += "Hyper-V Replica is set up for it ($($Row.replication)): the replication does not follow a move made here" }
    if ($null -eq $Row.usedGB) { $found += 'the size of its disks could not be read' }
    return $found
}

# The processors of the two sides, for a running VM only (a VM that is off moves without that
# check). $From and $To are results of Get-MoveProcessor, each with the Name of its computer. A side
# whose maker or description is not known stops the move as one that could not be read. The models
# are compared (Get-MoveCpuModel), not the steppings.
function Get-MoveCpuBlockers {
    param($Row, $From, $To)
    if (-not $Row.running) { return @() }
    foreach ($side in @($From, $To)) {
        $why = "$($side.Why)"
        if (-not $why -and -not ("$($side.Vendor)" -and "$($side.Id)")) { $why = 'Windows named no maker or no description of its processor' }
        if ($why) { return @("the processors could not be read on $($side.Name): $why") }
    }
    $pair = "$($From.Name) and $($To.Name)"
    if ($From.Vendor -ne $To.Vendor) {
        return @("$pair have processors of different makers ($($From.Vendor), $($To.Vendor)): a running VM cannot move between them; shut it down to move it")
    }
    if ((Get-MoveCpuModel "$($From.Id)") -eq (Get-MoveCpuModel "$($To.Id)")) { return @() }
    if ($null -eq $Row.compat) { return @("its processor compatibility could not be read, and the processors of $pair differ") }
    if ($Row.compat) { return @() }
    return @(("its processor compatibility is off, and the processors of $pair differ ($($From.Id); $($To.Id)): Hyper-V refuses the live " +
            'move. Shut it down, turn on processor compatibility (Set-VMProcessor -CompatibilityForMigrationEnabled $true), and start it ' +
            'again; or move it while it is off'))
}

# What the destination lacks for the VM: room for its disks (what they hold now plus 5 percent plus
# 10 GB), free memory for a VM that runs (what it needs plus 2 GB), healthy storage on the cluster,
# and every fact of it that could not be read.
function Get-MoveRoomBlockers {
    param($Row, $Target)
    $at = Get-MoveTargetText $Target
    $found = @()
    if ($null -ne $Row.usedGB -and $null -ne $Target.FreeGB) {
        $need = [math]::Round([double]$Row.usedGB * 1.05 + 10, 1)
        $free = "$(Format-Number $Target.FreeGB 1) GB are free on the volume"
        if ($Target.Limit -eq 'pool') { $free = "the storage pool that all volumes of the cluster share has room for $(Format-Number $Target.FreeGB 1) GB" }
        if ($need -gt [double]$Target.FreeGB) { $found += "too little free space on ${at}: its disks need $(Format-Number $need 1) GB; $free" }
    }
    if ($Row.running -and $null -ne $Target.FreeMemoryGB) {
        $need = [math]::Round([double]$Row.memNeedGB + 2, 1)
        $free = "$(Format-Number $Target.FreeMemoryGB 1) GB are free"
        if ($need -gt [double]$Target.FreeMemoryGB) { $found += "too little free memory on $at for a running VM: it needs $(Format-Number $need 1) GB, $free" }
    }
    foreach ($fact in @($Target.Unread | Where-Object { $_ -and ($_.Only -ne 'running' -or $Row.running) })) {
        $found += "$($fact.What) could not be read on ${at}: $($fact.Why)"
    }
    $sick = @($Target.Unhealthy | Where-Object { $_ })
    if ($sick.Count -gt 0) {
        $found += "a virtual disk of the cluster is not healthy ($($sick -join ', ')): no VM is put on the cluster until its storage is healthy"
    }
    return @($found) + @($Target.Stops | Where-Object { $_ })
}

# Twins, names and fixed MAC addresses. One VM (one id) registered on two servers must never happen:
# found twice, nothing is moved and both places are named. $Where is what Find-MoveVM read now
# ($null when only the lists of the two sides were read: then the rows of the destination decide).
function Get-MoveTwinBlockers {
    param($Row, $Target, $Where)
    $at = Get-MoveTargetText $Target
    $id = "$($Row.id)"
    $found = @()
    $places = @(Get-MovePlaces -Where $Where)
    if ($places.Count -gt 1) { $found += "its id is found on $($places -join ' and '): two copies of one VM must never run, so nothing is moved" }
    elseif (@($Target.Rows | Where-Object { "$($_.id)" -ieq $id }).Count -gt 0) {
        $found += "a VM with the same id is on $at already (a twin: two copies of one VM must never run)"
    }
    $unread = @(@($Where.Unread) | Where-Object { $_ })
    if ($unread.Count -gt 0) { $found += "$($unread -join ', ') could not be asked whether a VM with this id is there: a twin cannot be ruled out" }
    if (@($Target.Rows | Where-Object { "$($_.name)" -ieq "$($Row.name)" -and "$($_.id)" -ine $id }).Count -gt 0) {
        $found += "a VM of the same name ($($Row.name)) is on $at already"
    }
    foreach ($card in @($Row.cards | Where-Object { $_ -and -not $_.DynamicMac -and "$($_.Mac)" })) {
        $other = @($Target.Rows | Where-Object { "$($_.id)" -ine $id -and @($_.macs) -contains (ConvertTo-MoveMac "$($card.Mac)") }) | Select-Object -First 1
        if ($other) { $found += "its card '$($card.Name)' has the fixed MAC address $(ConvertTo-MoveMac "$($card.Mac)"), and $($other.name) on $at has it too" }
    }
    return $found
}

# The folder at the destination: one that is there and holds files is never written into (up to
# five of its files are named), one that could not be looked at is not trusted to be empty, and a
# folder of its path that leads elsewhere or whose owner is no administrator stops the move ($Trust:
# what Get-MoveFolderTrust found). '' (not looked at), none and empty pass.
function Get-MoveFolderBlockers {
    param($Target, [string]$FolderState, [string[]]$FolderFiles = @(), [object[]]$Trust = @())
    $at = Get-MoveTargetText $Target
    $found = @(@($Trust | Where-Object { $_ }) | ForEach-Object { Get-MoveTrustBlockers -Item $_ -At $at })
    if ($FolderState -eq 'files') {
        $names = @($FolderFiles | Where-Object { $_ } | Select-Object -First 5)
        $list = ''
        if ($names.Count -gt 0) { $list = ": $($names -join ', ')" }
        return @("the folder for it on $at is there already and holds files$list") + $found
    }
    if ($FolderState -eq 'unread') { return @("the folder for it on $at could not be looked at: it is not known whether it holds files") + $found }
    return $found
}

# Everything that stops the move of one VM to one destination, as sentences: the VM itself, the
# processors (a running VM), the room there, twins and names, the folder there ($FolderState: what
# Get-NodeFolderFiles said, '' when it was not looked at; $FolderTrust: what Get-MoveFolderTrust
# found), the switches for its cards, and a VM that runs now while the run has no yes to move
# running VMs ($Live). Empty: nothing stops it here. The cluster role, the care and Hyper-V's own
# check are judged by Get-MoveRoleBlockers, Get-MoveCareBlockers and Test-MovePlan.
function Get-MoveBlockers {
    param($Row, $Target, $Where, [string]$FolderState, [string[]]$FolderFiles = @(), $Cpu = $null, [string]$Live = '', [object[]]$FolderTrust = @())
    $found = @(Get-MoveVMBlockers -Row $Row -Target $Target)
    if ($Cpu) { $found += @(Get-MoveCpuBlockers -Row $Row -From $Cpu.From -To $Cpu.To) }
    $found += @(Get-MoveRoomBlockers -Row $Row -Target $Target) + @(Get-MoveTwinBlockers -Row $Row -Target $Target -Where $Where)
    $found += @(Get-MoveFolderBlockers -Target $Target -FolderState $FolderState -FolderFiles $FolderFiles -Trust $FolderTrust)
    $found += @(Get-MoveCardBlockers -Row $Row -Target $Target)
    if ($Row.running -and $Live -ne 'yes') { $found += 'it was off when you marked it and runs now: this run has no yes to move running VMs' }
    return @($found | Where-Object { $_ })
}

# The switch that a card gets at the destination. '' for a card that is not connected, and for a
# card on a switch of Azure Local itself that the destination lacks (it stays unconnected). The
# switch of the same name when the destination has one: Hyper-V connects a card by the name of its
# switch. Else the switch the card was on before it left that side ($Wishes: MAC address -> switch)
# when the destination has it; else the switch chosen for its switch name ($Chosen: name -> switch,
# looked up under the wished name first; '' when the cards on it are to be left not connected).
# $null when it needs one and none is there.
function Get-MoveCardSwitch {
    param($Card, [string[]]$Have, $Wishes, $Chosen)
    $now = "$($Card.Switch)"
    $have = @($Have | Where-Object { $_ })
    if (-not $now) { return '' }
    if ($have -contains $now) { return $now }
    if (Test-MovePlatformSwitch -Name $now) { return '' }
    $wish = ''
    if ($Wishes) { $wish = "$($Wishes[(ConvertTo-MoveMac "$($Card.Mac)")])" }
    if ($wish -and $have -contains $wish) { return $wish }
    foreach ($key in @($wish, $now)) {
        if (-not ($key -and $Chosen -and $Chosen.ContainsKey($key))) { continue }
        if ("$($Chosen[$key])" -eq '' -or $have -contains "$($Chosen[$key])") { return "$($Chosen[$key])" }
    }
    return $null
}

# The cards of the VM that need a switch at the destination and have none, and, where repairing
# Hyper-V's report changed a running VM on this cluster before ($Target.NoRepair), every card whose
# switch the destination lacks. Not judged while the switches of the destination are not known
# (that fact is then an unread one of its own).
function Get-MoveCardBlockers {
    param($Row, $Target)
    if ($null -eq $Target.Switches) { return @() }
    $have = @($Target.Switches | Where-Object { $_ })
    $at = Get-MoveTargetText $Target
    $found = @()
    $moved = @()
    foreach ($card in @($Row.cards | Where-Object { $_ -and "$($_.Switch)" })) {
        $to = Get-MoveCardSwitch -Card $card -Have $have -Wishes $Target.Wishes -Chosen $Target.Chosen
        if ($null -eq $to) { $found += "a card needs a switch on $at and none is chosen: '$($card.Name)' (on '$($card.Switch)' now)" }
        elseif ("$to" -ne "$($card.Switch)") { $moved += "$($card.Name)" }
    }
    if ($Target.NoRepair -and $moved.Count -gt 0) {
        $found += ("a card of it needs another switch, or must be disconnected, on $at, and repairing Hyper-V's report changed a running VM " +
            "on this cluster before ($($Target.NoRepair)): the wizard does not repair cards here any more")
    }
    return $found
}

# What in the cluster role of a VM stops the wizard from removing it: a role that holds more than
# the VM itself (resource types other than 'Virtual Machine' and 'Virtual Machine Configuration'),
# a role whose resources could not be told (removing a role removes everything in it), and a role
# whose state does not fit the VM (Online for a running VM, Offline for one that is off).
function Get-MoveRoleBlockers {
    param($Group, $Row)
    if (-not $Group) { return @() }
    $types = @($Group.Types | Where-Object { $_ } | ForEach-Object { "$_" })
    if ($types -notcontains 'Virtual Machine') {
        return @("the resources of its cluster role '$($Group.Name)' could not be told: it is not known what removing the role would remove")
    }
    $found = @()
    $more = @($types | Where-Object { @('Virtual Machine', 'Virtual Machine Configuration') -notcontains $_ } | Select-Object -Unique)
    if ($more.Count -gt 0) {
        $found += "its cluster role '$($Group.Name)' holds more than the VM itself ($($more -join ', ')): removing the role would remove that too"
    }
    $fit = 'Offline'
    if ($Row.running) { $fit = 'Online' }
    if ("$($Group.State)" -ne $fit) {
        $found += ("its cluster role '$($Group.Name)' is $($Group.State), which does not fit a VM that is $($Row.state) (Online for a running VM, " +
            'Offline for one that is off): the cluster may be moving or starting it')
    }
    return $found
}

# What the path proof and the Windows builds say against removing a VM's cluster role here: the
# cluster's care failed in the proof, or this server's Windows is older than the cluster's ($Gap)
# and the care was not proven from here. Nothing for a VM without a role, and nothing in a run whose
# operator said yes to moving although the path is not proven ($Accepted): the step that removes
# the role then says what was not shown, and asks.
function Get-MoveCareBlockers {
    param($Group, $Proof, $Gap, [string]$Id, [bool]$Accepted = $false)
    if (-not $Group -or $Accepted) { return @() }
    $care = "$($Proof.care)"
    if ($care -eq 'failed') {
        return @(("the cluster's care failed in the path proof ($($Proof.careWhy)): a VM whose role is removed might stop, or could not be given " +
            'its role back from here'))
    }
    if (-not $Gap -or $care -eq 'proven') { return @() }
    return @(("this server's Windows (build $($Gap.Here)) is older than $($Gap.Node)'s (build $($Gap.Build)), and the cluster's care was not proven " +
            "from here with the test VM. To move it anyway: on a node, run Remove-ClusterGroup -VMId $(ConvertTo-QuotedLiteral $Id) -RemoveResources " +
            '-Force, then choose it again'))
}
