# Phase 1, step 1.9: the operating system of the test VM. The VM is built all the way: Windows is
# put on its disk from the ISO, it starts, and it gets its address, so that it shows after a move
# that it really works. The step is left out for a guest that is not Windows, or when the settings
# say that the system is installed by hand (VMInstallOS n): the VM then keeps the ISO in its DVD
# drive, as before.

# Step 1.9 of the dry run: what is installed and which address the VM gets, or why nothing is.
function Write-SetupPlanGuest {
    param($Cfg, $State)
    if ("$($Cfg.GuestOS)" -ne 'Windows') { Write-Line 'INFO' '1.9 Operating system: installed by you (the wizard installs Windows only)'; return }
    if (-not $Cfg.VMInstallOS) { Write-Line 'INFO' '1.9 Operating system: installed by you from the ISO in the DVD drive (VMInstallOS is n)'; return }
    if (-not $State.GuestDue) { Write-Line 'OK' "1.9 Operating system: the disk of $($Cfg.VMName) holds a system"; return }
    $State.Todo += 1
    if (-not $Cfg.VMImageName) {
        $State.Missing += 'VMImageName'
        Write-Line 'ASK' '1.9 Operating system: which edition of the ISO the VM gets (the questions show the list; in a settings file: VMImageName)'
        return
    }
    $name = "$($Cfg.VMComputerName)"
    if (-not $name) { $name = Get-GuestDefaultName -VMName $Cfg.VMName }
    Write-Line 'TODO' ("1.9 Operating system: '$($Cfg.VMImageName)' from the ISO onto the disk of $($Cfg.VMName), computer name $name, " +
        (Get-GuestAddressText -Cfg $Cfg))
    if (Test-GuestAddressTaken -Cfg $Cfg) {
        $State.Blocked += "VMAddress $($Cfg.VMAddress): something on the network already answers at that address"
        Write-Line 'FAIL' "1.9 Operating system: the address $($Cfg.VMAddress) already answers on the network: it is in use. Give the VM a free one."
    }
}

# The ISO the image is read from: the copy that step 1.7 made in this run, or the copy on the data
# volume, or the ISO of the settings.
function Get-GuestIsoPath {
    param($Cfg, $State)
    if ($State.Iso) { return "$($State.Iso)" }
    $copy = Join-Path $Cfg.IsoDir ([System.IO.Path]::GetFileName("$($Cfg.IsoPath)"))
    if (Test-Path -LiteralPath $copy -PathType Leaf) { return $copy }
    return "$($Cfg.IsoPath)"
}

# The image of the settings in the ISO, by its name. Throws with the names the ISO holds when it
# is not one of them.
function Find-GuestImage {
    param($Cfg, [string]$File)
    $all = @(Get-WindowsImage -ImagePath $File -ErrorAction Stop)
    $hit = @($all | Where-Object { "$($_.ImageName)" -eq "$($Cfg.VMImageName)" }) | Select-Object -First 1
    if ($hit) { return [int]$hit.ImageIndex }
    throw "the ISO holds no edition named '$($Cfg.VMImageName)'. It holds: $(@($all | ForEach-Object { "'$($_.ImageName)'" }) -join ', ')"
}

# A VM that runs with an empty disk does nothing: it is turned off, so that its disk can be written.
function Stop-GuestForInstall {
    param($Cfg)
    $vm = Get-VM -Name $Cfg.VMName -ErrorAction Stop
    if ("$($vm.State)" -eq 'Off') { return }
    Write-Line 'INFO' "The VM $($Cfg.VMName) is $($vm.State) with an empty disk: it is turned off."
    Stop-VM -Name $Cfg.VMName -TurnOff -Force -ErrorAction Stop
}

# Step 1.9: the password is asked, the image goes onto the disk, the VM starts, Windows finishes,
# and the VM gets its address. What the VM says of itself is kept for the check.
function Invoke-SetupStepGuest {
    param($Cfg, $State)
    $secret = Read-GuestPassword -Cfg $Cfg
    if (-not $secret) { throw 'no password for the administrator of the VM was given. Nothing was changed' }
    $guest = New-GuestPlan -Cfg $Cfg -Secret $secret
    $credential = New-GuestCredential -Cfg $Cfg -Secret $secret
    Stop-GuestForInstall -Cfg $Cfg
    $vhd = "$((Get-VMHardDiskDrive -VMName $Cfg.VMName | Select-Object -First 1).Path)"
    $install = { param($file) Install-GuestImage -Vhd $vhd -ImageFile $file -Index (Find-GuestImage -Cfg $Cfg -File $file) -Guest $guest }
    $null = Use-IsoImage -Cfg $Cfg -Iso (Get-GuestIsoPath -Cfg $Cfg -State $State) -Do $install
    Write-Line 'OK' "1.9 the image is on the disk of $($Cfg.VMName)"
    Set-GuestBoot -Cfg $Cfg
    $State.Guest = Start-GuestFirstRun -Cfg $Cfg -Guest $guest -Credential $credential
    Write-Line 'OK' "1.9 Windows runs in the VM: $($State.Guest.System), computer name $($State.Guest.Name)"
    if ("$($Cfg.VMAddress)" -ne 'dhcp') { Set-GuestAddress -Cfg $Cfg -Credential $credential }
    $State.Guest = Wait-GuestAddress -Cfg $Cfg -Credential $credential
    Write-Line 'OK' '1.9 Operating system done'
}

# The VM is read again: it runs, Windows answers the host (heartbeat), and it has the address it
# should have.
function Test-SetupGuest {
    param($State)
    $cfg = $State.Cfg
    $vm = Get-VM -Name $cfg.VMName -ErrorAction SilentlyContinue | Select-Object -First 1
    $have = @(Get-GuestRealAddresses -Facts $State.Guest)
    $want = "$($cfg.VMAddress)"
    $addressOk = (@($have | Where-Object { $want -eq 'dhcp' -or $_ -eq $want }).Count -gt 0)
    $alive = ($vm -and "$($vm.State)" -eq 'Running' -and "$($vm.Heartbeat)" -like 'Ok*')
    $facts = "state $($vm.State), heartbeat $($vm.Heartbeat), computer name $($State.Guest.Name), address $($have -join ', ')"
    if ($alive -and -not $addressOk -and $want -eq 'dhcp') { $facts += ' (the network behind the switch gave none: no DHCP service answers there)' }
    return (New-StepCheck -Ok ([bool]($alive -and $addressOk)) -Good "$($cfg.VMName) runs $($State.Guest.System): $facts" -Bad "$($cfg.VMName): $facts")
}

# Step 1.9: the operating system of the test VM.
function New-SetupStepGuest {
    param($Cfg, $State)
    $step = @{ Id = '1.9'; Name = 'Operating system'; Needed = [bool]$State.GuestDue; Changes = 'vm'; OnNo = 'skip'
        What = "puts '$($Cfg.VMImageName)' from the ISO onto the empty disk of $($Cfg.VMName), without the pages of Windows Setup, and starts",
        "the VM. Windows finishes by itself (some minutes). The VM gets $(Get-GuestAddressText -Cfg $Cfg).",
        'The password of its administrator is asked now: typed twice, not shown, not saved. The ISO leaves the DVD drive.',
        'The boot files are written by the bcdboot of this server, as for the disk of another computer (/offline, where it knows',
        'that); when it cannot write those of this image, a copy of the bcdboot that the image itself holds is run on this server',
        '(a program from the ISO).'
        Why = 'a VM with a running system shows after a move that it really works: it starts, it answers, it has its address.',
        'With n the VM stays as it is, and you install its system from the ISO yourself.'
        Command = 'Mount-VHD; Expand-WindowsImage; bcdboot /offline /v; Start-VM; Invoke-Command -VMName (PowerShell Direct)'
        Ask = 'Install the operating system into the VM now?' }
    $step.Action = { param($c) Invoke-SetupStepGuest -Cfg $c.Cfg -State $c }
    $step.Check = { param($c) Test-SetupGuest -State $c }
    return (New-FlowStep @step)
}
