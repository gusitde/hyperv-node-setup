# Way 1, the VM: its name, size, VLAN, version and installation ISO.

# The ports' driver VLAN tagged the VMs' traffic too: it is the default for the VM's card. Where the
# ports carry none, the VLAN of the host's card on a switch that is there already is the default.
function Set-WizardVlanDefault {
    param($Cfg, [bool]$Running, [object[]]$Ports)
    if ($Cfg.Given -notcontains 'VMVlanId' -and [int]$Cfg.VMVlanId -eq 0) {
        $hv = Get-HostVlan -Cfg $Cfg -Plan $Ports
        if ($hv -eq 0 -and $Running -and (Get-SwitchState $Cfg) -eq 'ready') { $hv = Get-HostCardVlanId -Cfg $Cfg }
        if ($hv -gt 0) { $Cfg.VMVlanId = $hv }
    }
}

# The VM's processors and memory, each asked until this host can give it: three tries. A value fixed
# on the command line or in a settings file is not asked again. Returns 0, 1 or 2 like Invoke-Wizard.
function Request-WizardVMSize {
    param($Cfg)
    $cs = Get-CimInstance -ClassName Win32_ComputerSystem
    for ($try = 1; $try -le 3; $try++) {
        $c = Get-WizardCode (Request-Setting $Cfg 'CpuCount' -Force:($try -gt 1)); if ($c) { return $c }
        if (-not $cs.NumberOfLogicalProcessors -or $Cfg.CpuCount -le [int]$cs.NumberOfLogicalProcessors) { break }
        Write-Line 'WARN' "This host has $($cs.NumberOfLogicalProcessors) logical processors: give the VM at most that many."
        if ((Test-GivenFixed $Cfg 'CpuCount') -or $try -eq 3) { return 1 }
    }
    for ($try = 1; $try -le 3; $try++) {
        $c = Get-WizardCode (Request-Setting $Cfg 'MemoryGB' -Force:($try -gt 1)); if ($c) { return $c }
        if (-not $cs.TotalPhysicalMemory -or ([int64]$Cfg.MemoryGB * 1GB) -lt [int64]$cs.TotalPhysicalMemory) { break }
        Write-Line 'WARN' "This host has $(Format-Number ([int64]$cs.TotalPhysicalMemory / 1GB)) GB of memory: give the VM less."
        if ((Test-GivenFixed $Cfg 'MemoryGB') -or $try -eq 3) { return 1 }
    }
    return 0
}

# The VM's configuration version, asked until this host can make it: three tries. Returns 0, 1 or 2.
function Request-WizardVersion {
    param($Cfg, [bool]$Running)
    $max = Get-MaxConfigVersion -Running $Running
    for ($try = 1; $try -le 3; $try++) {
        $c = Get-WizardCode (Request-Setting $Cfg 'TargetVersion' -Force:($try -gt 1)); if ($c) { return $c }
        if ([version]$Cfg.TargetVersion -le $max) { break }
        Write-Line 'WARN' "This host makes VMs up to version $max, not $($Cfg.TargetVersion)."
        if ((Test-GivenFixed $Cfg 'TargetVersion') -or $try -eq 3) { return 1 }
    }
    return 0
}

# The installation ISO: picked in a file window where the server has a desktop, typed otherwise, and
# typed too when the picked file is refused. Returns 0, 1 or 2.
function Request-WizardIso {
    param($Cfg)
    Write-Line 'ASK' 'Where is the installation ISO? A file window opens if this server has a desktop.'
    $picked = Show-IsoDialog
    $t = $null
    if ($picked) { $t = Test-SettingValue -Spec (Get-SettingSpec 'IsoPath') -Value $picked }
    if ($t -and $t.Ok) { $Cfg.IsoPath = $t.Value; Write-Line 'OK' "ISO: $($Cfg.IsoPath)"; return 0 }
    if ($t) { Write-Line 'WARN' $t.Reason }
    return (Get-WizardCode (Request-Setting $Cfg 'IsoPath' -Force))
}

# The VM: its name and, when it does not exist yet, its size, VLAN, version and ISO. Returns 0, 1 or 2.
function Request-WizardVM {
    param($Cfg, [bool]$Running, [object[]]$Ports)
    $c = Get-WizardCode (Request-Setting $Cfg 'VMName'); if ($c) { return $c }
    $vmExists = $Running -and [bool](Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue)
    if ($vmExists) {
        Write-Line 'INFO' "The VM $($Cfg.VMName) exists: it is kept as it is."
        if (Test-GuestInstallDue -Cfg $Cfg -VmExists $true) { return (Request-WizardGuest -Cfg $Cfg) }
        return 0
    }
    Set-WizardVlanDefault -Cfg $Cfg -Running $Running -Ports $Ports
    $c = Request-WizardVMSize -Cfg $Cfg; if ($c) { return $c }
    foreach ($k in 'DiskGB', 'GuestOS', 'VMVlanId') { $c = Get-WizardCode (Request-Setting $Cfg $k); if ($c) { return $c } }
    $c = Request-WizardVersion -Cfg $Cfg -Running $Running; if ($c) { return $c }
    if ($Cfg.Given -notcontains 'IsoPath') { $c = Request-WizardIso -Cfg $Cfg; if ($c) { return $c } }
    return (Request-WizardGuest -Cfg $Cfg)
}
