# Step 1.9, the first start: the VM starts from its disk, Windows finishes its own setup with the
# answer file, and the wizard waits until Windows answers from inside the VM. It asks through the
# host itself (PowerShell Direct: a session into a VM of this host that needs no network), so it
# works before the VM has any address. Then the VM gets its address: the one the network gives
# (dhcp), or the fixed one of the settings.

# The account the wizard signs in to the VM with: its administrator, with the password typed for it.
function New-GuestCredential {
    param($Cfg, [System.Security.SecureString]$Secret)
    return (New-Object System.Management.Automation.PSCredential("$($Cfg.VMAdminUser)", $Secret))
}

# What Windows in the VM says of itself: @{ Name; Addresses; System }, or @{ Error } while it does
# not answer (Windows is still setting itself up, or it refuses the sign-in). An answer that does
# not come is no error of the run: it is kept as text and not written to the log as one.
function Get-GuestFacts {
    param([string]$VMName, $Credential)
    $ask = {
        $ips = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -ne '127.0.0.1' })
        @{ Name = "$env:COMPUTERNAME"; System = "$((Get-CimInstance -ClassName Win32_OperatingSystem).Caption)"
            Addresses = @($ips | ForEach-Object { "$($_.IPAddress)/$($_.PrefixLength)" }) }
    }
    $problem = @()
    $facts = Invoke-Command -VMName $VMName -Credential $Credential -ScriptBlock $ask -ErrorAction SilentlyContinue -ErrorVariable problem
    if ($facts -and $facts.Name) { return $facts }
    return @{ Error = ("$(@($problem | ForEach-Object { $_.Exception.Message })[0])" -split "`r?`n")[0] }
}

# The IPv4 addresses of the guest that a network gave or that were set: not the ones Windows gives
# itself when it finds no network service (169.254.x.x).
function Get-GuestRealAddresses {
    param($Facts)
    return @(@($Facts.Addresses) | Where-Object { $_ -and "$_" -notlike '169.254.*' })
}

# The ISO leaves the DVD drive and the VM starts from its disk: with a system on the disk the ISO
# is not needed any more, and a VM with an ISO attached cannot move.
function Set-GuestBoot {
    param($Cfg)
    foreach ($d in @(Get-VMDvdDrive -VMName $Cfg.VMName | Where-Object { $_.Path })) {
        Set-VMDvdDrive -VMName $Cfg.VMName -ControllerNumber $d.ControllerNumber -ControllerLocation $d.ControllerLocation -Path $null
    }
    $disk = Get-VMHardDiskDrive -VMName $Cfg.VMName | Select-Object -First 1
    Set-VMFirmware -VMName $Cfg.VMName -FirstBootDevice $disk
}

# Starts the VM and waits until Windows in it answers under its computer name, for at most the
# minutes of the settings. Returns its facts; throws with what was last seen when it does not.
function Start-GuestFirstRun {
    param($Cfg, $Guest, $Credential)
    Start-VM -Name $Cfg.VMName -ErrorAction Stop
    Write-Line 'INFO' "The VM is started: Windows sets itself up now (some minutes, with one restart of its own). Waiting for it to answer ..."
    $name = $Cfg.VMName
    $wait = @{ Read = { Get-GuestFacts -VMName $name -Credential $Credential }; Done = { param($f) "$($f[0].Name)" -eq $Guest.ComputerName }
        Seconds = 60 * [int]$Cfg.GuestWaitMinutes; PollSeconds = [int]$Cfg.PollSeconds }
    $facts = @(Wait-ForValue @wait)[0]
    if ("$($facts.Name)" -eq $Guest.ComputerName) { return $facts }
    $seen = "its last answer: $($facts.Error)"
    if ($facts.Name) { $seen = "it answers as $($facts.Name), not as $($Guest.ComputerName)" }
    throw ("Windows in the VM did not answer as $($Guest.ComputerName) within $($Cfg.GuestWaitMinutes) minutes ($seen). The VM is left as it is: " +
        "look at its screen (vmconnect.exe localhost $name)")
}

# Sets the fixed address inside the VM: on its one network card, without DHCP, with the gateway
# and the DNS servers of the settings.
function Set-GuestAddress {
    param($Cfg, $Credential)
    $parts = "$($Cfg.VMAddress)".Split('/')
    $set = {
        param($ip, $prefix, $gateway, $dns)
        $nic = Get-NetAdapter -Physical | Sort-Object -Property ifIndex | Select-Object -First 1
        Set-NetIPInterface -InterfaceIndex $nic.ifIndex -AddressFamily IPv4 -Dhcp Disabled
        Get-NetIPAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Remove-NetIPAddress -Confirm:$false
        Get-NetRoute -InterfaceIndex $nic.ifIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Remove-NetRoute -Confirm:$false
        $new = @{ InterfaceIndex = $nic.ifIndex; IPAddress = $ip; PrefixLength = $prefix }
        if ($gateway) { $new['DefaultGateway'] = $gateway }
        $null = New-NetIPAddress @new -ErrorAction Stop
        if ($dns) { Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ServerAddresses @($dns -split ',') }
    }
    $list = @($parts[0], [int]$parts[1], "$($Cfg.VMGateway)", "$($Cfg.VMDns)")
    Invoke-Command -VMName $Cfg.VMName -Credential $Credential -ScriptBlock $set -ArgumentList $list -ErrorAction Stop
}

# Waits until the VM shows the address it should have (the fixed one, or one from the network), for
# at most the minutes of the settings. Returns the facts as last read.
function Wait-GuestAddress {
    param($Cfg, $Credential)
    $name = $Cfg.VMName
    $want = "$($Cfg.VMAddress)"
    $done = { param($f) @(Get-GuestRealAddresses -Facts $f[0] | Where-Object { $want -eq 'dhcp' -or $_ -eq $want }).Count -gt 0 }
    $wait = @{ Read = { Get-GuestFacts -VMName $name -Credential $Credential }; Done = $done
        Seconds = 60 * [int]$Cfg.GuestWaitMinutes; PollSeconds = [int]$Cfg.PollSeconds }
    return @(Wait-ForValue @wait)[0]
}

# True when something on the network already answers at the fixed address of the settings: it is
# in use, and the VM must not get it.
function Test-GuestAddressTaken {
    param($Cfg)
    if ("$($Cfg.VMAddress)" -eq 'dhcp' -or -not $Cfg.VMAddress) { return $false }
    $ip = "$($Cfg.VMAddress)".Split('/')[0]
    return [bool](Test-Connection -ComputerName $ip -Count 2 -Quiet -ErrorAction SilentlyContinue)
}

# The address of the settings in words: "the address the network gives (dhcp)", or the fixed one
# with its gateway and DNS servers.
function Get-GuestAddressText {
    param($Cfg)
    if ("$($Cfg.VMAddress)" -eq 'dhcp' -or -not $Cfg.VMAddress) { return 'the address the network gives (dhcp)' }
    $text = "the fixed address $($Cfg.VMAddress)"
    if ($Cfg.VMGateway) { $text += ", gateway $($Cfg.VMGateway)" }
    if ($Cfg.VMDns) { $text += ", DNS $($Cfg.VMDns)" }
    return $text
}
