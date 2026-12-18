# What a port heard by LLDP, turned into what can be read and judged. An LLDP message is a list of parts; each
# part has a type, and the parts of type 127 carry the mark of who defined them (Oui) with a number (Sub).
# Read here: who the device is (its chassis id and its name), on which of its ports the cable ends (its port id),
# and what a switch says about the settings that RDMA needs: the frame size (IEEE 802.3, Oui 00-12-0F, number 4),
# the VLAN of the port (IEEE 802.1, Oui 00-80-C2, number 1), the VLANs it names (number 3, one part each), priority
# flow control (number 11) and the sharing of bandwidth (number 9). A part that the device did not send is not
# there: nothing is guessed in its place.

# Bytes as text when every byte is a printable sign, else as pairs of hex digits with a dash between them.
function ConvertTo-CablesText {
    param([int[]]$Bytes)
    if ($Bytes.Count -eq 0) { return '' }
    if (@($Bytes | Where-Object { $_ -lt 32 -or $_ -gt 126 }).Count -eq 0) { return (-join @($Bytes | ForEach-Object { [char]$_ })) }
    return (@($Bytes | ForEach-Object { '{0:X2}' -f $_ }) -join '-')
}

# An id of LLDP (the chassis id, the port id) as text: its first byte says of which kind it is, the rest is the id.
# $MacKind: the kind that is a hardware address (4 for a chassis id, 3 for a port id). Such an id is always shown
# as pairs of hex digits, also when its bytes happen to be printable signs: it is compared with the addresses of
# a server's ports.
function ConvertTo-CablesId {
    param([int[]]$Data, [int]$MacKind)
    if ($Data.Count -lt 2) { return '' }
    $rest = @($Data | Select-Object -Skip 1)
    if ($Data[0] -eq $MacKind) { return (@($rest | ForEach-Object { '{0:X2}' -f $_ }) -join '-') }
    return (ConvertTo-CablesText -Bytes $rest)
}

# The first part of a kind, or $null: by its type, and for type 127 by its Oui and number.
function Get-CablesPart {
    param([object[]]$Parts, [int]$Type, [string]$Oui = '', [int]$Sub = 0)
    $fit = @($Parts | Where-Object { [int]$_.Type -eq $Type -and ($Type -ne 127 -or ("$($_.Oui)" -eq $Oui -and [int]$_.Sub -eq $Sub)) })
    if ($fit.Count -eq 0) { return $null }
    return $fit[0]
}

# The bytes of a part, or none when the part is not there: a part that was not sent must not read as a zero.
function Get-CablesBytes {
    param($Part)
    if (-not $Part) { return , [int[]]@() }
    return , [int[]]@($Part.Data)
}

# True when the device says of itself that it is a bridge (a switch) or a router: the part of type 7 holds one bit
# per kind of device (4 a bridge, 16 a router), for what it can be and for what it is. A computer says neither.
function Test-CablesIsSwitch {
    param($Part)
    $data = Get-CablesBytes -Part $Part
    if ($data.Count -lt 4) { return $false }
    return ((($data[1] -bor $data[3]) -band 20) -ne 0)
}

# A number that a part holds in its first two bytes, or 0 when the part is not there or too short.
function Get-CablesNumber {
    param($Part)
    if (-not $Part -or @($Part.Data).Count -lt 2) { return 0 }
    return (256 * [int]$Part.Data[0] + [int]$Part.Data[1])
}

# The priorities for which a switch says priority flow control is on: the second byte of that part holds one bit
# per priority. $null when the switch sent no such part; an empty list when it sent the part and names no priority
# (the comma keeps an empty list a list: PowerShell would hand it on as nothing).
function Get-CablesPfc {
    param($Part)
    if (-not $Part -or @($Part.Data).Count -lt 2) { return $null }
    return , @(0..7 | Where-Object { ([int]$Part.Data[1] -band (1 -shl $_)) -ne 0 })
}

# The VLANs that a switch names on a port: one part of IEEE 802.1, number 3, for each, with the VLAN in its first
# two bytes. None when the switch names none.
function Get-CablesVlans {
    param([object[]]$Parts)
    $named = @($Parts | Where-Object { [int]$_.Type -eq 127 -and "$($_.Oui)" -eq '00-80-C2' -and [int]$_.Sub -eq 3 })
    return @($named | ForEach-Object { Get-CablesNumber -Part $_ } | Where-Object { $_ -gt 0 } | Sort-Object -Unique)
}

# The share of a port, in percent, that a switch says each priority gets (IEEE 802.1Qaz, the part with number 9):
# after one byte of marks come four bytes that give each priority its class, two priorities to a byte, and eight
# bytes with the share of each class; then eight bytes that say how each class is served (0: strictly first, with
# no share of its own; 2: by its share; anything else: in another way). Returns the share by priority (0 to 7), and
# with it: under 'Classes' the class of each priority (priorities of one class have one share between them), under
# 'Strict' the priorities that are served strictly first, under 'Other' those served in another way. $null when
# the switch sent no such part or one that is too short to hold all three tables (21 bytes): shares that were not
# read whole, with how each class is served, are never taken as said.
function Get-CablesShares {
    param($Part)
    $data = Get-CablesBytes -Part $Part
    if ($data.Count -lt 21) { return $null }
    $shares = @{ Strict = @(); Other = @(); Classes = @{} }
    foreach ($priority in 0..7) {
        $byte = [int]$data[1 + [int][math]::Floor($priority / 2)]
        $class = ($byte -band 15)
        if ($priority % 2 -eq 0) { $class = (($byte -shr 4) -band 15) }
        $shares[$priority] = 0
        $shares.Classes[$priority] = $class
        if ($class -gt 7) { continue }
        $shares[$priority] = [int]$data[5 + $class]
        $how = [int]$data[13 + $class]
        if ($how -eq 0) { $shares.Strict += $priority }
        if ($how -ne 0 -and $how -ne 2) { $shares.Other += $priority }
    }
    return $shares
}

# What one port heard: @{ Port; Speed; Heard; Device; DevicePort; Chassis; System; About; IsSwitch; FrameSize; Vlan;
# Vlans; Pfc; Ets; Shares }. Device is the name the device gives itself, or its chassis id when it gives no name (a
# server names itself in its chassis id only). FrameSize and Vlan are 0, Vlans is empty, and Pfc and Shares are
# $null, when the device did not say them.
function ConvertTo-CablesNeighbour {
    param($Port)
    $parts = @($Port.Parts | Where-Object { $_ })
    $chassis = ConvertTo-CablesId -Data (Get-CablesBytes -Part (Get-CablesPart -Parts $parts -Type 1)) -MacKind 4
    $system = ConvertTo-CablesText -Bytes (Get-CablesBytes -Part (Get-CablesPart -Parts $parts -Type 5))
    $device = $system
    if (-not $device) { $device = $chassis }
    return @{ Port = "$($Port.Name)"; Speed = "$($Port.Speed)"; Heard = ($parts.Count -gt 0); Device = $device; Chassis = $chassis; System = $system
        DevicePort = (ConvertTo-CablesId -Data (Get-CablesBytes -Part (Get-CablesPart -Parts $parts -Type 2)) -MacKind 3)
        About = (ConvertTo-CablesText -Bytes (Get-CablesBytes -Part (Get-CablesPart -Parts $parts -Type 6)))
        IsSwitch = (Test-CablesIsSwitch -Part (Get-CablesPart -Parts $parts -Type 7))
        FrameSize = (Get-CablesNumber -Part (Get-CablesPart -Parts $parts -Type 127 -Oui '00-12-0F' -Sub 4))
        Vlan = (Get-CablesNumber -Part (Get-CablesPart -Parts $parts -Type 127 -Oui '00-80-C2' -Sub 1))
        Pfc = (Get-CablesPfc -Part (Get-CablesPart -Parts $parts -Type 127 -Oui '00-80-C2' -Sub 11)); Vlans = @(Get-CablesVlans -Parts $parts)
        Ets = [bool](Get-CablesPart -Parts $parts -Type 127 -Oui '00-80-C2' -Sub 9)
        Shares = (Get-CablesShares -Part (Get-CablesPart -Parts $parts -Type 127 -Oui '00-80-C2' -Sub 9)) }
}

# The server of a list that a port hears, by its name of today, or '' when it hears none of them. A server is known
# by the hardware address of the port at the other end ($Ports: address to name of the server), or by its name in
# what the device says of itself. The address comes first: a network adapter may speak LLDP by itself, with a name
# of its own and no word of the computer it sits in, and then only the address of the port tells whose it is.
function Get-CablesServer {
    param($Neighbour, [string[]]$Names = @(), [hashtable]$Ports = @{})
    $byPort = @($Neighbour.DevicePort, $Neighbour.Chassis | Where-Object { $_ -and $Ports.ContainsKey("$_") })
    if ($byPort.Count -gt 0) { return "$($Ports["$($byPort[0])"])" }
    $said = @($Neighbour.Chassis, $Neighbour.System | Where-Object { $_ } | ForEach-Object { ("$_" -split '\.')[0] })
    $byName = @($Names | Where-Object { $_ -and $said -contains ("$_" -split '\.')[0] })
    if ($byName.Count -gt 0) { return "$($byName[0])" }
    return ''
}

# A text cut to a length that fits a line of the console, with three dots where it was cut.
function Get-CablesShort {
    param([string]$Text, [int]$Max = 36)
    if ($Text.Length -le $Max) { return $Text }
    return ($Text.Substring(0, $Max - 3) + '...')
}

# The rows that the task shows: one per port, with what it hears and what the device says. A device that said
# nothing of a setting gets no word of it: "nothing said" is asked of the value itself, because a list made of
# nothing counts as one thing.
function Get-CablesRows {
    param([object[]]$Neighbours)
    return @($Neighbours | ForEach-Object {
            $says = @()
            if ($_.FrameSize -gt 0) { $says += "frame size $($_.FrameSize)" }
            if ($_.Vlan -gt 0) { $says += "VLAN $($_.Vlan)" }
            $pfc = $null -ne $_.Pfc
            if ($pfc -and @($_.Pfc).Count -eq 0) { $says += 'PFC on no priority' }
            if ($pfc -and @($_.Pfc).Count -gt 0) { $says += "PFC on priority $(@($_.Pfc) -join ', ')" }
            if ($_.Ets) { $says += 'ETS' }
            $hears = 'nothing'
            if ($_.Heard) { $hears = "$(Get-CablesShort -Text $_.Device), its port $($_.DevicePort)" }
            [pscustomobject]@{ Port = $_.Port; Speed = $_.Speed; Hears = $hears; 'It says' = ($says -join '; ') }
        })
}
