# Saving and restoring the IPv4 settings of a port.

# The IPv4 settings of one port as they are now: its name and interface index, DHCP on or off, the
# real addresses with their prefix, the default gateway and the DNS servers.
function Get-PortIpConfig {
    param($Row)
    $ix = [int]$Row.IfIndex
    $dhcp = ("$((Get-NetIPInterface -InterfaceIndex $ix -AddressFamily IPv4 -ErrorAction SilentlyContinue).Dhcp)" -eq 'Enabled')
    return [pscustomobject]@{
        Name = $Row.Current; IfIndex = $ix; Dhcp = $dhcp
        Addresses = @(Get-NetIPAddress -InterfaceIndex $ix -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { Test-RealAddress $_ } |
            ForEach-Object { [pscustomobject]@{ Ip = "$($_.IPAddress)"; Prefix = [int]$_.PrefixLength } })
        Gateway = (Get-PortGateway -Index @($ix))
        Dns = @((Get-DnsClientServerAddress -InterfaceIndex $ix -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses | Where-Object { $_ })
    }
}

# The IPv4 settings of the ports that carry the host's address: addresses, gateway, DNS, DHCP.
function Save-PortIpConfig {
    param([object[]]$Rows)
    return @(foreach ($r in @($Rows | Where-Object { $_.IPv4 })) { Get-PortIpConfig -Row $r })
}

# Puts saved IPv4 settings back on their port where they are missing, trying for up to 30 s (TCP/IP
# binds to the port again only some seconds after the switch is removed). Returns what is still missing.
# Only IPv4 is saved and restored.
function Restore-PortIpConfig {
    param([object[]]$Saved)
    $missing = @()
    for ($try = 1; $try -le 6; $try++) {
        $missing = @(Set-PortIpConfig -Saved $Saved)
        if ($missing.Count -eq 0) { break }
        Start-Sleep -Seconds 5
    }
    return $missing
}

# A static port: writes the saved addresses that are not on it, and the default gateway when the
# port has none.
function Add-PortStaticIp {
    param($Config)
    $have = @(Get-NetIPAddress -InterfaceIndex $Config.IfIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { "$($_.IPAddress)" })
    foreach ($a in $Config.Addresses) {
        if ($have -notcontains $a.Ip) {
            $null = New-NetIPAddress -InterfaceIndex $Config.IfIndex -IPAddress $a.Ip -PrefixLength $a.Prefix -ErrorAction SilentlyContinue
        }
    }
    if ($Config.Gateway -and -not (Get-PortGateway -Index @($Config.IfIndex))) {
        $null = New-NetRoute -DestinationPrefix '0.0.0.0/0' -InterfaceIndex $Config.IfIndex -NextHop $Config.Gateway -ErrorAction SilentlyContinue
    }
}

function Set-PortIpConfig {
    param([object[]]$Saved)
    $missing = @()
    foreach ($c in $Saved) {
        if ($c.Dhcp) { Set-NetIPInterface -InterfaceIndex $c.IfIndex -AddressFamily IPv4 -Dhcp Enabled -ErrorAction SilentlyContinue }
        else { Add-PortStaticIp -Config $c }
        # DHCP hands out its own DNS servers: they are written back only on a static port.
        if (-not $c.Dhcp -and @($c.Dns).Count -gt 0) {
            Set-DnsClientServerAddress -InterfaceIndex $c.IfIndex -ServerAddresses @($c.Dns) -ErrorAction SilentlyContinue
        }
        if (-not $c.Dhcp) {
            $now = @(Get-NetIPAddress -InterfaceIndex $c.IfIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { "$($_.IPAddress)" })
            foreach ($a in $c.Addresses) { if ($now -notcontains $a.Ip) { $missing += "$($a.Ip) on $($c.Name)" } }
        }
    }
    return $missing
}
