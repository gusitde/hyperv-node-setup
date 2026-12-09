# What may be done with the disks and the RAID drives of a controller: which disks can go into a
# new RAID drive, which levels they allow and what each level gives, and which RAID drive the
# wizard never deletes.

# The RAID levels the wizard offers. Min, Max (0: no limit) and Even say how many disks a level
# takes; Survives says in words what the drive lives through.
$script:RaidLevels = @(
    @{ Level = 'RAID0'; Min = 1; Max = 0; Even = $false; Survives = 'NO failed disk: one failure loses everything on the drive' }
    @{ Level = 'RAID1'; Min = 2; Max = 2; Even = $true; Survives = 'one failed disk' }
    @{ Level = 'RAID5'; Min = 3; Max = 0; Even = $false; Survives = 'one failed disk' }
    @{ Level = 'RAID6'; Min = 4; Max = 0; Even = $false; Survives = 'two failed disks' }
    @{ Level = 'RAID10'; Min = 4; Max = 0; Even = $true; Survives = 'one failed disk, and a second one when it is not its mirror' }
)

# The room a level gives with $Count disks, the smallest of which holds $Smallest bytes.
function Get-RaidLevelBytes {
    param([string]$Level, [int]$Count, [int64]$Smallest)
    switch ($Level) {
        'RAID0' { return [int64]$Count * $Smallest }
        'RAID1' { return $Smallest }
        'RAID5' { return [int64]($Count - 1) * $Smallest }
        'RAID6' { return [int64]($Count - 2) * $Smallest }
        'RAID10' { return [int64][math]::Floor($Count / 2) * $Smallest }
    }
    return [int64]0
}

# The levels that $Count disks allow on a controller, each as @{ Level; Bytes; Survives; Text }.
# A level the controller does not name as supported is left out (a controller that names none
# is not asked).
function Get-RaidLevelChoices {
    param([int]$Count, [int64]$Smallest, [string[]]$Supported)
    $out = @()
    foreach ($l in $script:RaidLevels) {
        $fits = ($Count -ge $l.Min -and ($l.Max -eq 0 -or $Count -le $l.Max) -and (-not $l.Even -or $Count % 2 -eq 0))
        if (-not $fits -or (@($Supported).Count -gt 0 -and @($Supported) -notcontains $l.Level)) { continue }
        $bytes = Get-RaidLevelBytes -Level $l.Level -Count $Count -Smallest $Smallest
        $out += @{ Level = $l.Level; Bytes = $bytes; Survives = $l.Survives
            Text = ('{0,-6} {1,9}   survives {2}' -f $l.Level, (Format-Size $bytes), $l.Survives) }
    }
    return $out
}

# The numbers of the RAID drives a disk is part of, as a text: "RAID drive 0".
function Get-RaidDiskUse {
    param($Disk)
    $numbers = @($Disk.Volumes | ForEach-Object { if ("$_" -match 'Disk\.Virtual\.(\d+)') { $Matches[1] } })
    if ($numbers.Count -eq 0) { return '' }
    return ('RAID drive ' + ($numbers -join ', '))
}

# Why a disk cannot go into a new RAID drive, or '' when it can. It can when the controller holds
# it ready and unused, its health is good, it foretells no failure, it is no spare, and it is not
# a disk that the record of deleted RAID drives leaves out ($LeftOut, Raid/Record.ps1).
function Get-RaidDiskWhyNot {
    param($Disk, [hashtable]$LeftOut = @{})
    $use = Get-RaidDiskUse -Disk $Disk
    $left = Get-RaidLeftOutWhy -Disk $Disk -LeftOut $LeftOut
    if ($left) { return $left }
    if ($Disk.Health -ne 'OK') { return "its health reads $($Disk.Health) ($($Disk.State), $($Disk.Raid))" }
    if ($Disk.Predicted) { return 'it foretells its own failure' }
    if ($use) { return "in use by $use" }
    if ($Disk.Spare -and $Disk.Spare -ne 'None') { return "it is a hot spare ($($Disk.Spare))" }
    if ($Disk.Raid -ne 'Ready') { return "the controller does not hold it ready (it reads $($Disk.Raid))" }
    return ''
}

# Why the marked disks cannot make one RAID drive together, or '': they must sit on one
# controller and be of one kind (a controller does not mix HDD with SSD, or SAS with SATA).
function Get-RaidSetWhyNot {
    param([object[]]$Disks)
    if (@($Disks | ForEach-Object { $_.Controller } | Select-Object -Unique).Count -gt 1) { return 'the marked disks sit on more than one controller' }
    $kinds = @($Disks | ForEach-Object { "$($_.Media) $($_.Protocol)" } | Select-Object -Unique)
    if ($kinds.Count -gt 1) { return "the marked disks are of more than one kind ($($kinds -join '; ')): one RAID drive takes one kind" }
    return ''
}

# The drive letters on a disk of Windows that hold files of Hyper-V: the folders of the host, and
# the configuration and the disks of every VM. Empty where Hyper-V is not installed.
function Get-RaidHyperVLetters {
    if (-not (Get-Command -Name Get-VM -ErrorAction SilentlyContinue)) { return @() }
    $paths = @()
    try {
        $vmHost = Get-VMHost -ErrorAction Stop
        $paths += @("$($vmHost.VirtualHardDiskPath)", "$($vmHost.VirtualMachinePath)")
        foreach ($vm in @(Get-VM -ErrorAction Stop)) {
            $paths += @("$($vm.Path)", "$($vm.ConfigurationLocation)")
            $paths += @(Get-VMHardDiskDrive -VM $vm -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Path)" })
        }
    }
    catch { $null = $_ }
    return @($paths | Where-Object { $_ -match '\A([A-Za-z]):' } | ForEach-Object { $_.Substring(0, 1).ToUpperInvariant() } | Select-Object -Unique)
}

# The drive letters on a disk of Windows.
function Get-RaidDiskLetters {
    param([int]$Number)
    return @(Get-Partition -DiskNumber $Number -ErrorAction SilentlyContinue | ForEach-Object { Get-PartLetter $_ } | Where-Object { $_ })
}

# Why the wizard does not delete a RAID drive, or '' when it may after the typed yes. Never: the
# disk Windows starts from, a disk that holds Windows, the page file, the wizard or its log, and a
# disk that holds files of Hyper-V. $Protected: the disks of Windows that are never touched
# (Get-ProtectedDisks), $HyperV: the letters that hold files of Hyper-V.
function Get-RaidDeleteWhyNot {
    param($Volume, [hashtable]$Protected, [string[]]$HyperV)
    if ($Volume.WindowsCount -gt 1) { return 'more than one disk of Windows could be this RAID drive: the wizard cannot tell which' }
    $w = $Volume.Windows
    if (-not $w -and $Volume.Health -eq 'OK') { return 'Windows shows no disk for it, so the wizard cannot tell what is on it' }
    if (-not $w) { return '' }
    if ($w.Boot -or $w.System) { return "it is disk $($w.Number) of Windows, which Windows starts from" }
    if ($Protected.ContainsKey([int]$w.Number)) { return "it is disk $($w.Number) of Windows: $($Protected[[int]$w.Number])" }
    $used = @(Get-RaidDiskLetters -Number $w.Number | Where-Object { @($HyperV) -contains $_ })
    $said = "it is disk $($w.Number) of Windows, and $($used -join ': and '): holds files of Hyper-V (a VM, or the folders of this host)"
    if ($used.Count -gt 0) { return $said }
    return ''
}
