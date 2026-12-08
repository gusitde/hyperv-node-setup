# The scan (phase 3), part 8: the transfer test against one node: Measure-TransferPath with the passes mocked (Measure-FileRate
# returns @{ MBps; Direct }), the checks before it writes anything (Get-TransferBlock), the cap at the link speed. There is one read
# pass; the result keys are measured, node, sizeMB, diskWriteMBps, uploadMBps, downloadMBps, error, direct, capped; 1 Gbps = 119.209 MB/s.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # Install-HVMocks mocks Measure-TransferPath; this file tests the real one, taken before any mock.
    $script:RealMeasure = Get-Command -Name Measure-TransferPath -CommandType Function
}
AfterAll { Restore-HVEnvironment }

Describe 'Scan: the transfer test against one node' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $script:Cfg = New-HVCfg -Extra @{ DriveLetter = 'V' }
        $script:Run = {
            param([double]$Link = 0, [int]$Size = 8, $Config = $script:Cfg)
            return (& $script:RealMeasure -Cfg $Config -NodeName 'AZL-N1' -NodeFqdn 'azl-n1.corp.example' -LinkGbps $Link -SizeMB $Size)
        }
        Mock Measure-FileRate { Add-HVCall "Rate:$Mode"; @{ MBps = 905.2; Direct = $true } }
        Mock Measure-FileRate { Add-HVCall "Rate:$Mode"; @{ MBps = 310.5; Direct = $true } } -ParameterFilter { $Path -like 'V:\*' }
        Mock Measure-FileRate { Add-HVCall "Rate:$Mode"; @{ MBps = 880.4; Direct = $true } } -ParameterFilter { $Mode -eq 'read' }
    }

    Context 'the three passes' {
        It 'writes the test file here, sends one to the node, reads it back (one read), and returns the rates' {
            $r = & $script:Run
            $r.measured | Should -BeTrue; $r.node | Should -Be 'AZL-N1'; $r.sizeMB | Should -Be 8
            $r.diskWriteMBps | Should -Be 310.5; $r.uploadMBps | Should -Be 905.2; $r.downloadMBps | Should -Be 880.4
            $r.error | Should -BeExactly ''; $r.direct | Should -BeTrue; $r.capped | Should -BeFalse
            Get-HVCallCount 'Rate:read' | Should -Be 1; Get-HVCallCount 'Rate:write' | Should -Be 2
            Should -Invoke Measure-FileRate -ParameterFilter { $Path -like 'V:\HVNode-speedtest-*.tmp' -and $Mode -eq 'write' -and $SizeMB -eq 8 }
            Should -Invoke Measure-FileRate -ParameterFilter { $Path -like '\\azl-n1.corp.example\ADMIN$\Temp\HVNode-speedtest-*.tmp' -and $Mode -eq 'write' }
            Should -Invoke Measure-FileRate -ParameterFilter { $Path -like '\\azl-n1.corp.example\ADMIN$\Temp\HVNode-speedtest-*.tmp' -and $Mode -eq 'read' }
        }
        It 'the result keeps its keys in order (it becomes JSON); left comes last and is not part of the scan' {
            @((& $script:Run).Keys) -join ',' | Should -Be 'measured,node,sizeMB,diskWriteMBps,uploadMBps,downloadMBps,error,direct,capped,left'
        }
        It 'the default size is 1024 MB' {
            $null = & $script:RealMeasure -Cfg $script:Cfg -NodeName 'AZL-N1' -NodeFqdn 'azl-n1.corp.example'
            Should -Invoke Measure-FileRate -ParameterFilter { $Mode -eq 'write' -and $SizeMB -eq 1024 }
        }
        It 'an upload that fails: not measured, no read pass, the error names the administrative share and TCP 445' {
            Mock Measure-FileRate { Add-HVCall "Rate:$Mode"; @{ MBps = 0.0; Direct = $false } } -ParameterFilter { $Path -like '\\*' }
            $r = & $script:Run
            $r.measured | Should -BeFalse; $r.downloadMBps | Should -Be 0; $r.uploadMBps | Should -Be 0
            $r.error | Should -Match 'ADMIN\$ must be open to this account, on TCP 445'
            $r.error | Should -Match 'could not be written to or read from AZL-N1'
            Get-HVCallCount 'Rate:read' | Should -Be 0
        }
        It 'a pass that could not leave the file cache out: direct is false' {
            Mock Measure-FileRate { Add-HVCall "Rate:$Mode"; @{ MBps = 880.4; Direct = $false } } -ParameterFilter { $Mode -eq 'read' }
            $r = & $script:Run
            $r.direct | Should -BeFalse; $r.measured | Should -BeTrue
        }
        It 'a figure above what the link carries is cut to the link speed, and says so: 1 Gbps = 119.2 MB/s' {
            $r = & $script:Run 1
            $r.uploadMBps | Should -Be 119.2; $r.downloadMBps | Should -Be 119.2; $r.capped | Should -BeTrue
            $r.diskWriteMBps | Should -Be 310.5 -Because 'the data volume is not a network figure'
        }
        It 'a figure under the link speed is kept: 10 Gbps carries 1192.1 MB/s' {
            $r = & $script:Run 10
            $r.uploadMBps | Should -Be 905.2; $r.downloadMBps | Should -Be 880.4; $r.capped | Should -BeFalse
        }
    }

    Context 'the test files are deleted, also when a pass throws' {
        It 'both folders are cleaned before and after' {
            Mock Remove-TransferFiles { Add-HVCall 'Clean' }
            $null = & $script:Run
            Should -Invoke Remove-TransferFiles -Times 2 -Exactly -ParameterFilter { $Folder -eq 'V:\' }
            Should -Invoke Remove-TransferFiles -Times 2 -Exactly -ParameterFilter { $Folder -eq '\\azl-n1.corp.example\ADMIN$\Temp' }
        }
        It 'the result key left holds what the two clean-ups after the test return, and nothing of the two before it' {
            Mock Remove-TransferFiles {
                if ($Quiet) { return @('left-from-before') }
                if ($Folder -eq 'V:\') { return @('V:\HVNode-speedtest-aaaa1111.tmp') }
                return @('node-folder (not checked)')
            }
            $r = & $script:Run
            @($r.left) | Should -Be @('V:\HVNode-speedtest-aaaa1111.tmp', 'node-folder (not checked)')
            @($r.Keys)[-1] | Should -Be 'left'
        }
        It 'when everything is deleted the key left is an empty list' {
            Mock Remove-TransferFiles { Add-HVCall 'Clean'; @() }
            $r = & $script:Run
            $r.Contains('left') | Should -BeTrue
            @($r.left).Count | Should -Be 0
        }
        It 'a pass that throws: the error goes on, and the files are still deleted' {
            Mock Remove-TransferFiles { Add-HVCall 'Clean' }
            Mock Measure-FileRate { throw 'disk gone' } -ParameterFilter { $Mode -eq 'read' }
            { & $script:Run } | Should -Throw 'disk gone'
            Get-HVCallCount 'Clean' | Should -Be 4
        }
    }
}
