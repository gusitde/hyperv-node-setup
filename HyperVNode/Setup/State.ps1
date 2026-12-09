# Phase 1, the state its parts share. The parts: Read (the server as it is), Plan with PlanStorage
# and PlanSwitch (the dry run), Gate (what ends the phase before a step), Apply (the changes) and
# Checks (the server read again). The phase itself and its steps are in Phases/Setup.

# What one pass of phase 1 knows, handed from part to part.
#   Exit     the exit code, as soon as a part ends the phase; $null while it goes on
#   Again    $true when the phase goes on with a second pass at once (Hyper-V runs without a restart)
#   Installed   $true when this pass installed the Hyper-V role (its step was asked and said yes to)
#   Cfg      the settings
#   Disks to FwMissing   the server as it was read
#   HostChanges to Blocked   what the dry run found
#   HostOnPorts to FinishCard   what the switch step says and finishes
#   Iso, Guest, Ready   what the steps 1.7, 1.9 and 1.10 leave for the next step and for the check
#   GuestDue   $true when step 1.9 has a system to install
#   VmOutside  the files of a test VM that is there, as far as they are not on the data volume
#   StorageMade   $true when this pass made the place for the VMs (step 1.2)
function New-SetupState {
    return @{
        Exit = $null; Again = $false; Installed = $false; Cfg = $null
        Disks = $null; Protected = $null; DiskRows = $null; Role = $null; Running = $null; Ports = $null; PortWarn = $null
        Asked = $null; Renames = $null; Volume = $null; Pick = $null; Target = $null; FwMissing = $null
        HostChanges = @(); SwitchState = 'unknown'; VmExists = $false; Todo = 0; Missing = @(); Blocked = @()
        HostOnPorts = $null; SwitchBits = @(); VlanNote = ''; TeamWarn = $null; PortText = $null; RemoteWhy = $null
        FinishRows = @(); FinishCard = $null
        Iso = ''; Ready = @(); GuestDue = $false; Guest = $null; VmOutside = @(); StorageMade = $false
    }
}
