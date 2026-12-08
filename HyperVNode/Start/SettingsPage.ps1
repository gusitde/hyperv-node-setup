# The settings entry of the first page: what the wizard holds now, where each value comes from, and
# the way to have the questions asked again.

# Where the value of one setting comes from.
function Get-SettingOrigin {
    param($Cfg, [string]$Key)
    if (@($Cfg.FromSaved) -contains $Key) { return 'saved answer' }
    if ($Cfg.Given -contains $Key) { return 'command line or settings file' }
    return 'default, or not answered yet'
}

# The settings as a table. Left out: the two identities that the questions write for themselves,
# and the two ways to name the place for the VMs while they are empty (the place is there, or it
# is marked in phase 1).
function Get-SettingRows {
    param($Cfg)
    $hidden = @('DiskUniqueId', 'DataTargetId')
    if ([int]$Cfg.DiskNumber -lt 0) { $hidden += 'DiskNumber' }
    if (-not $Cfg.DataTarget) { $hidden += 'DataTarget' }
    $shown = @($script:Settings | Where-Object { $hidden -notcontains $_.Key })
    return @($shown | ForEach-Object {
            [pscustomobject]@{ Setting = $_.Key; Value = (Format-SettingValue -Spec $_ -Value $Cfg.($_.Key)); From = (Get-SettingOrigin -Cfg $Cfg -Key $_.Key) }
        })
}

# Shows the settings. For the wizard's own answers it offers to have the questions asked again:
# nothing is deleted, the answers so far become the values in [brackets]. Returns 0.
function Show-Settings {
    param($Cfg)
    Write-Title 'Settings'
    Write-Line 'INFO' "From: $($Cfg.Source)"
    Write-Table (Get-SettingRows -Cfg $Cfg)
    if (-not (Test-AnswersRun $Cfg)) {
        Write-Line 'INFO' 'These settings come from a settings file: change them there. The wizard asks none of them.'
        return 0
    }
    $why = 'Phase 1 then asks every question again, and phase 2 the cluster, with the values above in [brackets]: Enter keeps each.',
    'Nothing on the server is changed by this answer.'
    if (Read-YesNo -Question 'Have the questions asked again?' -Why $why) {
        Reset-AnswersGiven -Cfg $Cfg
        Write-Line 'OK' 'The questions are asked again the next time phase 1 or phase 2 is chosen.'
    }
    return 0
}
