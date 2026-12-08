# Settings: Test-SettingValue for the types int, letter, label, cidr, switchname and adapters.
# The other types are in Settings.ValidateTypes.Tests.ps1. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Settings: the check of a value, by type (part 1)' {
    It 'every type of the manifest has a test of its own, named after the type, in this file or in Settings.ValidateTypes.Tests.ps1' {
        $types = @($script:Settings | ForEach-Object { $_.Type } | Select-Object -Unique)
        $text = ''
        foreach ($name in 'Settings.Validate.Tests.ps1', 'Settings.ValidateTypes.Tests.ps1') {
            $text += [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot $name))
        }
        foreach ($t in $types) { $text | Should -Match "(?m)^\s+It '$t[ :]" -Because "no It block is named after the type $t" }
    }
    It 'int: <Value> -> ok=<Ok> value=<Out>' -ForEach @(
        @{ Value = '3'; Ok = $true; Out = 3 }
        @{ Value = '16'; Ok = $true; Out = 16 }
        @{ Value = '4.0'; Ok = $true; Out = 4 }
        @{ Value = 7; Ok = $true; Out = 7 }
        @{ Value = '0'; Ok = $false; Out = $null }
        @{ Value = '17'; Ok = $false; Out = $null }
        @{ Value = 'abc'; Ok = $false; Out = $null }
        @{ Value = '2.5'; Ok = $false; Out = $null }
        @{ Value = [double]2.5; Ok = $false; Out = $null }
    ) {
        $t = Test-SettingValue -Spec (Get-SettingSpec 'MaxMigrations') -Value $Value
        $t.Ok | Should -Be $Ok
        if ($Ok) { $t.Value | Should -Be $Out } else { $t.Reason | Should -Match 'MaxMigrations' }
    }
    It 'int DiskNumber accepts -1 and 0' {
        (Test-SettingValue -Spec (Get-SettingSpec 'DiskNumber') -Value '-1').Ok | Should -BeTrue
        (Test-SettingValue -Spec (Get-SettingSpec 'DiskNumber') -Value 0).Ok | Should -BeTrue
        (Test-SettingValue -Spec (Get-SettingSpec 'DiskNumber') -Value '1000').Ok | Should -BeFalse
    }
    It 'letter: <Value> -> ok=<Ok> value=<Out>' -ForEach @(
        @{ Value = 'v'; Ok = $true; Out = 'V' }
        @{ Value = 'V:'; Ok = $true; Out = 'V' }
        @{ Value = 'e:\'; Ok = $true; Out = 'E' }
        @{ Value = 'C'; Ok = $false; Out = $null }
        @{ Value = 'A'; Ok = $false; Out = $null }
        @{ Value = '1'; Ok = $false; Out = $null }
        @{ Value = 'VV'; Ok = $false; Out = $null }
    ) {
        $t = Test-SettingValue -Spec (Get-SettingSpec 'DriveLetter') -Value $Value
        $t.Ok | Should -Be $Ok
        if ($Ok) { $t.Value | Should -BeExactly $Out }
    }
    It 'label: <Value> -> ok=<Ok>' -ForEach @(
        @{ Value = 'HyperV-Data'; Ok = $true }
        @{ Value = 'a b_c-1'; Ok = $true }
        @{ Value = 'bad/label'; Ok = $false }
        @{ Value = 'x' * 33; Ok = $false }
        @{ Value = 'x' * 32; Ok = $true }
    ) {
        (Test-SettingValue -Spec (Get-SettingSpec 'VolumeLabel') -Value $Value).Ok | Should -Be $Ok
    }
    It 'cidr: empty is allowed, a host address is normalized to its network, garbage is refused' {
        $spec = Get-SettingSpec 'MigrationNetwork'
        $t = Test-SettingValue -Spec $spec -Value ''
        $t.Ok | Should -BeTrue
        $t.Value | Should -BeExactly ''
        (Test-SettingValue -Spec $spec -Value '10.10.50.17/24').Value | Should -BeExactly '10.10.50.0/24'
        (Test-SettingValue -Spec $spec -Value '10.10.50.0/33').Ok | Should -BeFalse
        (Test-SettingValue -Spec $spec -Value 'lan').Ok | Should -BeFalse
    }
    It 'switchname: <Value> -> ok=<Ok>' -ForEach @(
        @{ Value = 'ExtSwitch'; Ok = $true }
        @{ Value = 'My Switch 1'; Ok = $true }
        @{ Value = ''; Ok = $false }
        @{ Value = 'a\b'; Ok = $false }
        @{ Value = 'a[1]'; Ok = $false }
        @{ Value = 'a]'; Ok = $false }
        @{ Value = 'a|b'; Ok = $false }
        @{ Value = 'a?b'; Ok = $false }
        @{ Value = 'x' * 101; Ok = $false }
        @{ Value = 'x' * 100; Ok = $true }
    ) {
        (Test-SettingValue -Spec (Get-SettingSpec 'SwitchName') -Value $Value).Ok | Should -Be $Ok
    }
    It 'adapters: a comma list, an array and an empty value' {
        $spec = Get-SettingSpec 'NetAdapterName'
        $t = Test-SettingValue -Spec $spec -Value 'Port1, Port2'
        $t.Ok | Should -BeTrue
        @($t.Value) | Should -Be @('Port1', 'Port2')
        @((Test-SettingValue -Spec $spec -Value @('A', 'B')).Value).Count | Should -Be 2
        (Test-SettingValue -Spec $spec -Value '').Ok | Should -BeFalse
        (Test-SettingValue -Spec $spec -Value ' , ').Ok | Should -BeFalse
    }
    It 'adapters: more than 2 ports are refused' {
        $spec = Get-SettingSpec 'NetAdapterName'
        (Test-SettingValue -Spec $spec -Value '1 2 3').Ok | Should -BeFalse
        (Test-SettingValue -Spec $spec -Value @('A', 'B', 'C')).Ok | Should -BeFalse
        (Test-SettingValue -Spec $spec -Value '1,2').Ok | Should -BeTrue
    }
}
