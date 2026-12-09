# Phase 1, the changes: one function per step. The step itself (what, why, the question, the
# check) is in Phases/SetupSteps and Phases/SetupStepsVM.

# Step 1.1: renames the ports. The ports chosen for the switch are found again by their numbers, so
# that the settings hold their new names.
function Invoke-SetupStepPorts {
    param($Cfg, $State)
    $ports = $State.Ports
    $chosenNums = @(Get-ChosenPorts -Cfg $Cfg -Plan $ports | ForEach-Object { $_.Number })
    foreach ($w in @(Rename-Ports -Plan $ports)) { Write-Line 'WARN' "1.1 Ports: $w" }
    if ($chosenNums.Count -gt 0) { $Cfg.NetAdapterName = @($ports | Where-Object { $chosenNums -contains $_.Number } | ForEach-Object { $_.Target }) }
    Write-Line 'OK' '1.1 Ports done'
}

# The path of the ISO as it is after step 1.2: when the volume it is on gets the drive letter of
# the settings, the ISO is read under that letter.
function Get-SetupIsoPath {
    param($Cfg, $Target)
    $moves = ($Target -and $Target.Kind -eq 'volume' -and $Target.Letter -and $Target.Letter -ne $Cfg.DriveLetter)
    if ($moves -and $Cfg.IsoPath -like "$($Target.Letter):\*") { return ($Cfg.DriveLetter + $Cfg.IsoPath.Substring(1)) }
    return "$($Cfg.IsoPath)"
}

# Step 1.2: the place of the plan becomes the data volume, or the picked disk is set up as it.
function Invoke-SetupStepStorage {
    param($Cfg, $State)
    $target = $State.Target
    if (-not $target) {
        Initialize-DataDisk -Cfg $Cfg -Row $State.Pick.Row
        $State.StorageMade = $true
        Write-Line 'OK' '1.2 Storage done'
        return
    }
    $iso = Get-SetupIsoPath -Cfg $Cfg -Target $target
    Set-DataTarget -Cfg $Cfg -Target $target
    $State.StorageMade = $true
    Write-Line 'OK' "1.2 Storage done: $($Cfg.DriveLetter): is the place for the VMs"
    if ($iso -ne "$($Cfg.IsoPath)") {
        $Cfg.IsoPath = $iso
        Write-Line 'INFO' "IsoPath is now $iso`: its volume got the letter $($Cfg.DriveLetter):."
    }
    # The volume exists now and is found by its letter: the place's key and identity are not needed any more.
    if ($State.Asked) { $Cfg.DataTarget = ''; $Cfg.DataTargetId = ''; Save-Answers $Cfg }
}

# Step 1.4: installs the Hyper-V role or its PowerShell commands. Ends the pass: with exit code 10
# when Windows must restart, or for a second pass at once when Hyper-V runs now. When the role is
# neither installed nor running afterwards, the pass is not ended here: the check fails the step.
function Invoke-SetupStepRole {
    param($State)
    if ($State.Role -in @('Available', 'NoModule')) {
        $restart = Install-HyperVRole -State $State.Role
        $State.Installed = $true
        Write-Line 'OK' '1.4 Hyper-V role done'
        if ($restart) { $State.Role = 'RestartPending' } else { $State.Role = Get-HyperVRoleState }
    }
    if ($State.Role -eq 'RestartPending') { $State.Exit = 10; return }
    # Only a role that runs now lets the phase go on at once. Anything else is left to the check of
    # the step, which fails it.
    if ($State.Role -eq 'Running') { $State.Again = $true; $State.Exit = 0 }
}

# Step 1.6: makes the switch, or finishes the VLAN move that an earlier run left half done.
function Invoke-SetupStepSwitch {
    param($Cfg, $State)
    if ($State.SwitchState -eq 'absent') {
        $notes = @(New-NodeSwitch -Cfg $Cfg -Plan $State.Ports)
        Write-Line 'OK' '1.6 Switch done'
        foreach ($note in $notes) { Write-Line 'WARN' $note }
        return
    }
    Complete-SetupVlanMove -Cfg $Cfg -FinishRows $State.FinishRows -FinishCard $State.FinishCard
    Write-Line 'OK' '1.6 Switch done (VLAN move finished)'
}

# Step 1.7: copies the installation ISO to the data volume.
function Invoke-SetupStepIso {
    param($Cfg, $State)
    $State.Iso = Copy-IsoToDataVolume -Cfg $Cfg -Source $Cfg.IsoPath
    Write-Line 'OK' "1.7 ISO done: $($State.Iso)"
}

# Step 1.8: builds the VM around the copied ISO.
function Invoke-SetupStepVM {
    param($Cfg, $State)
    New-NodeVM -Cfg $Cfg -Iso $State.Iso
    Write-Line 'OK' '1.8 Test VM done'
}

# The restart that the Hyper-V role needs, 15 seconds after it is announced.
function Restart-ForHyperV {
    Write-Line 'WARN' 'Windows restarts in 15 seconds for Hyper-V (Ctrl+C stops it). After the restart start the wizard and choose phase 1 again.'
    Start-Sleep -Seconds 15
    Restart-Computer -Force
}
