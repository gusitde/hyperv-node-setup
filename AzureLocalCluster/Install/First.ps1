# The script of the first start of a new system, as a text that goes into the install image. It runs on the new
# server as the system, at the end of the install and again at every start until it says that it is done. It gives
# the management port its address, opens remote management for the wizard, and calls the wizard: the sign of
# life. It is done when the address is in use and the call got through; after five starts it gives up. Either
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

# The lines that open remote management for the wizard: Windows Remote Management over HTTPS (port 5986), with
# a certificate that the server makes for itself, for the local administrator, and a firewall rule for the address
# of the wizard alone. The wizard uses this way alone: it shares no domain with a server that was just installed.
# The listener over HTTP (port 5985), which a Windows server has from its start, is left as it is: there Windows
# encrypts what is sent itself, and the deployment of Azure Local reaches the server over it. Nothing here allows
# a sign-in or a message that is not encrypted. What is there already is left: the lines can run again.
function Get-InstallFirstRemoteLines {
    param($Plan)
    $rule = "New-NetFirewallRule -Name AzlFirst-WinRM-HTTPS -DisplayName 'Azure Local first start: remote management (HTTPS)'"
    $rule += " -Direction Inbound -Action Allow -Protocol TCP -LocalPort 5986 -RemoteAddress '$($Plan.Wizard)' | Out-Null"
    return @('$name = $env:COMPUTERNAME',
        '$cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -eq "CN=$name" } | Select-Object -First 1',
        'if (-not $cert) { $cert = New-SelfSignedCertificate -DnsName $name, $ip -CertStoreLocation Cert:\LocalMachine\My }',
        'Enable-PSRemoting -Force -SkipNetworkProfileCheck | Out-Null',
        '$secure = @(Get-ChildItem WSMan:\localhost\Listener -ErrorAction SilentlyContinue | Where-Object { $_.Keys -contains "Transport=HTTPS" })',
        'if ($cert -and $secure.Count -eq 0) {',
        "    `$make = 'winrm create winrm/config/Listener?Address=*+Transport=HTTPS @{Hostname=`"' + `$name + '`";'",
        "    `$make += 'CertificateThumbprint=`"' + `$cert.Thumbprint + '`"}'",
        '    cmd /c $make 2>$null | Out-Null', '}',
        "if (-not (Get-NetFirewallRule -Name AzlFirst-WinRM-HTTPS -ErrorAction SilentlyContinue)) { $rule }")
}

# The lines that call the wizard: the sign of life. The call is tried for five minutes: the network of a server
# that has just started needs its time.
function Get-InstallFirstCallLines {
    param($Plan)
    return @('$called = $false', 'for ($try = 1; $try -le 30 -and -not $called; $try++) {', '    try {',
        "        `$null = (New-Object System.Net.WebClient).DownloadString('$($Plan.Alive)?host=' + `$env:COMPUTERNAME + '&ip=' + `$ip)",
        '        $called = $true', '    }',
        "    catch { 'sign of life, try ' + `$try + ': it did not get through: ' + `$_.Exception.Message; Start-Sleep -Seconds 10 }", '}')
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
    $lines += @(Get-InstallFirstRemoteLines -Plan $Plan)
    $lines += @(Get-InstallFirstCallLines -Plan $Plan)
    $lines += @('$mine = @(Get-NetIPAddress -AddressFamily IPv4 -IPAddress $ip -ErrorAction SilentlyContinue)',
        '$bound = [bool]($mine | Where-Object { $_.AddressState -eq "Preferred" })',
        "'address in use: ' + `$bound + ' | sign of life: ' + `$called + ' | start ' + `$starts",
        'if (($bound -and $called) -or $starts -ge 5) {', '    New-Item $done -ItemType File -Force | Out-Null',
        '    schtasks /delete /tn AzlFirstStart /f 2>$null | Out-Null', '}', 'Stop-Transcript | Out-Null', '')
    return ($lines -join "`r`n")
}
