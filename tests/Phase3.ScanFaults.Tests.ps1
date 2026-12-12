# Phase 3 (the scan), part 2: what a side that cannot be read does to the phase, and what the scan file records of the scan.
# A node whose VMs cannot be read is a FAIL line ("could not be scanned ... its VMs are missing from the scan") and ends the phase with
# exit 1 after the scan is saved; a cluster that cannot be read fails step 3.2 (exit 3), so nothing is saved. The scan file keeps
# meta.accountBlock.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 3: a side that cannot be read' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $script:Cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24'; DriveLetter = 'V' }
        $script:Scan = { Clear-HVRun; return (Get-HVExit (Invoke-PhaseScan -Cfg $script:Cfg)) }
        $script:Saved = { return (Get-Content -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.scan.json') -Raw | ConvertFrom-Json) }
        $script:Has = { param($Name) return (Test-Path -LiteralPath (Join-Path (Get-HVFolder) $Name)) }
    }

    Context 'a node whose VMs cannot be read' {
        BeforeEach { $global:HVWorld.VmRowsFail = @('azl-n2.corp.example') }
        It 'a FAIL line says its VMs are missing from the scan, the others are scanned, exit 1' {
            & $script:Scan | Should -Be 1
            (Get-HVLineMatch '^FAIL AZL-N2 could not be scanned \(cannot reach azl-n2\.corp\.example \(WinRM\)\): its VMs are missing from the scan\.$').Count |
                Should -Be 1
            (Get-HVLineMatch '^INFO AZL-N1: 3 VM\(s\)$').Count | Should -Be 1; (Get-HVLineMatch '^INFO AZL-N3: 2 VM\(s\)$').Count | Should -Be 1
            (Get-HVLineMatch '^OK checked: AZL-OLD: 2 of 3 node\(s\) scanned, 5 VM\(s\); the VMs of the other node\(s\) are missing$').Count | Should -Be 1
        }
        It 'the phase ends with the one WARN that the scan is not complete, not with the OK line, and exit 1' {
            & $script:Scan | Should -Be 1
            $warn = '^WARN Phase 3 is not complete: a part of the cluster could not be read \(see the FAIL lines above\)\. What was read is saved\. ' +
                'Nothing was changed on this host or on the cluster\.$'
            (Get-HVLineMatch $warn).Count | Should -Be 1
            (Get-HVLineMatch '^OK Phase 3 is complete').Count | Should -Be 0
        }
        It 'the scan is saved with the node marked as not scanned and its error; the VM list has the VMs of the others' {
            $null = & $script:Scan
            $s = & $script:Saved
            $n2 = @($s.nodes | Where-Object { $_.name -eq 'AZL-N2' })[0]
            $n2.scanned | Should -BeFalse; $n2.error | Should -Be 'cannot reach azl-n2.corp.example (WinRM)'; $n2.vms | Should -Be 0
            @($s.nodes | Where-Object { $_.scanned }).Count | Should -Be 2
            @(Import-Csv -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.vms.csv') -UseCulture | Where-Object computer -eq 'AZL-N3').Count | Should -Be 2
        }
    }

    Context 'a node that is Down' {
        It 'it is not scanned: a WARN, exit 0, the latency of the other two is read' {
            Add-HVCluster -W $global:HVWorld -States @('0', '1', '0')
            Set-HVLinkDone -W $global:HVWorld
            $global:HVWorld.Nodes['azl-n1.corp.example'].VMs = @((New-HVClusterVm -Name 'APP-WEB01' -Cpu 4 -MemGB 16))
            & $script:Scan | Should -Be 0
            (Get-HVLineMatch '^WARN AZL-N2 is Down: its VMs are not scanned\.$').Count | Should -Be 1
            Get-HVCallCount 'Get-PathLatency' | Should -Be 2
            $n2 = @((& $script:Saved).nodes | Where-Object { $_.name -eq 'AZL-N2' })[0]
            $n2.state | Should -Be 'Down'; $n2.scanned | Should -BeFalse
        }
    }

    Context 'a cluster or a host that cannot be read ends the phase at its step' {
        It 'a cluster that cannot be read: FAIL, step 3.2 fails, exit 3, the later steps are left, nothing is saved' {
            $global:HVWorld.ClusterResult = @{ Error = "'AZL-OLD' was not found in DNS."; Name = ''; Fqdn = ''; Domain = ''; Nodes = @() }
            & $script:Scan | Should -Be 3
            (Get-HVLineMatch "^FAIL The cluster: 'AZL-OLD' was not found in DNS\.$").Count | Should -Be 1
            $step = "^FAIL Step 3\.2 The cluster failed: the step ran, but its result is not there: the cluster could not be read: 'AZL-OLD' was not found"
            (Get-HVLineMatch $step).Count | Should -Be 1
            (Get-HVConsoleMatch '^  3\.2 +The cluster +FAIL +\d\d:\d\d').Count | Should -Be 1
            (Get-HVConsoleMatch '^  3\.3 +The path +LEFT').Count | Should -Be 1
            (Get-HVConsoleMatch '^  3\.4 +Transfer test +LEFT').Count | Should -Be 1
            (Get-HVConsoleMatch '^  3\.5 +Save +LEFT').Count | Should -Be 1
            & $script:Has 'HyperV-Node.scan.json' | Should -BeFalse; & $script:Has 'HyperV-Node.vms.csv' | Should -BeFalse
        }
        It 'no node could be scanned: step 3.2 fails, exit 3' {
            $global:HVWorld.VmRowsFail = @('azl-n1.corp.example', 'azl-n2.corp.example', 'azl-n3.corp.example')
            & $script:Scan | Should -Be 3
            (Get-HVLineMatch '^FAIL AZL-N\d could not be scanned').Count | Should -Be 3
            (Get-HVLineMatch 'AZL-OLD: 0 of 3 node\(s\) scanned, 0 VM\(s\)').Count | Should -Be 1
            & $script:Has 'HyperV-Node.scan.json' | Should -BeFalse
        }
        It 'the hardware of this host cannot be read: step 3.1 fails, exit 3, the cluster is not read' {
            Mock Get-CimInstance { throw 'WMI is broken' } -ParameterFilter { $ClassName -eq 'Win32_Processor' -and -not $ComputerName }
            & $script:Scan | Should -Be 3
            (Get-HVLineMatch "^FAIL Step 3\.1 This host failed: .*this host's hardware could not be read \(WMI is broken\)").Count | Should -Be 1
            Get-HVCallCount 'Find-Cluster' | Should -Be 0
            & $script:Has 'HyperV-Node.scan.json' | Should -BeFalse
        }
    }

    Context 'what the scan file records of the scan' {
        It 'the account and the time of the scan, and meta.accountBlock as the scan found it' {
            Mock Get-AccountDelegationBlock { 'is marked "Account is sensitive and cannot be delegated"' }
            $null = & $script:Scan
            $m = (& $script:Saved).meta
            $m.script | Should -Be $script:ScriptVersion; $m.account | Should -Be 'CORP\hvadmin'
            $m.accountBlock | Should -Be 'is marked "Account is sensitive and cannot be delegated"'
            $m.scannedAt | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d$'
        }
        It 'no block: accountBlock is saved as an empty text' {
            Mock Get-AccountDelegationBlock { '' }
            $null = & $script:Scan
            (& $script:Saved).meta.accountBlock | Should -BeExactly ''
        }
        It 'the keys of the scan file keep their order: meta, host, cluster, nodes, volumes, vms, path' {
            $null = & $script:Scan
            (& $script:Saved).PSObject.Properties.Name -join ',' | Should -Be 'meta,host,cluster,nodes,volumes,vms,path'
        }
    }
}
