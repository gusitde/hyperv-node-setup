# Settings: Test-SettingValue for the types vmname, choice, iso, bool, cluster, target and text, and the check of the cluster name
# on the command line (Read-CommandLine uses the same table). Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Settings: the check of a value, by type (part 2)' {
    It 'vmname: <Value> -> ok=<Ok>' -ForEach @(
        @{ Value = 'VM01'; Ok = $true }
        @{ Value = 'web-1.corp'; Ok = $true }
        @{ Value = '-VM'; Ok = $false }
        @{ Value = 'my vm'; Ok = $false }
        @{ Value = 'a' * 63; Ok = $true }
        @{ Value = 'a' * 64; Ok = $false }
    ) {
        (Test-SettingValue -Spec (Get-SettingSpec 'VMName') -Value $Value).Ok | Should -Be $Ok
    }
    It 'choice: <Value> for <Key> -> ok=<Ok> value=<Out>' -ForEach @(
        @{ Value = 'Linux'; Ok = $true; Out = 'Linux'; Key = 'GuestOS' }
        @{ Value = 'windows'; Ok = $true; Out = 'Windows'; Key = 'GuestOS' }
        @{ Value = 'Mac'; Ok = $false; Out = $null; Key = 'GuestOS' }
        @{ Value = '10.0'; Ok = $true; Out = '10.0'; Key = 'TargetVersion' }
        @{ Value = 10; Ok = $true; Out = '10.0'; Key = 'TargetVersion' }
        @{ Value = [double]9; Ok = $true; Out = '9.0'; Key = 'TargetVersion' }
        @{ Value = 12; Ok = $true; Out = '12.0'; Key = 'TargetVersion' }
        @{ Value = 10.5; Ok = $false; Out = $null; Key = 'TargetVersion' }
        @{ Value = '13.0'; Ok = $false; Out = $null; Key = 'TargetVersion' }
    ) {
        $t = Test-SettingValue -Spec (Get-SettingSpec $Key) -Value $Value
        $t.Ok | Should -Be $Ok
        if ($Ok) { $t.Value | Should -BeExactly $Out }
    }
    It 'iso: a real file is ok; wrong extension, missing file and a small file are refused' {
        $spec = Get-SettingSpec 'IsoPath'
        $good = New-HVIso -Dir $TestDrive
        $t = Test-SettingValue -Spec $spec -Value $good
        $t.Ok | Should -BeTrue
        $t.Value | Should -BeExactly $good
        (Test-SettingValue -Spec $spec -Value ('"' + $good + '"')).Value | Should -BeExactly $good
        $txt = Join-Path $TestDrive 'a.txt'
        [IO.File]::WriteAllBytes($txt, (New-Object byte[] (2MB)))
        (Test-SettingValue -Spec $spec -Value $txt).Reason | Should -Match 'does not end in .iso'
        (Test-SettingValue -Spec $spec -Value (Join-Path $TestDrive 'none.iso')).Reason | Should -Match 'not found'
        $small = New-HVIso -Dir $TestDrive -Name 'small.iso' -Bytes 1000
        (Test-SettingValue -Spec $spec -Value $small).Reason | Should -Match 'smaller than 1 MB'
        (Test-SettingValue -Spec $spec -Value '').Ok | Should -BeFalse
    }
    It 'bool: <Value> -> ok=<Ok> value=<Out>' -ForEach @(
        @{ Value = $true; Ok = $true; Out = $true }
        @{ Value = $false; Ok = $true; Out = $false }
        @{ Value = 'y'; Ok = $true; Out = $true }
        @{ Value = 'YES'; Ok = $true; Out = $true }
        @{ Value = 'ja'; Ok = $true; Out = $true }
        @{ Value = 'n'; Ok = $true; Out = $false }
        @{ Value = 'nein'; Ok = $true; Out = $false }
        @{ Value = 'maybe'; Ok = $false; Out = $null }
    ) {
        $t = Test-SettingValue -Spec (Get-SettingSpec 'RestartIfNeeded') -Value $Value
        $t.Ok | Should -Be $Ok
        if ($Ok) { $t.Value | Should -Be $Out }
    }
}

Describe 'Settings: the cluster, target and text types' {
    It 'cluster: <Value> -> ok=<Ok>' -ForEach @(
        @{ Value = 'AZL-OLD'; Ok = $true }
        @{ Value = 'azl-cl01.corp.example'; Ok = $true }
        @{ Value = 'AZL-N1'; Ok = $true }
        @{ Value = '10.20.30.40'; Ok = $false }
        @{ Value = '10.20.30'; Ok = $false }
        @{ Value = '-AZL'; Ok = $false }
        @{ Value = 'azl cl'; Ok = $false }
        @{ Value = 'azl_cl'; Ok = $false }
    ) {
        (Test-SettingValue -Spec (Get-SettingSpec 'ClusterName') -Value $Value).Ok | Should -Be $Ok
    }
    It 'cluster: an address is refused with the reason "not an address", and the name stays as typed when it is accepted' {
        $spec = Get-SettingSpec 'ClusterName'
        $refused = Test-SettingValue -Spec $spec -Value '10.20.30.40'
        $refused.Reason | Should -Match '^ClusterName: '
        $refused.Reason | Should -Match 'not an address'
        (Test-SettingValue -Spec $spec -Value ' AZL-OLD ').Value | Should -BeExactly 'AZL-OLD'
    }
    It 'the command line takes the cluster name <Value> like the table: <Match>' -ForEach @(
        @{ Value = '10.20.30.40'; Match = $false }
        @{ Value = '1.2'; Match = $false }
        @{ Value = ''; Match = $true }
        @{ Value = 'AZL-OLD'; Match = $true }
        @{ Value = 'azl-cl01.corp.example'; Match = $true }
        @{ Value = 'azl cl'; Match = $false }
    ) {
        $line = Read-CommandLine -Bound @{ ClusterName = $Value }
        ($line.Error -eq '') | Should -Be $Match
        if ($Match) { $line.Values['ClusterName'] | Should -BeExactly $Value }
    }
    It 'the command line and the settings table agree on every cluster name above' {
        foreach ($name in '10.20.30.40', 'AZL-OLD', 'azl-cl01.corp.example', 'azl cl', '-AZL') {
            $table = (Test-SettingValue -Spec (Get-SettingSpec 'ClusterName') -Value $name).Ok
            ((Read-CommandLine -Bound @{ ClusterName = $name }).Error -eq '') | Should -Be $table -Because $name
        }
    }
    It 'target: <Value> -> ok=<Ok> value=<Out>' -ForEach @(
        @{ Value = 'd'; Ok = $true; Out = 'D:' }
        @{ Value = 'E:'; Ok = $true; Out = 'E:' }
        @{ Value = 'disk2'; Ok = $true; Out = 'Disk2' }
        @{ Value = 'Disk0Free'; Ok = $true; Out = 'Disk0Free' }
        @{ Value = 'disk1part3'; Ok = $true; Out = 'Disk1Part3' }
        @{ Value = 'C:'; Ok = $false; Out = $null }
        @{ Value = 'Disk'; Ok = $false; Out = $null }
        @{ Value = 'somewhere'; Ok = $false; Out = $null }
    ) {
        $t = Test-SettingValue -Spec (Get-SettingSpec 'DataTarget') -Value $Value
        $t.Ok | Should -Be $Ok
        if ($Ok) { $t.Value | Should -BeExactly $Out } else { $t.Reason | Should -Match 'STORAGE list' }
    }
    It 'text: 300 characters are ok, 301 are refused' {
        $spec = Get-SettingSpec 'DiskUniqueId'
        (Test-SettingValue -Spec $spec -Value ('x' * 300)).Ok | Should -BeTrue
        $t = Test-SettingValue -Spec $spec -Value ('x' * 301)
        $t.Ok | Should -BeFalse
        $t.Reason | Should -Match 'at most 300'
    }
    It 'names: a list or one text with commas gives the list; a control character, a name over 200 characters or 41 names are refused' {
        $spec = Get-SettingSpec 'EventLogs'
        @((Test-SettingValue -Spec $spec -Value @('System', ' Application ')).Value) | Should -Be @('System', 'Application')
        $two = @((Test-SettingValue -Spec $spec -Value 'System, Microsoft-Windows-WinRM/Operational').Value)
        $two | Should -Be @('System', 'Microsoft-Windows-WinRM/Operational')
        (Test-SettingValue -Spec $spec -Value ('Sys' + [char]7 + 'tem')).Ok | Should -BeFalse
        (Test-SettingValue -Spec $spec -Value ('x' * 201)).Ok | Should -BeFalse
        $t = Test-SettingValue -Spec $spec -Value @(1..41 | ForEach-Object { "Log$_" })
        $t.Ok | Should -BeFalse
        $t.Reason | Should -Match '^EventLogs: at most 40 names$'
        @($script:Defaults.EventLogs) | Should -Be @('*')
        $skip = @('Security', 'Microsoft-Windows-PowerShell/Operational', 'Windows PowerShell', 'PowerShellCore/Operational')
        @($script:Defaults.EventLogsSkip) | Should -Be $skip
        $script:Defaults.EventMaxPerRead | Should -Be 2000
    }
}
