# Phase 3 (the scan), part 3: step 3.3 The path: the link speed of both sides and the live-migration settings of this host.
# It reads only and asks nothing; the transfer test is its own step (Phase3.ScanTransfer.Tests.ps1).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 3: the path' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $script:Cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24'; DriveLetter = 'V' }
        $script:Scan = { Clear-HVRun; return (Get-HVExit (Invoke-PhaseScan -Cfg $script:Cfg)) }
        $script:Saved = { return (Get-Content -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.scan.json') -Raw | ConvertFrom-Json) }
    }

    It 'the step says what it reads and why, and reads without asking anything' {
        $null = & $script:Scan
        (Get-HVConsoleMatch "STEP \d/5 +3\.3 +The path").Count | Should -Be 1
        (Get-HVConsoleMatch "What: reads the link speed of both sides and this host's live-migration settings\.$").Count | Should -Be 1
        (Get-HVConsoleMatch 'Why:  the time a move takes depends on the slowest part of this path\.$').Count | Should -Be 1
    }
    It 'the check names the slowest link of the two sides, with one decimal' {
        $null = & $script:Scan
        (Get-HVLineMatch '^OK checked: the slowest link between the two sides: 25\.0 Gbps$').Count | Should -Be 1
    }
    It 'the slowest link of this host and the scanned nodes; the latency of each node; the settings of this host' {
        $global:HVWorld.Nodes['azl-n2.corp.example'].Cap.Nic = 10e9
        $null = & $script:Scan
        (Get-HVLineMatch '^OK checked: the slowest link between the two sides: 10\.0 Gbps$').Count | Should -Be 1
        $s = & $script:Saved
        $s.path.linkGbps | Should -Be 10; $s.path.maxMigrations | Should -Be 2; $s.path.option | Should -Be 'SMB'; $s.path.auth | Should -Be 'Kerberos'
        @($s.nodes | ForEach-Object { $_.latencyMs }) | Should -Be @(0.8, 0.8, 0.8)
        @($s.nodes | ForEach-Object { $_.nicGbps }) | Should -Be @(25, 10, 25)
    }
}
