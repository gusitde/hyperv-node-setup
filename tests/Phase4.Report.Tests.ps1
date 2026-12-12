# Phase 4 (the report): Invoke-PhaseReport makes HyperV-Node.report.html from the SAVED scan; it reads one file and writes one page,
# and touches no server. Steps: 4.1 Sizing, 4.2 Move time, 4.3 Checks, 4.4 Report page. The figures are worked out by hand in the
# comments (world of Initialize-HVScanWorld: host 32 logical processors, 256 GB, V: 6519.3 GB with 4000 GB free; the platform VM,
# ERP-APP01 of version 9.9 and GPU01 are not in the fit: 4 VMs are: APP-SQL01, APP-WEB01, DYN01, FS01).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 4: the report from the saved scan' {
    BeforeAll {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        Invoke-HVTestScan | Should -Be 0
        $script:Copy = Join-Path ([System.IO.Path]::GetTempPath()) ('hvscan-' + [guid]::NewGuid().ToString('N') + '.json')
        Copy-Item -LiteralPath (Get-ScanFilePath) -Destination $script:Copy
    }
    AfterAll { Remove-Item -LiteralPath $script:Copy -Force -ErrorAction SilentlyContinue }
    BeforeEach {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        Install-HVMocksExtraScan
        Copy-Item -LiteralPath $script:Copy -Destination (Get-ScanFilePath)
    }

    Context 'the run' {
        It 'four steps from the saved scan, exit 0, the page is written, nothing was moved' {
            Invoke-HVTestReport | Should -Be 0
            foreach ($id in '4.1', '4.2', '4.3', '4.4') { (Get-HVConsoleMatch "STEP \d/4 +$([regex]::Escape($id)) ").Count | Should -Be 1 -Because $id }
            (Get-HVLineMatch '^OK Phase 4 is complete\. Nothing was moved\. Nothing on the cluster was changed\.$').Count | Should -Be 1
            (Get-HVLineMatch '^OK The sizing report is in .*HyperV-Node\.report\.html \(open it in a browser; it needs no internet\)$').Count | Should -Be 1
            Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.report.html') | Should -BeTrue
            @(Get-HVChangeCalls).Count | Should -Be 0; @($global:HVAdCalls).Count | Should -Be 0
        }
        It 'it says which scan the report is made from' {
            $null = Invoke-HVTestReport
            $from = '^INFO From the scan of \d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d: HV-NODE-01 and the cluster AZL-OLD \(3 node\(s\), 7 VM\(s\)\)$'
            (Get-HVLineMatch $from).Count | Should -Be 1
        }
        It 'the sizing lines: the two sides, memory, disk, processors, the fit' {
            $null = Invoke-HVTestReport
            (Get-HVLineMatch '^INFO This host: 32 logical processors, 256 GB memory, V: 6\.37 TB \(3\.91 TB free\)$').Count | Should -Be 1
            (Get-HVLineMatch '^INFO Cluster AZL-OLD: 7 VM\(s\) on 3 node\(s\) scanned; 4 are in the fit$').Count | Should -Be 1
            $memory = "^WARN Memory: the VMs in the fit need 200 GB; with this host's own VMs that is 83\.8 % of its 248 GB \(comfortable up to 80 %\)$"
            (Get-HVLineMatch $memory).Count | Should -Be 1
            $disk = '^WARN Disk: the VMs in the fit hold 2\.78 TB on disk; the data volume would be 82\.4 % full, and 103\.1 % if their disks grow'
            (Get-HVLineMatch $disk).Count | Should -Be 1
            (Get-HVLineMatch '^OK Processors: 34 virtual processors on 32 logical processors = 1\.06 to 1 \(comfortable up to 4 to 1\)$').Count | Should -Be 1
            (Get-HVLineMatch '^WARN Fit: 3 of 4 VM\(s\) fit comfortably, the smallest first; memory runs out first$').Count | Should -Be 1
            (Get-HVLineMatch '^OK checked: 3 of 4 VM\(s\) in the fit fit comfortably$').Count | Should -Be 1
        }
        It 'the move line: 3033 GB (disks and the memory of the running VMs), 25 Gbps x 119.209 x 30 % = 894 MB/s, 1.0 hour' {
            $null = Invoke-HVTestReport
            (Get-HVLineMatch ('^INFO Move: 2\.96 TB to transfer for the VMs in the fit; about 1\.0 hours of transfer ' +
                '\(894 MB/s, assumed from the 25\.0 Gbps link\)$')).Count | Should -Be 1
            (Get-HVLineMatch '^OK checked: 2\.96 TB to transfer; about 1\.0 hours of transfer; rate assumed$').Count | Should -Be 1
        }
        It 'the findings: the ones that stop something, one line each, and the count of each kind' {
            $null = Invoke-HVTestReport
            (Get-HVLineMatch '^FAIL Version: 1 VM\(s\) have a configuration version this host cannot run$').Count | Should -Be 1
            (Get-HVLineMatch '^FAIL Devices: 1 VM\(s\) use a pass-through disk, an assigned device or a GPU partition$').Count | Should -Be 1
            (Get-HVLineMatch '^INFO Findings: 2 FAIL, 8 WARN, 4 PASS, 6 INFO\. The report shows each with what to do\.$').Count | Should -Be 1
            (Get-HVLineMatch '^OK checked: 20 finding\(s\) are in the report$').Count | Should -Be 1
        }
        It 'the table of the results shows the four steps as OK' {
            $null = Invoke-HVTestReport
            foreach ($id in '4.1', '4.2', '4.3', '4.4') {
                (Get-HVConsoleMatch "^  $([regex]::Escape($id)) +\S.* +OK +\d\d:\d\d").Count | Should -Be 1 -Because $id
            }
        }
    }

    Context 'the data of the page' {
        BeforeEach { $null = Invoke-HVTestReport; $script:J = Get-HVSavedReport }
        It 'the fit figures, worked out by hand' {
            # memory: (8.09 + 129.02 + 16.15 + 38.32 + 16.15) / 248 = 83.76 %, shown 83.8; worst: DYN01 can grow to 64 GB: 94.2
            # disk: (2519.3 + 2851) / 6519.3 = 82.37 %, shown 82.4; worst: (2519.3 + 4200) / 6519.3 = 103.07 %, shown 103.1
            # count: D by score WEB 0.081, DYN 0.193, FS 0.332, SQL 0.650: SQL needs 129 GB over the 198.4 GB that is comfortable: 3 fit
            $f = $script:J.fit
            $f.vms | Should -Be 4; $f.memUsableGB | Should -Be 248; $f.memHostGB | Should -Be 8.1; $f.memIncomingGB | Should -Be 199.6
            $f.memPercent | Should -Be 83.8; $f.memWorstPercent | Should -Be 94.2; $f.cpuHost | Should -Be 2; $f.cpuIncoming | Should -Be 32
            $f.cpuRatio | Should -Be 1.06; $f.diskSizeGB | Should -Be 6519.3; $f.diskUsedNowGB | Should -Be 2519.3
            $f.diskIncomingGB | Should -Be 2851; $f.diskIncomingMaxGB | Should -Be 4200
            $f.diskPercent | Should -Be 82.4; $f.diskWorstPercent | Should -Be 103.1
            $f.fitsAll | Should -BeFalse; $f.fitCount | Should -Be 3; $f.limit | Should -Be 'memory'; $f.judged | Should -BeTrue
            $f.memLevel | Should -Be 'WARN'; $f.diskLevel | Should -Be 'WARN'; $f.cpuLevel | Should -Be 'PASS'; $f.noSize | Should -Be 0
        }
        It 'the estimate: 3033 GB at 894.0675 MB/s (shown 894.1), 1.0 hour, the rate assumed' {
            $e = $script:J.estimate
            $e.dataGB | Should -Be 3033; $e.rateMBps | Should -Be 894.1; $e.rateExactMBps | Should -Be 894.0675
            $e.basis | Should -Be 'assumed'; $e.hours | Should -Be 1
        }
        It 'the fit figures equal Get-FitSummary on the same VMs; the VMs of both sides; the counted ones are the incoming' {
            $j = $script:J
            $j.meta.script | Should -Be $script:ScriptVersion; $j.cluster.name | Should -Be 'AZL-OLD'
            @($j.nodes).Count | Should -Be 3; @($j.vms).Count | Should -Be 8
            $inc = @($j.vms | Where-Object { $_.side -eq 'cluster' -and $_.counted })
            @($inc | ForEach-Object { $_.name } | Sort-Object) | Should -Be @('APP-SQL01', 'APP-WEB01', 'DYN01', 'FS01')
            $cap = [pscustomobject]@{ known = $true; logical = $j.host.logical; memoryGB = $j.host.memoryGB }
            $volume = @{ sizeGB = $j.host.volume.sizeGB; freeGB = $j.host.volume.freeGB }
            $hostRows = @($j.vms | Where-Object { $_.side -eq 'host' })
            $exp = Get-FitSummary -HostCap $cap -Volume $volume -HostVMs $hostRows -Incoming $inc -Policy $script:FitPolicy
            foreach ($k in @($exp.Keys | Where-Object { $_ -ne 'unknown' })) { "$($j.fit.$k)" | Should -Be "$($exp[$k])" -Because $k }
            $j.policy.comfortPercent | Should -Be 80
        }
        It 'the marks of the VMs: the platform VM, version 9.9 and the GPU device are not counted' {
            $v = { param($n) @($script:J.vms | Where-Object { $_.name -like $n })[0] }
            (& $v 'azl-old-arcbridge*').flags | Should -Match 'platform'; (& $v 'azl-old-arcbridge*').movable | Should -BeTrue
            (& $v 'azl-old-arcbridge*').counted | Should -BeFalse
            (& $v 'ERP-APP01').movable | Should -BeFalse; (& $v 'ERP-APP01').counted | Should -BeFalse
            (& $v 'GPU01').flags | Should -Match 'device'; (& $v 'GPU01').counted | Should -BeFalse
            (& $v 'APP-SQL01').counted | Should -BeTrue; (& $v 'FS01').flags | Should -Match 'compat'; (& $v 'VM01').otherSide | Should -Be 'ok'
        }
        It 'meta.accountBlock is in the data of the page' {
            @($script:J.meta.PSObject.Properties.Name) -join ',' | Should -Be 'script,scannedAt,account,accountBlock'
            $script:J.meta.accountBlock | Should -BeExactly ''
        }
        It 'phase 4 writes the report page and no VM list (that is phase 3''s file)' {
            Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.vms.csv') | Should -BeFalse -Because 'this test folder holds only the copied scan'
        }
    }
}
