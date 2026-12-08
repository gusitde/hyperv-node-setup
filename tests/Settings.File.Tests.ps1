# Settings, way 2: the JSON settings file (Read-ConfigFile) and the command line on top of it (Resolve-Config).
# The answers saved by the wizard are in Settings.Answers.Tests.ps1. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Settings: Read-ConfigFile' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'loads the shipped HyperV-Node.example.json without error' {
        $r = Read-ConfigFile -Path (Join-Path $global:HVRoot 'HyperV-Node.example.json')
        $r.Error | Should -BeExactly ''
        $r.Values.DriveLetter | Should -Be 'V'
        $r.Values.MaxMigrations | Should -Be 2
        $r.Values.TargetVersion | Should -Be '10.0'
        $r.Values.DiskNumber | Should -Be -1
        $r.Values.Keys | Should -Not -Contain 'SwitchName' -Because 'an empty value takes the default'
        $r.Values.Keys | Should -Not -Contain '_note'
    }
    It 'an unknown key is an error naming the key' {
        $p = Join-Path $TestDrive 'u.json'
        '{ "Foo": 1 }' | Set-Content $p
        $r = Read-ConfigFile -Path $p
        $r.Error | Should -Match "unknown setting 'Foo'"
        $r.Values | Should -BeNullOrEmpty
    }
    It 'broken JSON is an error that mentions \\' {
        $p = Join-Path $TestDrive 'b.json'
        '{ "SwitchName": "x", ' | Set-Content $p
        $r = Read-ConfigFile -Path $p
        $r.Error | Should -Match 'not valid JSON'
        $r.Error | Should -Match ([regex]::Escape('\\'))
    }
    It 'an invalid path escape (a single backslash) is broken JSON too' {
        $p = Join-Path $TestDrive 'b2.json'
        '{ "IsoPath": "D:\ISO\x.iso" }' | Set-Content $p
        (Read-ConfigFile -Path $p).Error | Should -Match 'not valid JSON'
    }
    It 'a missing file is an error' {
        (Read-ConfigFile -Path (Join-Path $TestDrive 'nope.json')).Error | Should -Match 'was not found'
    }
    It 'numeric TargetVersion <Raw> becomes <Out>' -ForEach @(
        @{ Raw = '10'; Out = '10.0' }, @{ Raw = '10.0'; Out = '10.0' }, @{ Raw = '9'; Out = '9.0' }
        @{ Raw = '12'; Out = '12.0' }, @{ Raw = '"11.0"'; Out = '11.0' }
    ) {
        $p = Join-Path $TestDrive 't.json'
        "{ `"TargetVersion`": $Raw }" | Set-Content $p
        $r = Read-ConfigFile -Path $p
        $r.Error | Should -BeExactly ''
        $r.Values.TargetVersion | Should -BeExactly $Out
    }
    It 'a bad value is an error naming the setting' {
        $p = Join-Path $TestDrive 'v.json'
        '{ "MaxMigrations": 99, "TargetVersion": 13 }' | Set-Content $p
        $r = Read-ConfigFile -Path $p
        $r.Error | Should -Match 'MaxMigrations'
        $r.Error | Should -Match 'TargetVersion'
    }
    It 'keys that start with _ are notes, empty values are skipped, NetAdapterName may be a list' {
        $p = Join-Path $TestDrive 'n.json'
        $json = '{ "_x": "note", "SwitchName": "", "NetAdapterName": ["Port1","Port2"], "RestartIfNeeded": true, '
        ($json + '"MigrationNetwork": "10.10.50.9/24" }') | Set-Content $p
        $r = Read-ConfigFile -Path $p
        $r.Error | Should -BeExactly ''
        @($r.Values.NetAdapterName) | Should -Be @('Port1', 'Port2')
        $r.Values.RestartIfNeeded | Should -BeTrue
        $r.Values.MigrationNetwork | Should -Be '10.10.50.0/24'
        $r.Values.Keys | Should -Not -Contain 'SwitchName'
    }
    It 'Read-ConfigFile does not check the ISO file, only cleans the path, and has no -SkipIso' {
        $p = Join-Path $TestDrive 'i.json'
        '{ "IsoPath": "  \"D:\\gone.iso\" ", "SwitchName": "S", "DiskUniqueId": "UID-X" }' | Set-Content $p
        $r = Read-ConfigFile -Path $p
        $r.Error | Should -BeExactly ''
        $r.Values.IsoPath | Should -Be 'D:\gone.iso'
        $r.Values.SwitchName | Should -Be 'S'
        $r.Values.DiskUniqueId | Should -Be 'UID-X'
        (Get-Command Read-ConfigFile).Parameters.ContainsKey('SkipIso') | Should -BeFalse
    }
    It 'an empty MigrationNetwork or ClusterName is kept as a given empty value, not skipped' {
        $p = Join-Path $TestDrive 'e.json'
        '{ "MigrationNetwork": "", "ClusterName": "  ", "SwitchName": "" }' | Set-Content $p
        $r = Read-ConfigFile -Path $p
        $r.Error | Should -BeExactly ''
        $r.Values.Keys | Should -Contain 'MigrationNetwork'
        $r.Values.Keys | Should -Contain 'ClusterName'
        $r.Values.ClusterName | Should -BeExactly ''
        $r.Values.Keys | Should -Not -Contain 'SwitchName'
    }
    It 'a ClusterName that is an address is an error naming the setting' {
        $p = Join-Path $TestDrive 'c.json'
        '{ "ClusterName": "10.20.30.40" }' | Set-Content $p
        $r = Read-ConfigFile -Path $p
        $r.Error | Should -Match 'ClusterName'
        $r.Error | Should -Match 'not an address'
        $r.Values | Should -BeNullOrEmpty
    }
}

Describe 'Settings: Resolve-Config, the command line on top of the file' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'the command line value wins over the file value, the rest comes from the file' {
        $p = Join-Path $TestDrive 'r.json'
        '{ "SwitchName": "FromFile", "VMName": "FileVM", "CpuCount": 6 }' | Set-Content $p
        $r = Resolve-Config -Bound @{ ConfigFile = $p; SwitchName = 'FromCmd'; CpuCount = 2 }
        $r.Code | Should -Be 0
        $r.Cfg.SwitchName | Should -Be 'FromCmd'
        $r.Cfg.CpuCount | Should -Be 2
        $r.Cfg.VMName | Should -Be 'FileVM'
        $r.Cfg.Source | Should -Be "file $p"
    }
    It 'without a file and without saved answers the defaults apply and the source is the questions' {
        $r = Resolve-Config -Bound @{}
        $r.Code | Should -Be 0
        $r.Cfg.Source | Should -Be 'questions'
        $r.Cfg.VMName | Should -Be 'VM01'
    }
    It 'in a session that cannot ask the questions are not offered' {
        Set-HVCanAsk $false
        $r = Resolve-Config -Bound @{}
        $r.Cfg.Source | Should -Match 'this session cannot ask'
    }
    It 'a bad file stops with code 1' {
        $p = Join-Path $TestDrive 'bad.json'
        '{ "Zed": 1 }' | Set-Content $p
        (Resolve-Config -Bound @{ ConfigFile = $p }).Code | Should -Be 1
    }
    It 'a MigrationNetwork on the command line is normalized, a bad one stops with code 1' {
        (Resolve-Config -Bound @{ MigrationNetwork = '10.10.50.17/24' }).Cfg.MigrationNetwork | Should -Be '10.10.50.0/24'
        (Resolve-Config -Bound @{ MigrationNetwork = 'lan' }).Code | Should -Be 1
    }
    It 'an IsoPath on the command line that is not a file is not checked here (code 0)' {
        (Resolve-Config -Bound @{ IsoPath = (Join-Path $TestDrive 'none.iso') }).Code | Should -Be 0
    }
    It 'a DiskNumber on the command line clears the disk identity that the file holds' {
        $p = Join-Path $TestDrive 'd.json'
        '{ "DiskUniqueId": "UID-X", "DiskNumber": 3 }' | Set-Content $p
        $r = Resolve-Config -Bound @{ ConfigFile = $p; DiskNumber = 1 }
        $r.Cfg.DiskNumber | Should -Be 1
        $r.Cfg.DiskUniqueId | Should -BeExactly ''
    }
}
