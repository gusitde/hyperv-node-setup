# Steps 1.7 and 1.8: the installation ISO and the VM.

# True when two files hold the same content (the SHA-256 of both is compared).
function Test-SameFileContent {
    param([string]$One, [string]$Other)
    $first = (Get-FileHash -LiteralPath $One -Algorithm SHA256).Hash
    return ($first -eq (Get-FileHash -LiteralPath $Other -Algorithm SHA256).Hash)
}

# A file of the ISO's name that is there already is kept only when it is the same ISO (same size and
# same content) and nobody but the administrators can change it: owner and permissions are those of
# a file that an administrator put there. Throws, with which of the two it is, when it is not kept.
function Assert-KeptIso {
    param([string]$Source, [string]$Target, [int64]$Length)
    $same = ((Get-Item -LiteralPath $Target).Length -eq $Length)
    if ($same) {
        Write-Line 'INFO' "A file named $Target is there already: its content is compared with the ISO (this can take a minute) ..."
        $same = Test-SameFileContent -One $Source -Other $Target
    }
    if (-not $same) { throw "A different file named $Target already exists. Rename or remove it, then choose phase 1 again." }
    $open = Get-IsoOpenText -Path $Target
    if (-not $open) { return }
    throw ("The file $Target is the same ISO, but $open. Remove it, then choose phase 1 again: the ISO is copied again.")
}

# Who besides the trusted accounts can change an ISO file, as the end of a sentence; '' when nobody.
function Get-IsoOpenText {
    param([string]$Path)
    $open = @(Get-ItemTrustFindings -Path $Path | ForEach-Object { "$_ it" })
    if ($open.Count -eq 0) { return '' }
    return ('accounts other than the administrators group, the system and the account that runs the wizard can change it ' +
        "($($open -join '; '))")
}

# An ISO that was given at its place on the data volume is used as it is only when nobody but the
# trusted accounts can change it (the same owner and permission checks as for a kept ISO).
function Assert-IsoInPlace {
    param([string]$Target)
    $open = Get-IsoOpenText -Path $Target
    if (-not $open) { return }
    throw ("The ISO $Target was given at its place on the data volume, but $open. Remove it, give the ISO from a folder that " +
        'only administrators can change, then choose phase 1 again: the ISO is copied again.')
}

# Removes the file of a copy that was not finished; says what is left, as a sentence for the error.
function Remove-IsoPartial {
    param([string]$Partial)
    if (-not (Test-Path -LiteralPath $Partial)) { return 'No part of the copy was left behind.' }
    Remove-Item -LiteralPath $Partial -Force -ErrorAction SilentlyContinue
    if (-not (Test-Path -LiteralPath $Partial)) { return 'The copy was removed again.' }
    return "The copy could not be removed: delete $Partial by hand."
}

# Copies the ISO under a name nobody can foresee (a part of a new GUID before .partial), then gives
# the copy the name of the ISO. A copy that fails, comes out short or cannot be given that name is
# removed again, and the error says so; a run that is stopped during the copy removes it too.
function Copy-IsoFile {
    param([string]$Source, [string]$Target, [int64]$Length)
    $partial = '{0}.{1}.partial' -f $Target, ([guid]::NewGuid().ToString('N').Substring(0, 12))
    Write-Line 'INFO' ('Copying the ISO ({0}) to {1} ...' -f (Format-Size $Length), $Target)
    $step = 'copy'
    try {
        Copy-Item -LiteralPath $Source -Destination $partial -Force -ErrorAction Stop
        if ((Get-Item -LiteralPath $partial -ErrorAction Stop).Length -ne $Length) { $step = 'short'; throw 'short' }
        $step = 'name'
        Rename-Item -LiteralPath $partial -NewName ([System.IO.Path]::GetFileName($Target)) -ErrorAction Stop
        $step = 'done'
    }
    catch { throw (Get-IsoCopyError -Step $step -Partial $partial -Target $Target -Why $_.Exception.Message) }
    finally { if ($step -ne 'done') { Remove-Item -LiteralPath $partial -Force -ErrorAction SilentlyContinue } }
}

# The error of a copy of the ISO that did not end with its name: what failed, and what is left of it.
function Get-IsoCopyError {
    param([string]$Step, [string]$Partial, [string]$Target, [string]$Why)
    $left = Remove-IsoPartial -Partial $Partial
    if ($Step -eq 'short') { return "The copy of the ISO to $Partial is incomplete. $left" }
    if ($Step -eq 'name') { return "The copy of the ISO could not be given its name $Target ($Why). $left" }
    return "The copy of the ISO to $Partial failed ($Why). $left"
}

# Copies the installation ISO to the data volume and returns the path of the copy. The test VM boots
# from it, so a file that somebody else put there under that name, or that others can change, is
# never used, and nothing is put into an ISO folder whose owner is not a trusted account.
function Copy-IsoToDataVolume {
    param($Cfg, [string]$Source)
    $target = Join-Path $Cfg.IsoDir ([System.IO.Path]::GetFileName($Source))
    Assert-FolderOwner -Path $Cfg.IsoDir
    if ($Source -ieq $target) {
        Assert-IsoInPlace -Target $target
        return $target
    }
    $sourceLength = (Get-Item -LiteralPath $Source).Length
    if (Test-Path -LiteralPath $target -PathType Leaf) {
        Assert-KeptIso -Source $Source -Target $target -Length $sourceLength
        return $target
    }
    if (-not (Test-Path -LiteralPath $Cfg.IsoDir)) { $null = New-Item -ItemType Directory -Path $Cfg.IsoDir }
    Copy-IsoFile -Source $Source -Target $target -Length $sourceLength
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

# Builds the test VM. Its folder, the folder of its disk and the folder of its configuration (New-VM
# -Path puts it into <Root>\<VM>\Virtual Machines) are not used when they are there already with an
# owner that is not a trusted account: the step fails before anything is put there.
function New-NodeVM {
    param($Cfg, [string]$Iso)
    $vhd = Get-VhdPath $Cfg
    $vmDir = Join-Path $Cfg.Root $Cfg.VMName
    $dirs = @($vmDir, (Join-Path $vmDir 'Virtual Hard Disks'), (Join-Path $vmDir 'Virtual Machines'))
    foreach ($dir in $dirs) { Assert-FolderOwner -Path $dir }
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

# The dry-run line of step 1.7. DONE when the ISO is in its place already: given there (it is used as
# it is), or a file of its name is there with the same size as the ISO (only the sizes are compared
# here, which is quick; the step compares the content before it keeps the file). Else TODO.
function Write-IsoPlanLine {
    param($Cfg)
    $source = "$($Cfg.IsoPath)"
    $target = Join-Path $Cfg.IsoDir ([System.IO.Path]::GetFileName($source))
    if ($source -ieq $target) { Write-Line 'DONE' "1.7 ISO: $target is in its place already, and it is used as it is"; return }
    $size = $null
    try {
        $there = (Test-Path -LiteralPath $target -PathType Leaf)
        if ($there -and (Get-Item -LiteralPath $target).Length -eq (Get-Item -LiteralPath $source).Length) { $size = (Get-Item -LiteralPath $source).Length }
    }
    catch { $size = $null }
    if ($null -eq $size) { Write-Line 'TODO' "1.7 ISO: copy $source to $($Cfg.IsoDir)"; return }
    Write-Line 'DONE' ("1.7 ISO: $target is there already, with the same size as $source ($(Format-Size $size); only the sizes are compared " +
        'here, the step compares the content before it keeps the file)')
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
        else { Write-IsoPlanLine -Cfg $Cfg }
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
