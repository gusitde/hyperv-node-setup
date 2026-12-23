# Step 14 of chapter 2: the texts that the wizard writes into the install image of a server (S-INS-10, S-INS-11, S-INS-19):
# the answer file of Windows Setup, the script that runs before Windows Setup and proves the boot mirror, the start
# file of the installer that names it, the script of the first start, and the script that runs after Setup.
# S-INS-11 runs the script before Setup under the real cmd.exe, with every command of the installer replaced by a
# stand-in (Helpers/Extra.Install.ps1): no disk is read and none is cleaned. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll { Restore-HVEnvironment }

Describe 'Step 14: the texts of the install image' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    # Given the texts that the wizard writes into the image for a server whose boot mirror is disk 5; When they are
    # read; Then the answer file names disk 5 and no other, in both places, and holds the password only in the form
    # that Setup reads; the script before Setup reads the disk before it cleans, cleans that one disk, starts Windows
    # Setup and never ends; no line of it puts a number before a redirection; the start file names the script; the
    # first-start script is PowerShell without an error; and the script after Setup still runs Microsoft's own first
    # start; So that the install lands on the boot mirror and on nothing else; As measured by the texts themselves.
    It 'S-INS-10: the texts of the image name one disk, prove it before it is cleaned, and never put a number before a redirection' {
        $secret = ConvertTo-SecureString -String 'Pass-word-of-the-test-1' -AsPlainText -Force
        $answer = Get-InstallAnswerText -Plan @{ Name = 'AZN-01'; TimeZone = 'W. Europe Standard Time'; Disk = 5 } -Password $secret
        { [xml]$answer } | Should -Not -Throw
        $answer | Should -Not -Match 'Pass-word-of-the-test-1|RunSynchronous|InstallToAvailablePartition'
        ([regex]::Matches($answer, '<DiskID>(\d+)</DiskID>') | ForEach-Object { $_.Groups[1].Value }) | Should -Be @('5', '5')
        $answer | Should -Match '<InstallTo><DiskID>5</DiskID><PartitionID>3</PartitionID></InstallTo>'
        $lines = @((Get-InstallPickText -Disk 5) -split "`r`n")
        $lines[2] | Should -Be 'wpeinit'
        $read = [array]::IndexOf($lines, '>%TEMP%\azl-o.txt 2>&1 diskpart /s %TEMP%\azl-d.txt')
        $clean = [array]::IndexOf($lines, '>> %TEMP%\azl-p.txt echo clean')
        $setup = [array]::IndexOf($lines, '%SYSTEMDRIVE%\setup.exe')
        $read | Should -BeGreaterThan 0
        $clean | Should -BeGreaterThan $read
        $setup | Should -BeGreaterThan $clean
        $lines[$clean - 1] | Should -Be '> %TEMP%\azl-p.txt echo select disk 5'
        @($lines | Where-Object { $_ -match '\bclean\b' -and $_ -notmatch '^echo ' }).Count | Should -Be 1
        @($lines | Where-Object { $_ -match '^\s*echo .*[<>|&]' }) | Should -BeNullOrEmpty
        @($lines | Where-Object { $_ -match '(%\w+%|%%\w|\d)>' -and $_ -notmatch ' 2>&1 ' }) | Should -BeNullOrEmpty
        @($lines | Where-Object { $_ })[-1] | Should -Be 'goto wait'
        @($lines | Where-Object { $_ -match '^\s*exit\b' }) | Should -BeNullOrEmpty
        (Get-InstallShellText) | Should -Be "[LaunchApps]`r`n%SYSTEMDRIVE%\Windows\System32\azl-pick.cmd`r`n"
        $plan = @{ Address = '10.10.50.11'; Prefix = 24; Gateway = '10.10.50.1'; Dns = @('10.10.50.2'); Mac = '02:00:00:00:01:A3' }
        $plan.Alive = 'http://10.10.50.5:47311/w/alive'
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput((Get-InstallFirstText -Plan $plan), [ref]$null, [ref]$errors)
        @($errors).Count | Should -Be 0
        (Get-InstallCompleteText) | Should -Match 'Bootstrap-Setup\.ps1 -Install'
    }

    # Given the script that runs before Windows Setup, with the commands of the installer replaced by stand-ins;
    # When the real cmd.exe runs it for a disk that is the boot mirror, for a data drive while another disk is the
    # mirror, for a disk that is not there, and with a clean that fails; Then only the proven disk is cleaned and
    # Windows Setup starts; and in every other case the script refuses, cleans nothing, says which disk is the
    # mirror, and does not start Windows Setup; So that the install can never clean a data drive; As measured by
    # what the script printed, and by the clean script that it wrote.
    It 'S-INS-11: under the real cmd.exe the script cleans only the proven boot mirror, and refuses every other disk' {
        $boss = "Microsoft DiskPart version 10.0.26100.1`n`nDisk 5 is now the selected disk.`n`nDELLBOSS VD`nDisk ID: {0000}`nType   : SATA`n"
        $data = "Disk 5 is now the selected disk.`n`nEXAMPLE SSD 1600`nType   : SAS`nLocation Path : PCIROOT(0)#DELLBOSS`n"
        $good = Invoke-HVPickScript -Disk 5 -Samples @{ 5 = $boss }
        $good | Should -Match 'SETUP-STARTED'
        $good | Should -Not -Match 'REFUSING'
        @($good -split "`r?`n" | Where-Object { $_ -eq 'select disk 5' }).Count | Should -Be 1
        @($good -split "`r?`n" | Where-Object { $_ -eq 'clean' }).Count | Should -Be 1
        (Invoke-HVPickScript -Disk 5 -Samples @{ 5 = $boss.ToLower() }) | Should -Match 'SETUP-STARTED'
        $wrong = Invoke-HVPickScript -Disk 5 -Samples @{ 5 = $data; 8 = $boss }
        $wrong | Should -Match 'REFUSING: disk 5 is not the mirror of a boot card'
        $wrong | Should -Match '(?m)^  disk 8\s*$'
        $wrong | Should -Not -Match 'SETUP-STARTED'
        @($wrong -split "`r?`n" | Where-Object { $_ -match '^(clean|select disk \d+)\s*$' }) | Should -BeNullOrEmpty
        $none = Invoke-HVPickScript -Disk 12 -Samples @{ 5 = $boss }
        $none | Should -Match 'REFUSING: disk 12 is not the mirror of a boot card'
        $none | Should -Match '(?m)^  disk 5\s*$'
        $none | Should -Not -Match 'SETUP-STARTED'
        $failed = Invoke-HVPickScript -Disk 5 -Samples @{ 5 = $boss } -CleanFails
        $failed | Should -Match 'REFUSING: disk 5 could not be cleaned'
        $failed | Should -Not -Match 'SETUP-STARTED'
    }

    # Given the line of the first-start script that makes the certificate of remote management, on a server whose clock
    # is off: fourteen hours ahead (more than a hardware clock in UTC that Windows reads as local time can be: twelve
    # hours at most, eight on 20 December 2026), and thirty days behind; When the line runs with stand-ins for Get-Date and
    # New-SelfSignedCertificate; Then the certificate it asks for is valid at the true time in both cases, from two days
    # before the server's clock to two years after it; So that the wizard reaches a new server over HTTPS whatever its
    # clock says, and task 14.6 can set its time sources; As measured by the dates that the stand-in received.
    It 'S-INS-19: the certificate of the first start is valid at the true time on a server whose clock is off' {
        $line = @(Get-InstallFirstRemoteLines -Plan @{ Wizard = '10.10.50.5' }) | Where-Object { $_ -match 'New-SelfSignedCertificate' }
        @($line).Count | Should -Be 1
        $real = [DateTime]::new(2026, 12, 20, 18, 0, 0, [DateTimeKind]::Utc)
        foreach ($skew in @([TimeSpan]::FromHours(14), [TimeSpan]::FromDays(-30))) {
            $script:HVClock = $real + $skew
            $script:HVAsked = $null
            $made = & {
                function Get-Date { $script:HVClock }
                function New-SelfSignedCertificate {
                    param($DnsName, $CertStoreLocation, $NotBefore, $NotAfter)
                    $script:HVAsked = @{ From = $NotBefore; To = $NotAfter }
                    'made'
                }
                $cert = $null; $name = 'AZN-01'; $ip = '10.10.50.11'
                Invoke-Expression $line
                $cert
            }
            $made | Should -Be 'made'
            $script:HVAsked.From | Should -BeOfType [DateTime]
            $script:HVAsked.To | Should -BeOfType [DateTime]
            $script:HVAsked.From | Should -BeLessOrEqual $real
            $script:HVAsked.To | Should -BeGreaterOrEqual $real.AddDays(300)
        }
    }

    # Given a new system with its management port, a second port on the same network whose driver calls itself an NDIS client, and
    # a port for storage: each got an address and a way out by DHCP, the last one has an address set by hand too, and its driver
    # may be there a moment later than the others; and the port of the iDRAC inside the server, which is a Remote NDIS or a USB
    # device; When the lines of the first start for the network run, with stand-ins for the commands of Windows; Then the
    # management port has the planned address, DHCP is off on the two other ports, what it gave is gone, and the address set by
    # hand and the port of the iDRAC are as they were; and when Windows refuses the planned address, so that the port has only the
    # one that Windows gives itself, or no port carries the hardware address of the management port, no other port is changed; So
    # that the servers pass Azure's own check of their network, and none is left without an address; As measured by the addresses
    # in the end and by the calls that the stand-ins received.
    It 'S-INS-20: the first start takes DHCP from every port but the management port, and only when that one has its address' {
        $stand = @'
Import-Module Microsoft.PowerShell.Utility
$ErrorActionPreference = 'Continue'; $PSModuleAutoLoadingPreference = 'None'
$world = @{ Looks = 0; Late = 1; Refused = $false; Off = @(); Out = @(); Ip = @{ 7 = @('Dhcp 10.10.50.107'); 8 = @('Dhcp 10.10.50.108')
        9 = @('Dhcp 10.10.50.109', 'Manual 10.71.1.9'); 10 = @('Dhcp 169.254.1.10'); 11 = @('Dhcp 169.254.1.11') } }
function Get-NetAdapter {
    [CmdletBinding()] param([switch]$Physical)
    $world.Looks++
    $card = {
        param($n, $index, $kind)
        [pscustomobject]@{ Name = $n; ifIndex = $index; InterfaceDescription = $kind; MacAddress = "02-00-00-00-01-A$index"; Status = 'Up' }
    }
    & $card 'SLOT 1 Port 2' 7 'Example 10Gb Adapter (NDIS VBD Client)'; & $card 'SLOT 1 Port 1' 8 'Example 10Gb Adapter (NDIS VBD Client) #2'
    if ($world.Looks -ge $world.Late) { & $card 'NIC1' 9 'Example 25Gb Adapter' }
    & $card 'Ethernet' 10 'Remote NDIS Compatible Device'; & $card 'Ethernet 2' 11 'Example USB Ethernet Adapter'
}
function Get-NetIPAddress {
    [CmdletBinding()] param([int]$InterfaceIndex, $AddressFamily, $IPAddress)
    foreach ($one in @($world.Ip[$InterfaceIndex])) {
        $from, $ip = $one -split ' '
        if (-not $IPAddress -or $ip -eq $IPAddress) { [pscustomobject]@{ On = $InterfaceIndex; PrefixOrigin = $from; IPAddress = $ip } }
    }
}
function Set-NetIPInterface { [CmdletBinding()] param($InterfaceIndex, $AddressFamily, $Dhcp) $world.Off += "$InterfaceIndex $Dhcp" }
function Remove-NetIPAddress {
    [CmdletBinding()] param([Parameter(ValueFromPipeline)]$One, [switch]$Confirm)
    process { $world.Ip[[int]$One.On] = @($world.Ip[[int]$One.On] | Where-Object { $_ -notlike "* $($One.IPAddress)" }) }
}
function New-NetIPAddress {
    [CmdletBinding()] param([int]$InterfaceIndex, $IPAddress, $PrefixLength, $DefaultGateway)
    if ($world.Refused) { $world.Ip[$InterfaceIndex] = @('WellKnown 169.254.7.7'); Write-Error 'The object already exists.'; return }
    $world.Ip[$InterfaceIndex] = @("Manual $IPAddress")
}
function Get-NetRoute { [CmdletBinding()] param($InterfaceIndex, $DestinationPrefix) [pscustomobject]@{ On = $InterfaceIndex } }
function Remove-NetRoute { [CmdletBinding()] param([Parameter(ValueFromPipeline)]$One, [switch]$Confirm) process { $world.Out += $One.On } }
function Set-DnsClientServerAddress { [CmdletBinding()] param($InterfaceIndex, $ServerAddresses) }
function Start-Sleep { [CmdletBinding()] param($Seconds) }
'@
        $plan = @{ Address = '10.10.50.11'; Prefix = 24; Gateway = '10.10.50.1'; Dns = @('10.10.50.2'); Mac = '02:00:00:00:01:A7'
            Alive = 'http://10.10.50.5:47311/w/alive'; Wizard = '10.10.50.5' }
        $end = '"off: $($world.Off -join ", "); ways out gone: $($world.Out -join ", ")"' + "`r`n" +
            '@(7, 8, 9, 10, 11 | ForEach-Object { "$_ [$($world.Ip[$_] -join ", ")]" }) -join " "'
        $run = {
            param([string]$Set, [string[]]$Lines)
            $shell = [powershell]::Create()
            try { @($shell.AddScript((@($stand, $Set) + $Lines + @(Get-InstallFirstOtherLines) + $end) -join "`r`n").Invoke() | ForEach-Object { "$_" }) }
            finally { $shell.Dispose() }
        }
        $network = @(Get-InstallFirstNetworkLines -Plan $plan)
        foreach ($late in 1, 2) {
            (& $run "`$world.Late = $late" $network) | Should -Be @('port: SLOT 1 Port 2 Up', 'DHCP is off on: SLOT 1 Port 1', 'DHCP is off on: NIC1',
                'off: 7 Disabled, 8 Disabled, 9 Disabled; ways out gone: 8, 9',
                '7 [Manual 10.10.50.11] 8 [] 9 [Manual 10.71.1.9] 10 [Dhcp 169.254.1.10] 11 [Dhcp 169.254.1.11]') -Because (
                "the card for storage shows at look $late")
        }
        $as = '8 [Dhcp 10.10.50.108] 9 [Dhcp 10.10.50.109, Manual 10.71.1.9] 10 [Dhcp 169.254.1.10] 11 [Dhcp 169.254.1.11]'
        (& $run '$world.Refused = $true' $network) | Should -Be @('port: SLOT 1 Port 2 Up', 'off: 7 Disabled; ways out gone: ',
            "7 [WellKnown 169.254.7.7] $as") -Because (
            'the server can be reached at the address that DHCP gave to another port, and at no address that Windows gave itself')
        (& $run '$port = $null; $ip = "10.10.50.11"') | Should -Be @('off: ; ways out gone: ', "7 [Dhcp 10.10.50.107] $as") -Because (
            'without the management port the server would have no address at all')
        $whole = Get-InstallFirstText -Plan $plan
        $whole.IndexOf('$rest = @()') | Should -BeGreaterThan $whole.IndexOf('New-NetIPAddress') -Because 'the management port has its address by then'
        $whole.IndexOf('$rest = @()') | Should -BeLessThan $whole.IndexOf('TcpClient')
    }
}
