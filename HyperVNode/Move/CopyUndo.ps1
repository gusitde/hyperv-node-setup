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
# step with what Hyper-V holds (Remove-MovePlannedHeld).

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

# After a discard: Hyper-V's module is loaded again in this window (Remove-Module, then Import-Module
# of the version that was loaded, as auto-loading loads it), so that it forgets a planned VM it held.
# Said in the detail log. Never throws. Whether this clears what the module holds is not proven on a
# server: the error of a later Compare-VM -Register says to start the wizard again (Get-MoveRegisterError).
function Update-MoveHyperVModule {
    $mod = @(Get-Module -Name 'Hyper-V') | Sort-Object Version -Descending | Select-Object -First 1
    if (-not $mod) { Write-DetailLog -Kind 'FACT' -Text 'the Hyper-V module is not loaded in this window: nothing to load again'; return }
    try {
        Remove-Module -Name 'Hyper-V' -Force -ErrorAction Stop
        Import-Module -Name 'Hyper-V' -RequiredVersion $mod.Version -Global -ErrorAction Stop
        Write-DetailLog -Kind 'FACT' -Text "the Hyper-V module $($mod.Version) is loaded again in this window (Remove-Module, Import-Module) after a discard"
    }
    catch { Write-DetailLog -Kind 'FACT' -Text "the Hyper-V module $($mod.Version) could not be loaded again: $(Get-MoveErrorLine $_)" }
}

# Discards a planned VM that Get-MovePlannedVM read on one computer ('' = this server) and reads back
# that it is gone, for at most the seconds of the setting SettleSeconds (Hyper-V may answer with a
# job, 4096, that ends a moment later). Through Hyper-V's module first (Remove-MovePlannedHeld), and
# through WMI (DestroySystem) only when that is not possible; then the module is loaded again
# (Update-MoveHyperVModule). Returns '' when it is gone, else why not, in words. Never throws. An
# object of another class than Msvm_PlannedComputerSystem is never given to Hyper-V.
function Remove-MovePlannedVM {
    param($Planned, [string]$Fqdn, $Cfg)
    $class = "$($Planned.CimSystemProperties.ClassName)"
    if ($class -ne $script:MovePlannedClass) { return "it is read as '$class', not as a planned VM, so it was not touched" }
    $id = "$($Planned.Name)"
    try {
        $code = 0
        if (-not (Remove-MovePlannedHeld -Id $id -Fqdn $Fqdn)) { $code = Invoke-MovePlannedDestroy -Planned $Planned -Fqdn $Fqdn }
        if ($code -ne 0 -and $code -ne 4096) { return "Hyper-V answered the order to discard it with the code $code" }
        Update-MoveHyperVModule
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
