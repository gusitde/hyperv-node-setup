# The stand-in for task 13.7 of chapter 2: two Dell switches with SmartFabric OS10, as far as the task reads and
# sets them. Each has a name, an address, the lines of its ports, its VLANs, and the text of its policies and maps
# (the settings of the switch as a whole). The seam of the task (Invoke-ChapterTwoSwitchSession) answers from this
# world. WRITTEN FROM DELL'S DOCUMENTATION, NOT CAPTURED FROM A SWITCH: a show command gets the text in the form of
# the OS10 User Guide (its example "Configure RoCE on the switch"); the names of the policies are made up. Lines
# typed after "configure terminal" change the world as that guide says OS10 takes them, and every typed line is
# noted in HVSwitches.Typed, so that a test counts what was sent. No test starts ssh. Fictional names only. ASCII.

# The wizard's own functions of the task whose verb is one that the list of S-C2DRY-8 looks for.
$global:HVSwitchOwn = @('Invoke-ChapterTwoSwitchSession', 'Set-SwitchRead', 'New-SwitchJudgement', 'New-SwitchTarget', 'Invoke-SwitchPortsStep',
    'Invoke-SwitchOffer', 'Update-SwitchRows')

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

# One switch of the world: its port as a new switch has it (an access port in VLAN 1), VLAN 1 alone.
function global:New-HVSwitchUnit {
    param([string]$Name, [string]$Address, [string]$Port)
    $says = "Dell SmartFabric OS10 Enterprise`nOS Version: 10.5.6.1`nSystem Type: S5248F-ON"
    return @{ Name = $Name; Address = $Address; Says = $says; Vlans = @(1); Qos = @($global:HVSwitchQos)
        Ports = @{ $Port = @('no shutdown', 'switchport access vlan 1') } }
}

# Sets the world up afresh: tor-a with the port of NIC1, tor-b with the port of NIC2, nothing set for storage yet.
# Refuse: a typed line that the switch refuses with its percent sign. Drop: a typed line that the switch takes and
# does not keep. Moved: a port of the server that hears another switch port from its second read on.
function global:Set-HVSwitches {
    $global:HVSwitches = @{ Typed = [System.Collections.Generic.List[string]]::new(); Refuse = ''; Drop = ''; Moved = ''; Reads = 0
        Units = [ordered]@{ 'tor-a' = (New-HVSwitchUnit -Name 'tor-a' -Address '10.10.50.251' -Port 'ethernet1/1/5')
            'tor-b' = (New-HVSwitchUnit -Name 'tor-b' -Address '10.10.50.252' -Port 'ethernet1/1/3') } }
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

# The blocks of the settings of the switch as a whole whose first line starts with a word.
function global:Get-HVSwitchSection {
    param($Unit, [string]$Start)
    $out = @(); $take = $false
    foreach ($line in @($Unit.Qos)) {
        if ($line -notmatch '^\s') { $take = $line.StartsWith($Start) }
        if ($take) { $out += $line }
    }
    return $out
}

# What the switch writes for a show command, in the form of Dell's guide.
function global:Get-HVSwitchShow {
    param($Unit, [string]$Line)
    $what = ($Line -replace '\s*\|\s*no-more\s*\z', '')
    if ($what -match '\Ashow running-configuration interface ethernet (\S+)\z') {
        $port = "ethernet$($Matches[1])"
        if (-not $Unit.Ports.ContainsKey($port)) { return @('% Error: Invalid interface.') }
        return @('!', "interface $port") + @($Unit.Ports[$port] | ForEach-Object { " $_" })
    }
    if ($what -eq 'show vlan') {
        return @('Q: A - Access (Untagged), T - Tagged', '    NUM    Status    Description                     Q Ports') +
            @($Unit.Vlans | Sort-Object | ForEach-Object { "    {0,-6} Active" -f $_ })
    }
    $kinds = @{ 'class-map' = 'class-map'; 'policy-map' = 'policy-map'; 'qos-map' = 'qos-map'; 'system-qos' = 'system qos'; 'wred' = 'wred' }
    $kind = $what -replace '\Ashow running-configuration ', ''
    if ($what -like 'show running-configuration *' -and $kinds.ContainsKey($kind)) { return @(Get-HVSwitchSection -Unit $Unit -Start $kinds[$kind]) }
    return @('% Error: Unrecognized command.')
}

# One line of a port, typed in the configuration mode: taken as OS10 takes it. A line that sets one value takes
# the place of the line that set it before; "no" in front takes a line away; the allowed VLANs are a list.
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

# One typed line in the configuration mode. Returns what the switch writes for it (nothing, or a refusal).
function global:Set-HVSwitchLine {
    param($Unit, $State, [string]$Line)
    $w = $global:HVSwitches
    if ($w.Refuse -and $Line -eq $w.Refuse) { return @('% Error: Unrecognized command.') }
    if ($Line -match '\Ano interface vlan (\d+)\z') { $gone = [int]$Matches[1]; $Unit.Vlans = @($Unit.Vlans | Where-Object { $_ -ne $gone }); return @() }
    if ($Line -match '\Ainterface vlan (\d+)\z') { $Unit.Vlans = @($Unit.Vlans + [int]$Matches[1] | Sort-Object -Unique); $State.Port = 'vlan'; return @() }
    if ($Line -match '\Ainterface ethernet (\S+)\z') { $State.Port = "ethernet$($Matches[1])"; return @() }
    if ($Line -eq 'exit') { $State.Port = ''; return @() }
    if ($State.Port -and $State.Port -ne 'vlan' -and $Line -ne $w.Drop) { Set-HVSwitchPortLine -Unit $Unit -Port $State.Port -Line $Line; return @() }
    if ($State.Port) { return @() }
    return @('% Error: Unrecognized command.')
}

# The seam answered from the world: the first contact gives what the switch says of itself; typed lines are shown
# as a terminal shows them, with the name of the switch before them, and answered one after the other.
function global:Invoke-HVSwitchSession {
    param([string]$Address, [string]$User, [string]$Command, [string[]]$Lines)
    $w = $global:HVSwitches
    $unit = @($w.Units.Values | Where-Object { $_.Address -eq $Address })[0]
    if (-not $unit) { return @{ Exit = 255; Text = '' } }
    if ($Command) { $w.Typed.Add("$($unit.Name): $Command"); return @{ Exit = 0; Text = $unit.Says } }
    $out = @(); $state = @{ Mode = ''; Port = '' }
    foreach ($line in @($Lines)) {
        $w.Typed.Add("$($unit.Name): $line")
        $out += "$($unit.Name)$($state.Mode)# $line"
        if ($line -eq 'configure terminal') { $state.Mode = '(config)'; continue }
        if ($line -eq 'end') { $state.Mode = ''; $state.Port = ''; continue }
        if ($state.Mode) { $out += @(Set-HVSwitchLine -Unit $unit -State $state -Line $line); continue }
        if ($line -like 'show *') { $out += @(Get-HVSwitchShow -Unit $unit -Line $line) }
    }
    return @{ Exit = 0; Text = ($out -join "`n") }
}

# What a storage port of the server hears by LLDP from its switch port, from the world as it is now: the frame size
# (1532 until one is set), the VLANs that the port allows, priority flow control and the shares once the port has
# its policies, and what the switch says it is.
function global:Get-HVSwitchHeard {
    param([string]$Name, [string]$Port)
    $unit = $global:HVSwitches.Units[$Name]
    $lines = @($unit.Ports[$Port])
    $mtu = [int](@($lines | Where-Object { $_ -like 'mtu *' } | ForEach-Object { ($_ -split ' ')[1] }) + @(1532))[0]
    $trunk = @($lines | Where-Object { $_ -like 'switchport trunk allowed vlan *' })
    $allowed = @($trunk | ForEach-Object { ($_ -split '\s+')[-1] -split ',' } | ForEach-Object { [int]$_ })
    $about = ($unit.Says -replace "`n", ' ') -replace 'OS Version', 'Version'
    $heard = @{ Name = $Name; Port = $Port; FrameSize = $mtu; Vlan = 1; Vlans = $allowed; About = $about }
    if ($lines -contains 'priority-flow-control mode on' -and $lines -contains 'service-policy input type network-qos pfc') { $heard.PfcBits = 8 }
    if ($lines -contains 'service-policy output type queuing ets') { $heard.Shares = @(10, 10, 10, 50, 10, 5, 4, 1) }
    return (New-HVHeardSwitch @heard)
}

# The ports of the server as the world has them now: NIC1 hears tor-a and NIC2 hears tor-b on their storage ports,
# and one 1 Gb port hears a switch that is no part of the task. From its second read on, a port named in Moved
# hears another port of its switch.
function global:Sync-HVSwitchCables {
    param([string]$Server)
    $w = $global:HVSwitches
    $w.Reads++
    $where = [ordered]@{ NIC1 = @('tor-a', 'ethernet1/1/5'); NIC2 = @('tor-b', 'ethernet1/1/3') }
    $ports = @()
    foreach ($nic in $where.Keys) {
        $parts = Get-HVSwitchHeard -Name $where[$nic][0] -Port $where[$nic][1]
        if ($w.Moved -eq $nic -and $w.Reads -gt 1) { $parts = New-HVHeardSwitch -Name $where[$nic][0] -Port 'ethernet1/1/40' }
        $ports += New-HVCablePort -Name $nic -Parts $parts
    }
    $ports += New-HVCablePort -Name 'SLOT 1 Port 1' -Speed '1 Gbps' -Parts (New-HVHeardSwitch -Port 'port7')
    $global:HVCables[$Server].Ports = $ports
}

# The mocks: the seam answers from the world, the OpenSSH client counts as there, and every read of LLDP gives what
# the ports hear from the world as it is at that moment.
function global:Install-HVSwitchMocks {
    Mock Get-ChapterTwoSwitchClient { 'C:\Windows\System32\OpenSSH\ssh.exe' }
    Mock Invoke-ChapterTwoSwitchSession { Invoke-HVSwitchSession -Address $Address -User $User -Command $Command -Lines $Lines }
    Mock Get-ChapterTwoPortNeighbours { $global:HVCables.Asked.Add("$Server"); Sync-HVSwitchCables -Server $Server; return $global:HVCables[$Server] }
}
