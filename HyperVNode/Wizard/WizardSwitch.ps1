# Way 1, the virtual switch: its name and the ports it is made on.

# Shows the PORTS table and has the ports for the switch marked; they go into the settings.
# Returns 0 (marked), 1 (nothing to mark with) or 2 (cancelled).
function Select-WizardPorts {
    param($Cfg, [object[]]$Ports)
    Write-Line 'ASK' ("Mark the port(s) for the switch, at most $($script:MaxSwitchPorts) (two make a teamed switch). " +
        'The network on them drops for a few seconds:')
    Show-Ports $Ports
    $pick = Select-Ports -Plan $Ports -Max $script:MaxSwitchPorts
    if ($pick.Cancelled) { return 2 }
    if (-not $pick.Shown) {
        Write-Line 'FAIL' ('The ports are marked in a window or a console check list, never typed, and neither can be shown here ' +
            '(a remote session or no console). Run the script in the server''s own Windows PowerShell window ' +
            '(at the server or from the iDRAC virtual console), or give NetAdapterName in a JSON file.')
        return 1
    }
    $Cfg.NetAdapterName = @($pick.Picked)
    return 0
}

# Turns the ports of the settings into port names (numbers and old names are looked up) and says
# why they cannot make the switch; '' when they can.
function Resolve-WizardPorts {
    param($Cfg, [object[]]$Ports)
    $sel = Resolve-PortSelection -Tokens $Cfg.NetAdapterName -Plan $Ports -Map @(Read-PortNameMap)
    $why = $sel.Error
    if (-not $why) {
        $Cfg.NetAdapterName = $sel.Targets
        $why = Get-AdapterProblem -Names $Cfg.NetAdapterName -Plan $Ports -SwitchName $Cfg.SwitchName
    }
    return $why
}

# The ports for the switch, marked now or taken as given, until they fit this host: three tries.
# Saved ports that do not fit are marked again; ports fixed on the command line or in a settings
# file end the questions. Returns 0, 1 or 2 like Invoke-Wizard.
function Request-WizardPorts {
    param($Cfg, [object[]]$Ports)
    $askAdapters = ($Cfg.Given -notcontains 'NetAdapterName')
    for ($try = 1; $try -le 3; $try++) {
        if ($askAdapters) { $c = Select-WizardPorts -Cfg $Cfg -Ports $Ports; if ($c) { return $c } }
        $why = Resolve-WizardPorts -Cfg $Cfg -Ports $Ports
        if (-not $why) { break }
        Write-Line 'WARN' $why
        if ($try -eq 3) { return 1 }
        if (-not $askAdapters) {
            if (Test-GivenFixed $Cfg 'NetAdapterName') { return 1 }
            $askAdapters = $true   # the saved ports do not fit this host now: they are marked again
        }
    }
    return 0
}

# The switch: its name and, when it is not there yet, its ports. Returns 0, 1 or 2.
function Request-WizardSwitch {
    param($Cfg, [bool]$Running, [object[]]$Ports)
    if ($Running) {
        $existing = @(Get-VMSwitch -ErrorAction SilentlyContinue | ForEach-Object { "$($_.Name) ($($_.SwitchType))" })
        if ($existing.Count -gt 0) { Write-Line 'INFO' ('Switches on this host: ' + ($existing -join ', ')) }
    }
    $c = Get-WizardCode (Request-Setting $Cfg 'SwitchName'); if ($c) { return $c }
    if ($Running -and (Get-SwitchState $Cfg) -eq 'wrongtype') {
        Write-Line 'FAIL' "A switch named '$($Cfg.SwitchName)' exists but is not External."
        return 1
    }
    if (-not $Running -or (Get-SwitchState $Cfg) -eq 'absent') { return (Request-WizardPorts -Cfg $Cfg -Ports $Ports) }
    return 0
}
