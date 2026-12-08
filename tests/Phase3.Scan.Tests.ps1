# Phase 3 (the scan): Invoke-PhaseScan reads both sides and saves HyperV-Node.scan.json and HyperV-Node.vms.csv. Exit codes:
# 0 done, 1 Hyper-V is not running or a node could not be read in full, 3 a step failed.
# Steps: 3.1 This host, 3.2 The cluster, 3.3 The path, 3.4 Transfer test, 3.5 Save. Without a cluster name 3.2 and 3.4 are left out.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 3: the scan' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $script:Cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24'; DriveLetter = 'V' }
        $script:Scan = { param($Cfg = $script:Cfg) Clear-HVRun; return (Get-HVExit (Invoke-PhaseScan -Cfg $Cfg)) }
        $script:Saved = { return (Get-Content -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.scan.json') -Raw | ConvertFrom-Json) }
        $script:Csv = { return @(Import-Csv -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.vms.csv') -UseCulture) }
    }

    Context 'Hyper-V is not running' {
        It 'FAIL, exit 1, nothing is read and nothing is saved' {
            Reset-HV -Kind 'blank'; Install-HVMocks; Install-HVMocksExtraScan
            & $script:Scan | Should -Be 1
            (Get-HVLineMatch '^FAIL Hyper-V is not running on this host: phase 1 first\.$').Count | Should -Be 1
            @(Get-HVReadCalls).Count | Should -Be 0
            Test-Path (Join-Path (Get-HVFolder) 'HyperV-Node.scan.json') | Should -BeFalse
        }
    }

    Context 'this host only: no cluster is named' {
        BeforeEach { $script:HostCfg = New-HVCfg -Extra @{ DriveLetter = 'V' } }
        It 'three steps (the cluster step and the transfer test are left out), exit 0, both files saved, nothing changed on either side' {
            & $script:Scan $script:HostCfg | Should -Be 0
            (Get-HVConsoleMatch 'STEP \d/3 +3\.1 +This host').Count | Should -Be 1
            (Get-HVConsoleMatch 'STEP \d/3 +3\.3 +The path').Count | Should -Be 1
            (Get-HVConsoleMatch 'STEP \d/3 +3\.5 +Save').Count | Should -Be 1
            (Get-HVConsoleMatch '3\.2 +The cluster').Count | Should -Be 0
            (Get-HVConsoleMatch '3\.4 +Transfer test').Count | Should -Be 0
            (Get-HVLineMatch '^OK Phase 3 is complete\. Nothing was changed on this host or on the cluster\.$').Count | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            Get-HVCallCount 'Find-Cluster' | Should -Be 0; Get-HVCallCount 'Get-DirectoryComputer' | Should -Be 0
        }
        It 'this host and its VM: the table, the VM list (one VM, side host) and the scan file' {
            & $script:Scan $script:HostCfg | Should -Be 0
            (Get-HVConsoleMatch '^==== VMS ON THIS HOST \(HV-NODE-01\)').Count | Should -Be 1
            (Get-HVConsoleMatch 'VMS ON THE CLUSTER').Count | Should -Be 0
            $csv = & $script:Csv
            $csv.Count | Should -Be 1; $csv[0].name | Should -Be 'VM01'; $csv[0].side | Should -Be 'host'
            $s = & $script:Saved
            $s.cluster.name | Should -BeExactly ''; @($s.nodes).Count | Should -Be 0; @($s.vms).Count | Should -Be 0; @($s.host.vms).Count | Should -Be 1
            $saved = '^OK checked: the scan is saved in .*HyperV-Node\.scan\.json; the VM list is in .*HyperV-Node\.vms\.csv \(opens in Excel\)'
            (Get-HVLineMatch $saved).Count | Should -Be 1
        }
        It 'no node to measure with: the transfer test is not offered and nothing is asked' {
            & $script:Scan $script:HostCfg | Should -Be 0
            Get-HVCallCount 'Read-Answer' | Should -Be 0; Get-HVCallCount 'Measure-TransferPath' | Should -Be 0
            (& $script:Saved).path.measured | Should -BeFalse
        }
        It 'the steps are checked and the table shows each as OK' {
            $null = & $script:Scan $script:HostCfg
            foreach ($id in '3.1', '3.3', '3.5') { (Get-HVConsoleMatch "^  $([regex]::Escape($id)) +\S.* +OK +\d\d:\d\d").Count | Should -Be 1 -Because $id }
        }
    }

    Context 'with a cluster: every node that is Up is scanned' {
        It 'five steps in order, exit 0, the VM list has the cluster VMs first and then this host' {
            & $script:Scan | Should -Be 0
            foreach ($id in '3.1', '3.2', '3.3', '3.4', '3.5') { (Get-HVConsoleMatch "STEP \d/5 +$([regex]::Escape($id)) ").Count | Should -Be 1 -Because $id }
            (Get-HVConsoleMatch '^==== VMS ON THE CLUSTER AZL-OLD').Count | Should -Be 1
            $csv = & $script:Csv
            $csv.Count | Should -Be 8
            @($csv | ForEach-Object { $_.side } | Select-Object -Unique) | Should -Be @('cluster', 'host')
            $csv[-1].name | Should -Be 'VM01'
        }
        It 'each node says how many VMs it has, and the step checks the sum' {
            $null = & $script:Scan
            (Get-HVLineMatch '^INFO AZL-N1: 3 VM\(s\)$').Count | Should -Be 1
            (Get-HVLineMatch '^INFO AZL-N3: 2 VM\(s\)$').Count | Should -Be 1
            (Get-HVLineMatch '^OK checked: AZL-OLD: 3 of 3 node\(s\) scanned, 7 VM\(s\)$').Count | Should -Be 1
            (Get-HVLineMatch '^OK checked: HV-NODE-01: 32 logical processors, 256 GB memory, V: 6\.37 TB \(3\.91 TB free\), 1 VM\(s\)$').Count | Should -Be 1
        }
        It 'the only question is the one before the transfer test; no change is made, the transfer test is not run on the default answer' {
            $null = & $script:Scan
            Get-HVCallCount 'Read-Answer' | Should -Be 1
            @(Get-HVChangeCalls).Count | Should -Be 0
            Get-HVCallCount 'Measure-TransferPath' | Should -Be 0
            @($global:HVAdCalls).Count | Should -Be 0
        }
        It 'storage health and the CSV volumes are read from the first scanned node only' {
            $null = & $script:Scan
            Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter { $ClassName -eq 'MSFT_VirtualDisk' }
            Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter { $ClassName -eq 'Win32_Volume' -and $Filter -eq "FileSystem='CSVFS'" }
            $s = & $script:Saved
            $s.volumes[0].name | Should -Be 'C:\ClusterStorage\Vol1'; $s.volumes[0].sizeGB | Should -Be 9000
            $s.cluster.storage.known | Should -BeTrue; $s.cluster.storage.virtualDisks | Should -Be 1
        }
        It 'the VMs are marked against this host before they are saved: the platform VM, version 9.9, the GPU device' {
            $null = & $script:Scan
            $csv = & $script:Csv
            (@($csv | Where-Object name -eq 'ERP-APP01')[0]).movable | Should -Be 'False'
            (@($csv | Where-Object name -eq 'GPU01')[0]).flags | Should -Match 'device'
            (@($csv | Where-Object name -like 'azl-old-arcbridge*')[0]).flags | Should -Match 'platform'
            (@($csv | Where-Object name -eq 'APP-SQL01')[0]).movable | Should -Be 'True'
            (@($csv | Where-Object name -eq 'FS01')[0]).flags | Should -Match 'compat'
        }
    }
}
