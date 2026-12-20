# The task engine, part 2: a task that is left out by itself with a reason (Ready), a task whose text is completed when it comes up,
# an extra task that may fail (OnFail continue), and a declined task when nobody can answer or when somebody can. Tasks are built in the
# test with New-HVStep; they only record their calls.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'A task that is left out by itself with a reason' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVDefaultAnswer 'y'
        $script:Ctx = @{ Exit = $null }
        $script:Left = New-HVStep -Id '3.4' -Name 'Transfer test'
        $script:Left.Ready = { param($c, $s) 'there is nothing to measure against' }
        $script:Next = New-HVStep -Id '3.5' -Name 'Save' -Changes ''
    }

    It 'the row is SKIP with the reason, the line says why, no question is asked and the action does not run' {
        $run = Invoke-FlowSteps -Title 'T' -Steps @($script:Left, $script:Next) -Ctx $script:Ctx
        $run.Rows[0].Result | Should -Be 'SKIP'
        $run.Rows[0].Detail | Should -Be 'there is nothing to measure against'
        (Get-HVLineMatch '^INFO 3\.4 Transfer test: not done, there is nothing to measure against\. Nothing was changed by this task\.$').Count |
            Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Get-HVStepCalls | Should -Not -Contain 'Action:3.4'
    }
    It 'the next task runs and the run ends with exit 0' {
        $run = Invoke-FlowSteps -Title 'T' -Steps @($script:Left, $script:Next) -Ctx $script:Ctx
        $run.Exit | Should -Be 0
        Get-HVStepCalls | Should -Be @('Action:3.5', 'Check:3.5')
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('SKIP', 'OK')
        (Get-HVConsoleMatch '^  3\.4 +Transfer test +SKIP ').Count | Should -Be 1
    }
    It 'the same reason when nobody can answer: it is the reason that is named, not "nobody can answer"' {
        Set-HVCanAsk $false
        $run = Invoke-FlowSteps -Title 'T' -Steps @($script:Left, $script:Next) -Ctx $script:Ctx
        $run.Exit | Should -Be 0
        (Get-HVLineMatch '^INFO 3\.4 Transfer test: not done, there is nothing to measure against\.').Count | Should -Be 1
        (Get-HVLineMatch 'nobody can answer').Count | Should -Be 0
    }
}

Describe 'A task that completes its own text when it comes up' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVDefaultAnswer 'y'
        $script:Ctx = @{ Exit = $null }
    }

    It 'Ready returns an empty text and sets What: the head shows the new text, the task is asked and done' {
        $step = New-HVStep -Id '3.4' -Name 'Transfer test'
        $step.What = @('the old text')
        $step.Ready = { param($c, $s) $s.What = @('the text with the node name AZL-N1'); '' }
        $run = Invoke-FlowSteps -Title 'T' -Steps @($step) -Ctx $script:Ctx
        (Get-HVConsoleMatch '^      What: the text with the node name AZL-N1$').Count | Should -Be 1
        (Get-HVConsoleMatch 'the old text').Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 1
        $run.Rows[0].Result | Should -Be 'OK'
    }
    It 'Ready runs before the head is written, on every run of the task' {
        $step = New-HVStep -Id '3.4' -Name 'Transfer test'
        $step.Ready = { param($c, $s) Add-HVCall 'Ready'; '' }
        $null = Invoke-FlowSteps -Title 'T' -Steps @($step) -Ctx $script:Ctx
        $calls = @($global:HVCalls)
        [array]::IndexOf($calls, 'Ready') | Should -BeLessThan ([array]::IndexOf($calls, 'Read-Answer'))
        Get-HVCallCount 'Ready' | Should -Be 1
    }
}

Describe 'An extra task (OnFail continue)' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVDefaultAnswer 'y'
        $script:Ctx = @{ Exit = $null }
        $script:Extra = New-HVStep -Id '3.4' -Name 'Transfer test' -Throw 'the test file could not be written.'
        $script:Extra.OnFail = 'continue'
        $script:Next = New-HVStep -Id '3.5' -Name 'Save' -Changes ''
    }

    It 'a failing extra: row FAIL, the line ends "The step goes on without it.", the next task runs, exit 0' {
        $run = Invoke-FlowSteps -Title 'T' -Steps @($script:Extra, $script:Next) -Ctx $script:Ctx
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('FAIL', 'OK')
        $line = '^FAIL Task 3\.4 Transfer test failed: the test file could not be written\. The step goes on without it\.$'
        (Get-HVLineMatch $line).Count | Should -Be 1
        Get-HVStepCalls | Should -Be @('Action:3.4', 'Action:3.5', 'Check:3.5')
        $run.Exit | Should -Be 0
    }
    It 'a check that is not Ok fails an extra the same way' {
        $step = New-HVStep -Id '3.4' -Name 'Transfer test' -CheckOk $false
        $step.OnFail = 'continue'
        $run = Invoke-FlowSteps -Title 'T' -Steps @($step, $script:Next) -Ctx $script:Ctx
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'FAIL'
        (Get-HVLineMatch 'The step goes on without it\.$').Count | Should -Be 1
    }
    It 'a task that is not an extra ends the run with 3 at the same failure, and the line has no such sentence' {
        $plain = New-HVStep -Id '3.4' -Name 'Transfer test' -Throw 'the test file could not be written.'
        $run = Invoke-FlowSteps -Title 'T' -Steps @($plain, $script:Next) -Ctx $script:Ctx
        $run.Exit | Should -Be 3
        (Get-HVLineMatch 'The step goes on without it').Count | Should -Be 0
        $run.Rows[1].Result | Should -Be 'LEFT'
    }
}

Describe 'A declined task: nobody can answer, or somebody does' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Ctx = @{ Exit = $null }
        $script:Steps = @((New-HVStep -Id '1.1' -Name 'Firewall'), (New-HVStep -Id '1.2' -Name 'Switch'))
    }

    It 'nobody can answer: exit 1, the line says "nobody can answer", the row is STOP, nothing was changed' {
        Set-HVCanAsk $false
        $run = Invoke-FlowSteps -Title 'T' -Steps $script:Steps -Ctx $script:Ctx
        $run.Exit | Should -Be 1
        (Get-HVLineMatch '^INFO 1\.1 Firewall: not done, nobody can answer\. Nothing was changed by this task\.$').Count | Should -Be 1
        (Get-HVLineMatch 'by your answer').Count | Should -Be 0
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('STOP', 'LEFT')
        Get-HVStepCalls | Should -Be @()
    }
    It 'somebody answers no: exit 2 and "by your answer"' {
        Set-HVDefaultAnswer 'n'
        $run = Invoke-FlowSteps -Title 'T' -Steps $script:Steps -Ctx $script:Ctx
        $run.Exit | Should -Be 2
        (Get-HVLineMatch '^INFO 1\.1 Firewall: not done, by your answer\. Nothing was changed by this task\.$').Count | Should -Be 1
        (Get-HVLineMatch 'nobody can answer').Count | Should -Be 0
    }
    It 'a declined task that the step can do without (skip) goes on in both cases: SKIP, exit 0' -ForEach @(
        @{ Can = $true }, @{ Can = $false }
    ) {
        Set-HVCanAsk $Can
        Set-HVDefaultAnswer 'n'
        $steps = @((New-HVStep -Id '1.1' -Name 'Firewall' -OnNo 'skip'), (New-HVStep -Id '1.2' -Name 'Switch' -Changes ''))
        $run = Invoke-FlowSteps -Title 'T' -Steps $steps -Ctx $script:Ctx
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'SKIP'
    }
}

Describe 'A Ready block that throws' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVDefaultAnswer 'y'
        $script:Ctx = @{ Exit = $null }
        $script:Broken = New-HVStep -Id '3.4' -Name 'Transfer test'
        $script:Broken.Ready = { param($c, $s) throw 'the volume could not be read' }
        $script:Next = New-HVStep -Id '3.5' -Name 'Save' -Changes ''
    }

    It 'the task fails: row FAIL, the line says it could not be prepared, no question, the action does not run, exit 3' {
        $run = Invoke-FlowSteps -Title 'T' -Steps @($script:Broken, $script:Next) -Ctx $script:Ctx
        $run.Exit | Should -Be 3
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('FAIL', 'LEFT')
        $line = '^FAIL Task 3\.4 Transfer test failed: it could not be prepared: the volume could not be read$'
        (Get-HVLineMatch $line).Count | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Get-HVStepCalls | Should -Be @()
    }
    It 'an extra task (OnFail continue): the line ends "The step goes on without it.", the next task runs, exit 0' {
        $script:Broken.OnFail = 'continue'
        $run = Invoke-FlowSteps -Title 'T' -Steps @($script:Broken, $script:Next) -Ctx $script:Ctx
        $run.Exit | Should -Be 0
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('FAIL', 'OK')
        $line = '^FAIL Task 3\.4 Transfer test failed: it could not be prepared: the volume could not be read\. The step goes on without it\.$'
        (Get-HVLineMatch $line).Count | Should -Be 1
        Get-HVStepCalls | Should -Be @('Action:3.5', 'Check:3.5')
    }
    It 'the head of the task is still shown before the line' {
        $null = Invoke-FlowSteps -Title 'T' -Steps @($script:Broken) -Ctx $script:Ctx
        (Get-HVConsoleMatch '^  TASK 1/1  3\.4  Transfer test').Count | Should -Be 1
    }
}
