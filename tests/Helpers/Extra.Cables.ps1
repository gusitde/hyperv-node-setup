# The stand-in for task 13.5 of chapter 2: what the network ports of a server hear by LLDP, in the shape in which
# Windows holds it (read on real servers: a server at the other end of a cable names itself by its computer name
# and its port by a MAC address; a switch names itself, and its port by a name). No test reaches a real server: the
# function that switches LLDP on, reads and switches it off again is replaced. Fictional names only. ASCII only.

# One part of an LLDP message: its type, for type 127 who defined it (Oui) and its number, and its bytes.
function global:New-HVLldpPart {
    param([int]$Type, [int[]]$Data, [string]$Oui = '00', [int]$Sub = 0)
    return @{ Type = $Type; Oui = $Oui; Sub = $Sub; Data = [int[]]$Data }
}

# The bytes of a text.
function global:Get-HVBytes {
    param([string]$Text)
    return [int[]]@([System.Text.Encoding]::ASCII.GetBytes($Text))
}

# What a port hears from a server at the other end of its cable, when the Windows there speaks LLDP: its computer
# name as the chassis id (kind 7), the MAC address of its port as the port id (kind 3). $Number: which server it
# is (1 or 2): the address of its port holds it.
function global:New-HVHeardServer {
    param([string]$Name, [int]$Last, [int]$Number = 1)
    return @((New-HVLldpPart -Type 1 -Data (@(7) + (Get-HVBytes $Name))), (New-HVLldpPart -Type 2 -Data @(3, 2, 0, 0, 0, $Number, $Last)),
        (New-HVLldpPart -Type 3 -Data @(0, 121)))
}

# What a port hears from a server whose Windows is silent: its network adapter speaks LLDP by itself, with a name of
# its own and no word of the computer. Only the MAC address of the port (the port id) tells whose it is.
function global:New-HVHeardAdapter {
    param([int]$Last, [int]$Number = 1)
    return @((New-HVLldpPart -Type 1 -Data @(4, 2, 0, 0, 0, $Number, $Last)), (New-HVLldpPart -Type 2 -Data @(3, 2, 0, 0, 0, $Number, $Last)),
        (New-HVLldpPart -Type 5 -Data (Get-HVBytes 'Example 25Gb Adapter fw_version:1.2.3')))
}

# What a port hears from a switch: a MAC address as the chassis id (kind 4), the name of its port (kind 5), its
# name, what it is, and that it is a bridge and a router (the part of type 7, which a computer does not send); and,
# when the switch says them, its frame size, the VLAN of the port and its PFC priorities. $Vlans: the VLANs it names,
# one part each. $Shares: the share of each priority, 0 to 7, in percent: the part then gives each priority a class
# of its own. $About: what the switch says it is, in place of the made-up text. $Chassis: the six numbers of its own
# address, by which switches are told apart.
function global:New-HVHeardSwitch {
    param([string]$Name = 'SW-A', [string]$Port = 'port7', [int]$FrameSize = 0, [int]$Vlan = 0, [int]$PfcBits = -1, [switch]$Ets,
        [int[]]$Vlans = @(), [int[]]$Shares = @(), [string]$About = '', [int[]]$Chassis = @(2, 0, 0, 0, 9, 1))
    if (-not $About) { $About = "$Name example switch" }
    $parts = @((New-HVLldpPart -Type 1 -Data (@(4) + $Chassis)), (New-HVLldpPart -Type 2 -Data (@(5) + (Get-HVBytes $Port))),
        (New-HVLldpPart -Type 5 -Data (Get-HVBytes $Name)), (New-HVLldpPart -Type 6 -Data (Get-HVBytes $About)),
        (New-HVLldpPart -Type 7 -Data @(0, 20, 0, 16)))
    if ($FrameSize -gt 0) { $parts += (New-HVLldpPart -Type 127 -Oui '00-12-0F' -Sub 4 -Data @([int][math]::Floor($FrameSize / 256), ($FrameSize % 256))) }
    if ($Vlan -gt 0) { $parts += (New-HVLldpPart -Type 127 -Oui '00-80-C2' -Sub 1 -Data @([int][math]::Floor($Vlan / 256), ($Vlan % 256))) }
    if ($PfcBits -ge 0) { $parts += (New-HVLldpPart -Type 127 -Oui '00-80-C2' -Sub 11 -Data @(8, $PfcBits)) }
    if ($Ets -and $Shares.Count -ne 8) { $parts += (New-HVLldpPart -Type 127 -Oui '00-80-C2' -Sub 9 -Data @(0, 0, 0, 0)) }
    if ($Shares.Count -eq 8) { $parts += (New-HVLldpPart -Type 127 -Oui '00-80-C2' -Sub 9 -Data (@(0, 1, 35, 69, 103) + $Shares + @(2, 2, 2, 2, 2, 2, 2, 2))) }
    foreach ($v in $Vlans) {
        $named = @([int][math]::Floor($v / 256), ($v % 256), 4) + (Get-HVBytes ('V{0:d3}' -f ($v % 1000)))
        $parts += (New-HVLldpPart -Type 127 -Oui '00-80-C2' -Sub 3 -Data $named)
    }
    return $parts
}

# One port with what it hears.
function global:New-HVCablePort {
    param([string]$Name, [object[]]$Parts = @(), [string]$Speed = '25 Gbps')
    return @{ Name = $Name; Description = 'Example Adapter'; Speed = $Speed; Parts = @($Parts) }
}

# The world: OLD-N1 and OLD-N2 hear each other on their two 25 Gb ports (storage on cables between the servers)
# and a switch on their two 1 Gb ports. On the first of the two cables the Windows of the other server speaks, on
# the second its network adapter speaks by itself. Each server has the hardware addresses 02-00-00-00-0n-90 and
# 02-00-00-00-0n-91 on those two ports. LLDP is off again after every read, until a test says otherwise.
function global:Set-HVCables {
    $global:HVCables = @{ Asked = [System.Collections.Generic.List[string]]::new() }
    foreach ($n in 1, 2) {
        $other = 3 - $n
        $ports = @((New-HVCablePort -Name 'NIC1' -Parts (New-HVHeardServer -Name "OLD-N$other" -Number $other -Last 144)),
            (New-HVCablePort -Name 'NIC2' -Parts (New-HVHeardAdapter -Number $other -Last 145)),
            (New-HVCablePort -Name 'SLOT 1 Port 1' -Speed '1 Gbps' -Parts (New-HVHeardSwitch -Port "port$(6 + $n)")),
            (New-HVCablePort -Name 'SLOT 1 Port 2' -Speed '1 Gbps' -Parts (New-HVHeardSwitch -Port "port$(8 + $n)")))
        $addresses = @("02-00-00-00-0$n-90", "02-00-00-00-0$n-91", "02-00-00-00-0$n-A0", "02-00-00-00-0$n-A1")
        $global:HVCables["OLD-N$n"] = @{ Feature = $true; Ports = $ports; LeftOn = @(); Addresses = $addresses }
    }
}

# The mocks: the whole read answers from the world; the three functions that would reach a server throw.
function global:Install-HVCablesMocks {
    Mock Enable-ChapterTwoPortAgents { throw "test guard: a test tried to switch LLDP on at $Server" }
    Mock Get-ChapterTwoPortMessages { throw "test guard: a test tried to read LLDP at $Server" }
    Mock Disable-ChapterTwoPortAgents { throw "test guard: a test tried to switch LLDP off at $Server" }
    Mock Get-ChapterTwoPortAddresses {
        if (-not $global:HVCables.ContainsKey($Server)) { throw "Connecting to remote server $Server failed: WinRM cannot complete the operation." }
        return @($global:HVCables[$Server].Addresses)
    }
    Mock Get-ChapterTwoPortNeighbours {
        $global:HVCables.Asked.Add("$Server")
        if (-not $global:HVCables.ContainsKey($Server)) { throw "Connecting to remote server $Server failed: WinRM cannot complete the operation." }
        return $global:HVCables[$Server]
    }
}
