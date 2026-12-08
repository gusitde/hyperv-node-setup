# Phase 1, the dry run of step 1.2: the place for the VMs.

# Step 1.2 of the dry run: the data volume that exists, the place of the STORAGE list, the disk picked by
# itself, or the place that is still to be marked.
function Write-SetupPlanStorage {
    param($Cfg, $State)
    $volume = $State.Volume; $target = $State.Target; $pick = $State.Pick
    if ($volume.State -eq 'ready') { Write-SetupPlanDataVolume -Cfg $Cfg -Volume $volume }
    elseif ($target) {
        $State.Todo += 1
        Write-SetupPlanTarget -Cfg $Cfg -Target $target -Asked $State.Asked
    }
    elseif ($pick) {
        $State.Todo += 1
        Write-Line 'TODO' ("1.2 Storage: ERASE disk {0} ({1}, {2}) -> GPT, NTFS 64 KB, {3}: '{4}'" -f $pick.Row.Number, $pick.Row.Name, $pick.Row.Size,
            $Cfg.DriveLetter, $Cfg.VolumeLabel)
    }
    else {
        $State.Todo += 1; $State.Missing += 'DataTarget'
        $text = "1.2 Storage: the place for the VMs (it gets {0}: and Hyper-V's folders): mark it in the STORAGE list (the wizard asks at the console), " +
            'or set DataTarget to its key in the JSON file'
        Write-Line 'ASK' ($text -f $Cfg.DriveLetter)
    }
}

# Step 1.2 of the dry run when the data volume exists: its line, and a warning when the room left on it
# is less than the VM's disk can grow to.
function Write-SetupPlanDataVolume {
    param($Cfg, $Volume)
    Write-Line 'OK' "1.2 Storage: $($Volume.Detail); Hyper-V's folders in $($Cfg.Root)"
    $vmThere = [bool]((Get-Command -Name Get-VM -ErrorAction SilentlyContinue) -and (Get-VM -Name $Cfg.VMName -ErrorAction SilentlyContinue))
    $left = [int64](Get-Volume -DriveLetter $Cfg.DriveLetter -ErrorAction SilentlyContinue).SizeRemaining
    if (-not $vmThere -and $left -gt 0 -and $left -lt ([int64]$Cfg.DiskGB * 1GB + 20GB)) {
        Write-Line 'WARN' ("1.2 Storage: only {0} free on {1}:; the VM disk can grow to {2} GB" -f (Format-Size $left), $Cfg.DriveLetter, $Cfg.DiskGB)
    }
}

# Step 1.2 of the dry run for a place of the STORAGE list: what happens to it, and a warning when it has
# less room than the VM's disk can grow to.
function Write-SetupPlanTarget {
    param($Cfg, $Target, $Asked)
    $free = "1.2 Storage: a new volume {0}: '{1}' (NTFS 64 KB) in the {2} free space of {3}; the other partitions stay as they are; " +
        "Hyper-V's folders go to {4}"
    $raw = "1.2 Storage: ERASE the RAW {0} and set it up as {1}: '{2}' (GPT, NTFS 64 KB); Hyper-V's folders go to {3}"
    switch ($Target.Kind) {
        'volume' { Write-SetupPlanLetter -Cfg $Cfg -Target $Target -Asked $Asked }
        'free' { Write-Line 'TODO' ($free -f $Cfg.DriveLetter, $Cfg.VolumeLabel, (Format-Size $Target.SizeBytes), $Target.Disk, $Cfg.Root) }
        default { Write-Line 'TODO' ($raw -f $Target.Disk, $Cfg.DriveLetter, $Cfg.VolumeLabel, $Cfg.Root) }
    }
    $need = [int64]$Cfg.DiskGB * 1GB + 20GB
    if ($Target.FreeBytes -lt $need) {
        Write-Line 'WARN' ("1.2 Storage: only {0} free on {1}; the VM disk can grow to {2} GB" -f (Format-Size $Target.FreeBytes), $Target.Key, $Cfg.DiskGB)
    }
}

# Step 1.2 of the dry run for an existing volume that gets the drive letter: its line, and what the new
# letter means for an ISO or a settings file that is on that volume.
function Write-SetupPlanLetter {
    param($Cfg, $Target, $Asked)
    $text = "1.2 Storage: the volume {0} ('{1}', {2} {3}, {4} free, {5}) gets the letter {6}:; nothing on it is erased; Hyper-V's folders go to {7}"
    Write-Line 'TODO' ($text -f $Target.Key, $Target.Label, (Format-Size $Target.SizeBytes), $Target.FileSystem, (Format-Size $Target.FreeBytes),
        $Target.Disk, $Cfg.DriveLetter, $Cfg.Root)
    if ($Target.Letter -and $Target.Letter -ne $Cfg.DriveLetter -and $Cfg.IsoPath -like "$($Target.Letter):\*") {
        $isoNew = $Cfg.DriveLetter + $Cfg.IsoPath.Substring(1)
        $next = 'Change IsoPath in the settings file to it for the next runs.'
        if ($Asked) { Write-Line 'INFO' "1.2 Storage: the ISO on $($Target.Letter): is then read as $isoNew (the saved answers change with it)" }
        else { Write-Line 'WARN' "1.2 Storage: the ISO on $($Target.Letter): is then read as $isoNew. $next" }
    }
    if (-not $Asked -and $Cfg.ConfigFile -and $Target.Letter -and $Target.Letter -ne $Cfg.DriveLetter) {
        $cf = "$((Resolve-Path -LiteralPath $Cfg.ConfigFile -ErrorAction SilentlyContinue).ProviderPath)"
        if ($cf -like "$($Target.Letter):\*") {
            $text = "1.2 Storage: the settings file {0} is on {1}:, which becomes {2}:: run the next run with -ConfigFile {2}{3}"
            Write-Line 'WARN' ($text -f $cf, $Target.Letter, $Cfg.DriveLetter, $cf.Substring(1))
        }
    }
}
