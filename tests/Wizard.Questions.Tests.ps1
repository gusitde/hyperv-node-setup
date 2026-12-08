# Way 1, the questions of phase 1 (Invoke-Wizard): the answers fill the settings, are saved, and the steps follow:
# after the questions come the go question and one question for each step.
# Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Wizard: the questions of phase 1' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Cfg = New-HVQuestionsCfg
        Enable-HVMarking
    }

    It 'fills the settings from the answers, saves them and makes the changes' {
        $code = Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso })
        $code | Should -Be 0
        $global:HVAnswers.Count | Should -Be 0 -Because 'every queued answer was used'
        $global:HVPrompts[13] | Should -Be '  > [y/N]' -Because 'the 13 questions come first, then the go question'
        $script:Cfg.DriveLetter | Should -Be 'V'
        $script:Cfg.VolumeLabel | Should -Be 'HyperV-Data'
        $script:Cfg.MaxMigrations | Should -Be 2
        $script:Cfg.SwitchName | Should -Be 'ExtSw'
        @($script:Cfg.NetAdapterName) | Should -Be @('Port1')
        $script:Cfg.VMName | Should -Be 'VM01'
        $script:Cfg.CpuCount | Should -Be 4
        $script:Cfg.MemoryGB | Should -Be 8
        $script:Cfg.DiskGB | Should -Be 127
        $script:Cfg.GuestOS | Should -Be 'Windows'
        $script:Cfg.TargetVersion | Should -Be '10.0'
        $script:Cfg.IsoPath | Should -Be $script:Iso
    }
    It 'saves the answers and makes the changes of what was answered' {
        $null = Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso })
        Test-Path -LiteralPath $global:HVAnswersPath | Should -BeTrue
        $saved = Read-HVAnswersFile
        $saved.SwitchName | Should -Be 'ExtSw'
        @($saved.NetAdapterName) | Should -Be @('Port1')
        $saved.IsoPath | Should -Be $script:Iso
        Get-HVCallCount 'Initialize-Disk' | Should -Be 1
        Get-HVCallCount 'New-VMSwitch' | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 1
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $Name -eq 'ExtSw' }
    }
    It 'a prompt shows the default in brackets, the question and its why are printed above it' {
        $null = Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso })
        @($global:HVPrompts | Where-Object { $_ -eq '  > [V]' }).Count | Should -Be 1
        @($global:HVPrompts | Where-Object { $_ -eq '  > [2]' }).Count | Should -Be 1
        @($global:HVPrompts | Where-Object { $_ -eq '  > (Enter cancels)' }).Count | Should -BeGreaterThan 0
        @($global:HVPrompts | Where-Object { $_ -eq '  >' }).Count | Should -Be 1 -Because 'only the migration network has no default and may stay empty'
        (Get-HVConsoleMatch '^  Drive letter of the data volume$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  Live migrations at the same time$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  How many VMs this host sends or receives at once').Count | Should -Be 1
    }
    It 'typed answers replace the defaults (letter, label, memory, Linux, version 9.0)' {
        $typed = @{ DriveLetter = 'w'; VolumeLabel = 'Data 2'; MaxMigrations = '3'; SwitchName = 'ExtSw'; VMName = 'Web1'
            CpuCount = '8'; MemoryGB = '16'; DiskGB = '200'; GuestOS = 'Linux'; TargetVersion = '9.0'; IsoPath = $script:Iso }
        $null = Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers (New-HVAnswerList $typed)
        $script:Cfg.DriveLetter | Should -Be 'W'
        $script:Cfg.VolumeLabel | Should -Be 'Data 2'
        $script:Cfg.MaxMigrations | Should -Be 3
        $script:Cfg.VMName | Should -Be 'Web1'
        $script:Cfg.CpuCount | Should -Be 8
        $script:Cfg.MemoryGB | Should -Be 16
        $script:Cfg.DiskGB | Should -Be 200
        $script:Cfg.GuestOS | Should -Be 'Linux'
        $script:Cfg.TargetVersion | Should -Be '9.0'
        Should -Invoke New-VM -Times 1 -Exactly -ParameterFilter { $Name -eq 'Web1' -and $Version -eq '9.0' }
        Should -Invoke Format-Volume -Times 1 -Exactly -ParameterFilter { $Partition.DriveLetter -eq 'W' -and $NewFileSystemLabel -eq 'Data 2' }
    }
    It 'a required question answered with Enter: exit 2, zero changes, no go question, nothing saved' {
        $code = Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers @('', '', '', '', '')
        $code | Should -Be 2 -Because 'the 5th question is the switch name: required, no default'
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 5
        (Get-HVLineMatch '^INFO Cancelled\. Nothing was changed\.').Count | Should -Be 1
        Test-Path -LiteralPath $global:HVAnswersPath | Should -BeFalse
    }
    It 'an invalid answer, then a valid one, is accepted' {
        $answers = New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso }
        $answers = $answers[0..3] + @('bad|name') + $answers[4..12]
        $null = Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers $answers
        $script:Cfg.SwitchName | Should -Be 'ExtSw'
        $global:HVPrompts[14] | Should -Be '  > [y/N]' -Because '14 questions, the switch name twice, then the go question'
        (Get-HVLineMatch '^WARN SwitchName').Count | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
    It 'three invalid answers in a row: exit 1, nothing changed, nothing saved' {
        $code = Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers @('', '', '', '', 'a|b', 'c?d', 'e*f')
        $code | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^WARN SwitchName').Count | Should -Be 3
        (Get-HVLineMatch '^FAIL No valid answer\. Nothing was changed\.').Count | Should -Be 1
        Test-Path -LiteralPath $global:HVAnswersPath | Should -BeFalse
    }
    It 'the marked port is the one used (mark 2: Port2)' {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Enable-HVMarking @('2', 'Enter')
        $null = Invoke-HVQuestionsRun -Cfg (New-HVQuestionsCfg) -Answers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso })
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $NetAdapterName -contains 'Port2' }
    }
    It 'an ISO answer that is not a real file is asked again' {
        $answers = New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = (Join-Path $TestDrive 'missing.iso') }
        $null = Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers ($answers + @($script:Iso))
        $script:Cfg.IsoPath | Should -Be $script:Iso
        (Get-HVLineMatch '^WARN IsoPath: .*not found').Count | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
    It 'a TargetVersion above what the host makes is asked again' {
        $global:HVWorld.Versions = @('8.0', '9.0', '10.0')
        $answers = New-HVAnswerList @{ SwitchName = 'ExtSw'; TargetVersion = '12.0'; IsoPath = $script:Iso }
        $answers = $answers[0..11] + @('10.0') + $answers[12]
        $null = Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers $answers
        $script:Cfg.TargetVersion | Should -Be '10.0'
        (Get-HVLineMatch '^WARN This host makes VMs up to version 10\.0, not 12\.0\.').Count | Should -Be 1
    }
}
