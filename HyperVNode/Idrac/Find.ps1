# Where the iDRAC of this server answers. The iDRAC is the management controller of a Dell server:
# the RAID drives of the server are made and deleted through it (Phases/RaidDrive.ps1).

# The port on which an iDRAC answers HTTPS as it leaves the factory. An iDRAC that was given
# another port is named with it: 10.10.20.8:8443.
$script:IdracFactoryPort = 443

# True for an IPv4 address written as four numbers (10.10.20.8).
function Test-Ipv4Text {
    param([string]$Text)
    $ip = $null
    if ("$Text" -notmatch '\A\d{1,3}(\.\d{1,3}){3}\z') { return $false }
    return [System.Net.IPAddress]::TryParse($Text, [ref]$ip)
}

# An answer such as 10.10.20.8 or 10.10.20.8:8443 as @{ Address; Port }, or $null when it is
# neither.
function ConvertTo-IdracPlace {
    param([string]$Text)
    $address = "$Text".Trim()
    $port = $script:IdracFactoryPort
    if ($address -match '\A(.+):(\d{1,5})\z') { $address = $Matches[1]; $port = [int]$Matches[2] }
    if (-not (Test-Ipv4Text $address) -or $port -lt 1 -or $port -gt 65535) { return $null }
    return @{ Address = $address; Port = $port }
}

# The IPv4 addresses that the management controller of this server names itself. They are read
# inside the server (over IPMI): no network is asked, so no other computer can answer in its place.
# Empty when Windows shows no such controller, or it names no address.
function Get-IdracOwnAddresses {
    try { $devices = @(Get-PcsvDevice -ErrorAction Stop) } catch { return @() }
    $named = @($devices | ForEach-Object { "$($_.IPv4Address)".Trim() })
    return @($named | Where-Object { (Test-Ipv4Text $_) -and $_ -ne '0.0.0.0' } | Select-Object -Unique)
}

# True when the place answers on its port within the time of the settings.
function Test-IdracPlace {
    param($Cfg, $Place)
    return (Test-TcpPort -ComputerName $Place.Address -Port $Place.Port -TimeoutMs (1000 * [int]$Cfg.IdracTimeoutSeconds))
}

# The first address the server names itself that answers, as @{ Address; Port }, or $null. An
# address that does not answer from this server is said: the iDRAC may sit in a network that this
# server does not reach.
function Find-IdracOwnPlace {
    param($Cfg)
    foreach ($address in @(Get-IdracOwnAddresses)) {
        $place = @{ Address = $address; Port = $script:IdracFactoryPort }
        if (Test-IdracPlace -Cfg $Cfg -Place $place) {
            Write-Line 'OK' "The iDRAC of this server answers at $address (the address its management controller names itself)."
            return $place
        }
        Write-Line 'WARN' ("The management controller of this server names the address $address, and nothing answers there on " +
            "TCP $($place.Port) from this server.")
    }
    return $null
}

# Where the iDRAC of this server answers: the address the server names itself, or else the one
# that is typed. Returns @{ Address; Port }, or $null when none was given or none answers.
function Read-IdracPlace {
    param($Cfg)
    $place = Find-IdracOwnPlace -Cfg $Cfg
    if ($place) { return $place }
    $why = @('The IPv4 address of the iDRAC of THIS server, as its own page shows it (iDRAC Settings > Connectivity > Network).',
        "It must answer from this server. Behind the address a port can be named (10.10.20.8:8443); without one it is $script:IdracFactoryPort.")
    for ($try = 1; $try -le 3; $try++) {
        Write-Host ''
        Write-Host '  Address of the iDRAC of this server' -ForegroundColor White
        Write-Explain $why
        $answer = "$(Read-Answer '  > (Enter cancels)')".Trim()
        if (-not $answer) { return $null }
        $place = ConvertTo-IdracPlace -Text $answer
        if ($place -and (Test-IdracPlace -Cfg $Cfg -Place $place)) { return $place }
        Write-Line 'WARN' "'$answer' is not an IPv4 address that answers from this server on its HTTPS port."
    }
    return $null
}
