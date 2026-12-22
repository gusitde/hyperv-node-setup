# Task 13.7, what a Dell switch with SmartFabric OS10 wrote, turned into what can be judged. The running
# configuration of OS10 is a list of blocks: a line that starts at the left edge names the block ("interface
# ethernet1/1/5", "policy-map type queuing NAME"), and the lines below it, moved in by spaces, are its settings.
# The blocks are found by their own first line wherever they stand in the text, so what the terminal shows around
# them (the name of the switch, the command as it was typed) does not matter. Only what the switch wrote is taken:
# a block that is not in the text is not there for the wizard, and nothing is guessed in its place. The forms
# read here are the ones of Dell's OS10 User Guide (the example "Configure RoCE on the switch").

# The blocks of a text whose first line starts with $Start (a regular expression, at the left edge): each as
# @{ Head; Lines }, Lines being its settings without the spaces before them. A line with an exclamation mark alone
# only parts blocks and is no setting.
function Get-SwitchBlocks {
    param([string]$Text, [string]$Start)
    $blocks = @()
    $now = $null
    foreach ($line in @(Get-SwitchTextLines -Text $Text)) {
        if ($line -match "^(?:$Start)") { $now = @{ Head = $line.Trim(); Lines = @() }; $blocks += $now; continue }
        if ($line -notmatch '^\s+\S') { $now = $null; continue }
        if ($now -and $line.Trim() -ne '!') { $now.Lines += $line.Trim() }
    }
    return $blocks
}

# A list of numbers as a switch writes it ("711-712,720") as the numbers themselves.
function ConvertFrom-SwitchList {
    param([string]$Text)
    $all = @()
    foreach ($part in @("$Text" -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })) {
        if ($part -match '\A(\d+)-(\d+)\z') { $all += @([int]$Matches[1]..[int]$Matches[2]) }
        elseif ($part -match '\A\d+\z') { $all += [int]$part }
    }
    return @($all | Sort-Object -Unique)
}

# The name of a port as the running configuration writes it, from the name that the switch says by LLDP: both are
# "ethernet1/1/5" on OS10, and a name with a space after the word is taken too.
function Get-SwitchPortName {
    param([string]$Port)
    return ("$Port".Trim().ToLowerInvariant() -replace '\Aethernet\s+', 'ethernet')
}

# The value after the words of a setting in the lines of a block, or '' when no line starts with them.
function Get-SwitchValue {
    param([string[]]$Lines, [string]$Words)
    $line = @($Lines | Where-Object { "$_" -like "$Words *" } | Select-Object -First 1)
    if ($line.Count -eq 0) { return '' }
    return "$($line[0])".Substring($Words.Length).Trim()
}

# One port from its block: @{ Read; Lines; Mode; Allowed; Access; Mtu; Pfc; NetworkQos; Queuing; Ets; QosMap; Trust;
# Edge; Channel }. Channel is the number of the port channel that the port is a member of. Read is $false when the
# text holds no block of the port: nothing is then known of it. A setting that the block does not hold is '' (or
# $false, or no number): the switch writes only what differs from its own defaults.
function ConvertFrom-SwitchPort {
    param([string]$Text, [string]$Port)
    $name = Get-SwitchPortName -Port $Port
    $ports = @(Get-SwitchBlocks -Text $Text -Start 'interface\s+ethernet')
    $block = @($ports | Where-Object { (Get-SwitchPortName -Port ($_.Head -replace '\Ainterface\s+', '')) -eq $name })
    if ($block.Count -eq 0) { return @{ Read = $false; Port = $name; Lines = @() } }
    $lines = @($block[-1].Lines)
    return @{ Read = $true; Port = $name; Lines = $lines; Mode = (Get-SwitchValue -Lines $lines -Words 'switchport mode')
        Allowed = @(ConvertFrom-SwitchList -Text (Get-SwitchValue -Lines $lines -Words 'switchport trunk allowed vlan'))
        Access = (Get-SwitchValue -Lines $lines -Words 'switchport access vlan'); Mtu = (Get-SwitchValue -Lines $lines -Words 'mtu')
        Pfc = ($lines -contains 'priority-flow-control mode on'); Ets = ($lines -contains 'ets mode on')
        NetworkQos = (Get-SwitchValue -Lines $lines -Words 'service-policy input type network-qos')
        Queuing = (Get-SwitchValue -Lines $lines -Words 'service-policy output type queuing')
        QosMap = (Get-SwitchValue -Lines $lines -Words 'qos-map traffic-class'); Trust = (Get-SwitchValue -Lines $lines -Words 'trust-map dot1p')
        Edge = ($lines -contains 'spanning-tree port type edge'); Channel = @((Get-SwitchValue -Lines $lines -Words 'channel-group') -split '\s+')[0] }
}

# The VLANs that the switch has, from its table of VLANs ("show vlan"): each row of the table starts with the number
# of a VLAN and its state. $null when the text holds no such table: the VLANs are then not read.
function ConvertFrom-SwitchVlans {
    param([string]$Text)
    $lines = @(Get-SwitchTextLines -Text $Text)
    if (@($lines | Where-Object { $_ -match '^\s*NUM\s+Status\b' }).Count -eq 0) { return $null }
    return , @($lines | ForEach-Object { if ($_ -match '^[*@MRPCI\s]*\s(\d+)\s+(Active|Inactive)\b') { [int]$Matches[1] } } | Sort-Object -Unique)
}

# The classes of a policy block: the name of each class with its settings, as @{ Name; Lines }. In a policy the
# classes follow one another, each under a line "class NAME".
function Get-SwitchPolicyClasses {
    param($Block)
    $classes = @()
    $now = $null
    foreach ($line in @($Block.Lines)) {
        if ($line -match '\Aclass\s+(\S+)') { $now = @{ Name = $Matches[1]; Lines = @() }; $classes += $now; continue }
        if ($now) { $now.Lines += $line }
    }
    return $classes
}

# The name that stands at the end of the first line of a block ("policy-map type queuing NAME").
function Get-SwitchBlockName {
    param($Block)
    return ("$($Block.Head)" -split '\s+')[-1]
}

# The priorities that a policy of the kind network-qos pauses.
function Get-SwitchPaused {
    param($Block)
    $classes = @(Get-SwitchPolicyClasses -Block $Block | Where-Object { $_.Lines -contains 'pause' })
    return @($classes | ForEach-Object { ConvertFrom-SwitchList -Text (Get-SwitchValue -Lines $_.Lines -Words 'pfc-cos') } | Sort-Object -Unique)
}

# The classes of a policy of the kind queuing, each with its share and the profile that marks congestion.
function Get-SwitchShareClasses {
    param($Block)
    foreach ($class in @(Get-SwitchPolicyClasses -Block $Block)) {
        $percent = Get-SwitchValue -Lines $class.Lines -Words 'bandwidth percent'
        @{ Class = $class.Name; Percent = $percent; Profile = (Get-SwitchValue -Lines $class.Lines -Words 'random-detect') }
    }
}

# The settings of the switch as a whole that the storage needs, from its blocks: @{ Pfc; Queues; Shares; Ecn; Maps;
# Trust; Ets }. Pfc: the policies of the kind network-qos, by name, each with the priorities it pauses. Queues: the
# classes of the kind queuing, by name, each with its queue. Shares: the policies of the kind queuing, by name, each
# with the share and the congestion profile of each of its classes. Ecn: the profiles that mark congestion. Maps:
# the maps from traffic class to queue, by name. Trust and Ets: what the block "system qos" sets for every port.
function ConvertFrom-SwitchQos {
    param([string]$Text)
    $qos = @{ Pfc = @{}; Queues = @{}; Shares = @{}; Ecn = @(); Maps = @{}; Trust = ''; Ets = $false }
    foreach ($b in @(Get-SwitchBlocks -Text $Text -Start 'policy-map\s+type\s+network-qos')) {
        $qos.Pfc[(Get-SwitchBlockName -Block $b)] = @(Get-SwitchPaused -Block $b)
    }
    foreach ($b in @(Get-SwitchBlocks -Text $Text -Start 'class-map\s+type\s+queuing')) {
        $qos.Queues[(Get-SwitchBlockName -Block $b)] = (Get-SwitchValue -Lines $b.Lines -Words 'match queue')
    }
    foreach ($b in @(Get-SwitchBlocks -Text $Text -Start 'policy-map\s+type\s+queuing')) {
        $qos.Shares[(Get-SwitchBlockName -Block $b)] = @(Get-SwitchShareClasses -Block $b)
    }
    $marking = @(Get-SwitchBlocks -Text $Text -Start 'wred\s+\S' | Where-Object { $_.Lines -contains 'random-detect ecn' })
    $qos.Ecn = @($marking | ForEach-Object { Get-SwitchBlockName -Block $_ })
    foreach ($b in @(Get-SwitchBlocks -Text $Text -Start 'qos-map\s+traffic-class')) { $qos.Maps[(Get-SwitchBlockName -Block $b)] = @($b.Lines) }
    $system = @(Get-SwitchBlocks -Text $Text -Start 'system\s+qos')
    if ($system.Count -eq 0) { return $qos }
    $qos.Trust = (Get-SwitchValue -Lines $system[-1].Lines -Words 'trust-map dot1p')
    $qos.Ets = ($system[-1].Lines -contains 'ets mode on')
    return $qos
}

# The queue of a priority by a map from traffic class to queue: the line "queue N qos-group LIST" whose list holds
# the priority. A switch that trusts the priority of a frame (dot1p) gives priorities 3 and 7 the traffic class of
# the same number, by its own default map. '' when the map names no queue for it.
function Get-SwitchQueue {
    param([string[]]$Map, [int]$Priority)
    foreach ($line in @($Map)) {
        if ($line -match '\Aqueue\s+(\d+)\s+qos-group\s+(\S+)' -and @(ConvertFrom-SwitchList -Text $Matches[2]) -contains $Priority) { return "$($Matches[1])" }
    }
    return ''
}
