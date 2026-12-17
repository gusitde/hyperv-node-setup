# The task engine: a task is built, asked when it changes something, done and read back; the run ends where a
# task fails, is declined, or says Windows must restart. Tasks are built in the test; they only record their calls.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'New-FlowStep and New-StepCheck' {
    It 'a task has defaults: needed, only reads, asks "Run this task?", stops on a no' {
        $step = New-FlowStep -Id '1.1' -Name 'Ports'
        $step.Id | Should -Be '1.1'
        $step.Name | Should -Be 'Ports'
        $step.Needed | Should -BeTrue
        $step.Changes | Should -Be ''
        $step.Typed | Should -BeFalse
        $step.OnNo | Should -Be 'stop'
        $step.Ask | Should -Be 'Run this task?'
        $step.Command | Should -Be ''
        $step.Data | Should -BeNullOrEmpty
    }
    It 'marks, what and why are always lists' {
        $step = New-FlowStep -Id '1.1' -Name 'Ports' -Marks 'WINDOWS MUST RESTART' -What 'one line'
        @($step.Marks) | Should -Be @('WINDOWS MUST RESTART')
        @($step.What) | Should -Be @('one line')
        @($step.Why).Count | Should -Be 0
        $step.Marks -is [array] | Should -BeTrue
    }
    It 'every given field is kept, the switch Typed too' {
        $action = { 'x' }
        $step = New-FlowStep -Id '1.2' -Name 'Storage' -Needed $false -Changes 'server' -Typed -OnNo 'skip' -Command 'Format-Volume' `
            -Ask 'Erase?' -Data @{ Disk = 1 } -Action $action
        $step.Needed | Should -BeFalse
        $step.Typed | Should -BeTrue
        $step.OnNo | Should -Be 'skip'
        $step.Command | Should -Be 'Format-Volume'
        $step.Ask | Should -Be 'Erase?'
        $step.Data.Disk | Should -Be 1
        $step.Action | Should -Be $action
    }
    It 'New-StepCheck gives the Good text when Ok and the Bad text when not' {
        $good = New-StepCheck -Ok $true -Good 'it is there' -Bad 'it is not'
        $good.Ok | Should -BeTrue
        $good.Text | Should -Be 'it is there'
        $bad = New-StepCheck -Ok $false -Good 'it is there' -Bad 'it is not'
        $bad.Ok | Should -BeFalse
        $bad.Text | Should -Be 'it is not'
    }
}

Describe 'Invoke-FlowSteps: asking' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Ctx = @{ Exit = $null }
    }

    It 'a task that only reads is not asked; its action and its check run' {
        $run = Invoke-FlowSteps -Title 'T' -Steps @(New-HVStep -Id '1.1' -Changes '') -Ctx $script:Ctx
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        Get-HVStepCalls | Should -Be @('Action:1.1', 'Check:1.1')
    }
    It 'a task that changes is asked with its own question and the plain yes' {
        Set-HVAnswers @('y')
        $null = Invoke-FlowSteps -Title 'T' -Steps @(New-HVStep -Id '1.2') -Ctx $script:Ctx
        (Get-HVConsoleMatch '^  Do 1\.2 now\?$').Count | Should -Be 1
        @($global:HVPrompts) | Should -Be @('  > [y/N]')
    }
    It 'a typed task is asked with the typed yes: a plain y declines it' {
        Set-HVAnswers @('y')
        $run = Invoke-FlowSteps -Title 'T' -Steps @(New-HVStep -Id '1.2' -Typed) -Ctx $script:Ctx
        @($global:HVPrompts)[0] | Should -Match 'Type yes'
        $run.Rows[0].Result | Should -Be 'STOP'
        Get-HVStepCalls | Should -Be @()
    }
    It 'a typed task with the answer yes is done' {
        Set-HVAnswers @('YES')
        $run = Invoke-FlowSteps -Title 'T' -Steps @(New-HVStep -Id '1.2' -Typed) -Ctx $script:Ctx
        $run.Rows[0].Result | Should -Be 'OK'
    }
    It 'yes: the action runs, then the check; the row is OK with the text of the check' {
        Set-HVAnswers @('y')
        $run = Invoke-FlowSteps -Title 'T' -Steps @(New-HVStep -Id '1.2') -Ctx $script:Ctx
        Get-HVStepCalls | Should -Be @('Action:1.2', 'Check:1.2')
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be 'good 1.2'
        (Get-HVLineMatch '^OK checked: good 1\.2').Count | Should -Be 1
    }
}

Describe 'Invoke-FlowSteps: what ends a run' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVDefaultAnswer 'y'
        $script:Ctx = @{ Exit = $null }
    }

    It 'a check that is not Ok fails the task: exit 3, the action is not undone, later tasks are LEFT' {
        $steps = @((New-HVStep -Id '1.1' -CheckOk $false), (New-HVStep -Id '1.2'))
        $run = Invoke-FlowSteps -Title 'T' -Steps $steps -Ctx $script:Ctx
        $run.Exit | Should -Be 3
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('FAIL', 'LEFT')
        $run.Rows[0].Detail | Should -Be 'the task ran, but its result is not there: bad 1.1'
        Get-HVStepCalls | Should -Be @('Action:1.1', 'Check:1.1') -Because 'nothing runs after it, and nothing is undone'
        Get-HVCallCount 'Read-Answer' | Should -Be 1
        (Get-HVLineMatch '^FAIL Task 1\.1 Test task failed: the task ran, but its result is not there: bad 1\.1').Count | Should -Be 1
    }
    It 'an action that throws fails the task with the first line of the message; no check runs' {
        $steps = @((New-HVStep -Id '1.1' -Throw "first line`nsecond line"), (New-HVStep -Id '1.2'))
        $run = Invoke-FlowSteps -Title 'T' -Steps $steps -Ctx $script:Ctx
        $run.Exit | Should -Be 3
        $run.Rows[0].Result | Should -Be 'FAIL'
        $run.Rows[0].Detail | Should -Be 'first line'
        $run.Rows[1].Result | Should -Be 'LEFT'
        Get-HVStepCalls | Should -Be @('Action:1.1')
        (Get-HVLineMatch '^FAIL Task 1\.1 Test task failed: first line$').Count | Should -Be 1
    }
    It 'a no at a task with OnNo stop: STOP, exit 2, later tasks LEFT, nothing changed by the task' {
        Set-HVDefaultAnswer 'n'
        $steps = @((New-HVStep -Id '1.1' -OnNo 'stop'), (New-HVStep -Id '1.2'))
        $run = Invoke-FlowSteps -Title 'T' -Steps $steps -Ctx $script:Ctx
        $run.Exit | Should -Be 2
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('STOP', 'LEFT')
        Get-HVStepCalls | Should -Be @()
        (Get-HVLineMatch '^INFO 1\.1 Test task: not done, by your answer\. Nothing was changed by this task\.').Count | Should -Be 1
    }
    It 'a no at a task with OnNo skip: SKIP, and the next task runs' {
        Set-HVAnswers @('n', 'y')
        $steps = @((New-HVStep -Id '1.1' -OnNo 'skip'), (New-HVStep -Id '1.2'))
        $run = Invoke-FlowSteps -Title 'T' -Steps $steps -Ctx $script:Ctx
        $run.Exit | Should -Be 0
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('SKIP', 'OK')
        Get-HVStepCalls | Should -Be @('Action:1.2', 'Check:1.2')
    }
    It 'a task that is not needed is not run, not asked, and shows as DONE; the others are numbered without it' {
        $steps = @((New-HVStep -Id '1.1' -Needed $false), (New-HVStep -Id '1.2'))
        $run = Invoke-FlowSteps -Title 'T' -Steps $steps -Ctx $script:Ctx
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('DONE', 'OK')
        @($run.Rows | ForEach-Object { $_.Seconds }) | Should -Be @(-1, 0)
        Get-HVStepCalls | Should -Be @('Action:1.2', 'Check:1.2')
        Get-HVCallCount 'Read-Answer' | Should -Be 1
        (Get-HVConsoleMatch '^  TASK 1/1  1\.2 ').Count | Should -Be 1
    }
    It 'Ctx.Exit set by an action ends the run with that code (10); the rest is LEFT; the task itself is OK' {
        $steps = @((New-HVStep -Id '1.1' -SetExit 10), (New-HVStep -Id '1.2'))
        $run = Invoke-FlowSteps -Title 'T' -Steps $steps -Ctx $script:Ctx
        $run.Exit | Should -Be 10
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'LEFT')
        Get-HVStepCalls | Should -Be @('Action:1.1', 'Check:1.1')
    }
    It 'every task done: exit 0 and a row for each task, in the order of the tasks' {
        $steps = @(1..3 | ForEach-Object { New-HVStep -Id "1.$_" -Changes '' })
        $run = Invoke-FlowSteps -Title 'T' -Steps $steps -Ctx $script:Ctx
        $run.Exit | Should -Be 0
        @($run.Rows | ForEach-Object { $_.Id }) | Should -Be @('1.1', '1.2', '1.3')
    }
}

Describe 'Confirm-PhaseSteps' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'in a session that cannot ask: 0, the DRY RUN line names the step, nothing is asked' {
        Set-HVCanAsk $false
        Confirm-PhaseSteps -Phase 2 | Should -Be 0
        (Get-HVLineMatch '^INFO DRY RUN: nothing was changed\. .*choose step 2\.$').Count | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'a no (or Enter): 2 and "Nothing was changed."' {
        Set-HVAnswers @('n', '')
        Confirm-PhaseSteps -Phase 1 | Should -Be 2
        Confirm-PhaseSteps -Phase 1 | Should -Be 2
        (Get-HVLineMatch '^INFO Nothing was changed\.$').Count | Should -Be 2
    }
    It 'a yes: $null, the step goes on; the question names the tasks' {
        Set-HVAnswers @('y')
        Confirm-PhaseSteps -Phase 1 | Should -BeNullOrEmpty
        (Get-HVConsoleMatch '^  Go through the tasks now\?').Count | Should -Be 1
    }
}
