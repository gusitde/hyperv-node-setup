# The task engine, part 3: a task whose question names what a person chose first (Choose, S-ADD-44). Tasks are built in the test with New-HVStep;
# they only record their calls.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # A task whose part Choose is the given block, and one after it that only reads.
    function script:Invoke-ChooseRun {
        param([scriptblock]$Choose, [scriptblock]$Ready = $null, [string]$Throw = '')
        $step = New-HVStep -Id '18.4' -Name 'Storage network' -Throw $Throw
        $step.Choose = $Choose
        $step.Ready = $Ready
        $step.Again = $true
        return (Invoke-FlowSteps -Title 'T' -Steps @($step, (New-HVStep -Id '18.5' -Name 'Witness' -Changes '')) -Ctx @{ Exit = $null; Port = 'Port3' })
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'A task that asks for a choice before its own question' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Heads = -1
        $script:Pick = { param($c, $s)
            Add-HVCall 'Choose'
            $script:Heads = (Get-HVConsoleMatch '^  TASK 1/2  18\.4').Count
            $s.Ask = "Use $($c.Port)?"
            '' }
    }

    # Given a task whose question depends on what a person chooses; When it comes up; Then its head is shown, the choice is made once, and
    # the question names it; So that a person says yes to what they chose, and knows by then what the task does; As measured by the head
    # that stands at the choice, the question, the order of the calls, and a second try that asks for no second choice.
    It 'S-ADD-44: the choice comes after the head and before the question, and is made once' {
        Set-HVAnswers @('y')
        $run = Invoke-ChooseRun -Choose $script:Pick
        $script:Heads | Should -Be 1
        (Get-HVConsoleMatch '^  Use Port3\?$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  Do 18\.4 now\?$').Count | Should -Be 0
        @($global:HVCalls | Where-Object { $_ -match '^(Choose|Read-Answer|Action:18\.4|Check:18\.4)$' }) |
            Should -Be @('Choose', 'Read-Answer', 'Action:18.4', 'Check:18.4')
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK')
        $global:HVCalls.Clear()
        Set-HVAnswers @('y', 'r', '')
        (Invoke-ChooseRun -Choose $script:Pick -Throw 'no link').Rows[0].Detail | Should -Be 'no link'
        Get-HVCallCount 'Choose' | Should -Be 1
        Get-HVCallCount 'Action:18.4' | Should -Be 2
    }

    # Given a task that names a word to type; When its choice sets that word; Then only the word goes on; So that a choice can ask for the name of what
    # it changes; As measured by the row after a plain yes, and after the word.
    It 'S-ADD-44: the word to type can come from the choice' {
        $word = { param($c, $s) $s.Word = 'AZL-NEW'; $s.Hint = 'the name of the cluster'; '' }
        foreach ($case in @{ Said = 'y'; Want = 'STOP' }, @{ Said = 'AZL-NEW'; Want = 'OK' }) {
            Set-HVAnswers @($case.Said)
            (Invoke-ChooseRun -Choose $word).Rows[0].Result | Should -Be $case.Want
        }
    }

    # Given a choice that finds nothing to do, one that fails, and a task that is left out or fails before its choice; When the task comes up; Then it
    # is left out with the reason or fails with it, nothing is asked and its action does not run, and no choice is made for a task
    # that does not run; So that nobody chooses for nothing; As measured by the rows, the questions and the calls.
    It 'S-ADD-44: a choice that says why leaves the task out, one that fails fails it, and a task that does not run asks for none' -ForEach @(
        @{ Pick = { 'there is one port' }; Ready = $null; Rows = @('SKIP', 'OK'); Detail = 'there is one port'; Exit = 0 }
        @{ Pick = { throw 'no ports' }; Ready = $null; Rows = @('FAIL', 'LEFT'); Detail = 'it could not be prepared: no ports'; Exit = 3 }
        @{ Pick = { Add-HVCall 'Choose'; '' }; Ready = { 'it is there' }; Rows = @('SKIP', 'OK'); Detail = 'it is there'; Exit = 0 }
        @{ Pick = { Add-HVCall 'Choose'; '' }; Ready = { throw 'no answer' }; Rows = @('FAIL', 'LEFT')
            Detail = 'it could not be prepared: no answer'; Exit = 3 }) {
        $run = Invoke-ChooseRun -Choose $Pick -Ready $Ready
        $run.Exit | Should -Be $Exit
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be $Rows
        $run.Rows[0].Detail | Should -Be $Detail
        (Get-HVConsoleMatch '^  TASK 1/2  18\.4').Count | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Get-HVCallCount 'Choose' | Should -Be 0
        Get-HVStepCalls | Should -Not -Contain 'Action:18.4'
    }
}
