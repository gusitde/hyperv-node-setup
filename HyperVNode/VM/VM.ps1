# Steps 1.7 and 1.8: the installation ISO and the VM.

function Copy-IsoToDataVolume {
    param($Cfg, [string]$Source)
    $target = Join-Path $Cfg.IsoDir ([System.IO.Path]::GetFileName($Source))
    if ($Source -ieq $target) { return $target }
    $sourceLength = (Get-Item -LiteralPath $Source).Length
    if (Test-Path -LiteralPath $target -PathType Leaf) {
        if ((Get-Item -LiteralPath $target).Length -eq $sourceLength) { return $target }
        throw "A different file named $target already exists. Rename or remove it, then choose phase 1 again."
    }
    if (-not (Test-Path -LiteralPath $Cfg.IsoDir)) { $null = New-Item -ItemType Directory -Path $Cfg.IsoDir }
    $partial = "$target.partial"
    Write-Line 'INFO' ('Copying the ISO ({0}) to {1} ...' -f (Format-Size $sourceLength), $target)
    Copy-Item -LiteralPath $Source -Destination $partial -Force
    if ((Get-Item -LiteralPath $partial).Length -ne $sourceLength) { throw "The copy of the ISO to $partial is incomplete." }
    Rename-Item -LiteralPath $partial -NewName ([System.IO.Path]::GetFileName($target))
    return $target
}

function Test-VersionSupported {
    param($Cfg)
    $want = [version]$Cfg.TargetVersion
    return (@(Get-VMHostSupportedVersion | Where-Object { [version]"$($_.Version)" -eq $want }).Count -gt 0)
}

function Get-VhdPath {
    param($Cfg)
    return (Join-Path (Join-Path (Join-Path $Cfg.Root $Cfg.VMName) 'Virtual Hard Disks') "$($Cfg.VMName).vhdx")
}

function New-NodeVM {
    param($Cfg, [string]$Iso)
    $vhd = Get-VhdPath $Cfg
    if (Test-Path -LiteralPath $vhd) { throw "$vhd already exists but no VM named $($Cfg.VMName) does. Move or delete the file, then choose phase 1 again." }
    try {
        $vhdDir = $vhd -replace '[\\/][^\\/]+$', ''
        if ($vhdDir -and -not (Test-Path -LiteralPath $vhdDir)) { $null = New-Item -ItemType Directory -Path $vhdDir -Force }
        $null = New-VM -Name $Cfg.VMName -Generation 2 -Version $Cfg.TargetVersion -MemoryStartupBytes ([int64]$Cfg.MemoryGB * 1GB) `
            -Path $Cfg.Root -NewVHDPath $vhd -NewVHDSizeBytes ([uint64]$Cfg.DiskGB * 1GB) -SwitchName $Cfg.SwitchName -ErrorAction Stop
        Set-NodeVMSettings -Cfg $Cfg -Iso $Iso
    }
    catch {
        $why = $_.Exception.Message
        throw ("building the VM failed ($why). " + (Undo-NodeVM -Cfg $Cfg -Vhd $vhd))
    }
}

# Removes a half-made VM and its new disk; says what is really left.
function Undo-NodeVM {
    param($Cfg, [string]$Vhd)
    if (Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue) { Remove-VM -Name $Cfg.VMName -Force -ErrorAction SilentlyContinue }
    for ($try = 1; $try -le 5 -and (Test-Path -LiteralPath $Vhd); $try++) {
        Remove-Item -LiteralPath $Vhd -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $Vhd) { Start-Sleep -Seconds 2 }
    }
    $left = @()
    if (Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue) { $left += "the VM $($Cfg.VMName)" }
    if (Test-Path -LiteralPath $Vhd) { $left += $Vhd }
    if ($left.Count -eq 0) { return 'The half-made VM and its disk were removed; choose phase 1 again.' }
    return ('Still there, remove by hand before phase 1 is chosen again: ' + ($left -join ' and '))
}

function Set-NodeVMSettings {
    param($Cfg, [string]$Iso)
    Set-VM -Name $Cfg.VMName -AutomaticCheckpointsEnabled $false -CheckpointType Production -AutomaticStopAction ShutDown
    $proc = @{ VMName = $Cfg.VMName; Count = $Cfg.CpuCount; CompatibilityForMigrationEnabled = $true }
    if ((Get-Command -Name Set-VMProcessor).Parameters.ContainsKey('CompatibilityForMigrationMode')) {
        $proc['CompatibilityForMigrationMode'] = 'MinimumFeatureSet'
    }
    Set-VMProcessor @proc
    Add-VMDvdDrive -VMName $Cfg.VMName -Path $Iso
    $dvd = Get-VMDvdDrive -VMName $Cfg.VMName | Select-Object -First 1
    $template = 'MicrosoftWindows'
    if ($Cfg.GuestOS -eq 'Linux') { $template = 'MicrosoftUEFICertificateAuthority' }
    Set-VMFirmware -VMName $Cfg.VMName -EnableSecureBoot On -SecureBootTemplate $template -FirstBootDevice $dvd
    if ([int]$Cfg.VMVlanId -gt 0) { $null = Set-VMNetworkAdapterVlan -VMName $Cfg.VMName -Access -VlanId ([int]$Cfg.VMVlanId) }
}

# Steps 1.7 and 1.8 in the dry run: the ISO and the VM's size, checked before anything is built.
# Returns @{ Missing; Blocked }.
function Test-VMInputs {
    param($Cfg)
    $missing = @(); $blocked = @()
    if (-not $Cfg.IsoPath) { $missing += 'IsoPath'; Write-Line 'ASK' "1.7 ISO: where the installation ISO is; then it is copied to $($Cfg.IsoDir)" }
    else {
        $why = Test-IsoFile $Cfg.IsoPath
        if ($why) { $blocked += "IsoPath '$($Cfg.IsoPath)': $why"; Write-Line 'FAIL' "1.7 ISO: $($Cfg.IsoPath): $why" }
        else { Write-Line 'TODO' "1.7 ISO: copy $($Cfg.IsoPath) to $($Cfg.IsoDir)" }
    }
    $cs = Get-CimInstance -ClassName Win32_ComputerSystem
    if ($cs.NumberOfLogicalProcessors -and $Cfg.CpuCount -gt [int]$cs.NumberOfLogicalProcessors) {
        $blocked += "CpuCount $($Cfg.CpuCount) is more than the $($cs.NumberOfLogicalProcessors) logical processors of this host"
    }
    if ($cs.TotalPhysicalMemory -and ([int64]$Cfg.MemoryGB * 1GB) -ge [int64]$cs.TotalPhysicalMemory) {
        $blocked += ('MemoryGB {0} is not less than the {1:N0} GB of this host' -f $Cfg.MemoryGB, ([int64]$cs.TotalPhysicalMemory / 1GB))
    }
    $vmVlan = 'no VLAN'
    if ([int]$Cfg.VMVlanId -gt 0) { $vmVlan = "VLAN $($Cfg.VMVlanId)" }
    Write-Line 'TODO' ('1.8 VM: {0}, Gen 2, version {1}, {2} vCPU, {3} GB, {4} GB disk on {5}:, processor compatibility on, Secure Boot ({6}), {7}' -f `
            $Cfg.VMName, $Cfg.TargetVersion, $Cfg.CpuCount, $Cfg.MemoryGB, $Cfg.DiskGB, $Cfg.DriveLetter, $Cfg.GuestOS, $vmVlan)
    return @{ Missing = $missing; Blocked = $blocked }
}
