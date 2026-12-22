# The script of the first start of a new system, as a text that goes into the install image. It runs on the new
# server as the system, at the end of the install and again at every start until it says that it is done. It gives
# the management port its address, takes DHCP from the other ports, opens remote management for the wizard, and calls the
# wizard from that address:
# the sign of life. It is done when the address is in use and the call got through; after five starts it gives up. Either
# way it removes its own task. Its log is on the new server (C:\Windows\Temp\azl-first.log).

# The lines that give the management port its address. The port is found by its hardware address, not by its
# speed and not by DHCP: a server has several ports of one kind, and only one of them is cabled to the management
# network. The script waits up to five minutes for the port: a driver may need its time.
function Get-InstallFirstNetworkLines {
    param($Plan)
    $mac = ("$($Plan.Mac)" -replace '[^0-9A-Fa-f]', '').ToUpperInvariant()
    $dns = @($Plan.Dns | ForEach-Object { "'$_'" }) -join ','
    return @("`$mac = '$mac'", "`$ip = '$($Plan.Address)'", '$port = $null', '$until = (Get-Date).AddMinutes(5)', 'do {',
        '    $ports = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue)',
        "    `$port = `$ports | Where-Object { (`$_.MacAddress -replace '[^0-9A-Fa-f]', '') -eq `$mac } | Select-Object -First 1",
        '    if ($port) { break }', '    Start-Sleep -Seconds 6', '} while ((Get-Date) -lt $until)',
        "if (`$port) { 'port: ' + `$port.Name + ' ' + `$port.Status } else { 'port: none carries the hardware address ' + `$mac }",
        '$has = $false',
        'if ($port) { $has = [bool](Get-NetIPAddress -InterfaceIndex $port.ifIndex -IPAddress $ip -ErrorAction Ignore) }',
        'if ($port -and -not $has) {', '    $index = $port.ifIndex',
        '    Set-NetIPInterface -InterfaceIndex $index -Dhcp Disabled -ErrorAction SilentlyContinue',
        '    $others = Get-NetIPAddress -InterfaceIndex $index -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -ne $ip }',
        '    $others | Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue',
        '    if (-not (Get-NetIPAddress -InterfaceIndex $index -IPAddress $ip -ErrorAction SilentlyContinue)) {',
        "        New-NetIPAddress -InterfaceIndex `$index -IPAddress `$ip -PrefixLength $([int]$Plan.Prefix) -DefaultGateway '$($Plan.Gateway)' | Out-Null",
        '    }', "    Set-DnsClientServerAddress -InterfaceIndex `$index -ServerAddresses $dns", '}')
}

# The lines that take DHCP from every other port, with the address and the way out that it gave. Azure's own check of the
# network refuses an address on a port for storage, and one from DHCP on the second management port, and a server with two
# ports on one network has such an address from its first start (seen on real servers, 21 December 2026). The ports are
# listed again: the driver of another card may have come after the management port. The port of the iDRAC inside the server
# (Remote NDIS, USB) is left as it is. While the management port does not hold its address, nothing is changed: the server
# would have no address at all.
function Get-InstallFirstOtherLines {
    $quiet = '-ErrorAction SilentlyContinue'
    $which = "`$_.ifIndex -ne `$port.ifIndex -and `$_.InterfaceDescription -notmatch 'Remote NDIS|USB'"
    return @('$rest = @()', "`$holds = `$port -and (Get-NetIPAddress -InterfaceIndex `$port.ifIndex -IPAddress `$ip $quiet)",
        "if (`$holds) { `$rest = @(Get-NetAdapter -Physical $quiet | Where-Object { $which }) }",
        "foreach (`$one in `$rest) { Set-NetIPInterface -InterfaceIndex `$one.ifIndex -AddressFamily IPv4 -Dhcp Disabled $quiet }",
        'if ($rest.Count -gt 0) { Start-Sleep -Seconds 4 }', 'foreach ($one in $rest) {',
        "    `$given = @(Get-NetIPAddress -InterfaceIndex `$one.ifIndex -AddressFamily IPv4 $quiet | Where-Object { `$_.PrefixOrigin -eq 'Dhcp' })",
        "    `$given | Remove-NetIPAddress -Confirm:`$false $quiet",
        "    `$out = @(Get-NetRoute -InterfaceIndex `$one.ifIndex -DestinationPrefix '0.0.0.0/0' $quiet)",
        "    `$out | Remove-NetRoute -Confirm:`$false $quiet",
        "    'DHCP is off on: ' + `$one.Name", '}')
}

# The lines that open remote management for the wizard: Windows Remote Management over HTTPS (port 5986), with
# a certificate that the server makes for itself, for the local administrator, and a firewall rule for the address
# of the wizard alone. The certificate is valid from two days before the server's clock to two years after it: a
# server whose hardware clock holds UTC while Windows reads it as local time starts hours off (seen on 20 December
# 2026: eight hours ahead), and the wizard's side refuses a certificate that is not valid yet even though it skips
# the checks of the authority and the name. Task 14.6 then sets the time sources of the server. The wizard uses
# this way alone: it shares no domain with a server that was just installed.
# The listener over HTTP (port 5985), which a Windows server has from its start, is left as it is: there Windows
# encrypts what is sent itself, and the deployment of Azure Local reaches the server over it. Nothing here allows
# a sign-in or a message that is not encrypted. What is there already is left: the lines can run again.
function Get-InstallFirstRemoteLines {
    param($Plan)
    $rule = "New-NetFirewallRule -Name AzlFirst-WinRM-HTTPS -DisplayName 'Azure Local first start: remote management (HTTPS)'"
    $rule += " -Direction Inbound -Action Allow -Protocol TCP -LocalPort 5986 -RemoteAddress '$($Plan.Wizard)' | Out-Null"
    return @('$name = $env:COMPUTERNAME',
        '$cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -eq "CN=$name" } | Select-Object -First 1',
        ('if (-not $cert) { $cert = New-SelfSignedCertificate -DnsName $name, $ip -CertStoreLocation Cert:\LocalMachine\My' +
            ' -NotBefore (Get-Date).AddDays(-2) -NotAfter (Get-Date).AddYears(2) }'),
        'Enable-PSRemoting -Force -SkipNetworkProfileCheck | Out-Null',
        '$secure = @(Get-ChildItem WSMan:\localhost\Listener -ErrorAction SilentlyContinue | Where-Object { $_.Keys -contains "Transport=HTTPS" })',
        'if ($cert -and $secure.Count -eq 0) {',
        "    `$make = 'winrm create winrm/config/Listener?Address=*+Transport=HTTPS @{Hostname=`"' + `$name + '`";'",
        "    `$make += 'CertificateThumbprint=`"' + `$cert.Thumbprint + '`"}'",
        '    cmd /c $make 2>$null | Out-Null', '}',
        "if (-not (Get-NetFirewallRule -Name AzlFirst-WinRM-HTTPS -ErrorAction SilentlyContinue)) { $rule }")
}

# The lines that call the wizard: the sign of life. The call leaves from the planned address, and from no other: a
# server often has a second port on the management network, with an address of its own (by DHCP), and Windows may
# send from that one. The wizard takes a call from the planned address alone, so a call from the other address is
# dropped without an answer (seen on 19 December 2026: thirty calls, none got through). So the call is made on a
# connection that is bound to the planned address, and asks with a few lines of HTTP of its own. It is tried
# $Tries times, $Seconds apart (five minutes and more): the network of a server that has just started needs its time.
function Get-InstallFirstCallLines {
    param($Plan, [int]$Tries = 30, [int]$Seconds = 10)
    $alive = [System.Uri]"$($Plan.Alive)"
    $failed = "'sign of life, try ' + `$try + ', from ' + `$ip + ': it did not get through: ' + `$_.Exception.Message"
    return @('$called = $false', "for (`$try = 1; `$try -le $Tries -and -not `$called; `$try++) {", '    $client = $null', '    try {',
        '        $from = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Parse($ip), 0)',
        '        $client = New-Object System.Net.Sockets.TcpClient($from)',
        '        $client.SendTimeout = 20000', '        $client.ReceiveTimeout = 20000',
        "        `$client.Connect('$($alive.Host)', $($alive.Port))",
        "        `$get = 'GET $($alive.AbsolutePath)?host=' + `$env:COMPUTERNAME + '&ip=' + `$ip + ' HTTP/1.1'",
        "        `$ask = @(`$get, 'Host: $($alive.Authority)', 'Connection: close', '', '') -join ""``r``n""",
        '        $bytes = [System.Text.Encoding]::ASCII.GetBytes($ask)',
        '        $client.GetStream().Write($bytes, 0, $bytes.Length)',
        '        $answer = (New-Object System.IO.StreamReader($client.GetStream())).ReadLine()',
        "        if (""`$answer"" -notmatch '\AHTTP/1\.[01] 200\b') { throw ""the wizard answered: `$answer"" }",
        '        $called = $true', '    }',
        "    catch { $failed; Start-Sleep -Seconds $Seconds }",
        '    finally { if ($client) { $client.Close() } }', '}')
}

# The whole script. $Plan: @{ Address; Prefix; Gateway; Dns; Mac; Alive; Wizard }: the address that the server
# gets, its network, the hardware address of its management port, the address of the wizard that it calls, and
# the address that the wizard reaches it from. The script runs at every start until it is done: the address is in
# use and the call got through. After five starts it gives up. Either way it takes its own task away, so that
# nothing of it runs on the server later.
function Get-InstallFirstText {
    param($Plan)
    $lines = @("`$ErrorActionPreference = 'Continue'", "`$ProgressPreference = 'SilentlyContinue'", "`$keep = 'C:\ProgramData\AzlFirstStart'",
        'New-Item -ItemType Directory -Path $keep -Force | Out-Null', '$done = Join-Path $keep "done"', '$count = Join-Path $keep "starts"',
        'if (Test-Path $done) { schtasks /delete /tn AzlFirstStart /f 2>$null | Out-Null; exit 0 }',
        '$starts = 0', 'if (Test-Path $count) { $starts = [int](Get-Content $count -TotalCount 1) }', '$starts++', 'Set-Content -Path $count -Value $starts',
        "Start-Transcript -Path 'C:\Windows\Temp\azl-first.log' -Append | Out-Null", "'=== first start ' + `$starts + ', ' + (Get-Date) + ' ==='")
    $lines += @(Get-InstallFirstNetworkLines -Plan $Plan)
    $lines += @(Get-InstallFirstOtherLines)
    $lines += @(Get-InstallFirstRemoteLines -Plan $Plan)
    $lines += @(Get-InstallFirstCallLines -Plan $Plan)
    $lines += @('$mine = @(Get-NetIPAddress -AddressFamily IPv4 -IPAddress $ip -ErrorAction SilentlyContinue)',
        '$bound = [bool]($mine | Where-Object { $_.AddressState -eq "Preferred" })',
        "'address in use: ' + `$bound + ' | sign of life: ' + `$called + ' | start ' + `$starts",
        'if (($bound -and $called) -or $starts -ge 5) {', '    New-Item $done -ItemType File -Force | Out-Null',
        '    schtasks /delete /tn AzlFirstStart /f 2>$null | Out-Null', '}', 'Stop-Transcript | Out-Null', '')
    return ($lines -join "`r`n")
}
