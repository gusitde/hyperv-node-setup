# Phase 1, the dry run: its frame, the ports, the notes on the switch, the firewall, the role.

# The dry run: the steps 1.1 to 1.9 as OK, TODO, WARN or ASK lines. Counts what there is to do
# (State.Todo) and collects the settings still missing (State.Missing) and the reasons that stop
# the run (State.Blocked). Ends the run on a switch that exists but is not External.
function Write-SetupPlan {
    param($Cfg, $State)
    Write-Title 'Dry run first: nothing is changed'
    Write-Line 'INFO' "Settings from: $($Cfg.Source)"
    Write-SetupPlanPorts -State $State
    Set-SetupSwitchNotes -Cfg $Cfg -State $State
    Write-SetupPlanStorage -Cfg $Cfg -State $State
    Write-SetupPlanFirewall -State $State
    Write-SetupPlanRole -State $State
    if (-not $State.Running) { Write-SetupPlanBeforeRole -Cfg $Cfg -State $State }
    else { Write-SetupPlanAfterRole -Cfg $Cfg -State $State }
    if ($null -eq $State.Exit) { Write-SetupPlanGuest -Cfg $Cfg -State $State }
}

# Step 1.1 of the dry run: the ports and the names they get.
function Write-SetupPlanPorts {
    param($State)
    $ports = $State.Ports
    $renames = $State.Renames
    if ($ports.Count -eq 0) { Write-Line 'WARN' '1.1 Ports: no physical network port was found' }
    elseif ($renames.Count -eq 0) { Write-Line 'OK' ('1.1 Ports: ' + (($ports | ForEach-Object { $_.Target }) -join ', ')) }
    else {
        $State.Todo += 1
        Write-Line 'TODO' ('1.1 Ports: rename ' + (($renames | ForEach-Object { "'$($_.Current)' -> $($_.Target)" }) -join ', '))
    }
    foreach ($w in $State.PortWarn) { Write-Line 'WARN' "1.1 Ports: $w" }
}

# What happens to the chosen ports when the switch is made, as the parts of one sentence: the team,
# the VLAN that leaves the drivers, a second address that gets its own host card.
function Get-SetupSwitchBits {
    param($Cfg, $Chosen, $HostOnPorts, $HostVlan)
    $bits = @()
    if ($Chosen.Count -gt 1) {
        $bits += 'the two ports make one team (SET): both physical switch ports must carry the same VLANs; the gateway is tested through each port'
    }
    if ($HostOnPorts -and $HostVlan -gt 0) { $bits += "the host's VLAN $HostVlan moves from the driver of $($Chosen[0].Target) to its virtual card" }
    $rest = @($Chosen | Where-Object { [int]$_.Vlan -gt 0 -and -not ($HostOnPorts -and $_.Target -eq $Chosen[0].Target) })
    if ($rest.Count -gt 0) {
        $bits += ('the driver VLAN of ' + (($rest | ForEach-Object { "$($_.Target) ($($_.Vlan))" }) -join ', ') +
            " goes to 0 (the VM card carries VLAN $($Cfg.VMVlanId))")
    }
    foreach ($x in @($Chosen | Select-Object -Skip 1 | Where-Object { $_.IPv4 })) {
        $xv = ''
        if ([int]$x.Vlan -gt 0) { $xv = " with VLAN $($x.Vlan)" }
        $bits += "the address of $($x.Target) ($($x.IPv4)) moves to its own host card 'vEthernet ($($x.Target))'$xv"
    }
    if ($HostOnPorts) { $bits += "then the host's address and gateway must answer" }
    return $bits
}

# What the switch step says in the dry run and in its own explanation, worked out once: whether the
# host's own address is on the chosen ports, the note on the VLAN move, the team warning, the ports
# as text, and why a remote session cannot make the switch.
function Set-SetupSwitchNotes {
    param($Cfg, $State)
    $ports = $State.Ports
    $chosen = @(Get-SwitchRows -Cfg $Cfg -Plan $ports)
    $hostOnPorts = (@($chosen | Where-Object { $_.IPv4 }).Count -gt 0)
    $hostVlan = Get-HostVlan -Cfg $Cfg -Plan $ports
    $bits = @(Get-SetupSwitchBits -Cfg $Cfg -Chosen $chosen -HostOnPorts $hostOnPorts -HostVlan $hostVlan)
    $vlanNote = ''
    if ($bits.Count -gt 0) { $vlanNote = '; ' + ($bits -join '; ') }
    $teamWarn = Get-TeamWarning -Rows $chosen
    $portText = @($chosen | ForEach-Object { $ip = ''; if ($_.IPv4) { $ip = ", $($_.IPv4)" }; "$($_.Target) ($($_.Card)$ip)" }) -join ', '
    $remoteWhy = "this server's own network ($portText) moves to the switch: run the script from the iDRAC virtual console or at the server, " +
        'not over RDP or PowerShell remoting'
    $State.HostOnPorts = $hostOnPorts; $State.SwitchBits = $bits; $State.VlanNote = $vlanNote; $State.TeamWarn = $teamWarn
    $State.PortText = $portText; $State.RemoteWhy = $remoteWhy
}

# Step 1.3 of the dry run: the two firewall rules, and a domain policy that ignores local rules.
function Write-SetupPlanFirewall {
    param($State)
    $fwMissing = $State.FwMissing
    if (Test-LocalFirewallRulesIgnored) {
        Write-Line 'WARN' ('1.3 Firewall: a domain policy ignores local firewall rules on this server: TCP 6600 and 445 must be opened by that policy ' +
            '(check 12 shows the rules in effect)')
    }
    if ($fwMissing.Count -eq 0) { Write-Line 'OK' '1.3 Firewall: TCP 6600 and 445 rules present' }
    else { $State.Todo += 1; Write-Line 'TODO' ('1.3 Firewall: add ' + (($fwMissing | ForEach-Object { $_.Name }) -join ', ')) }
}

# Step 1.4 of the dry run: the Hyper-V role.
function Write-SetupPlanRole {
    param($State)
    switch ($State.Role) {
        'Running' { Write-Line 'OK' '1.4 Hyper-V: installed and running' }
        'RestartPending' { Write-Line 'WARN' '1.4 Hyper-V: installed, Windows must restart (if it stays like this: virtualization in the BIOS)' }
        'NoModule' { $State.Todo += 1; Write-Line 'TODO' '1.4 Hyper-V: add the Hyper-V PowerShell module' }
        default { $State.Todo += 1; Write-Line 'TODO' '1.4 Hyper-V: install the role with its tools (Windows must restart; then phase 1 is chosen again)' }
    }
}
