# The stand-in for task 13.7 of chapter 2: two Dell switches with SmartFabric OS10, as far as the task reads and
# sets them. Each has a name, an address, an identity, the lines of its ports, its VLANs, and the text of its policies
# and maps (the settings of the switch as a whole). The seam of the task, the four parts of a connection (Open-, Write-,
# Read- and Close-ChapterTwoSwitchWire), answers from this world, sign by sign as a terminal would: the prompt with the
# place in it, the typed line, the answer, the next prompt. WRITTEN FROM DELL'S DOCUMENTATION, NOT CAPTURED FROM A SWITCH:
# a show command gets the text in the form of the OS10 User Guide (its example "Configure RoCE on the switch"); the names
# of the policies are made up. Lines typed after "configure terminal" change the world as that guide says OS10 takes
# them, each at the place where it is typed: a line of a port that is typed outside its port hits the switch as a whole.
# Every typed line is noted in HVSwitches.Typed with the prompt before it. No test starts ssh. Fictional names. ASCII.

# The wizard's own functions of the task whose verb is one that the list of S-C2DRY-8 looks for.
$global:HVSwitchOwn = @('Set-SwitchRead', 'New-SwitchJudgement', 'New-SwitchTarget', 'Invoke-SwitchPortsStep', 'Invoke-SwitchTry', 'Invoke-SwitchOffer',
    'Update-SwitchRows', 'Update-SwitchSent', 'Add-SwitchQosBlock', 'Set-SwitchConsole', 'New-SwitchSent')

# The settings of a switch as a whole, as the storage needs them: priority 3 alone is paused, the storage has 50
# percent and the heartbeat of the cluster 1 percent, and the class of the storage marks congestion.
$global:HVSwitchQos = @(
    'class-map type network-qos storage', ' match qos-group 3', 'class-map type queuing q0', ' match queue 0',
    'class-map type queuing q3', ' match queue 3', 'class-map type queuing q7', ' match queue 7',
    'qos-map traffic-class queues', ' queue 0 qos-group 0-2,4-6', ' queue 3 qos-group 3', ' queue 7 qos-group 7',
    'policy-map type network-qos pfc', ' !', ' class storage', '  pause', '  pfc-cos 3',
    'policy-map type queuing ets', ' !', ' class q0', '  bandwidth percent 49', ' !', ' class q3', '  bandwidth percent 50',
    '  random-detect ecn', ' !', ' class q7', '  bandwidth percent 1', 'system qos', ' trust-map dot1p default',
    'wred ecn', ' random-detect ecn')

# One switch of the world: its port as a new switch has it (an access port in VLAN 1), VLAN 1 alone, which is its default
# one. $Last: the last number of its identity, which its ports send by LLDP and which it names itself. States: its words
# for a VLAN without and with a port. Pair: it works with another switch as a pair (VLT), and the link between the two,
# port channel 1000, is in every VLAN. Gone: it takes no connection any more.
function global:New-HVSwitchUnit {
    param([string]$Name, [string]$Address, [string]$Port, [int]$Last)
    $says = "Dell SmartFabric OS10 Enterprise`nOS Version: 10.5.6.1`nSystem Type: S5248F-ON"
    return @{ Name = $Name; Address = $Address; Says = $says; Last = $Last; Vlans = @(1); Default = 1; Qos = @($global:HVSwitchQos)
        States = @('Inactive', 'Active'); Pair = $false; Gone = $false
        Ports = @{ $Port = @('no shutdown', 'switchport access vlan 1') } }
}

# Sets the world up afresh: tor-a with the port of NIC1, tor-b with the port of NIC2, nothing set for storage yet.
# Refuse: lines that a switch refuses, each with the number of the time from which it does; Refusal: the words for it.
# Drop: a line that the switch takes and does not keep. Cut: a line at which the connection breaks, once; Late: the
# switch takes that line first. At: what happens at a sign-in ("sign-in 2") or at a typed line, before it is taken.
# Moved: a port of the server that hears another switch port from its second read on. More: further ports of the server, or
# another place for one, each with the switch and the port that it hears.
function global:Set-HVSwitches {
    $global:HVSwitches = @{ Typed = [System.Collections.Generic.List[string]]::new(); SignIns = [System.Collections.Generic.List[string]]::new()
        Refuse = @{}; Refusal = '% Error: Unrecognized command.'; Drop = ''; Cut = ''; Late = $false; At = @{}; Moved = ''; Reads = 0; More = [ordered]@{}
        Units = [ordered]@{ 'tor-a' = (New-HVSwitchUnit -Name 'tor-a' -Address '10.10.50.251' -Port 'ethernet1/1/5' -Last 1)
            'tor-b' = (New-HVSwitchUnit -Name 'tor-b' -Address '10.10.50.252' -Port 'ethernet1/1/3' -Last 2) } }
}

# A storage port of a switch as the storage needs it, with its VLAN made on the switch.
function global:Set-HVSwitchReady {
    param([string]$Name, [string]$Port, [int]$Vlan)
    $unit = $global:HVSwitches.Units[$Name]
    $unit.Vlans = @(1, $Vlan)
    $unit.Ports[$Port] = @('no shutdown', 'switchport mode trunk', 'switchport access vlan 1', "switchport trunk allowed vlan $Vlan", 'mtu 9216',
        'priority-flow-control mode on', 'service-policy input type network-qos pfc', 'service-policy output type queuing ets', 'ets mode on',
        'qos-map traffic-class queues', 'spanning-tree port type edge')
}

# The blocks of the settings of the switch as a whole whose first line starts with a word; $Not: every other block.
function global:Get-HVSwitchSection {
    param($Unit, [string]$Start, [switch]$Not)
    $out = @(); $take = $false
    foreach ($line in @($Unit.Qos)) {
        if ($line -notmatch '^\s') { $take = ($line.StartsWith($Start) -ne [bool]$Not) }
        if ($take) { $out += $line }
    }
    return $out
}

# The ports that are in a VLAN, as the table of the VLANs names them: untagged (A) or tagged (T), a port channel as Po.
function global:Get-HVSwitchVlanPorts {
    param($Unit, [int]$Vlan)
    foreach ($port in @($Unit.Ports.Keys | Sort-Object)) {
        $short = $port -replace '\Aethernet', 'Eth' -replace '\Aport-channel', 'Po'
        $trunk = @($Unit.Ports[$port] | Where-Object { $_ -like 'switchport trunk allowed vlan *' })
        $tagged = @($trunk | ForEach-Object { ($_ -split '\s+')[-1] -split ',' })
        if ($Unit.Ports[$port] -contains "switchport access vlan $Vlan") { "A $short" }
        if ($tagged -contains "$Vlan") { "T $short" }
    }
    if ($Unit.Pair) { "$(@('T', 'A')[[int]($Vlan -eq $Unit.Default)]) Po1000" }
}

# The table of the VLANs, each with the ports that are in it, one on a line.
function global:Get-HVSwitchVlanTable {
    param($Unit)
    'Codes: * - Default VLAN, M - Management VLAN, R - Remote Port Mirroring VLANs'
    'Q: A - Access (Untagged), T - Tagged'
    '    NUM    Status    Description                     Q Ports'
    foreach ($vlan in @($Unit.Vlans | Sort-Object)) {
        $in = @(Get-HVSwitchVlanPorts -Unit $Unit -Vlan $vlan)
        $mark = @(' ', '*')[[int]($vlan -eq $Unit.Default)]
        '{0}   {1,-6} {2,-41} {3}' -f $mark, $vlan, $Unit.States[[int]($in.Count -gt 0)], "$($in | Select-Object -First 1)"
        $in | Select-Object -Skip 1 | ForEach-Object { (' ' * 53) + $_ }
    }
}

# What the switch writes for a show command, in the form of Dell's guide.
function global:Get-HVSwitchShow {
    param($Unit, [string]$Line)
    $what = ($Line -replace '\s*\|\s*no-more\s*\z', '')
    if ($what -eq 'show version') { return @($Unit.Says -split "`n") }
    if ($what -eq 'show vlan') { return @(Get-HVSwitchVlanTable -Unit $Unit) }
    if ($what -match '\Ashow (running-configuration|lldp) interface ethernet (\S+?)( local-device)?\z') {
        $port = "ethernet$($Matches[2])"
        if (-not $Unit.Ports.ContainsKey($port)) { return @('% Error: Invalid interface.') }
        if ($Matches[1] -eq 'lldp') { return @("Device ID: 02:00:00:00:0a:0$($Unit.Last)", "Port ID: $port", "System Name: $($Unit.Name)") }
        return @('!', "interface $port") + @($Unit.Ports[$port] | ForEach-Object { " $_" })
    }
    $kinds = @{ 'class-map' = 'class-map'; 'policy-map' = 'policy-map'; 'qos-map' = 'qos-map'; 'system-qos' = 'system qos'; 'wred' = 'wred'
        'trust-map' = 'trust' }
    $kind = $what -replace '\Ashow running-configuration ', ''
    if ($what -like 'show running-configuration *' -and $kinds.ContainsKey($kind)) { return @(Get-HVSwitchSection -Unit $Unit -Start $kinds[$kind]) }
    return @('% Error: Unrecognized command.')
}

# One line of a port, typed inside that port: taken as OS10 takes it. A line that sets one value takes the place of
# the line that set it before; "no" in front takes a line away; the allowed VLANs are a list.
function global:Set-HVSwitchPortLine {
    param($Unit, [string]$Port, [string]$Line)
    $lines = @($Unit.Ports[$Port])
    $trunk = @($lines | Where-Object { $_ -like 'switchport trunk allowed vlan *' })
    $allowed = @($trunk | ForEach-Object { ($_ -split '\s+')[-1] -split ',' } | Where-Object { $_ })
    $lines = @($lines | Where-Object { $_ -notlike 'switchport trunk allowed vlan *' })
    if ($Line -match '\A(no )?switchport trunk allowed vlan (\S+)\z') {
        $named = @($Matches[2] -split ',')
        if ($Matches[1]) { $allowed = @($allowed | Where-Object { $named -notcontains $_ }) } else { $allowed = @($allowed + $named | Select-Object -Unique) }
    }
    elseif ($Line -like 'no *') { $lines = @($lines | Where-Object { $_ -ne $Line.Substring(3) -and -not ($Line -eq 'no mtu' -and $_ -like 'mtu *') }) }
    elseif ($Line -eq 'switchport mode access') { $lines = @($lines | Where-Object { $_ -notlike 'switchport mode *' }) }
    else {
        $one = @('switchport mode', 'mtu', 'service-policy input type network-qos', 'service-policy output type queuing', 'qos-map traffic-class',
            'trust-map dot1p') | Where-Object { $Line -like "$_ *" }
        if ($one) { $lines = @($lines | Where-Object { $_ -notlike "$one *" }) }
        $lines = @($lines | Where-Object { $_ -ne $Line }) + @($Line)
    }
    if ($allowed.Count -gt 0) { $lines += "switchport trunk allowed vlan $(@($allowed | Sort-Object { [int]$_ }) -join ',')" }
    $Unit.Ports[$Port] = $lines
}

# One line typed in the configuration, at the place where the conversation stands. Returns what the switch writes for
# it (nothing, or a refusal). Outside a port "no" takes a whole map, policy or class off the switch.
function global:Set-HVSwitchLine {
    param($Wire, [string]$Line)
    $unit = $Wire.Unit
    if ($Line -eq 'end' -or ($Line -eq 'exit' -and -not $Wire.Port)) { $Wire.Mode = ''; $Wire.Port = ''; return }
    if ($Line -eq 'exit') { $Wire.Mode = 'config'; $Wire.Port = ''; return }
    if ($Line -match '\Ainterface vlan (\d+)\z') {
        $unit.Vlans = @($unit.Vlans + [int]$Matches[1] | Sort-Object -Unique)
        $Wire.Mode = "conf-if-vl-$($Matches[1])"; $Wire.Port = 'vlan'
        return
    }
    if ($Line -match '\Ainterface ethernet (\S+)\z' -and $unit.Ports.ContainsKey("ethernet$($Matches[1])")) {
        $Wire.Mode = "conf-if-eth$($Matches[1])"; $Wire.Port = "ethernet$($Matches[1])"
        return
    }
    if ($Wire.Port -eq 'vlan') { return }
    if ($Wire.Port) { if ($Line -ne $global:HVSwitches.Drop) { Set-HVSwitchPortLine -Unit $unit -Port $Wire.Port -Line $Line }; return }
    if ($Line -match '\Ano interface vlan (\d+)\z') { $gone = [int]$Matches[1]; $unit.Vlans = @($unit.Vlans | Where-Object { $_ -ne $gone }); return }
    if ($Line -match '\Ano ((qos-map|policy-map|class-map) .+)\z') { $unit.Qos = @(Get-HVSwitchSection -Unit $unit -Start $Matches[1] -Not); return }
    return '% Error: Unrecognized command.'
}

# The connection to the switch at an address: its first prompt waits to be read. An address without a switch ends at
# once, as ssh does (255).
function global:Open-HVSwitchWire {
    param([string]$Address)
    $w = $global:HVSwitches
    $unit = @($w.Units.Values | Where-Object { $_.Address -eq $Address })[0]
    if (-not $unit) { return @{ Out = ''; Ended = $true; Exit = 255 } }
    $w.SignIns.Add("$($unit.Name)")
    if ($w.At["sign-in $($w.SignIns.Count)"]) { & $w.At["sign-in $($w.SignIns.Count)"] }
    if ($unit.Gone) { return @{ Out = ''; Ended = $true; Exit = 255 } }
    return @{ Unit = $unit; Out = "`r`n$($unit.Name)# "; Mode = ''; Port = ''; Ended = $false; Exit = 0 }
}

# One typed line: noted, taken, answered. What the terminal shows for it waits to be read: the line itself, what the
# switch writes, and its next prompt. A connection that breaks at it shows a part of the answer and no prompt.
function global:Write-HVSwitchWire {
    param($Wire, [string]$Text)
    if ($Wire.Ended) { throw 'The pipe has been ended.' }
    $w = $global:HVSwitches
    $line = $Text.TrimEnd("`n")
    $at = "$($Wire.Unit.Name)$(@('', "($($Wire.Mode))")[[int][bool]$Wire.Mode])#"
    $w.Typed.Add("$at $line")
    if ($w.At[$line]) { & $w.At[$line] }
    $cut = ($w.Cut -and $line -eq $w.Cut)
    if ($cut) { $w.Cut = '' }
    $times = @($w.Typed | Where-Object { $_ -like "$($Wire.Unit.Name)*# $line" }).Count
    $said = @()
    if ($cut -and -not $w.Late -and $Wire.Mode) { $said = @() }
    elseif ($w.Refuse[$line] -and $times -ge $w.Refuse[$line]) { $said = @($w.Refusal) }
    elseif ($Wire.Mode) { $said = @(Set-HVSwitchLine -Wire $Wire -Line $line) }
    elseif ($line -eq 'configure terminal') { $Wire.Mode = 'config' }
    elseif ($line -eq 'exit') { $Wire.Ended = $true; return }
    else { $said = @(Get-HVSwitchShow -Unit $Wire.Unit -Line $line) }
    if ($cut) { $Wire.Ended = $true; $Wire.Exit = 255; $said = @($said | Select-Object -First ([int]($said.Count / 2))) }
    $Wire.Out += "$line`r`n" + (@($said | ForEach-Object { "$_`r`n" }) -join '')
    if (-not $cut) { $Wire.Out += "$($Wire.Unit.Name)$(@('', "($($Wire.Mode))")[[int][bool]$Wire.Mode])# " }
}

# What waits to be read, '' when nothing does, or $null once the connection has ended.
function global:Read-HVSwitchWire {
    param($Wire)
    $out = $Wire.Out
    $Wire.Out = ''
    if (-not $out -and $Wire.Ended) { return $null }
    return $out
}
