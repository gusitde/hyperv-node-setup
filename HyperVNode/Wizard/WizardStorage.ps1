# Way 1, the data volume: its drive letter, the place for the VMs, its label.

# Asks the drive letter until it names no drive that cannot be used: three tries. A letter fixed on
# the command line or in a settings file is not asked again. Returns 0, 1 or 2 like Invoke-Wizard.
function Request-WizardDriveLetter {
    param($Cfg)
    for ($try = 1; $try -le 3; $try++) {
        $c = Get-WizardCode (Request-Setting $Cfg 'DriveLetter' -Force:($try -gt 1)); if ($c) { return $c }
        Update-Derived $Cfg
        $state = Get-DataVolumeState -Cfg $Cfg
        if ($state.State -ne 'conflict') { break }
        Write-Line 'WARN' $state.Detail
        if ((Test-GivenFixed $Cfg 'DriveLetter') -or $try -eq 3) { return 1 }
    }
    return 0
}

# The place saved in the settings, found again in the STORAGE list. Returns its row; or nothing,
# after a WARN and with the saved place taken out of the settings, when it cannot be used any more.
function Resolve-WizardSavedPlace {
    param($Cfg, [object[]]$Rows)
    $found = Resolve-DataTarget -Cfg $Cfg -Rows $Rows
    $chosen = $found.Row
    if ($chosen -and $chosen.Kind -eq 'asis') {
        $found.Why = "$($chosen.Key) is in use now ($($chosen.Users)) and cannot get a new letter"
        $chosen = $null
    }
    if ($chosen) { if ($found.Note) { Write-Line 'INFO' $found.Note } }
    else {
        Write-Line 'WARN' "$($found.Why). Mark the place again."
        $Cfg.DataTarget = ''; $Cfg.DataTargetId = ''
    }
    return $chosen
}

# Shows the STORAGE list and has the place for the VMs marked. Returns @{ Code; Row }: Code 0 with
# the marked row, 1 (no place at all, or nothing to mark with) or 2 (cancelled).
function Select-WizardPlace {
    param($Cfg, [object[]]$Rows)
    if ($Rows.Count -eq 0) {
        Write-StorageWhyNot -Empty $true
        Write-Line 'FAIL' $script:NoPlaceText
        return @{ Code = 1; Row = $null }
    }
    Write-Line 'ASK' ("Mark where the VMs go; Hyper-V's folders go there. A 'keep' line keeps its own drive letter; " +
        "any other place gets $($Cfg.DriveLetter):.")
    Show-Storage $Rows
    Write-StorageWhyNot -Empty $false
    $pick = Select-Storage -Rows $Rows -Letter $Cfg.DriveLetter
    if ($pick.Cancelled) { return @{ Code = 2; Row = $null } }
    if (-not $pick.Shown) {
        Write-Line 'FAIL' ('The place for the VMs is marked in a window or a console list, never typed, and neither can be shown here ' +
            '(a remote session or no console). Run the script in the server''s own Windows PowerShell window, ' +
            'or give DataTarget in a JSON file (a key of the STORAGE list).')
        return @{ Code = 1; Row = $null }
    }
    $row = @($Rows | Where-Object { $_.Key -eq $pick.Key }) | Select-Object -First 1
    return @{ Code = 0; Row = $row }
}

# Takes the chosen place into the settings: a 'keep' line makes its own letter the drive letter, any
# other place is kept by its key and its identity.
function Set-WizardPlace {
    param($Cfg, $Row)
    if ($Row.Kind -eq 'asis') {
        # Marked as it is: that volume is the data volume under its own letter; nothing changes on it.
        $Cfg.DriveLetter = $Row.Letter
        Update-Derived $Cfg
        $Cfg.DataTarget = ''; $Cfg.DataTargetId = ''
        Write-Line 'INFO' "The VMs go to $($Cfg.Root) on $($Row.Letter):, which keeps its letter."
    }
    else {
        $Cfg.DataTarget = $Row.Key
        $Cfg.DataTargetId = Get-PlaceId $Row
    }
}

# The place for the VMs: the one saved in the settings when it can still be used, else the one
# marked now; it is taken into the settings. Returns @{ Code; Row } (Code 0, 1 or 2).
function Request-WizardPlace {
    param($Cfg, [hashtable]$Protected)
    $cands = @(Get-StorageCandidates -Disks @(Get-Disk) -Protected $Protected)
    $chosen = $null
    if ($Cfg.DataTarget -or $Cfg.DataTargetId) { $chosen = Resolve-WizardSavedPlace -Cfg $Cfg -Rows $cands }
    if (-not $chosen) {
        $marked = Select-WizardPlace -Cfg $Cfg -Rows $cands
        if ($marked.Code) { return $marked }
        $chosen = $marked.Row
    }
    Set-WizardPlace -Cfg $Cfg -Row $chosen
    return @{ Code = 0; Row = $chosen }
}

# The data volume, asked only while the drive letter of the settings is not a ready volume: the
# letter, the place for the VMs and, for a volume that is made new, its label. Returns 0, 1 or 2.
function Request-WizardStorage {
    param($Cfg, [hashtable]$Protected)
    if ((Get-DataVolumeState -Cfg $Cfg).State -ne 'ready') {
        $c = Request-WizardDriveLetter -Cfg $Cfg; if ($c) { return $c }
        $chosen = $null
        if ((Get-DataVolumeState -Cfg $Cfg).State -eq 'absent' -and $Cfg.DiskNumber -lt 0) {
            $place = Request-WizardPlace -Cfg $Cfg -Protected $Protected
            if ($place.Code) { return $place.Code }
            $chosen = $place.Row
        }
        if ((Get-DataVolumeState -Cfg $Cfg).State -eq 'absent' -and (-not $chosen -or $chosen.Kind -ne 'volume')) {
            $c = Get-WizardCode (Request-Setting $Cfg 'VolumeLabel'); if ($c) { return $c }
        }
    }
    return 0
}
