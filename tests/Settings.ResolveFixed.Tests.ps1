# Resolve-Config: a disk number on the command line over a place in the file, the list of settings that came from the
# saved answers (FromSaved), and Test-GivenFixed (a value given and not from the saved answers is fixed: never asked
# again). Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Resolve-Config: DiskNumber, FromSaved and Test-GivenFixed' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'DiskNumber on the command line without DataTarget clears the file DataTarget and DataTargetId' {
        $p = Join-Path $TestDrive 'dn.json'; '{ "DataTarget": "Disk1", "DataTargetId": "raw:X" }' | Set-Content $p
        $c = (Resolve-Config -Bound @{ ConfigFile = $p; DiskNumber = 1 }).Cfg
        $c.DataTarget | Should -BeExactly ''; $c.DataTargetId | Should -BeExactly ''
        $c2 = (Resolve-Config -Bound @{ ConfigFile = $p; DiskNumber = 1; DataTarget = 'Disk2' }).Cfg
        $c2.DataTarget | Should -Be 'Disk2'; $c2.DataTargetId | Should -BeExactly ''
        $c3 = (Resolve-Config -Bound @{ ConfigFile = $p }).Cfg
        $c3.DataTarget | Should -Be 'Disk1'; $c3.DataTargetId | Should -Be 'raw:X'
    }
    It 'FromSaved holds the keys read from the saved answers that are not on the command line' {
        Write-HVAnswersFile -Values @{ SwitchName = 'Saved'; CpuCount = 6 } -Computer 'HV-NODE-01'
        $c = (Resolve-Config -Bound @{ CheckReady = [switch]$true; CpuCount = 2 }).Cfg
        @($c.FromSaved) | Should -Be @('SwitchName')
    }
    It 'FromSaved is empty for -ConfigFile, and not empty for a run that reads the saved answers' {
        Write-HVAnswersFile -Values @{ SwitchName = 'Saved' } -Computer 'HV-NODE-01'
        $f = Join-Path $TestDrive 'fs2.json'; '{ "SwitchName": "File" }' | Set-Content $f
        @((Resolve-Config -Bound @{ ConfigFile = $f }).Cfg.FromSaved).Count | Should -Be 0
        @((Resolve-Config -Bound @{}).Cfg.FromSaved).Count | Should -BeGreaterThan 0
    }
    It 'Test-GivenFixed: given and not from the saved answers' {
        $c = [pscustomobject]@{ Given = @('A', 'B'); FromSaved = @('A') }
        Test-GivenFixed $c 'A' | Should -BeFalse
        Test-GivenFixed $c 'B' | Should -BeTrue
        Test-GivenFixed $c 'C' | Should -BeFalse
        Test-GivenFixed ([pscustomobject]@{ Given = @('A') }) 'A' | Should -BeTrue
    }
}
