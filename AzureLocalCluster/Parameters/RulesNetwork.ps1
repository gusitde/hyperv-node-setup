# The rules of the addresses that task 9.2 asks: the management network of the new cluster (its gateway, its size,
# its DNS servers), the address of each server and of its iDRAC, the six addresses in a row for the cluster's own
# services, and the VLANs of the storage networks. Each rule answers as the rules in Rules.ps1 do: @{ Value; Doubt }.
# A rule asks no network: whether an address is free is the work of task 9.3. The rules come from Microsoft's pages
# for the deployment of Azure Local (prerequisites, network considerations).

# The ranges that Azure Local keeps for itself: no address of the plan lies in them.
$script:ParameterReserved = @('10.244.0.0/16', '10.96.0.0/24')

# An IPv4 address as a number, and a number as an address: the sums of the six addresses are done on numbers.
function ConvertTo-ParametersNumber {
    param([string]$Address)
    $o = @("$Address".Split('.') | ForEach-Object { [long]$_ })
    return [long]($o[0] * 16777216 + $o[1] * 65536 + $o[2] * 256 + $o[3])
}

function ConvertTo-ParametersAddress {
    param([long]$Number)
    $o = @(16777216, 65536, 256, 1 | ForEach-Object { [long]([math]::Floor($Number / $_) % 256) })
    return ($o -join '.')
}

# Why a text cannot be an address of the plan, or '': it is no IPv4 address, or it lies in a range that Azure Local
# keeps for itself.
function Get-ParametersAddressDoubt {
    param([string]$Address)
    if (-not (Test-Ipv4Text $Address)) { return 'an address is written as four numbers, like 10.10.50.11' }
    foreach ($range in $script:ParameterReserved) {
        if (Test-IpInSubnet -Ip $Address -Cidr $range) { return "it lies in $($range): Azure Local keeps that range for itself" }
    }
    return ''
}

# The management network as this run answered it: @{ Cidr; First; Last } with the first and the last address that a
# machine can have, as numbers. $null while the gateway or the size is not answered.
function Get-ParametersSubnet {
    param($Bag)
    $cidr = ConvertTo-SubnetCidr "$($Bag.Now['network.gateway'])/$($Bag.Now['network.prefix'])"
    if (-not $cidr) { return $null }
    $net = ConvertTo-ParametersNumber ($cidr -split '/')[0]
    $size = [long][math]::Pow(2, 32 - [int]$Bag.Now['network.prefix'])
    return @{ Cidr = $cidr; First = ($net + 1); Last = ($net + $size - 2) }
}

# Why an address is not an address that a machine of the management network can have, or ''.
function Get-ParametersInSubnetDoubt {
    param([string]$Address, $Bag)
    $subnet = Get-ParametersSubnet -Bag $Bag
    $number = ConvertTo-ParametersNumber $Address
    if ($number -lt $subnet.First -or $number -gt $subnet.Last) { return "it is no address of a machine in the management network $($subnet.Cidr)" }
    if ($Address -eq "$($Bag.Now['network.gateway'])") { return 'that is the gateway' }
    if (@("$($Bag.Now['network.dns'])" -split ',') -contains $Address) { return 'that is a DNS server' }
    return ''
}

# The gateway of the management network.
function Get-ParametersGatewayCheck {
    param([string]$Value, $Bag, [int]$Index)
    return (New-ParametersCheck -Value $Value -Doubt (Get-ParametersAddressDoubt -Address $Value))
}

# The size of the management network, as its prefix length: 8 to 29, so that six addresses in a row fit. The gateway
# must be an address of a machine in a network of that size.
function Get-ParametersPrefixCheck {
    param([string]$Value, $Bag, [int]$Index)
    $text = $Value.TrimStart('/')
    if ($text -notmatch '\A\d{1,2}\z' -or [int]$text -lt 8 -or [int]$text -gt 29) {
        return (New-ParametersCheck -Value $Value -Doubt 'the size is a prefix length from 8 to 29: 24 stands for 255.255.255.0')
    }
    $gateway = "$($Bag.Now['network.gateway'])"
    $net = ConvertTo-ParametersNumber ((ConvertTo-SubnetCidr "$gateway/$text") -split '/')[0]
    $at = (ConvertTo-ParametersNumber $gateway) - $net
    $doubt = ''
    if ($at -lt 1 -or $at -gt ([math]::Pow(2, 32 - [int]$text) - 2)) { $doubt = "in a network of that size the gateway $gateway is no address of a machine" }
    return (New-ParametersCheck -Value "$([int]$text)" -Doubt $doubt)
}

# The DNS servers: one to four addresses, with commas or spaces, each one once. They are kept with commas.
function Get-ParametersDnsCheck {
    param([string]$Value, $Bag, [int]$Index)
    $list = @($Value -split '[\s,;]+' | Where-Object { $_ })
    $kept = ($list -join ',')
    if ($list.Count -lt 1 -or $list.Count -gt 4) { return (New-ParametersCheck -Value $kept -Doubt 'one to four DNS servers, with commas between them') }
    foreach ($address in $list) {
        $doubt = Get-ParametersAddressDoubt -Address $address
        if ($doubt) { return (New-ParametersCheck -Value $kept -Doubt "$($address): $doubt") }
    }
    if (@($list | Sort-Object -Unique).Count -ne $list.Count) { return (New-ParametersCheck -Value $kept -Doubt 'a DNS server is named twice') }
    return (New-ParametersCheck -Value $kept)
}

# The time servers: one to five names or addresses, with commas or spaces, each one once. They are kept with commas.
function Get-ParametersTimeCheck {
    param([string]$Value, $Bag, [int]$Index)
    $list = @($Value -split '[\s,;]+' | Where-Object { $_ })
    $kept = ($list -join ',')
    if ($list.Count -lt 1 -or $list.Count -gt 5) { return (New-ParametersCheck -Value $kept -Doubt 'one to five time servers, with commas between them') }
    $bad = @($list | Where-Object { $_ -notmatch '\A[A-Za-z0-9][A-Za-z0-9.\-]*\z' })
    if ($bad.Count -gt 0) { return (New-ParametersCheck -Value $kept -Doubt "$($bad[0]) is no name and no address of a server") }
    if (@($list | Sort-Object -Unique).Count -ne $list.Count) { return (New-ParametersCheck -Value $kept -Doubt 'a time server is named twice') }
    return (New-ParametersCheck -Value $kept)
}

# The address that a server gets in the management network: an address of a machine there, of this server alone.
function Get-ParametersServerAddressCheck {
    param([string]$Value, $Bag, [int]$Index)
    $doubt = Get-ParametersAddressDoubt -Address $Value
    if (-not $doubt) { $doubt = Get-ParametersInSubnetDoubt -Address $Value -Bag $Bag }
    $taken = @(Get-ParametersOtherServers -Bag $Bag -Field 'address' -Index $Index) + @(Get-ParametersIdracAddresses -Bag $Bag -Index 0)
    if (-not $doubt -and $taken -contains $Value) { $doubt = 'another server or an iDRAC of the plan has that address' }
    return (New-ParametersCheck -Value $Value -Doubt $doubt)
}

# The addresses of the iDRACs that this run answered, without their ports. $Index: the server that is left out.
function Get-ParametersIdracAddresses {
    param($Bag, [int]$Index)
    return @(Get-ParametersOtherServers -Bag $Bag -Field 'idrac' -Index $Index | ForEach-Object { ("$_" -split ':')[0] })
}

# The address of the iDRAC of a server, with its port when that is not the one of the factory: of this server alone.
function Get-ParametersIdracCheck {
    param([string]$Value, $Bag, [int]$Index)
    $place = ConvertTo-IdracPlace $Value
    $form = 'the address of an iDRAC is written like 10.10.60.11, or with its port like 10.10.60.11:8443'
    if (-not $place) { return (New-ParametersCheck -Value $Value -Doubt $form) }
    $kept = "$($place.Address)"
    if ([int]$place.Port -ne [int]$script:IdracFactoryPort) { $kept = "$($place.Address):$($place.Port)" }
    $doubt = Get-ParametersAddressDoubt -Address "$($place.Address)"
    $taken = @(Get-ParametersIdracAddresses -Bag $Bag -Index $Index) + @(Get-ParametersOtherServers -Bag $Bag -Field 'address' -Index 0)
    $taken += @("$($Bag.Now['network.gateway'])") + @("$($Bag.Now['network.dns'])" -split ',')
    if (-not $doubt -and $taken -contains "$($place.Address)") { $doubt = 'a server, an iDRAC, the gateway or a DNS server of the plan has that address' }
    return (New-ParametersCheck -Value $kept -Doubt $doubt)
}

# The first of the six addresses in a row for the cluster's own services: all six are addresses of machines in the
# management network, none lies in a range that Azure Local keeps for itself, and none is the gateway, a DNS server,
# or the address of a server or of an iDRAC of the plan. Each of the six is looked at, not the first alone: in a
# wide network a row can start outside a kept range and run into it.
function Get-ParametersPoolCheck {
    param([string]$Value, $Bag, [int]$Index)
    $doubt = Get-ParametersAddressDoubt -Address $Value
    if ($doubt) { return (New-ParametersCheck -Value $Value -Doubt $doubt) }
    $first = ConvertTo-ParametersNumber $Value
    $taken = @(Get-ParametersOtherServers -Bag $Bag -Field 'address' -Index 0) + @(Get-ParametersIdracAddresses -Bag $Bag -Index 0)
    for ($number = $first; $number -le ($first + 5); $number++) {
        $address = ConvertTo-ParametersAddress $number
        $why = Get-ParametersAddressDoubt -Address $address
        if (-not $why) { $why = Get-ParametersInSubnetDoubt -Address $address -Bag $Bag }
        if (-not $why -and $taken -contains $address) { $why = 'a server or an iDRAC of the plan has that address' }
        $run = "the six addresses run to $(ConvertTo-ParametersAddress ($first + 5))"
        if ($why) { return (New-ParametersCheck -Value $Value -Doubt "$run; $($address): $why") }
    }
    return (New-ParametersCheck -Value $Value)
}

# The VLAN of a storage network: 1 to 4094, and the two storage networks have each their own ($Index 2 is the
# second network: it is compared with the first).
function Get-ParametersVlanCheck {
    param([string]$Value, $Bag, [int]$Index)
    if ($Value -notmatch '\A\d{1,4}\z' -or [int]$Value -lt 1 -or [int]$Value -gt 4094) {
        return (New-ParametersCheck -Value $Value -Doubt 'a VLAN is a number from 1 to 4094')
    }
    $doubt = ''
    $first = "$($Bag.Now['network.vlan1'])"
    if ($Index -eq 2 -and "$([int]$Value)" -eq $first) { $doubt = 'that is the VLAN of the first storage network: the second has its own' }
    return (New-ParametersCheck -Value "$([int]$Value)" -Doubt $doubt)
}
