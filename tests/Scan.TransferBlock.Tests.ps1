# The scan (phase 3), part 9: what must hold before the transfer test writes anything (Get-TransferBlock), the free space of a node's
# system drive, and the closing of a result (Complete-TransferResult). New tests of code that no old test reached.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:RealMeasure = Get-Command -Name Measure-TransferPath -CommandType Function
    $script:SystemDrive = $env:SystemDrive
}
AfterAll {
    $env:SystemDrive = $script:SystemDrive
    Restore-HVEnvironment
}

Describe 'Scan: before the transfer test writes anything' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $env:SystemDrive = 'C:'
        $script:Block = {
            param([string]$Letter = 'V', [int]$Size = 8)
            return (Get-TransferBlock -Cfg @{ DriveLetter = $Letter } -NodeFqdn 'azl-n1.corp.example' -SizeMB $Size)
        }
    }
    AfterEach { $env:SystemDrive = $script:SystemDrive }

    Context 'Get-TransferBlock' {
        It 'everything holds: no reason' {
            & $script:Block | Should -BeExactly ''
        }
        It 'the data volume is the Windows drive: the test never writes there' {
            $env:SystemDrive = 'V:'
            & $script:Block | Should -Be 'the data volume is the Windows drive: the test never writes there'
        }
        It 'the data volume is not there' {
            & $script:Block 'Q' | Should -Be 'the data volume Q: was not found'
        }
        It 'less than twice the test file free on the data volume' {
            $global:HVWorld.Volumes['V'].SizeRemaining = [int64]15MB
            & $script:Block | Should -Be 'the data volume V: has less than 16 MB free'
        }
        It 'exactly twice the test file free is enough' {
            $global:HVWorld.Volumes['V'].SizeRemaining = [int64]16MB
            & $script:Block | Should -BeExactly ''
        }
        It 'the system drive of the node has less than 10 GB free: the test does not write there' {
            $global:HVWorld.NodeFree = [int64]9GB
            & $script:Block | Should -Be 'the system drive of the node has less than 10 GB free: the test does not write there'
        }
        It 'the system drive of the node has exactly 10 GB free: enough' {
            $global:HVWorld.NodeFree = [int64]10GB
            & $script:Block | Should -BeExactly ''
        }
        It 'the free space of the node cannot be read: that alone does not stop the test' {
            Mock Get-CimInstance { throw 'RPC server is unavailable' } -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' }
            & $script:Block | Should -BeExactly ''
        }
    }

    Context 'a reason ends the test before any file is made' {
        It 'the result says why, keeps the size, and no pass ran' {
            $global:HVWorld.NodeFree = [int64]1GB
            Mock Measure-FileRate { Add-HVCall 'Measure-FileRate'; @{ MBps = 1.0; Direct = $true } }
            $r = & $script:RealMeasure -Cfg @{ DriveLetter = 'V' } -NodeName 'AZL-N1' -NodeFqdn 'azl-n1.corp.example' -SizeMB 8
            $r.measured | Should -BeFalse; $r.sizeMB | Should -Be 8; $r.node | Should -Be 'AZL-N1'
            $r.error | Should -Match '^the system drive of the node has less than 10 GB free'
            Get-HVCallCount 'Measure-FileRate' | Should -Be 0
        }
    }

    Context 'Get-NodeSystemFreeBytes' {
        It 'the free bytes of the system drive of the node, asked for that drive' {
            Mock Get-CimInstance { [pscustomobject]@{ SystemDrive = 'D:' } } -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' }
            $global:HVWorld.NodeFree = [int64]50GB
            Get-NodeSystemFreeBytes -NodeFqdn 'azl-n1.corp.example' | Should -Be 50GB
            Should -Invoke Get-CimInstance -ParameterFilter {
                $ClassName -eq 'Win32_LogicalDisk' -and $Filter -eq "DeviceID='D:'" -and $ComputerName -eq 'azl-n1.corp.example'
            }
        }
        It 'a query that fails: $null' {
            Mock Get-CimInstance { throw 'access denied' } -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' }
            Get-NodeSystemFreeBytes -NodeFqdn 'azl-n1.corp.example' | Should -BeNullOrEmpty
        }
    }

    Context 'Complete-TransferResult' {
        BeforeEach {
            $script:Result = {
                param($Up, $Down, $Write = 100)
                return [ordered]@{ measured = $false; node = 'AZL-N1'; sizeMB = 8; diskWriteMBps = $Write; uploadMBps = $Up; downloadMBps = $Down
                    error = ''; direct = $true; capped = $false }
            }
        }
        It 'nothing came back: not measured, and the error names the node, ADMIN$ and TCP 445' {
            $r = & $script:Result 50 0
            Complete-TransferResult -Result $r -LinkGbps 10
            $r.measured | Should -BeFalse
            $r.error | Should -Be ('the test file could not be written to or read from AZL-N1 ' +
                '(its administrative share ADMIN$ must be open to this account, on TCP 445)')
        }
        It 'a rate came back: measured, no error' {
            $r = & $script:Result 50 60
            Complete-TransferResult -Result $r -LinkGbps 10
            $r.measured | Should -BeTrue; $r.error | Should -BeExactly ''; $r.capped | Should -BeFalse
        }
        It 'no link speed known: nothing is cut' {
            $r = & $script:Result 5000 6000
            Complete-TransferResult -Result $r -LinkGbps 0
            $r.uploadMBps | Should -Be 5000; $r.downloadMBps | Should -Be 6000; $r.capped | Should -BeFalse
        }
        It 'only the network figure above the link is cut: 2.5 Gbps carries 298 MB/s' {
            $r = & $script:Result 400 200 1000
            Complete-TransferResult -Result $r -LinkGbps 2.5
            $r.uploadMBps | Should -Be 298 -Because '2.5 x 119.209 = 298.0225, rounded to one decimal 298'
            $r.downloadMBps | Should -Be 200; $r.diskWriteMBps | Should -Be 1000; $r.capped | Should -BeTrue
        }
    }
}
