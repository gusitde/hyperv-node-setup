# What a move by copy leaves at the destination when it fails between the reading of the copy and
# its import: a planned VM. Hyper-V makes one of the copied configuration when it reads it in place
# (Compare-VM -Register) and keeps it until it is imported (Import-VM) or discarded. Read on a real
# server: Get-VM -Id finds it (a VM, Off, its path the folder of the copy, not clustered); the list
# of all VMs and Get-VM -Name do not. It is found and discarded through Hyper-V's own WMI service
# (the namespace root\virtualization\v2): the class Msvm_PlannedComputerSystem, whose Name is the id
# of the VM, and the method DestroySystem of Msvm_VirtualSystemManagementService. Only an object of
# that class is ever given to DestroySystem, never a VM (Msvm_ComputerSystem). The undo of a failed
# copy, the check before the shut-down and the repair of a broken copy (Phases/MoveBrokenFix.ps1)
# use it. The discard goes through Hyper-V's module first, so that the module of this window stays in
# task with what Hyper-V holds (Remove-MovePlannedHeld).

$script:MoveHyperVSpace = 'root\virtualization\v2'
$script:MovePlannedClass = 'Msvm_PlannedComputerSystem'

# The planned VM of an id on one computer ('' = this server), or $null. An error goes to the caller.
function Get-MovePlannedVM {
    param([string]$Id, [string]$Fqdn)
    $where = @{}
    if ($Fqdn) { $where['ComputerName'] = $Fqdn }
    $guid = ([guid]$Id).ToString()
    $all = @(Get-CimInstance @where -Namespace $script:MoveHyperVSpace -ClassName $script:MovePlannedClass -Filter "Name='$guid'" -ErrorAction Stop)
    return (@($all | Where-Object { $_ -and "$($_.Name)" -ieq $guid }) | Select-Object -First 1)
}

# What a person does after a discard by hand in another window (Get-MovePlannedHandText): start the
# wizard again, as the Hyper-V module of a wizard that runs still holds what was discarded behind its back.
$script:MovePlannedHandAfter = ('After a discard by hand, start the wizard again: the Hyper-V module of a wizard that runs does not see ' +
    'a discard made in another window.')

# The command that the wizard runs to discard the planned VM of an id, as one line for a sentence ('' =
# this server): Hyper-V's module first, and DestroySystem of its WMI service only when the module cannot
# (Remove-MovePlannedVM).
function Get-MovePlannedRunText {
    param([string]$Id, [string]$Fqdn)
    $on = ''
    if ($Fqdn) { $on = " -ComputerName $(ConvertTo-QuotedLiteral $Fqdn)" }
    return ("Remove-VM -VM (Get-VM$on -Id '$(([guid]$Id).ToString())') -Force (when Hyper-V's module cannot discard it: DestroySystem of " +
        "Hyper-V's WMI service)")
}

# The command that discards the planned VM of an id by hand, as one line for a sentence ('' = it is
# run on this server, else on the computer named). Where a person is to run it, $script:MovePlannedHandAfter follows.
function Get-MovePlannedHandText {
    param([string]$Id, [string]$Fqdn)
    $on = ''
    if ($Fqdn) { $on = " -ComputerName $(ConvertTo-QuotedLiteral $Fqdn)" }
    $read = "Get-CimInstance$on -Namespace root\virtualization\v2 -ClassName"
    return ("`$s = $read Msvm_VirtualSystemManagementService; `$p = $read Msvm_PlannedComputerSystem -Filter `"Name='$(([guid]$Id).ToString())'`"; " +
        'Invoke-CimMethod -InputObject $s -MethodName DestroySystem -Arguments @{ AffectedSystem = $p }')
}

# Discards the planned VM of an id through Hyper-V's own module (Remove-VM -Force on the object that
# Get-VM -Id returns), so that the module of this window knows that it is gone: a planned VM discarded
# behind its back stays in what it holds, and its next Compare-VM -Register of that id tries to delete
# it again and fails ("Deleting '<VM>' failed"). Only when the list of VMs there holds no VM of the id
# (Read-MoveVM); the caller has read the id as a Msvm_PlannedComputerSystem. Returns $true when the
# module took the order, else $false with the reason in the detail log (the caller then discards it
# through WMI). Never throws.
function Remove-MovePlannedHeld {
    param([string]$Id, [string]$Fqdn)
    $on = 'this server'
    if ($Fqdn) { $on = $Fqdn }
    $say = { param($Why) Write-DetailLog -Kind 'FACT' -Text "planned VM $Id on ${on}: discarded through WMI (DestroySystem), not the Hyper-V module: $Why" }
    try { $read = Read-MoveVM -Id $Id -Fqdn $Fqdn }
    catch { & $say "the module could not read it ($((Get-MoveErrorLine $_).TrimEnd('.')))"; return $false }
    if ($read.Vm) { & $say 'a VM of that id is registered there, so Remove-VM is not used'; return $false }
    if (-not $read.Held) { & $say 'Get-VM -Id does not find it there'; return $false }
    try { Remove-VM -VM $read.Held -Force -ErrorAction Stop }
    catch { & $say "Remove-VM refused it ($((Get-MoveErrorLine $_).TrimEnd('.')))"; return $false }
    Write-DetailLog -Kind 'FACT' -Text "planned VM $Id on ${on}: discarded through the Hyper-V module (Remove-VM -Force)"
    return $true
}

# Gives one planned VM to DestroySystem of Hyper-V's WMI service on one computer ('' = this server) and
# returns Hyper-V's answer (0 done, 4096 a job). An object of another class is never given: this
# throws. An error goes to the caller. Called by Remove-MovePlannedVM only.
function Invoke-MovePlannedDestroy {
    param($Planned, [string]$Fqdn)
    if ("$($Planned.CimSystemProperties.ClassName)" -ne $script:MovePlannedClass) { throw 'only a planned VM is ever given to DestroySystem' }
    $where = @{}
    if ($Fqdn) { $where['ComputerName'] = $Fqdn }
    $service = @(Get-CimInstance @where -Namespace $script:MoveHyperVSpace -ClassName Msvm_VirtualSystemManagementService -ErrorAction Stop) |
        Select-Object -First 1
    return [int](Invoke-CimMethod -InputObject $service -MethodName DestroySystem -Arguments @{ AffectedSystem = $Planned } -ErrorAction Stop).ReturnValue
}

# Discards a planned VM that Get-MovePlannedVM read on one computer ('' = this server) and reads back
# that it is gone, for at most the seconds of the setting SettleSeconds (Hyper-V may answer with a
# job, 4096, that ends a moment later). Through Hyper-V's module first (Remove-MovePlannedHeld), and
# through WMI (DestroySystem) only when that is not possible: $Way.Wmi is then $true (the module of
# this window may still hold it: Get-MoveRegisterError). Returns '' when it is gone, else why not, in
# words. Never throws. An object of another class than Msvm_PlannedComputerSystem is never given to Hyper-V.
function Remove-MovePlannedVM {
    param($Planned, [string]$Fqdn, $Cfg, [hashtable]$Way = @{})
    $class = "$($Planned.CimSystemProperties.ClassName)"
    if ($class -ne $script:MovePlannedClass) { return "it is read as '$class', not as a planned VM, so it was not touched" }
    $id = "$($Planned.Name)"
    try {
        $code = 0
        if (-not (Remove-MovePlannedHeld -Id $id -Fqdn $Fqdn)) { $Way.Wmi = $true; $code = Invoke-MovePlannedDestroy -Planned $Planned -Fqdn $Fqdn }
        if ($code -ne 0 -and $code -ne 4096) { return "Hyper-V answered the order to discard it with the code $code" }
        $wait = @{ Read = { [bool](Get-MovePlannedVM -Id $id -Fqdn $Fqdn) }; Done = { param($v) -not $v[0] }
            Seconds = [int]$Cfg.SettleSeconds; PollSeconds = [int]$Cfg.PollSeconds }
        if (@(Wait-ForValue @wait)[0]) { return "it is still there $([int]$Cfg.SettleSeconds) seconds after Hyper-V took the order" }
    }
    catch { return (Get-MoveErrorLine $_).TrimEnd('.') }
    return ''
}

# The error of a Compare-VM -Register that failed: Hyper-V's own error, unless its words name a delete.
# Then Hyper-V's module of this window may still hold a planned VM of the id that is gone (discarded
# behind its back): it tries to delete it again and fails, and a new window does not hold it. The
# sentence says so, and what to do first.
function Get-MoveRegisterError {
    param($Plan, $Problem)
    $line = (Get-MoveErrorLine $Problem).TrimEnd('.')
    if ($line -notmatch '(?i)delet') { return $Problem }
    return ("Hyper-V on $(Get-MoveSideText -Plan $Plan -Side 'to') could not register the copy: start the wizard again (a new PowerShell window) " +
        "and run the move once more. The Hyper-V module of this window may still hold an old planned VM of $($Plan.Row.name) that is gone " +
        "(Hyper-V said: $line)")
}

# The planned VM of a copy plan at its destination, discarded and read back. Returns a sentence about
# it, or '' when there is none: discarded, or still there with the command that discards it by hand.
function Clear-MoveCopyPlanned {
    param($Plan, $Cfg)
    $fqdn = Get-MoveCopyFqdn -Plan $Plan -Side 'to'
    $to = Get-MoveSideText -Plan $Plan -Side 'to'
    $hand = "a VM of its id that Get-VM -Id finds there and the list of VMs (Get-VM) does not show is one; discard it by hand there: " +
        (Get-MovePlannedHandText -Id "$($Plan.Row.id)" -Fqdn $fqdn) + ". $script:MovePlannedHandAfter"
    try { $planned = Get-MovePlannedVM -Id "$($Plan.Row.id)" -Fqdn $fqdn }
    catch { return "Whether Hyper-V holds a planned VM of the copy on $to could not be read ($((Get-MoveErrorLine $_).TrimEnd('.'))): $hand" }
    if (-not $planned) { return '' }
    $why = Remove-MovePlannedVM -Planned $planned -Fqdn $fqdn -Cfg $Cfg
    if (-not $why) { return "The planned VM that Hyper-V had made of the copy on $to was discarded (checked: it is gone)." }
    return "The planned VM that Hyper-V made of the copy on $to is still there ($why): $hand"
}

# Starts the VM again where it was, when it ran before its copy, and returns what was put back ($Said) with it, as the end of an error
# sentence. A VM that somebody has started there meanwhile runs already. A start that fails is ordered again (Start-MoveVMAgain).
function Restore-MoveCopyVM {
    param($Plan, $Stop, [string]$Said, $Cfg)
    return (Get-MoveBackText -Plan $Plan -Said $Said -Start (Start-MoveCopyBack -Plan $Plan -Stop $Stop -Cfg $Cfg))
}

# The start of Restore-MoveCopyVM alone: what Start-MoveVMAgain returns, or $null for a VM that did not run. $Tries: how many orders at most, else what
# the run says.
function Start-MoveCopyBack {
    param($Plan, $Stop, $Cfg, [int]$Tries = [int]$Cfg.StartTries)
    if (-not $Stop.Ran) { return $null }
    $at = @{ Id = "$($Plan.Row.id)"; But = (Get-MoveCopyFqdn -Plan $Plan -Side 'from'); Other = { Get-MoveCopyVM -Plan $Plan -Side 'to' }
        Twins = @($Plan.Twins); Tries = $Tries }
    return (Start-MoveVMAgain -Cfg $Cfg -Name "$($Plan.Row.name)" -Vm $Stop.Vm @at -Read { Get-MoveCopyVM -Plan $Plan -Side 'from' })
}

# What became of the VM at its old place, behind what was put back ($Said). $Start: what Start-MoveCopyBack returned.
function Get-MoveBackText {
    param($Plan, [string]$Said, $Start)
    $name = "$($Plan.Row.name)"
    if ($null -eq $Start) { return "$Said." }
    if ($Start.Ran) { return "$Said, and $name runs where it was." }
    if (-not $Start.Why) { return "$Said, and $name was started again where it was." }
    if ("$($Start.At)") { return "$Said. $name was NOT started again where it was: $($Start.Why)." }
    return "$Said. $name could NOT be started again where it was ($($Start.Why)): start it there."
}

# After a move by copy that failed before the VM was imported at the destination: the planned VM
# that Hyper-V made of the copy there is discarded (Clear-MoveCopyPlanned), the copies this run made
# are removed, and the VM is started again where it was when it ran before. Returns the end of the
# error sentence: what was put back, and what could not be. -Importing: it failed while Hyper-V took the copy in. The
# import can have been done all the same: then nothing at the destination is touched (Get-MoveCopyThereText). The VM is started
# first of all: it is off, and the destination, which is cleaned after that, can be the one in trouble. When that first order fails, the
# cleaning comes before the further ones: they can take days, and by then the files at the destination can be somebody's.
function Undo-MoveCopy {
    param($Plan, $Cfg, $Stop, [object[]]$List, [switch]$Importing)
    $start = Start-MoveCopyBack -Plan $Plan -Stop $Stop -Cfg $Cfg -Tries 1
    $there = ''
    if ($Importing) { $there = Get-MoveCopyThereText -Plan $Plan } else { $there = Get-MoveCopyTakenText -Plan $Plan }
    $clean = @{ Said = "Nothing was taken off $(Get-MoveSideText -Plan $Plan -Side 'from')"; More = " $there" }
    if (-not $there) { $clean = Clear-MoveCopyNew -Plan $Plan -Cfg $Cfg -List $List }
    if ($start -and "$($start.Why)" -and -not "$($start.At)") { $start = Start-MoveCopyBack -Plan $Plan -Stop $Stop -Cfg $Cfg }
    return "$(Get-MoveBackText -Plan $Plan -Said $clean.Said -Start $start)$($clean.More)"
}

# Why the files of a copy that failed before its registration stay at the destination all the same, as sentences, or '': a VM with this id or this name is
# there by now. Hours can lie between the copy and its end (a server that was silent), and somebody can have made a VM from the files.
function Get-MoveCopyTakenText {
    param($Plan)
    $ask = @{}
    $fqdn = "$(Get-MoveCopyFqdn -Plan $Plan -Side 'to')"
    if ($fqdn) { $ask.ComputerName = $fqdn }
    try {
        if (Get-MoveCopyVM -Plan $Plan -Side 'to') { return (Get-MoveCopyThereText -Plan $Plan) }
        $named = @(Get-VM @ask -ErrorAction Stop | Where-Object { "$($_.Name)" -eq "$($Plan.Row.name)" })
    }
    catch { return '' }
    if ($named.Count -eq 0) { return '' }
    return ("A VM named $($Plan.Row.name) is on $(Get-MoveSideText -Plan $Plan -Side 'to') by now, and it can stand on the files of the copy: they stay in " +
        "$($Plan.Folder).")
}

# Takes away at the destination what a copy that failed left there: the planned VM, then the files. Returns @{ Said; More }, two parts of the end of an
# error sentence. No error goes on to the caller.
function Clear-MoveCopyNew {
    param($Plan, $Cfg, [object[]]$List)
    $more = ''
    $left = @($List | Where-Object { $_ -and $_.Made } | ForEach-Object { "$($_.To)" })
    try {
        $planned = Clear-MoveCopyPlanned -Plan $Plan -Cfg $Cfg
        if ($planned) { $more = " $planned" }
        $left = @(Remove-MoveCopies -List $List)
    }
    catch { $more += " The new place could not be cleaned to the end ($((Get-MoveErrorLine $_).TrimEnd('.')))." }
    $said = 'Nothing was moved: the copies were removed'
    if ($left.Count -gt 0) { $said = "Nothing was moved, but these copies could not be removed: $($left -join '; ')" }
    return @{ Said = $said; More = $more }
}

# Before the shut-down of a move by copy: a planned VM of its id at the destination (a copy read there
# before and never imported) is said, and discarded only after a yes (the default is no). On a no,
# and when it cannot be read or discarded, nothing is moved: this throws. When it was discarded through
# WMI (the module of this window did not discard it), the OK line says to start the wizard again if the
# move then fails with a delete.
function Confirm-MoveCopyPlanned {
    param($Plan, $Cfg)
    $fqdn = Get-MoveCopyFqdn -Plan $Plan -Side 'to'
    $to = Get-MoveSideText -Plan $Plan -Side 'to'
    $name = "$($Plan.Row.name)"
    try { $planned = Get-MovePlannedVM -Id "$($Plan.Row.id)" -Fqdn $fqdn }
    catch { throw "Whether Hyper-V holds a planned VM of $name on $to could not be read ($((Get-MoveErrorLine $_).TrimEnd('.'))). Nothing was moved." }
    if (-not $planned) { return }
    $hand = "$(Get-MovePlannedHandText -Id "$($Plan.Row.id)" -Fqdn $fqdn). $script:MovePlannedHandAfter"
    $why = @(("What:    Hyper-V on $to holds a planned VM of the id of $name ($($Plan.Row.id)): a copy read there before and never imported. " +
        'Get-VM -Id finds it, the list of VMs does not. It is not a VM and never ran.'),
        ("Why:     a move by copy reads its copy there as a planned VM of the same id: step 5 moves $name only once this one is gone. " +
        "Discarding it touches no VM: $name stays on $(Get-MoveSideText -Plan $Plan -Side 'from')."),
        "Command: $(Get-MovePlannedRunText -Id "$($Plan.Row.id)" -Fqdn $fqdn)")
    if ($Cfg.NoQuestion -or -not (Read-YesNo -Question "Discard the planned VM of $name on ${to}?" -Why $why)) {
        throw "$name is not moved: the planned VM of its id on $to stays. Nothing was moved. Discard it there by hand: $hand"
    }
    $way = @{ Wmi = $false }
    $left = Remove-MovePlannedVM -Planned $planned -Fqdn $fqdn -Cfg $Cfg -Way $way
    if ($left) { throw "The planned VM of $name on $to could not be discarded ($left). Nothing was moved. Discard it there by hand: $hand" }
    $then = ''
    if ($way.Wmi) { $then = ' If the move then fails with a delete, start the wizard again.' }
    Write-Line 'OK' "checked: the planned VM of $name on $to is discarded.$then"
}
