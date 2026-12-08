# Storage: a drive letter in conflict is asked again by the wizard (way 1, the questions). Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Wizard: a drive letter in conflict is asked again' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Dvd = [pscustomobject]@{ DriveType = 'CD-ROM'; Size = 0; FileSystem = 'UDF'; FileSystemLabel = 'DVD' }
        $global:HVWorld.Volumes['V'] = $script:Dvd
        $script:Cfg = New-HVQuestionsCfg
    }

    It 'V: is a CD-ROM: the letter is asked again, W is accepted, the volume is made as W:' {
        Enable-HVMarking
        $typed = @{ DriveLetter = 'W'; SwitchName = 'ExtSw'; IsoPath = $script:Iso }
        Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers (@('') + (New-HVAnswerList $typed)) | Should -Be 0
        $script:Cfg.DriveLetter | Should -Be 'W'
        $global:HVAnswers.Count | Should -Be 0
        Get-HVCallCount 'Format-Volume' | Should -Be 1
        Should -Invoke New-Partition -Times 1 -Exactly -ParameterFilter { $DriveLetter -eq 'W' }
        (Get-HVLineMatch 'is a CD-ROM drive').Count | Should -BeGreaterThan 0
    }
    It 'three conflicting letters in a row: exit 1, nothing changed' {
        $global:HVWorld.Volumes['W'] = $script:Dvd
        Set-HVAnswers @('', 'W', 'V')
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        $global:HVAnswers.Count | Should -Be 0
        (Get-HVLineMatch '^FAIL No valid answer\. Nothing was changed').Count | Should -Be 1
    }
}
