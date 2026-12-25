# The move by copy: the plan. Windows does not move a VM between two of its editions that differ
# (Windows Server and Azure Local): Hyper-V's own check of a move cannot even be made, the request
# ends with error 0x80070032 "The request is not supported", and the receiving side notes event
# 21092. That holds in both directions, for a VM that runs and for one that is off (seen on real
# servers), and Microsoft says the same of this pair: live migration and Hyper-V Replica from Windows
# Server to Azure Local are not supported, and its own manual way is to copy the files of the VM
# and to import it in place. A plan that meets this refusal is therefore not refused: it becomes a
# copy plan (Method 'copy'), checked by what the wizard can read itself. The move then runs with
# the VM shut down (Move/CopyRun.ps1).

# True when an error of Hyper-V's check says that these two servers move no VM between them at all
# (it says nothing about the VM). The number is read, not the words: they are written in the
# language of Windows.
function Test-MoveEditionRefusal {
    param($Problem)
    $all = "$($Problem.FullyQualifiedErrorId) $($Problem.Exception.Message) $Problem"
    return ($all -match '(?i)0x80070032')
}

# Asks Hyper-V, with a VM of the source side, whether these two servers move a VM between them at
# all: the dry run of a move into $Folder, the same question the check of each move asks (without
# a folder Hyper-V does not take the question: seen on a real server). It changes nothing. True
# when Hyper-V refuses the pair itself: VMs then move by copy. Any other answer, another error, or
# no folder to ask with says nothing here: the check of each move judges it.
function Test-MovePairCopy {
    param($Vm, [string]$To, [string]$Folder)
    if (-not (Test-MoveFolderPath -Path $Folder)) { return $false }
    try { $null = Compare-VM -VM $Vm -DestinationHost $To -IncludeStorage -DestinationStoragePath $Folder -ErrorAction Stop; return $false }
    catch { return (Test-MoveEditionRefusal -Problem $_) }
}

# The line that says what the probe found, for a pair that moves by copy.
$script:MovePairCopyLine = ('Hyper-V was asked and does not move a VM directly between this server and the cluster (error 0x80070032: ' +
    'two editions of Windows). VMs are moved by copy here: shut down, copied, registered with the same identity.')

# What a card is known by across a copy: its name and its MAC address.
function Get-MoveCopyCardKey {
    param([string]$Name, [string]$Mac)
    return "$Name|$(ConvertTo-MoveMac $Mac)"
}

# What in the cards of a VM stops a move by copy: a card that needs a switch at the destination and
# has none, and two cards of one name and one MAC address that go to different switches (after the
# copy nothing tells them apart).
function Get-MoveCopyCardBlockers {
    param($Plan)
    $found = @()
    $there = Get-MoveSideText -Plan $Plan -Side 'to'
    $cards = @($Plan.Row.cards | Where-Object { $_ })
    foreach ($card in $cards) {
        if ($null -ne (Get-MoveCardSwitch -Card $card -Have @($Plan.Have) -Wishes $Plan.Wishes -Chosen $Plan.Switches)) { continue }
        $found += "the card '$($card.Name)' needs a switch on $there and none is chosen (there is no switch '$($card.Switch)' there)"
    }
    $key = { Get-MoveCopyCardKey -Name "$($_.Name)" -Mac "$($_.Mac)" }
    foreach ($same in @($cards | Group-Object $key | Where-Object { $_.Count -gt 1 })) {
        $to = @($same.Group | ForEach-Object { "$(Get-MoveCardTarget -Plan $Plan -Card $_)" } | Select-Object -Unique)
        if ($to.Count -lt 2) { continue }
        $found += ("two of its cards have the name '$($same.Group[0].Name)' and the same MAC address and go to different switches: " +
            'a move by copy cannot tell them apart')
    }
    return $found
}

# What the person does to move a VM whose disk stands on another disk by copy.
$script:MoveCopyParentStep = ('To move it: delete its checkpoints in Hyper-V Manager (that merges them into its disk) and wait until the ' +
    'merge has ended, or merge a differencing disk into a disk that stands alone (Edit Disk, Merge); then run the move again')

# The disks of a row that stand on another disk (a checkpoint or a differencing disk: the copy takes
# only disks that stand alone), each as a sentence with the way to move the VM all the same. Known
# from the row alone: the list before the pick shows them where every move will be by copy.
function Get-MoveCopyParentBlockers {
    param($Row)
    $found = @()
    foreach ($f in @(@($Row.files | Where-Object { $_ }) | Where-Object { @($_.Parents).Count -gt 0 })) {
        $found += ("its disk $($f.Path) stands on another disk (a checkpoint or a differencing disk): a move by copy takes only disks that " +
            "stand alone. $($script:MoveCopyParentStep)")
    }
    return $found
}

# What stops a move by copy, as sentences: a disk that stands on another disk, two disks of the same
# file name (they would land in one folder), and what its cards stop (Get-MoveCopyCardBlockers).
function Get-MoveCopyBlockers {
    param($Plan)
    $found = @(Get-MoveCopyParentBlockers -Row $Plan.Row)
    $files = @($Plan.Row.files | Where-Object { $_ })
    $names = @($files | ForEach-Object { [System.IO.Path]::GetFileName("$($_.Path)").ToLowerInvariant() })
    if (@($names | Select-Object -Unique).Count -lt $names.Count) {
        $found += "two of its disks have the same file name: they would land in one folder. $($script:MoveSameNameStep)"
    }
    return @($found) + @(Get-MoveCopyCardBlockers -Plan $Plan)
}

# Makes a plan a copy plan and checks it. Hyper-V answered (it moves nothing between these two), so
# Compared is set; Connect and Disconnect stay empty: what becomes of each card is worked out from
# the cards themselves (Get-MoveCardTarget does that when Hyper-V named none). Hard says that the
# VM runs and takes no shut-down from outside: the move can then only turn it off.
function Set-MoveCopyPlan {
    param($Plan)
    $Plan.Method = 'copy'
    $Plan.Hard = Test-MoveCopyHard -Plan $Plan
    $Plan.Compared = $true
    $Plan.Connect = @(); $Plan.Disconnect = @(); $Plan.Deferred = @()
    $Plan.Refused = @(Get-MoveCopyBlockers -Plan $Plan)
}

# The copy plan of a VM that still has its cluster role, on a pair of servers that the path proof
# showed to move VMs by copy. Hyper-V answers no question about a move of a VM while the cluster
# cares for it (its check of the move ends with an error that names the cluster: seen on a real
# cluster), so the refusal of the pair cannot be read yet. The plan is checked by what the wizard
# reads itself, and it says that Hyper-V is asked again at task I.3, once the role is gone: what
# Hyper-V refuses then ends the VM's flow before anything is moved.
function Set-MoveCopyRolePlan {
    param($Plan, $Problem)
    Set-MoveCopyPlan -Plan $Plan
    $Plan.Compared = $false
    $why = (Get-MoveErrorLine $Problem).TrimEnd('.')
    $Plan.Deferred = @("Hyper-V cannot be asked about it while the cluster cares for it ($why): it is asked again at task I.3, once the role is gone")
}

# The words for a VM that a move by copy can only turn off.
$script:MoveCopyHardWords = ('it runs now and takes no shut-down from outside (no operating system that answers, or its shut-down service is ' +
    'off): it is TURNED OFF for the move, which is like pulling its plug. A VM without an operating system loses nothing by it.')

# What a move by copy means for the VM, as the lines a check and a move task show.
function Get-MoveCopyWords {
    param($Plan)
    $from = Get-MoveSideText -Plan $Plan -Side 'from'
    $to = Get-MoveSideText -Plan $Plan -Side 'to'
    $lines = @("Windows does not move a VM directly between $from and $to (two editions of Windows): it is moved by copy, shut down.")
    if ($Plan.Direct) { $lines = @("it goes from $from to $to by copy, shut down: the way that Microsoft names for a move onto Azure Local.") }
    if ($Plan.Hard) { $lines += $script:MoveCopyHardWords }
    elseif ("$($Plan.Vm.State)" -eq 'Running') {
        $lines += "it runs now: it is shut down by its own shut-down (not a power-off), copied, and started again on $to."
    }
    else { $lines += 'it is off, and it is copied as it is.' }
    $old = 'its old disk files removed'
    if (-not $Plan.Run.Proving) { $old += ', unless another VM uses one of them' }
    if ($Plan.Keep) { $old = 'its old disk files stay there, as no yes was typed to delete them: a second copy, named in the record of the moves' }
    if ($Plan.Keep -and "$($Plan.KeepWords)") { $old = "$($Plan.KeepWords)" }
    $lines += ("its files are copied and compared ($(Format-GB $Plan.Row.usedGB) on disk), it is registered on $to with the same identity, and only " +
        "then is it taken off $from and $old.")
    return $lines
}

# The word for a move that was made, for the table at the end of a run: a move by copy says that
# the time shown is the time the VM was away (shut down, copied, started again).
function Get-MoveDoneWord {
    param($Ctx)
    if ("$($Ctx.Plan.Method)" -ne 'copy') { return 'moved' }
    if ("$($Ctx.StateBefore)" -eq 'Running') { return 'moved by copy (it was away for the time shown)' }
    return 'moved by copy (it was off)'
}

# The commands of a move by copy, in one line for the task that asks. A VM that is off is neither
# stopped nor started.
function Get-MoveCopyCommandText {
    param($Plan)
    $id = ConvertTo-QuotedLiteral "$($Plan.Row.id)"
    $folder = ConvertTo-QuotedLiteral "$($Plan.Folder)"
    if ("$($Plan.From)") { $id += " -ComputerName $(ConvertTo-QuotedLiteral "$($Plan.From)")" }
    $copy = "copy of its configuration and disks to $folder; Compare-VM -Path <configuration> -Register; Import-VM; Remove-VM at the source"
    if (-not $Plan.Row.running) { return "Get-VM -Id $id; $copy" }
    $stop = 'Stop-VM -Force'
    if ($Plan.Hard) { $stop = 'Stop-VM -TurnOff -Force' }
    return "Get-VM -Id $id | $stop; $copy; Start-VM"
}
