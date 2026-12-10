# The questions in the detail log (HyperVNode/UI/Prompts.ps1, Wizard/Ask.ps1, VM/GuestAnswer.ps1): every question is an ASK
# entry and its answer an ANSWER entry, whether it was typed, taken with Enter, given by the settings or nobody could answer;
# a password is "(not shown)". Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The real reader of an answer, taken before anything is mocked: its own entries are what is tested.
    $global:HVRealReadAnswer = (Get-Command -Name Read-Answer -CommandType Function).ScriptBlock
}
AfterAll {
    Close-DetailLog
    $global:HVSecretText = $null
    Restore-HVEnvironment
}

Describe 'The detail log: questions and answers' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Close-DetailLog
        # Read-Answer is the real one again; Read-Host gives the typed text of the test.
        Mock Read-Answer { & $global:HVRealReadAnswer $Prompt }
    }
    AfterEach { Close-DetailLog }

    It 'S-LOG-3: typed, Enter, given by the settings, nobody there: ASK and ANSWER for each; a password is "(not shown)" and nowhere else' {
        # Given: a detail log is open; the operator types y, then Enter, then a password; a setting is given; then nobody can answer
        $path = Open-HVDetailLog
        $secret = 'Fict1onal-Pass-Word!'
        $global:HVSecretText = $secret
        Mock Read-Host { 'y' } -ParameterFilter { $Prompt -cmatch 'y/N' }
        Mock Read-Host { '' } -ParameterFilter { $Prompt -cmatch 'Y/n' }
        Mock Read-Host { ConvertTo-SecureString -String $global:HVSecretText -AsPlainText -Force } -ParameterFilter { $AsSecureString }
        $cfg = New-HVCfg
        $cfg.Given = @('VMName')
        $cfg | Add-Member -NotePropertyName FromSaved -NotePropertyValue @() -Force
        # When: each question is asked and answered
        Read-YesNo -Question 'Make the test change?' | Should -BeTrue
        Read-YesNo -Question 'Keep the default?' -DefaultYes $true | Should -BeTrue
        $typed = Read-GuestSecret -Prompt '  Password (it is not shown)'
        Request-Setting -Cfg $cfg -Key 'VMName' | Should -Be 'ok'
        Set-HVCanAsk $false
        Read-YesNo -Question 'Nobody is there?' | Should -BeFalse
        # Then: the questions and the answers, in order; the password is "(not shown)"
        $asked = @(Get-HVDetailKind -Path $path -Kind 'ASK')
        $answered = @(Get-HVDetailKind -Path $path -Kind 'ANSWER')
        $asked | Should -Be @('Make the test change?', '> [y/N]', 'Keep the default?', '> [Y/n]', 'Password (it is not shown)',
            (Get-SettingSpec 'VMName').Ask, 'Nobody is there?', '> [y/N]')
        $answered | Should -Be @('typed: y', 'Enter: the default [Y/n]', '(not shown)', "given (command line or settings file), not asked: $($cfg.VMName)",
            'nobody can answer')
        $typed.Length | Should -Be $secret.Length -Because 'the stand-in password was read'
        $text = [System.IO.File]::ReadAllText($path)
        $text | Should -Not -Match ([regex]::Escape($secret))
        $text | Should -Not -Match 'Fict1onal'
    }
}
