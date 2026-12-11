# What a move by copy leaves at the destination when it fails between the reading of the copy and
# its import: a planned VM. Hyper-V makes one of the copied configuration when it reads it in place
# (Compare-VM -Register) and keeps it until it is imported (Import-VM) or discarded. Read on a real
# server: Get-VM -Id finds it (a VM, Off, its path the folder of the copy, not clustered); the list
# of all VMs and Get-VM -Name do not. It is found and discarded through Hyper-V's own WMI service
# (the namespace root\virtualization\v2): the class Msvm_PlannedComputerSystem, whose Name is the id
# of the VM, and the method DestroySystem of Msvm_VirtualSystemManagementService. Only an object of
# that class is ever given to DestroySystem, never a VM (Msvm_ComputerSystem). The undo of a failed
# copy, the check before the shut-down and the repair of a broken copy (Phases/MoveBrokenFix.ps1)
# use it.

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

# The command that discards the planned VM of an id by hand, as one line for a sentence ('' = it is
# run on this server, else on the computer named).
function Get-MovePlannedHandText {
    param([string]$Id, [string]$Fqdn)
    $on = ''
    if ($Fqdn) { $on = " -ComputerName $(ConvertTo-QuotedLiteral $Fqdn)" }
    $read = "Get-CimInstance$on -Namespace root\virtualization\v2 -ClassName"
    return ("`$s = $read Msvm_VirtualSystemManagementService; `$p = $read Msvm_PlannedComputerSystem -Filter `"Name='$(([guid]$Id).ToString())'`"; " +
        'Invoke-CimMethod -InputObject $s -MethodName DestroySystem -Arguments @{ AffectedSystem = $p }')
}

# Discards a planned VM that Get-MovePlannedVM read on one computer ('' = this server) and reads back
# that it is gone, for at most the seconds of the setting SettleSeconds (Hyper-V may answer with a
# job, 4096, that ends a moment later). Returns '' when it is gone, else why not, in words. Never
# throws. An object of another class than Msvm_PlannedComputerSystem is never given to Hyper-V.
function Remove-MovePlannedVM {
    param($Planned, [string]$Fqdn, $Cfg)
    $class = "$($Planned.CimSystemProperties.ClassName)"
    if ($class -ne $script:MovePlannedClass) { return "it is read as '$class', not as a planned VM, so it was not touched" }
    $where = @{}
    if ($Fqdn) { $where['ComputerName'] = $Fqdn }
    $id = "$($Planned.Name)"
    try {
        $service = @(Get-CimInstance @where -Namespace $script:MoveHyperVSpace -ClassName Msvm_VirtualSystemManagementService -ErrorAction Stop) |
            Select-Object -First 1
        $code = [int](Invoke-CimMethod -InputObject $service -MethodName DestroySystem -Arguments @{ AffectedSystem = $Planned } -ErrorAction Stop).ReturnValue
        if ($code -ne 0 -and $code -ne 4096) { return "Hyper-V answered the order to discard it with the code $code" }
        $wait = @{ Read = { [bool](Get-MovePlannedVM -Id $id -Fqdn $Fqdn) }; Done = { param($v) -not $v[0] }
            Seconds = [int]$Cfg.SettleSeconds; PollSeconds = [int]$Cfg.PollSeconds }
        if (@(Wait-ForValue @wait)[0]) { return "it is still there $([int]$Cfg.SettleSeconds) seconds after Hyper-V took the order" }
    }
    catch { return (Get-MoveErrorLine $_).TrimEnd('.') }
    return ''
}

# The planned VM of a copy plan at its destination, discarded and read back. Returns a sentence about
# it, or '' when there is none: discarded, or still there with the command that discards it by hand.
function Clear-MoveCopyPlanned {
    param($Plan, $Cfg)
    $fqdn = Get-MoveCopyFqdn -Plan $Plan -Side 'to'
    $to = Get-MoveSideText -Plan $Plan -Side 'to'
    $hand = "a VM of its id that Get-VM -Id finds there and the list of VMs (Get-VM) does not show is one; discard it by hand there: " +
        (Get-MovePlannedHandText -Id "$($Plan.Row.id)" -Fqdn $fqdn)
    try { $planned = Get-MovePlannedVM -Id "$($Plan.Row.id)" -Fqdn $fqdn }
    catch { return "Whether Hyper-V holds a planned VM of the copy on $to could not be read ($((Get-MoveErrorLine $_).TrimEnd('.'))): $hand" }
    if (-not $planned) { return '' }
    $why = Remove-MovePlannedVM -Planned $planned -Fqdn $fqdn -Cfg $Cfg
    if (-not $why) { return "The planned VM that Hyper-V had made of the copy on $to was discarded (checked: it is gone)." }
    return "The planned VM that Hyper-V made of the copy on $to is still there ($why): $hand"
}

# After a move by copy that failed before the VM was imported at the destination: the planned VM
# that Hyper-V made of the copy there is discarded (Clear-MoveCopyPlanned), the copies this run made
# are removed, and the VM is started again where it was when it ran before. Returns the end of the
# error sentence: what was put back, and what could not be.
function Undo-MoveCopy {
    param($Plan, $Cfg, $Stop, [object[]]$List)
    $planned = Clear-MoveCopyPlanned -Plan $Plan -Cfg $Cfg
    if ($planned) { $planned = " $planned" }
    $left = @(Remove-MoveCopies -List $List)
    $said = 'Nothing was moved: the copies were removed'
    if ($left.Count -gt 0) { $said = "Nothing was moved, but these copies could not be removed: $($left -join '; ')" }
    if (-not $Stop.Ran) { return "$said.$planned" }
    try { Start-VM -VM $Stop.Vm -ErrorAction Stop; return "$said, and $($Plan.Row.name) was started again where it was.$planned" }
    catch { return "$said. $($Plan.Row.name) could NOT be started again where it was ($(Get-MoveErrorLine $_)): start it there.$planned" }
}

# Before the shut-down of a move by copy: a planned VM of its id at the destination (a copy read there
# before and never imported) is said, and discarded only after a yes (the default is no). On a no,
# and when it cannot be read or discarded, nothing is moved: this throws.
function Confirm-MoveCopyPlanned {
    param($Plan, $Cfg)
    $fqdn = Get-MoveCopyFqdn -Plan $Plan -Side 'to'
    $to = Get-MoveSideText -Plan $Plan -Side 'to'
    $name = "$($Plan.Row.name)"
    try { $planned = Get-MovePlannedVM -Id "$($Plan.Row.id)" -Fqdn $fqdn }
    catch { throw "Whether Hyper-V holds a planned VM of $name on $to could not be read ($((Get-MoveErrorLine $_).TrimEnd('.'))). Nothing was moved." }
    if (-not $planned) { return }
    $hand = Get-MovePlannedHandText -Id "$($Plan.Row.id)" -Fqdn $fqdn
    $why = @("Hyper-V on $to holds a planned VM of the id of $name ($($Plan.Row.id)): a copy read there before and never imported. Get-VM -Id " +
        'finds it, the list of VMs does not. It is not a VM and never ran.',
        "A move by copy reads its copy there as a planned VM of the same id: phase 5 moves $name only once this one is gone. Discarding it " +
        "touches no VM: $name stays on $(Get-MoveSideText -Plan $Plan -Side 'from').", "Command: $hand")
    if (-not (Read-YesNo -Question "Discard the planned VM of $name on ${to}?" -Why $why)) {
        throw "$name is not moved: the planned VM of its id on $to stays (it is discarded by hand with: $hand). Nothing was moved."
    }
    $left = Remove-MovePlannedVM -Planned $planned -Fqdn $fqdn -Cfg $Cfg
    if ($left) { throw "The planned VM of $name on $to could not be discarded ($left). Nothing was moved. Discard it there by hand: $hand" }
    Write-Line 'OK' "checked: the planned VM of $name on $to is discarded."
}
