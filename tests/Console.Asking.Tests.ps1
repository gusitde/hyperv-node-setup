# Core/Console.ps1, the REAL functions: Read-Answer counts the empty answers and Test-CanAsk is false after 40 of them.
# Helpers.World.Tests.ps1 covers the counter and the mock; here Test-CanAsk itself and the question that cannot be shown.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # Taken before any mock, as Helpers.World.Tests.ps1 does it.
    $script:RealReadAnswer = (Get-Command -Name Read-Answer -CommandType Function).ScriptBlock
    $script:RealCanAsk = (Get-Command -Name Test-CanAsk -CommandType Function).ScriptBlock
}
AfterAll { Restore-HVEnvironment }

Describe 'Console: asking and the empty answers' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'the real Test-CanAsk follows the counter: true below 40 empty answers (in an interactive session), false from 40' {
        Set-HVEmptyAnswers 39
        (& $script:RealCanAsk) | Should -Be ([Environment]::UserInteractive)
        Set-HVEmptyAnswers 40
        (& $script:RealCanAsk) | Should -BeFalse
    }
    It 'forty empty answers in a row with the real Read-Answer: nobody is there any more' {
        Mock Read-Host { '  ' }
        foreach ($i in 1..40) { $null = & $script:RealReadAnswer 'prompt' }
        Get-HVEmptyAnswers | Should -Be 40
        (& $script:RealCanAsk) | Should -BeFalse
    }
    It 'a typed answer before the fortieth starts the count again' {
        Mock Read-Host { '' }
        foreach ($i in 1..39) { $null = & $script:RealReadAnswer 'prompt' }
        Mock Read-Host { 'x' }
        (& $script:RealReadAnswer 'prompt') | Should -Be 'x'
        Get-HVEmptyAnswers | Should -Be 0
    }
    It 'a question that cannot be shown counts as no answer and nobody is asked after it' {
        Mock Read-Host { throw 'no console' }
        (& $script:RealReadAnswer 'prompt') | Should -BeExactly ''
        Get-HVEmptyAnswers | Should -Be 40
        (& $script:RealCanAsk) | Should -BeFalse
        (Get-HVLineMatch '^INFO This session cannot answer questions \(no console\): taken as no answer\.').Count | Should -Be 1
    }
}
