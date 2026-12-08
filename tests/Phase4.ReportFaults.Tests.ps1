# Phase 4 (the report), part 2: no usable scan, a scan that is not complete, a node missing from the scan, a host that was not read, the
# page that cannot be written; the report from the same scan twice; phase 4 reads no server. A node whose VMs cannot be read
# (missingNodes): the report never gives a plain yes; meta.accountBlock gives a WARN about the account.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 4: a report that cannot be made, or not in full' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $script:Page = Join-Path (Get-HVFolder) 'HyperV-Node.report.html'
        $script:Edit = { param([scriptblock]$Change) $j = Read-HVScanJson; & $Change $j; Write-HVScanJson $j }
        $script:Small = {
            $W = $global:HVWorld
            $W.Nodes['azl-n1.corp.example'].VMs = @((New-HVClusterVm -Name 'S1' -Cpu 2 -MemGB 4 -DiskGB 40 -UsedGB 10),
                (New-HVClusterVm -Name 'S2' -Cpu 2 -MemGB 4))
            $W.Nodes['azl-n2.corp.example'].VMs = @((New-HVClusterVm -Name 'S4' -Cpu 2 -MemGB 4))
            $W.Nodes['azl-n3.corp.example'].VMs = @((New-HVClusterVm -Name 'S3' -Cpu 2 -MemGB 4))
        }
    }

    Context 'no usable scan' {
        It 'no saved scan: FAIL, exit 1, no page' {
            Invoke-HVTestReport | Should -Be 1
            (Get-HVLineMatch '^FAIL Phase 4: there is no saved scan yet: choose phase 3 first\.$').Count | Should -Be 1
            (Get-HVConsoleMatch 'STEP \d/4').Count | Should -Be 0
            Test-Path -LiteralPath $script:Page | Should -BeFalse
        }
        It 'a scan file that is broken: FAIL with the path, exit 1' {
            [System.IO.File]::WriteAllText((Get-ScanFilePath), 'not { json')
            Invoke-HVTestReport | Should -Be 1
            (Get-HVLineMatch '^FAIL Phase 4: the saved scan .*HyperV-Node\.scan\.json cannot be read: choose phase 3 again\.$').Count | Should -Be 1
            Test-Path -LiteralPath $script:Page | Should -BeFalse
        }
        It 'a scan file that is not complete: its own sentence, exit 1' {
            [System.IO.File]::WriteAllText((Get-ScanFilePath), '{ "meta": { "script": "1" } }')
            Invoke-HVTestReport | Should -Be 1
            (Get-HVLineMatch '^FAIL Phase 4: the saved scan .*HyperV-Node\.scan\.json is not complete: choose phase 3 again\.$').Count | Should -Be 1
        }
        It 'a cluster that was not read in the saved scan: the page holds this host only, with the error as a FAIL finding' {
            Invoke-HVTestScan | Should -Be 0
            & $script:Edit { param($j) $j.cluster.error = 'refused'; $j.nodes = @(); $j.vms = @() }
            Invoke-HVTestReport | Should -Be 0
            $d = Get-HVSavedReport
            $d.cluster.error | Should -Be 'refused'; @($d.vms | Where-Object side -eq 'cluster').Count | Should -Be 0; @($d.vms).Count | Should -Be 1
            @($d.checks | Where-Object { $_.level -eq 'FAIL' -and $_.title -eq 'The cluster could not be read' }).Count | Should -Be 1
            (Get-HVLineMatch '^INFO Cluster ').Count | Should -Be 0
        }
    }

    Context 'this host only' {
        BeforeEach { Invoke-HVTestScan -HostOnly | Should -Be 0 }
        It 'no cluster: exit 0, the sides, no VM in the fit, one INFO finding, the page' {
            Invoke-HVTestReport | Should -Be 0
            (Get-HVLineMatch '^INFO From the scan of .*: HV-NODE-01$').Count | Should -Be 1
            (Get-HVLineMatch '^INFO Fit: no VM of the cluster is in the fit$').Count | Should -Be 1
            (Get-HVLineMatch '^INFO Findings: 0 FAIL, 0 WARN, 0 PASS, 1 INFO\.').Count | Should -Be 1
            (Get-HVLineMatch '^INFO Cluster ').Count | Should -Be 0
            Test-Path -LiteralPath $script:Page | Should -BeTrue
            @((Get-HVSavedReport).checks)[0].title | Should -Be 'No cluster is linked: only this host was scanned'
        }
        # With no VM in the fit nothing is counted (see Scan.FitTotals.Tests.ps1): step 4.1 says "0 of 0" and the page holds fitCount 0.
        It 'no VM in the fit: the step check says 0 of 0, and the page holds fitCount 0 with fitsAll true' {
            $null = Invoke-HVTestReport
            (Get-HVLineMatch '^OK checked: 0 of 0 VM\(s\) in the fit fit comfortably$').Count | Should -Be 1
            $f = (Get-HVSavedReport).fit
            $f.fitCount | Should -Be 0; $f.fitsAll | Should -BeTrue
        }
    }

    Context 'a node that is missing from the scan: never a plain yes' {
        It 'the VMs of a node could not be read: phase 3 ends with 1; the report says the fit counts the scanned VMs only' {
            & $script:Small
            $global:HVWorld.VmRowsFail = @('azl-n2.corp.example')
            Invoke-HVTestScan | Should -Be 1
            Invoke-HVTestReport | Should -Be 0
            (Get-HVLineMatch ('^WARN Fit: all 3 VM\(s\) fit comfortably on this host; 1 node\(s\) are missing from the scan, ' +
                'so this counts the scanned VMs only$')).Count | Should -Be 1
            (Get-HVLineMatch '^OK Fit: ').Count | Should -Be 0
            $d = Get-HVSavedReport
            $d.cluster.missingNodes | Should -Be 1; $d.fit.fitsAll | Should -BeTrue
            $title = 'The node AZL-N2 could not be scanned: its VMs are missing from this report'
            @($d.checks | Where-Object { $_.level -eq 'WARN' -and $_.title -eq $title }).Count | Should -Be 1
        }
        It 'a node that is Down is missing too: the line is a WARN, not an OK' {
            & $script:Small
            Add-HVCluster -W $global:HVWorld -States @('0', '1', '0'); Set-HVLinkDone -W $global:HVWorld
            $global:HVWorld.Nodes['azl-n1.corp.example'].VMs = @((New-HVClusterVm -Name 'S1' -Cpu 2 -MemGB 4))
            Invoke-HVTestScan | Should -Be 0
            Invoke-HVTestReport | Should -Be 0
            (Get-HVLineMatch '^WARN Fit: all 1 VM\(s\) fit comfortably on this host; 1 node\(s\) are missing').Count | Should -Be 1
            (Get-HVSavedReport).cluster.missingNodes | Should -Be 1
        }
        It 'every node was scanned: the same fit is a plain OK' {
            & $script:Small
            Invoke-HVTestScan | Should -Be 0
            Invoke-HVTestReport | Should -Be 0
            (Get-HVLineMatch '^OK Fit: all 4 VM\(s\) fit comfortably on this host$').Count | Should -Be 1
            (Get-HVSavedReport).cluster.missingNodes | Should -Be 0
        }
    }

    Context 'a host that was not read in full is not judged' {
        BeforeEach { Invoke-HVTestScan | Should -Be 0 }
        It 'no logical processors: the fit is not judged, nothing fits, the FAIL says what could not be read' {
            & $script:Edit { param($j) $j.host.cap.logical = 0 }
            Invoke-HVTestReport | Should -Be 0
            (Get-HVLineMatch "^FAIL Fit: cannot be judged: this host's processors could not be read$").Count | Should -Be 1
            (Get-HVLineMatch "^OK checked: the sizing is made, but the fit is not judged \(this host's processors\)$").Count | Should -Be 1
            $d = Get-HVSavedReport
            $d.fit.judged | Should -BeFalse; @($d.fit.unknown) | Should -Be @('processors'); $d.fit.fitCount | Should -Be 0; $d.fit.fitsAll | Should -BeFalse
            @($d.checks | Where-Object { $_.level -eq 'FAIL' -and $_.title -eq "The fit cannot be judged: this host's processors could not be read" }).Count |
                Should -Be 1
        }
        It 'a data volume of size 0: the volume is named, its percent is not shown' {
            & $script:Edit { param($j) $j.host.volume.sizeGB = 0; $j.host.volume.freeGB = 0 }
            $null = Invoke-HVTestReport
            $d = Get-HVSavedReport
            @($d.fit.unknown) | Should -Be @('data volume'); $d.fit.diskPercent | Should -BeNullOrEmpty; $d.fit.diskLevel | Should -Be 'UNKNOWN'
            (Get-HVLineMatch "^FAIL Fit: cannot be judged: this host's data volume could not be read$").Count | Should -Be 1
        }
        It 'the account that scanned is one a server may not act for: the report has the WARN about it' {
            & $script:Edit { param($j) $j.meta.accountBlock = 'is in the group Protected Users' }
            $null = Invoke-HVTestReport
            $d = Get-HVSavedReport
            $d.meta.accountBlock | Should -Be 'is in the group Protected Users'
            $title = 'The account that scanned (CORP\hvadmin) is in the group Protected Users'
            @($d.checks | Where-Object { $_.level -eq 'WARN' -and $_.title -eq $title }).Count | Should -Be 1
        }
    }
}
