# Small checks of the settings: the ISO path (characters Windows refuses), an empty MigrationNetwork kept as given,
# and the reason a refused DataTarget gives. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Settings: ISO path, empty MigrationNetwork and the DataTarget reason' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    It 'a path with <What> is refused with the character message' -ForEach @(
        @{ What = 'a quote'; P = 'D:\ISO\a"b.iso' }, @{ What = '<'; P = 'D:\ISO\a<b.iso' }, @{ What = '>'; P = 'D:\ISO\a>b.iso' }
        @{ What = '|'; P = 'D:\ISO\a|b.iso' }, @{ What = 'a tab'; P = ("D:\ISO\a" + [char]9 + "b.iso") }
    ) {
        Test-IsoFile $P | Should -Be 'the path holds a character that a Windows path cannot have (" < > | or a tab)'
    }
    It 'a normal path still gets the other messages; a real ISO is ok' {
        Test-IsoFile '' | Should -Be 'no path was given'
        Test-IsoFile 'D:\x\y.txt' | Should -Match 'does not end in .iso'
        Test-IsoFile $script:Iso | Should -BeExactly ''
    }
    It 'Read-ConfigFile keeps an empty MigrationNetwork as the value empty (given), and still skips other empty strings' {
        $p = Join-Path $TestDrive 'mn.json'; '{ "MigrationNetwork": "", "SwitchName": "", "VMName": "VMX" }' | Set-Content $p
        $r = Read-ConfigFile -Path $p
        $r.Values.Contains('MigrationNetwork') | Should -BeTrue
        $r.Values['MigrationNetwork'] | Should -BeExactly ''
        $r.Values.Contains('SwitchName') | Should -BeFalse
        $c = (Resolve-Config -Bound @{ ConfigFile = $p }).Cfg
        $c.Given | Should -Contain 'MigrationNetwork'
        $c.MigrationNetwork | Should -BeExactly ''
    }
    It 'the target check reason ends with the keep hint' {
        $reason = (Test-SettingValue -Spec (Get-SettingSpec 'DataTarget') -Value 'keep E:').Reason
        $reason | Should -Match "; for a 'keep X:' line leave DataTarget empty and set DriveLetter to X$"
    }
}
