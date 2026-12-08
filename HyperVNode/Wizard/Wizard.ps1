# Way 1: the questions of phase 1, in the order of the settings table.

# What Request-Setting answered, as the code of the wizard: 0 (ok), 1 (invalid) or 2 (cancelled).
function Get-WizardCode {
    param($Answer)
    if ($Answer -eq 'cancelled') { return 2 }
    if ($Answer -eq 'invalid') { return 1 }
    return 0
}

# The questions of phase 1: the data volume, live migration, the switch, the test VM, the restart.
# What the settings hold already is not asked. The cluster is asked in phase 2.
# Returns 0 (all answered), 1 (no valid answer) or 2 (cancelled).
function Invoke-Wizard {
    param($Cfg, [hashtable]$Protected, [bool]$Running, [object[]]$Ports)
    Write-Section 'QUESTIONS'
    Write-Line 'INFO' 'Enter keeps the value in [brackets]. Where there is none, Enter cancels; nothing is changed then.'
    $c = Request-WizardStorage -Cfg $Cfg -Protected $Protected; if ($c) { return $c }
    foreach ($k in 'MigrationNetwork', 'MaxMigrations') { $c = Get-WizardCode (Request-Setting $Cfg $k); if ($c) { return $c } }
    $c = Request-WizardSwitch -Cfg $Cfg -Running $Running -Ports $Ports; if ($c) { return $c }
    $c = Request-WizardVM -Cfg $Cfg -Running $Running -Ports $Ports; if ($c) { return $c }
    if (-not $Running) { $c = Get-WizardCode (Request-Setting $Cfg 'RestartIfNeeded'); if ($c) { return $c } }
    # Nobody answered to the end (the session stopped being able to ask): defaults nobody gave are not saved.
    if (-not (Test-CanAsk)) { return 1 }
    Update-Derived $Cfg
    Save-Answers $Cfg
    return 0
}
