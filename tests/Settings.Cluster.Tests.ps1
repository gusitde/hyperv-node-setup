# The setting ClusterName: its row in the manifest, the cluster type (a computer name, never an address), the
# command line and the settings file (way 2). Phase 1 does not ask it; phase 2 does (Phase2.Cluster.Tests.ps1).
# The mode keys are Phase, CheckReady, ConfigFile, MinDiskTB and DestinationHost (no -Report or -SpeedTest). Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Settings: ClusterName' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'ClusterName is the last row of the manifest: type cluster, default empty, not required, asked with a Why' {
        $row = $script:Settings[-1]
        $row.Key | Should -Be 'ClusterName'; $row.Type | Should -Be 'cluster'; $row.Default | Should -BeExactly ''; $row.Required | Should -BeFalse
        $row.Ask | Should -Match 'Enter = none'
        $row.Why | Should -Match 'Failover Cluster Manager'
    }
    It 'cluster type accepts <In>' -ForEach @(
        @{ In = 'AZL-CL01' }, @{ In = 'azl-cl01.corp.example' }, @{ In = 'a' }, @{ In = '9node' }, @{ In = 'HV.sub.corp.example' }
    ) {
        $t = Test-SettingValue -Spec (Get-SettingSpec 'ClusterName') -Value $In
        $t.Ok | Should -BeTrue; $t.Value | Should -BeExactly $In
    }
    It 'cluster type refuses <In>' -ForEach @(
        @{ In = 'a b' }, @{ In = '-x' }, @{ In = 'x_y' }, @{ In = 'a..b' }, @{ In = 'a/b' }, @{ In = ('x' * 64) }, @{ In = '' }, @{ In = 'a.' }
    ) {
        $t = Test-SettingValue -Spec (Get-SettingSpec 'ClusterName') -Value $In
        $t.Ok | Should -BeFalse
        $t.Reason | Should -Match 'a computer name like AZL-CL01'
    }
    It 'an address is refused as a name: Windows signs in to the cluster by name only' -ForEach @(
        @{ In = '10.10.50.5' }, @{ In = '192.168.1.10' }, @{ In = '1234' }
    ) {
        $t = Test-SettingValue -Spec (Get-SettingSpec 'ClusterName') -Value $In
        $t.Ok | Should -BeFalse
        $t.Reason | Should -Match 'not an address: Windows signs in to the cluster by name only'
    }
    It 'the command line takes an empty ClusterName and a name, and refuses a bad one or an address, with the reason of the table' {
        foreach ($ok in '', 'AZL-CL01', 'azl.corp.example') {
            (Read-CommandLine -Bound @{ ClusterName = $ok }).Error | Should -BeExactly '' -Because $ok
        }
        foreach ($no in 'a b', '-x', 'x_y') {
            $why = (Read-CommandLine -Bound @{ ClusterName = $no }).Error
            $why | Should -Match '^The command line: ClusterName: .*a computer name like AZL-CL01.* Nothing was changed\.$'
        }
        (Read-CommandLine -Bound @{ ClusterName = '10.10.50.5' }).Error | Should -Match 'ClusterName: .*not an address'
    }
    It 'a refused ClusterName on the command line stops the run: FAIL line, exit 1, nothing changed' {
        $r = Resolve-Config -Bound @{ ClusterName = '10.10.50.5' }
        $r.Code | Should -Be 1
        (Get-HVLineMatch '^FAIL The command line: ClusterName: .*not an address.* Nothing was changed\.$').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'Phase and CheckReady are mode keys, off by default; Report and SpeedTest are no keys any more' {
        $script:ModeKeys | Should -Contain 'Phase'; $script:ModeKeys | Should -Contain 'CheckReady'
        foreach ($gone in 'Report', 'SpeedTest', 'Apply', 'PrepareMove') {
            $script:ModeKeys | Should -Not -Contain $gone
            $script:Defaults.Contains($gone) | Should -BeFalse -Because $gone
        }
        $script:Defaults['Phase'] | Should -Be 0; $script:Defaults['CheckReady'] | Should -BeFalse
        $c = New-NodeConfig -Values ([ordered]@{ CheckReady = [switch]$true })
        $c.CheckReady | Should -BeTrue
        $c.Given | Should -Not -Contain 'CheckReady'
    }
    It 'Read-ConfigFile keeps an empty ClusterName as given empty, and checks a name' {
        $p = Join-Path $TestDrive 'cl.json'; '{ "ClusterName": "" }' | Set-Content $p
        $r = Read-ConfigFile -Path $p
        $r.Values.Contains('ClusterName') | Should -BeTrue; $r.Values['ClusterName'] | Should -BeExactly ''
        (Resolve-Config -Bound @{ ConfigFile = $p }).Cfg.Given | Should -Contain 'ClusterName'
        '{ "ClusterName": "AZL-OLD" }' | Set-Content $p
        (Read-ConfigFile -Path $p).Values['ClusterName'] | Should -Be 'AZL-OLD'
        '{ "ClusterName": "a b" }' | Set-Content $p
        (Read-ConfigFile -Path $p).Error | Should -Match 'ClusterName'
    }
    It 'a settings file with an address as ClusterName is refused with the reason' {
        $p = Join-Path $TestDrive 'cl2.json'; '{ "ClusterName": "10.10.50.5" }' | Set-Content $p
        (Read-ConfigFile -Path $p).Error | Should -Match 'ClusterName.*not an address'
    }
    It 'the example JSON file still loads and gives ClusterName empty (no cluster) as given' {
        $r = Read-ConfigFile -Path (Join-Path $global:HVRoot 'HyperV-Node.example.json')
        $r.Error | Should -BeExactly ''
        $r.Values.Contains('ClusterName') | Should -BeTrue
        $r.Values['ClusterName'] | Should -BeExactly ''
    }
}
