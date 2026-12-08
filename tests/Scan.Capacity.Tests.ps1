# The scan (phase 3), part 1: the hardware of a computer and the figures the sizing starts from: Get-ComputerCapacity,
# Format-Number, Format-GB, Get-VMMemoryNeedGB and the policy values.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Scan: the capacity of a computer' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
    }

    Context 'Get-ComputerCapacity' {
        It 'this host: processors, memory in GB (free from KB), the fastest connected physical link, the CPU' {
            $physical = @{ ConnectorPresent = $true; Virtual = $false; MediaConnectState = 1 }
            $nics = @(10e9, 25e9) | ForEach-Object { [pscustomobject]($physical + @{ Speed = $_ }) }
            $nics += [pscustomobject]@{ ConnectorPresent = $true; Virtual = $true; MediaConnectState = 1; Speed = 100e9 }
            $nics += [pscustomobject]@{ ConnectorPresent = $true; Virtual = $false; MediaConnectState = 2; Speed = 100e9 }
            $nics += [pscustomobject]@{ ConnectorPresent = $false; Virtual = $false; MediaConnectState = 1; Speed = 100e9 }
            $global:HVWorld.HostNics = $nics
            $c = Get-ComputerCapacity
            $c.known | Should -BeTrue; $c.error | Should -BeExactly ''
            $c.logical | Should -Be 32; $c.memoryGB | Should -Be 256; $c.memoryFreeGB | Should -Be 128
            $c.nicGbps | Should -Be 25; $c.sockets | Should -Be 2; $c.cores | Should -Be 32
            $c.cpuModel | Should -Be 'Intel(R) Xeon(R) Gold 6430 CPU @ 2.10GHz'; $c.cpuVendor | Should -Be 'GenuineIntel'
            $c.cpuId | Should -Be 'Intel64 Family 6 Model 143 Stepping 8'
            $c.os | Should -Be 'Windows Server 2022 Datacenter'; $c.build | Should -Be '20348'
        }
        It 'a node: asked with -ComputerName, its own figures' {
            $c = Get-ComputerCapacity -ComputerName 'azl-n1.corp.example'
            Should -Invoke Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' -and $ComputerName -eq 'azl-n1.corp.example' }
            $c.logical | Should -Be 96; $c.memoryGB | Should -Be 384; $c.memoryFreeGB | Should -Be 96; $c.nicGbps | Should -Be 25
            $c.os | Should -Be 'Microsoft Azure Stack HCI'; $c.cpuId | Should -Be 'Intel64 Family 6 Model 85 Stepping 7'
        }
        It 'a failure gives known false with the first line of the error' {
            Mock Get-CimInstance { throw "RPC server is unavailable`nsecond line" } -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }
            $c = Get-ComputerCapacity -ComputerName 'azl-n1.corp.example'
            $c.known | Should -BeFalse; $c.error | Should -Be 'RPC server is unavailable'
        }
        It 'the memory of the system that cannot be read: known false, the processors stay zero' {
            Mock Get-CimInstance { throw 'no operating system class' } -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' }
            $c = Get-ComputerCapacity
            $c.known | Should -BeFalse; $c.error | Should -Be 'no operating system class'; $c.memoryGB | Should -Be 0
        }
        It 'a network query that fails: nicGbps 0, the rest still known' {
            Mock Get-CimInstance { throw 'no standard cim' } -ParameterFilter { $ClassName -eq 'MSFT_NetAdapter' }
            $c = Get-ComputerCapacity
            $c.known | Should -BeTrue; $c.nicGbps | Should -Be 0; $c.logical | Should -Be 32
        }
    }

    Context 'Format-Number and Format-GB: the figures as the report writes them' {
        BeforeEach {
            $script:Culture = [System.Threading.Thread]::CurrentThread.CurrentCulture
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('de-DE')
        }
        AfterEach { [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:Culture }
        It 'a point and thousands separators whatever the language of the server' {
            Format-Number 1234.5 1 | Should -Be '1,234.5'
            Format-Number 1234567 | Should -Be '1,234,567'
            Format-Number 0.5 2 | Should -Be '0.50'
        }
        It 'Format-GB: GB below 1024, TB with two decimals from 1024, a question mark when unknown' {
            Format-GB 607 | Should -Be '607 GB'
            Format-GB 1023.4 | Should -Be '1,023 GB'
            Format-GB 1024 | Should -Be '1.00 TB'
            Format-GB 6519.1 | Should -Be '6.37 TB'
            Format-GB $null | Should -Be '?'
        }
    }

    Context 'Get-VMMemoryNeedGB' {
        It 'start-up memory plus 32 MB for the first GB and 8 MB for each further GB: <Name>' -ForEach @(
            @{ Name = '8 GB static'; Vm = @{ memoryGB = 8; dynamic = $false; memAssignedGB = 8 }; Want = 8.09 }
            @{ Name = '1 GB'; Vm = @{ memoryGB = 1; dynamic = $false; memAssignedGB = 1 }; Want = 1.03 }
            @{ Name = '0.5 GB rounds up to one GB of overhead'; Vm = @{ memoryGB = 0.5; dynamic = $false; memAssignedGB = 0.5 }; Want = 0.53 }
            @{ Name = '128 GB'; Vm = @{ memoryGB = 128; dynamic = $false; memAssignedGB = 128 }; Want = 129.02 }
            @{ Name = 'dynamic, assigned larger: uses assigned'; Vm = @{ memoryGB = 4; dynamic = $true; memAssignedGB = 6 }; Want = 6.07 }
            @{ Name = 'dynamic, assigned smaller: uses start-up'; Vm = @{ memoryGB = 4; dynamic = $true; memAssignedGB = 2 }; Want = 4.05 }
            @{ Name = 'static, assigned larger is ignored'; Vm = @{ memoryGB = 4; dynamic = $false; memAssignedGB = 6 }; Want = 4.05 }
        ) { Get-VMMemoryNeedGB ([pscustomobject]$Vm) | Should -Be $Want }
    }

    Context 'the policy' {
        It 'the policy values' {
            $script:FitPolicy.ComfortPercent | Should -Be 80; $script:FitPolicy.CpuRatio | Should -Be 4; $script:FitPolicy.HostReserveGB | Should -Be 8
            $script:FitPolicy.RateEfficiency | Should -Be 80; $script:FitPolicy.AssumedLinkPercent | Should -Be 30
        }
        It 'one gigabit per second is 119.209 MB per second' {
            $script:MBPerGbps | Should -Be 119.209
        }
    }
}
