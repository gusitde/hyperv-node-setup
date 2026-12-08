# Settings: saved answers belong to a computer. The head of the saved file names the computer and its Service Tag; the tag
# decides when the file and this server both have one, else the computer name; a placeholder serial is no tag; a file that
# names no owner is used. Fictional names only.
# Covered elsewhere: Test-SavedAnswersMine as a table and Select-ConfigSource (Settings.Source), Save-Answers (Settings.Answers).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Settings: what Save-Answers writes about the computer' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'writes _computer' {
        Save-Answers (New-HVQuestionsCfg)
        (Read-HVAnswersFile)._computer | Should -Be 'HV-NODE-01'
    }
    It 'writes _serviceTag' {
        Save-Answers (New-HVQuestionsCfg)
        (Read-HVAnswersFile)._serviceTag | Should -Be 'ABC1234'
    }
    It 'writes an empty _serviceTag for a placeholder serial' {
        $global:HVWorld.Serial = 'Default string'
        Save-Answers (New-HVQuestionsCfg)
        (Read-HVAnswersFile)._serviceTag | Should -BeExactly ''
    }
}

Describe 'Settings: which saved answers a run uses' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Switch = { param([hashtable]$Bound = @{}) (Resolve-Config -Bound $Bound).Cfg.SwitchName }
    }

    It 'a saved file of another computer is ignored with no question, a file of this one is used' {
        Write-HVAnswersFile @{ SwitchName = 'Saved' } -Computer 'HV-OTHER'
        $r = Resolve-Config -Bound @{}
        $r.Cfg.SwitchName | Should -BeExactly ''
        $r.Cfg.Source | Should -Be 'questions'
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVLineMatch '^INFO Saved answers in .* belong to another server \(HV-OTHER').Count | Should -Be 1
        Write-HVAnswersFile @{ SwitchName = 'Saved' } -Computer 'HV-NODE-01'
        & $script:Switch | Should -Be 'Saved'
    }
    It 'when both sides have a service tag it decides: other tag ignored, same tag used even under another computer name' {
        Write-HVAnswersFile @{ SwitchName = 'Saved' } -Computer 'HV-NODE-01' -Tag 'ZZZ9999'
        & $script:Switch | Should -BeExactly ''
        Write-HVAnswersFile @{ SwitchName = 'Saved' } -Computer 'HV-RENAMED' -Tag 'ABC1234'
        & $script:Switch | Should -Be 'Saved'
    }
    It 'without a tag on this server the computer name decides' {
        $global:HVWorld.Serial = ''
        Write-HVAnswersFile @{ SwitchName = 'Saved' } -Computer 'HV-OTHER' -Tag 'ZZZ9999'
        & $script:Switch | Should -BeExactly ''
        Write-HVAnswersFile @{ SwitchName = 'Saved' } -Computer 'HV-NODE-01' -Tag 'ZZZ9999'
        & $script:Switch | Should -Be 'Saved'
    }
    It 'Get-ServiceTag: the serial "<Serial>" gives the tag "<Want>"' -ForEach @(
        @{ Serial = 'To Be Filled By O.E.M.'; Want = '' }, @{ Serial = 'System Serial Number'; Want = '' }
        @{ Serial = 'Default string'; Want = '' }, @{ Serial = '0'; Want = '' }, @{ Serial = '00000000'; Want = '' }
        @{ Serial = ''; Want = '' }, @{ Serial = 'None'; Want = '' }, @{ Serial = 'ABC1234'; Want = 'ABC1234' }
    ) {
        $global:HVWorld.Serial = $Serial
        Get-ServiceTag | Should -BeExactly $Want
    }
    It 'a placeholder serial on both sides: the computer name decides' {
        $global:HVWorld.Serial = 'To Be Filled By O.E.M.'
        Write-HVAnswersFile @{ SwitchName = 'Saved' } -Computer 'HV-OTHER' -Tag 'To Be Filled By O.E.M.'
        & $script:Switch | Should -BeExactly ''
        Write-HVAnswersFile @{ SwitchName = 'Saved' } -Computer 'HV-NODE-01' -Tag 'To Be Filled By O.E.M.'
        & $script:Switch | Should -Be 'Saved'
    }
    It 'a DiskNumber on the command line clears a saved DiskUniqueId, and one given with it is kept' {
        Write-HVAnswersFile @{ DiskNumber = 1; DiskUniqueId = 'UID-X' } -Computer 'HV-NODE-01' -Tag 'ABC1234'
        (Resolve-Config -Bound @{}).Cfg.DiskUniqueId | Should -Be 'UID-X'
        $r = Resolve-Config -Bound @{ DiskNumber = 2 }
        $r.Cfg.DiskNumber | Should -Be 2
        $r.Cfg.DiskUniqueId | Should -BeExactly ''
        (Resolve-Config -Bound @{ DiskNumber = 2; DiskUniqueId = 'UID-2' }).Cfg.DiskUniqueId | Should -Be 'UID-2'
    }
    It 'a saved file without _computer is still used' {
        '{ "SwitchName": "Old" }' | Set-Content -LiteralPath $global:HVAnswersPath
        & $script:Switch | Should -Be 'Old'
    }
}
