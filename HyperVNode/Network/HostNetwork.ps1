# The host's own network around the switch change: session, gateway, waiting for it.

function Test-RemoteSession {
    if ([bool](Get-Variable -Name PSSenderInfo -ErrorAction SilentlyContinue)) { return $true }
    # The session on the server's own screen (also the iDRAC virtual console) is the "glass" session;
    # a process started over RDP runs in another one. SESSIONNAME only tells how the window was
    # started: it stays RDP-Tcp after a reconnect at the console, and Console after one over RDP.
    $glass = $null
    $key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server'
    try { $glass = (Get-ItemProperty -LiteralPath $key -Name GlassSessionId -ErrorAction Stop).GlassSessionId }
    catch { $glass = $null }
    if ($null -ne $glass -and "$glass" -match '^\d+$') { return ([System.Diagnostics.Process]::GetCurrentProcess().SessionId -ne [int]$glass) }
    return ("$env:SESSIONNAME" -like 'RDP-Tcp*')
}

# The default gateway on the given cards (by interface index), or ''.
function Get-PortGateway {
    param([int[]]$Index)
    $r = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
            Where-Object { @($Index) -contains [int]$_.InterfaceIndex } | Sort-Object RouteMetric) | Select-Object -First 1
    if ($r -and "$($r.NextHop)" -and "$($r.NextHop)" -ne '0.0.0.0') { return "$($r.NextHop)" }
    return ''
}

function Test-Gateway {
    param([string]$Address)
    if (-not $Address) { return $false }
    return [bool](Test-Connection -ComputerName $Address -Count 2 -Quiet -ErrorAction SilentlyContinue)
}

# The interface index of the host's card(s) on the switch ("vEthernet (<switch>)", or "... 2").
function Get-HostCardIndex {
    param($Cfg)
    return @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { "$($_.Name)" -like "vEthernet ($($Cfg.SwitchName))*" } |
            ForEach-Object { [int]$_.ifIndex })
}

# The IPv4 addresses that are on the host's card(s) on the switch now.
function Get-HostCardAddresses {
    param($Cfg)
    return @(Get-HostCardIndex $Cfg | ForEach-Object { Get-NetIPAddress -InterfaceIndex $_ -AddressFamily IPv4 -ErrorAction SilentlyContinue } |
            ForEach-Object { "$($_.IPAddress)" })
}

# Waits up to 120 s (a switch port may hold the link for 30 to 50 s after the card restarts) for
# every address of the host on its card and for the gateway (when it answered before).
function Wait-HostNetwork {
    param($Cfg, [string[]]$Ips, [string]$Gateway)
    $ipOk = $false
    for ($i = 0; $i -lt 24; $i++) {
        $now = @(Get-HostCardAddresses -Cfg $Cfg)
        $ipOk = (@($Ips | Where-Object { $now -notcontains $_ }).Count -eq 0)
        if ($ipOk -and (-not $Gateway -or (Test-Gateway $Gateway))) { return '' }
        # Every 15 seconds a line: an operator who sees nothing would stop the wizard half way.
        if ($i % 3 -eq 2) { Write-Line 'INFO' "Waiting for the host's network through the switch: $(($i + 1) * 5) of 120 s." }
        Start-Sleep -Seconds 5
    }
    # The address is named first: without it on the card the gateway cannot answer either.
    if (-not $ipOk) { return "the host's address ($($Ips -join ', ')) is not on its card on the switch after 120 s" }
    return "the gateway $Gateway does not answer through the switch after 120 s"
}
