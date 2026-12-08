# The command line is checked by the settings table (Read-CommandLine in Settings/Resolve.ps1), the same table as a settings file, and
# not by limits on the parameters of the launcher. A value is handed on the way the table writes it (D becomes D:, V: becomes V); a
# refused value stops the run with "FAIL  The command line: <Setting>: <why>. Nothing was changed." and exit code 1. The launcher's
# parameters carry no Validate attribute on a setting of the table; only -Phase and -MinDiskTB have a range.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Read-CommandLine: a value is taken the way the table writes it' {
    It 'the setting <Key> given as <In> is handed on as <Out>' -ForEach @(
        @{ Key = 'DataTarget'; In = 'D'; Out = 'D:' }, @{ Key = 'DataTarget'; In = 'd:'; Out = 'D:' }
        @{ Key = 'DataTarget'; In = 'disk2free'; Out = 'Disk2Free' }, @{ Key = 'DataTarget'; In = 'Disk1Part3'; Out = 'Disk1Part3' }
        @{ Key = 'DriveLetter'; In = 'V:'; Out = 'V' }, @{ Key = 'DriveLetter'; In = 'v'; Out = 'V' }
        @{ Key = 'GuestOS'; In = 'linux'; Out = 'Linux' }, @{ Key = 'TargetVersion'; In = '12.0'; Out = '12.0' }
        @{ Key = 'ClusterName'; In = 'AZL-OLD'; Out = 'AZL-OLD' }, @{ Key = 'VMName'; In = 'VM-TEST.1'; Out = 'VM-TEST.1' }
    ) {
        $r = Read-CommandLine -Bound @{ $Key = $In }
        $r.Error | Should -BeExactly ''
        $r.Values[$Key] | Should -BeExactly $Out
    }
    It 'what is no setting of the table (Phase, ConfigFile, MinDiskTB) and what is checked later (ISO, subnet) is handed on as it is' {
        $r = Read-CommandLine -Bound @{ Phase = 3; ConfigFile = 'x.json'; MinDiskTB = 7; IsoPath = 'D:\none.iso'; MigrationNetwork = '10.10.50.7/24' }
        $r.Error | Should -BeExactly ''
        $r.Values['Phase'] | Should -Be 3; $r.Values['MinDiskTB'] | Should -Be 7
        $r.Values['IsoPath'] | Should -Be 'D:\none.iso'; $r.Values['MigrationNetwork'] | Should -Be '10.10.50.7/24'
    }
    It 'an empty ClusterName is taken as given empty' {
        $r = Read-CommandLine -Bound @{ ClusterName = '' }
        $r.Error | Should -BeExactly ''
        $r.Values.Contains('ClusterName') | Should -BeTrue
    }
}

Describe 'Read-CommandLine: a refused value' {
    It '<Key> = <In> is refused with the reason of the table: <Why>' -ForEach @(
        @{ Key = 'DriveLetter'; In = 'C'; Why = 'one letter from D to Z' }
        @{ Key = 'DiskNumber'; In = 5000; Why = 'between -1 and 999' }
        @{ Key = 'MaxMigrations'; In = 0; Why = 'between 1 and 16' }
        @{ Key = 'CpuCount'; In = 0; Why = 'between 1 and 240' }
        @{ Key = 'MemoryGB'; In = 9999; Why = 'between 1 and 4096' }
        @{ Key = 'DiskGB'; In = 5; Why = 'between 20 and 65536' }
        @{ Key = 'VMVlanId'; In = 5000; Why = 'between 0 and 4094' }
        @{ Key = 'GuestOS'; In = 'Mac'; Why = 'one of Windows, Linux' }
        @{ Key = 'TargetVersion'; In = '13.0'; Why = 'one of 8.0, 9.0, 10.0, 11.0, 12.0' }
        @{ Key = 'VMName'; In = '-x'; Why = 'letters, digits, . _ -, starting with a letter or digit, at most 63' }
        @{ Key = 'DataTarget'; In = 'C:'; Why = 'a key of the STORAGE list' }
        @{ Key = 'ClusterName'; In = '10.20.30.40'; Why = 'not an address' }
    ) {
        $r = Read-CommandLine -Bound @{ $Key = $In }
        $r.Error | Should -Match "^The command line: ${Key}: .*$([regex]::Escape($Why)).* Nothing was changed\.$"
        $r.Values.Contains($Key) | Should -BeFalse
    }
    It 'two refused values are both named, in one FAIL line' {
        $r = Read-CommandLine -Bound ([ordered]@{ DriveLetter = 'C'; MaxMigrations = 0 })
        $r.Error | Should -Be 'The command line: DriveLetter: one letter from D to Z; MaxMigrations: between 1 and 16. Nothing was changed.'
    }
}

Describe 'The run with a refused value on the command line' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'Resolve-Config: the FAIL line, code 1, and nothing is read from a file' {
        $r = Resolve-Config -Bound @{ DriveLetter = 'C' }
        $r.Code | Should -Be 1
        (Get-HVLineMatch '^FAIL The command line: DriveLetter: one letter from D to Z\. Nothing was changed\.$').Count | Should -Be 1
    }
    It 'Invoke-HyperVNode: exit code 1, no question, no change, no answers file' {
        Get-HVExit (Invoke-HyperVNode -Bound @{ Phase = 1; DriveLetter = 'C' }) | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        Test-Path -LiteralPath $global:HVAnswersPath | Should -BeFalse
    }
    It 'Resolve-Config: DataTarget D and DriveLetter V: are taken, written as D: and V' {
        $r = Resolve-Config -Bound @{ DataTarget = 'D'; DriveLetter = 'V:' }
        $r.Code | Should -Be 0
        $r.Cfg.DataTarget | Should -BeExactly 'D:'
        $r.Cfg.DriveLetter | Should -BeExactly 'V'
        $r.Cfg.Given | Should -Contain 'DataTarget'
    }
    It 'a value on the command line wins over the settings file, and is checked by the same table' {
        $file = Join-Path (Get-HVFolder) 'cl-settings.json'
        '{ "DriveLetter": "W" }' | Set-Content -LiteralPath $file
        (Resolve-Config -Bound @{ ConfigFile = $file; DriveLetter = 'x:' }).Cfg.DriveLetter | Should -BeExactly 'X'
        (Resolve-Config -Bound @{ ConfigFile = $file; DriveLetter = 'C' }).Code | Should -Be 1
    }
}

Describe 'The parameters of the launcher' {
    BeforeAll {
        $path = Join-Path $global:HVRoot 'Setup-HyperVNode.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$null)
        $script:LauncherParams = @($ast.ParamBlock.Parameters)
        $script:Checked = @($script:LauncherParams | Where-Object {
            @($_.Attributes | Where-Object { $_.TypeName.Name -like 'Validate*' }).Count -gt 0 } | ForEach-Object { $_.Name.VariablePath.UserPath })
    }

    It 'the param block has a parameter for every setting of the table that a person gives (not the two identities the questions write)' {
        $names = @($script:LauncherParams | ForEach-Object { $_.Name.VariablePath.UserPath })
        foreach ($s in @($script:Settings | Where-Object { $_.Key -notin 'DiskUniqueId', 'DataTargetId' })) { $names | Should -Contain $s.Key }
    }
    It 'only Phase and MinDiskTB carry a Validate attribute; no setting of the table does' {
        $script:Checked | Should -Be @('Phase', 'MinDiskTB')
        foreach ($s in $script:Settings) { $script:Checked | Should -Not -Contain $s.Key }
    }
    It 'Phase is limited to 1 to 5 and MinDiskTB to 1 to 1000' {
        $ranges = @{}
        foreach ($p in $script:LauncherParams) {
            $a = @($p.Attributes | Where-Object { $_.TypeName.Name -eq 'ValidateRange' })
            if ($a.Count -gt 0) { $ranges[$p.Name.VariablePath.UserPath] = @($a[0].PositionalArguments | ForEach-Object { $_.Value }) }
        }
        $ranges['Phase'] | Should -Be @(1, 5)
        $ranges['MinDiskTB'] | Should -Be @(1, 1000)
    }
}
