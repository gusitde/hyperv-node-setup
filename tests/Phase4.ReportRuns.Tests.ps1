# Phase 4 (the report), part 3: the report from the saved scan is the same every time and reads no server; the page that cannot be
# written; the desktop; phases 3 and 4 through the launcher; zero changing calls in every run.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 4: the same report, no server touched' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $script:Page = Join-Path (Get-HVFolder) 'HyperV-Node.report.html'
        $script:ReadCalls = @('Get-CimInstance', 'Get-VM', 'Get-VMHost', 'Get-VHD', 'Get-VMHardDiskDrive', 'Get-VMNetworkAdapter', 'Get-VMProcessor',
            'Get-VMSnapshot', 'Get-VMDvdDrive', 'Get-VMHostSupportedVersion', 'Get-VMMigrationNetwork', 'Get-Volume', 'Test-TcpPort',
            'Test-InboundPortOpen', 'Get-PathLatency', 'Find-Cluster', 'Get-DirectoryComputer', 'Get-ClusterStorageHealth')
    }

    Context 'the saved scan is all it reads' {
        It 'phase 4 in a world with nothing in it (no role, no VM): the report is made, with 0 CIM, Get-VM and Get-VMHost calls' {
            Invoke-HVTestScan | Should -Be 0
            $copy = Join-Path ([System.IO.Path]::GetTempPath()) ('hvscan-' + [guid]::NewGuid().ToString('N') + '.json')
            Copy-Item -LiteralPath (Get-ScanFilePath) -Destination $copy
            try {
                Reset-HV -Kind 'blank'
                Install-HVMocks
                Install-HVMocksExtraScan
                Copy-Item -LiteralPath $copy -Destination (Get-ScanFilePath)
            }
            finally { Remove-Item -LiteralPath $copy -Force }
            Invoke-HVTestReport | Should -Be 0
            @(Get-HVReadCalls).Count | Should -Be 0
            foreach ($name in $script:ReadCalls) { Get-HVCallCount $name | Should -Be 0 -Because $name }
            Get-HVCallCount 'Read-Answer' | Should -Be 0
            @(Get-HVChangeCalls).Count | Should -Be 0
            Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.report.html') | Should -BeTrue
        }
    }

    Context 'again from the same scan' {
        BeforeEach { Invoke-HVTestScan | Should -Be 0 }
        It 'phase 4 run twice gives the same figures, the same findings and the same page' {
            Invoke-HVTestReport | Should -Be 0
            $first = Get-HVSavedReport
            $hash = (Get-FileHash -LiteralPath $script:Page).Hash
            $lines = @($global:HVLines | Where-Object { $_ -notmatch 'is in .*report\.html|checked: the page is there' })
            Invoke-HVTestReport | Should -Be 0
            $second = Get-HVSavedReport
            ($second.fit | ConvertTo-Json) | Should -Be ($first.fit | ConvertTo-Json)
            ($second.estimate | ConvertTo-Json) | Should -Be ($first.estimate | ConvertTo-Json)
            ($second.checks | ConvertTo-Json -Depth 5) | Should -Be ($first.checks | ConvertTo-Json -Depth 5)
            (Get-FileHash -LiteralPath $script:Page).Hash | Should -Be $hash
            @($global:HVLines | Where-Object { $_ -notmatch 'is in .*report\.html|checked: the page is there' }) | Should -Be $lines
        }
        It 'the scan is not changed by the report: its bytes are the same after phase 4' {
            $before = (Get-FileHash -LiteralPath (Get-ScanFilePath)).Hash
            $null = Invoke-HVTestReport
            (Get-FileHash -LiteralPath (Get-ScanFilePath)).Hash | Should -Be $before
        }
        It 'the page is also made without the world: a changed world does not change the report' {
            $null = Invoke-HVTestReport
            $first = Get-HVSavedReport
            $global:HVWorld.Cpus = 4; $global:HVWorld.Ram = [int64]16GB
            $global:HVWorld.Nodes['azl-n1.corp.example'].VMs = @()
            $null = Invoke-HVTestReport
            ((Get-HVSavedReport).fit | ConvertTo-Json) | Should -Be ($first.fit | ConvertTo-Json)
        }
    }

    Context 'the page and the desktop' {
        BeforeEach { $script:OldRoot = $env:SystemRoot; $env:SystemRoot = 'C:\Windows'; Invoke-HVTestScan | Should -Be 0 }
        AfterEach { $env:SystemRoot = $script:OldRoot }
        It 'a template that is not there: step 4.4 fails, exit 3, a WARN says why' {
            Mock Get-ReportTemplatePath { Join-Path (Get-HVFolder) 'no-template.html' }
            Invoke-HVTestReport | Should -Be 3
            (Get-HVLineMatch '^WARN REPORT-TEMPLATE\.html is not next to the script').Count | Should -Be 1
            (Get-HVLineMatch '^FAIL Step 4\.4 Report page failed: the report page could not be written$').Count | Should -Be 1
            (Get-HVConsoleMatch '^  4\.4 +Report page +FAIL +\d\d:\d\d').Count | Should -Be 1
            (Get-HVLineMatch '^OK Phase 4 is complete').Count | Should -Be 0
        }
        It 'a server with a desktop opens the page through explorer.exe with the page as a quoted argument, one without does not' {
            Mock Start-Process { Add-HVCall 'Start-Process' }
            $null = Invoke-HVTestReport
            Get-HVCallCount 'Start-Process' | Should -Be 0
            $global:HVDesktop = $true
            $null = Invoke-HVTestReport
            Get-HVCallCount 'Start-Process' | Should -Be 1
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
                $FilePath -eq 'C:\Windows\explorer.exe' -and $ArgumentList -eq ('"' + $script:Page + '"')
            }
        }
        It 'a page that cannot be opened is not an error' {
            Mock Start-Process { throw 'no browser' }
            $global:HVDesktop = $true
            Invoke-HVTestReport | Should -Be 0
        }
    }

    Context 'through the launcher: -Phase 3 and -Phase 4' {
        It 'the scan and the report one after the other change nothing, on either side' {
            $bound = @{ Phase = 3; ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24'; DriveLetter = 'V'; SwitchName = 'ExtSwitch'
                NetAdapterName = @('Port1') }
            Get-HVExit (Invoke-HyperVNode -Bound $bound) | Should -Be 0
            $bound.Phase = 4
            Get-HVExit (Invoke-HyperVNode -Bound $bound) | Should -Be 0
            @(Get-HVChangeCalls).Count | Should -Be 0; @($global:HVAdCalls).Count | Should -Be 0
            Test-Path -LiteralPath $script:Page | Should -BeTrue
            (Get-HVLineMatch '^OK Phase 3 is complete').Count | Should -Be 1; (Get-HVLineMatch '^OK Phase 4 is complete').Count | Should -Be 1
        }
    }
}
