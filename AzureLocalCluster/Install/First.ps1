# The script of the first start of a new system, as a text that goes into the install image. It runs on the new
# server as the system, at the end of the install and again at every start until it says that it is done. It gives
# the management port its address, opens remote management for the wizard, and calls the wizard: the sign of
# life. It is done only when the address is in use and the call got through. Its log is on the new server
# (C:\Windows\Temp\azl-first.log).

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
        'if ($port) {', '    $index = $port.ifIndex', '    Set-NetIPInterface -InterfaceIndex $index -Dhcp Disabled -ErrorAction SilentlyContinue',
        '    $others = Get-NetIPAddress -InterfaceIndex $index -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -ne $ip }',
        '    $others | Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue',
        '    if (-not (Get-NetIPAddress -InterfaceIndex $index -IPAddress $ip -ErrorAction SilentlyContinue)) {',
        "        New-NetIPAddress -InterfaceIndex `$index -IPAddress `$ip -PrefixLength $([int]$Plan.Prefix) -DefaultGateway '$($Plan.Gateway)' | Out-Null",
        '    }', "    Set-DnsClientServerAddress -InterfaceIndex `$index -ServerAddresses $dns", '}')
}

# The lines that open remote management for the wizard: Windows Remote Management over HTTPS, with a certificate
# that the server makes for itself, for the local administrator. The plain way without encryption stays closed.
function Get-InstallFirstRemoteLines {
    $policy = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
    return @("reg add '$policy' /v LocalAccountTokenFilterPolicy /t REG_DWORD /d 1 /f | Out-Null", '$name = $env:COMPUTERNAME',
        '$cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -eq "CN=$name" } | Select-Object -First 1',
        'if (-not $cert) { $cert = New-SelfSignedCertificate -DnsName $name, $ip -CertStoreLocation Cert:\LocalMachine\My }',
        'Enable-PSRemoting -Force -SkipNetworkProfileCheck | Out-Null',
        'if ($cert) {', '    cmd /c "winrm delete winrm/config/Listener?Address=*+Transport=HTTPS" 2>$null | Out-Null',
        "    `$make = 'winrm create winrm/config/Listener?Address=*+Transport=HTTPS @{Hostname=`"' + `$name + '`";'",
        "    `$make += 'CertificateThumbprint=`"' + `$cert.Thumbprint + '`"}'",
        '    cmd /c $make 2>$null | Out-Null', '}',
        'netsh advfirewall firewall add rule name=AzlFirst-WinRM-HTTPS dir=in action=allow protocol=TCP localport=5986 | Out-Null')
}

# The whole script. $Plan: @{ Address; Prefix; Gateway; Dns; Mac; Alive }: the address that the server gets, its
# network, the hardware address of its management port, and the address of the wizard that it calls.
function Get-InstallFirstText {
    param($Plan)
    $done = 'C:\Windows\Temp\azl-first.done'
    $lines = @("`$ErrorActionPreference = 'Continue'", "`$ProgressPreference = 'SilentlyContinue'", "`$done = '$done'", 'if (Test-Path $done) { exit 0 }',
        "Start-Transcript -Path 'C:\Windows\Temp\azl-first.log' -Append | Out-Null", "'=== first start ' + (Get-Date) + ' ==='")
    $lines += @(Get-InstallFirstNetworkLines -Plan $Plan)
    $lines += @(Get-InstallFirstRemoteLines)
    $lines += @('$called = $false', 'try {',
        "    `$null = (New-Object System.Net.WebClient).DownloadString('$($Plan.Alive)?host=' + `$env:COMPUTERNAME + '&ip=' + `$ip)",
        '    $called = $true', "} catch { 'sign of life: it did not get through: ' + `$_.Exception.Message }",
        '$mine = @(Get-NetIPAddress -AddressFamily IPv4 -IPAddress $ip -ErrorAction SilentlyContinue)',
        '$bound = [bool]($mine | Where-Object { $_.AddressState -eq ''Preferred'' })',
        "'address in use: ' + `$bound + ' | sign of life: ' + `$called", 'if ($bound -and $called) { New-Item $done -Force | Out-Null }',
        'Stop-Transcript | Out-Null', '')
    return ($lines -join "`r`n")
}
