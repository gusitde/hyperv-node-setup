# The settings entry of the first page: what the wizard holds now, where each value comes from, the
# way to have the questions asked again, and the way to start over (Start/StartOver.ps1).

# Where the value of one setting comes from.
function Get-SettingOrigin {
    param($Cfg, [string]$Key)
    if (@($Cfg.FromSaved) -contains $Key) { return 'saved answer' }
    if ($Cfg.Given -contains $Key) { return 'command line or settings file' }
    return 'default, or not answered yet'
}

# The settings as a table. Left out: the two identities that the questions write for themselves,
# and the two ways to name the place for the VMs while they are empty (the place is there, or it
# is marked in step 1).
function Get-SettingRows {
    param($Cfg)
    $hidden = @('DiskUniqueId', 'DataTargetId')
    if ([int]$Cfg.DiskNumber -lt 0) { $hidden += 'DiskNumber' }
    if (-not $Cfg.DataTarget) { $hidden += 'DataTarget' }
    $shown = @($script:Settings | Where-Object { $hidden -notcontains $_.Key })
    return @($shown | ForEach-Object {
            [pscustomobject]@{ Setting = $_.Key; Value = (Format-SettingShown -Spec $_ -Value $Cfg.($_.Key)); From = (Get-SettingOrigin -Cfg $Cfg -Key $_.Key) }
        })
}

# The widest value of the page: with it a row of the three columns stays inside a window 120 wide.
$script:SettingShownWidth = 60

# A value as the page shows it. A list longer than the column is cut to its first names (up to
# three, as many as fit, at least one) and its count, so that it never widens the table; the whole
# list stays in the detail log and in the settings file. Every other value is shown as it is.
function Format-SettingShown {
    param($Spec, $Value)
    $text = Format-SettingValue -Spec $Spec -Value $Value
    $items = @($Value)
    if ($items.Count -lt 2 -or $text.Length -le $script:SettingShownWidth) { return $text }
    $tail = ", ... ($($items.Count) in all)"
    $head = "$($items[0])"
    foreach ($name in @($items[1..2])) {
        if (($head.Length + 2 + "$name".Length + $tail.Length) -gt $script:SettingShownWidth) { break }
        $head = "$head, $name"
    }
    return "$head$tail"
}

# The rows whose list the page cut.
function Get-SettingCutRows {
    param($Rows)
    return @($Rows | Where-Object { "$($_.Value)" -match ', \.\.\. \(\d+ in all\)$' })
}

# Where the whole of a cut list can be read: the detail log of this run (it holds every setting), else
# the place its value comes from: the settings file, the saved answers, or the guide for a default.
function Get-SettingCutWhere {
    param($Cfg, $Row)
    $log = Get-DetailLogPath
    if ($log) { return "the detail log $log" }
    if ($Row.From -eq 'saved answer') { return "the saved answers $(Get-AnswersPath)" }
    if ($Row.From -eq 'command line or settings file') {
        if ($Cfg.ConfigFile) { return "the settings file $($Cfg.ConfigFile)" }
        return 'the command line of this run'
    }
    return 'GUIDE.html, chapter "The settings as a JSON file", which names the defaults'
}

# One INFO line per cut list: the page shows its first names, and where the whole list is.
function Write-SettingCutWhere {
    param($Cfg, $Cut)
    foreach ($row in @($Cut)) {
        $where = Get-SettingCutWhere -Cfg $Cfg -Row $row
        Write-Line 'INFO' ('{0}: the page shows the first names and the count. The whole list is in {1}.' -f $row.Setting, $where)
    }
}

# Shows the settings. For the wizard's own answers it offers to have the questions asked again:
# nothing is deleted, the answers so far become the values in [brackets]. When the wizard holds notes
# on its steps it offers to start over as well. Returns 0.
function Show-Settings {
    param($Cfg)
    Write-Title 'Settings'
    Write-Line 'INFO' "From: $($Cfg.Source)"
    $rows = Get-SettingRows -Cfg $Cfg
    Write-Table $rows
    $cut = Get-SettingCutRows -Rows $rows
    if ($cut.Count -gt 0) { Write-SettingCutWhere -Cfg $Cfg -Cut $cut }
    if (-not (Test-AnswersRun $Cfg)) {
        Write-Line 'INFO' 'These settings come from a settings file: change them there. The wizard asks none of them.'
        $null = Read-StartOver -Cfg $Cfg
        return 0
    }
    $why = 'Step 1 then asks every question again, and step 2 the cluster, with the values above in [brackets]: Enter keeps each.',
    'Nothing on the server is changed by this answer.'
    if (Read-YesNo -Question 'Have the questions asked again?' -Why $why) {
        Reset-AnswersGiven -Cfg $Cfg
        Write-Line 'OK' 'The questions are asked again the next time step 1 or step 2 is chosen.'
    }
    $null = Read-StartOver -Cfg $Cfg
    return 0
}
