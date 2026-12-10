# Way 1: what is given is not asked, what is answered is saved for the next run, the restart question of a blank
# host, a cancel at the go question, and the cluster, which phase 1 does not ask. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Wizard: given settings, saved answers and the end of the questions' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Iso = New-HVIso -Dir $TestDrive
        Enable-HVMarking
    }

    It 'a value given on the command line is not asked' {
        $bound = @{ SwitchName = 'Given'; VMName = 'GivenVM'; IsoPath = $script:Iso }
        $cfg = New-HVQuestionsCfg $bound
        $answers = New-HVAnswerList -Skip $bound.Keys
        $answers.Count | Should -Be 11
        $null = Invoke-HVQuestionsRun -Cfg $cfg -Answers $answers
        $global:HVAnswers.Count | Should -Be 0
        (Get-HVConsoleMatch '^  Name of the virtual switch$').Count | Should -Be 0
        (Get-HVConsoleMatch '^  Name of the test VM$').Count | Should -Be 0
        (Get-HVConsoleMatch '^  Full path of the installation ISO').Count | Should -Be 0
        (Get-HVConsoleMatch '^  Drive letter of the data volume$').Count | Should -Be 1
        Should -Invoke New-VM -Times 1 -Exactly -ParameterFilter { $Name -eq 'GivenVM' -and $SwitchName -eq 'Given' }
    }
    It 'the answers saved by the wizard are read back by Read-ConfigFile with the same values' {
        $null = Invoke-HVQuestionsRun -Cfg (New-HVQuestionsCfg) -Answers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso })
        $r = Read-ConfigFile -Path $global:HVAnswersPath
        $r.Error | Should -BeExactly ''
        $r.Values.SwitchName | Should -Be 'ExtSw'
        @($r.Values.NetAdapterName) | Should -Be @('Port1')
        $r.Values.TargetVersion | Should -Be '10.0'
        $r.Values.IsoPath | Should -Be $script:Iso
        $r.Values.MaxMigrations | Should -Be 2
        $r.Values.RestartIfNeeded | Should -BeFalse
    }
    It 'a blank host (Hyper-V not installed) asks RestartIfNeeded last, installs the role and exits 10' {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        Enable-HVMarking
        $answers = (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso }) + @('n')
        $code = Invoke-HVQuestionsRun -Cfg (New-HVQuestionsCfg) -Answers $answers
        $code | Should -Be 10
        $global:HVPrompts[14] | Should -Be '  > [n]'
        (Get-HVConsoleMatch '^  Restart Windows by itself after the Hyper-V role is installed\? \(y/n\)$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  The role needs one restart\.').Count | Should -Be 1
        Get-HVCallCount 'Install-WindowsFeature' | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 0
        (Read-ConfigFile -Path $global:HVAnswersPath).Values.RestartIfNeeded | Should -BeFalse
    }
    It 'a no at the go question after the questions: exit 2, zero changes, the answers are kept for the next run' {
        $answers = (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso }) + @('n')
        $code = Invoke-HVQuestionsRun -Cfg (New-HVQuestionsCfg) -Answers $answers
        $code | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^INFO Nothing was changed\.').Count | Should -Be 1
        (Read-HVAnswersFile).SwitchName | Should -Be 'ExtSw'
    }
    It 'phase 1 does not ask the cluster: no question, no call of the cluster question, no ClusterName saved' {
        $null = Invoke-HVQuestionsRun -Cfg (New-HVQuestionsCfg) -Answers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso })
        (Get-HVConsoleMatch 'Azure Local cluster to link').Count | Should -Be 0
        Get-HVCallCount 'Request-WizardCluster' | Should -Be 0
        (Read-HVAnswersFile).PSObject.Properties.Name | Should -Not -Contain 'ClusterName'
    }
}
