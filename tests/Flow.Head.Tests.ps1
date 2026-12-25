# What a task shows: its head before the question, and the results table that ends a step.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The head of a task' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Step = New-FlowStep -Id '2.4a' -Name 'Account AZL-N1' -Changes 'directory' -Marks 'WINDOWS MUST RESTART', 'SECOND' `
            -What 'line one', 'line two' -Why 'the reason' -Command 'Set-ADComputer AZL-N1'
    }

    It 'the first line has TASK n/total, the id, the name, the mark of the change and the further marks' {
        Write-StepHead -Step $script:Step -Number 2 -Total 5
        $expected = '  TASK 2/5  2.4a  Account AZL-N1  [CHANGES ACTIVE DIRECTORY]  [WINDOWS MUST RESTART]  [SECOND]'
        (Get-HVConsoleMatch '^  TASK ').Count | Should -Be 1
        @(Get-HVConsoleMatch '^  TASK ')[0] | Should -Be $expected
    }
    It 'the change "<Changes>" is marked "<Mark>"' -ForEach @(
        @{ Changes = 'server'; Mark = 'CHANGES THIS SERVER' }, @{ Changes = 'directory'; Mark = 'CHANGES ACTIVE DIRECTORY' }
        @{ Changes = 'files'; Mark = 'WRITES TEST FILES' }, @{ Changes = 'vm'; Mark = 'CHANGES THE TEST VM' }
    ) {
        $step = New-FlowStep -Id '1.1' -Name 'N' -Changes $Changes
        Write-StepHead -Step $step -Number 1 -Total 1
        @(Get-HVConsoleMatch '^  TASK ')[0] | Should -Be "  TASK 1/1  1.1  N  [$Mark]"
    }
    It 'a task that only reads has no mark of change' {
        Write-StepHead -Step (New-FlowStep -Id '1.9' -Name 'Verify') -Number 1 -Total 1
        @(Get-HVConsoleMatch '^  TASK ')[0] | Should -Be '  TASK 1/1  1.9  Verify'
    }
    It 'What, Why and Command follow: the label stands on the first line only' {
        Write-StepHead -Step $script:Step -Number 1 -Total 1
        (Get-HVConsoleMatch '^      What: line one$').Count | Should -Be 1
        (Get-HVConsoleMatch '^ {12}line two$').Count | Should -Be 1
        (Get-HVConsoleMatch '^      Why:  the reason$').Count | Should -Be 1
        (Get-HVConsoleMatch '^      Command: Set-ADComputer AZL-N1$').Count | Should -Be 1
    }
    It 'without a command there is no Command line' {
        Write-StepHead -Step (New-FlowStep -Id '1.1' -Name 'N') -Number 1 -Total 1
        (Get-HVConsoleMatch 'Command:').Count | Should -Be 0
    }
    It 'the strip shows the tasks done so far: 0 of 4 at task 1, 2 of 4 at task 3' {
        Write-StepHead -Step $script:Step -Number 1 -Total 4
        Write-StepHead -Step $script:Step -Number 3 -Total 4
        (Get-HVConsoleMatch '^  \[.{30}\]  0/4 tasks$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  \[.{30}\]  2/4 tasks$').Count | Should -Be 1
    }
    It 'the strip fills in proportion: a full block per done share' {
        Write-FlowStrip -Done 15 -Total 30
        $full = [string](Get-Glyph 'Full')
        @(Get-HVConsoleMatch 'tasks$')[0] | Should -Match ('^  \[' + $full + '{15}.{15}\]  15/30 tasks$')
    }
    It 'the head counts over the needed tasks only, in a run' {
        Set-HVDefaultAnswer 'y'
        $steps = @((New-HVStep -Id '1.1' -Needed $false), (New-HVStep -Id '1.2'), (New-HVStep -Id '1.3'))
        $null = Invoke-FlowSteps -Title 'T' -Steps $steps -Ctx @{ Exit = $null }
        (Get-HVConsoleMatch '^  TASK 1/2  1\.2 ').Count | Should -Be 1
        (Get-HVConsoleMatch '^  TASK 2/2  1\.3 ').Count | Should -Be 1
        (Get-HVConsoleMatch '^  TASK .*1\.1 ').Count | Should -Be 0
    }
}

Describe 'The results table' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'one row per task in order, with the result and the time; the title and the header come first' {
        Set-HVDefaultAnswer 'y'
        $steps = @(1..3 | ForEach-Object { New-HVStep -Id "1.$_" -Name "Task $_" })
        $null = Invoke-FlowSteps -Title 'STEP ONE' -Steps $steps -Ctx @{ Exit = $null }
        (Get-HVConsoleMatch '^  STEP ONE$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  Task  +Name +Result +Time$').Count | Should -Be 1
        $rows = @(Get-HVConsoleMatch '^  1\.\d +Task \d +OK +\d\d:\d\d$')
        $rows.Count | Should -Be 3
        $rows[0] | Should -Match '^  1\.1 +Task 1 '
        $rows[2] | Should -Match '^  1\.3 +Task 3 '
    }
    It 'the totals line counts OK and DONE as done, FAIL as failed, SKIP STOP and LEFT as not done' {
        $rows = @('OK', 'DONE', 'FAIL', 'SKIP', 'STOP', 'LEFT') | ForEach-Object {
            [pscustomobject]@{ Id = "1.$_"; Name = "n $_"; Result = $_; Seconds = 61; Detail = '' }
        }
        Write-FlowSummary -Title 'T' -Rows $rows
        (Get-HVConsoleMatch '^  totals: 2 done, 1 failed, 3 not done \(1 stopped by an answer, 1 left out, 1 not reached\)$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  1\.OK +n OK +OK +01:01$').Count | Should -Be 1
    }
    It 'a long name is cut to 45 characters and three dots' {
        $name = 'A' * 60
        $row = [pscustomobject]@{ Id = '1.1'; Name = $name; Result = 'OK'; Seconds = 3; Detail = '' }
        Write-FlowSummary -Title 'T' -Rows @($row)
        (Get-HVConsoleMatch ('^  1\.1 +' + ('A' * 45) + '\.\.\. +OK +00:03$')).Count | Should -Be 1
        (Get-HVConsoleMatch ('A{46}')).Count | Should -Be 0
    }
    It 'a name of exactly 48 characters is kept whole' {
        $name = 'B' * 48
        $row = [pscustomobject]@{ Id = '1.1'; Name = $name; Result = 'OK'; Seconds = 0; Detail = '' }
        Write-FlowSummary -Title 'T' -Rows @($row)
        (Get-HVConsoleMatch ('^  1\.1 +' + $name + ' ')).Count | Should -Be 1
    }
    It 'a task that did not run has no time: a dash' {
        $steps = @((New-HVStep -Id '1.1' -Needed $false))
        $null = Invoke-FlowSteps -Title 'T' -Steps $steps -Ctx @{ Exit = $null }
        (Get-HVConsoleMatch '^  1\.1 +Test task +DONE +-$').Count | Should -Be 1
    }
    It 'Format-StepTime gives mm:ss, and a dash below zero' {
        Format-StepTime 0 | Should -Be '00:00'
        Format-StepTime 75 | Should -Be '01:15'
        Format-StepTime 3599 | Should -Be '59:59'
        Format-StepTime -1 | Should -Be '-'
    }
    # Given a task or a copy that took an hour or more; When its time is written; Then the hours stand before the minutes; So that nobody reads
    # the 355 minutes of a large disk as 355 hours; As measured by the text of five times.
    It 'S-LONGTIME-1: a time of an hour or more is written with its hours' {
        Format-StepTime 3600 | Should -BeExactly '1:00:00'
        Format-StepTime 4505 | Should -BeExactly '1:15:05'
        Format-StepTime 21312 | Should -BeExactly '5:55:12'
        Format-StepTime 86399 | Should -BeExactly '23:59:59'
        Format-StepTime 255600 | Should -BeExactly '71:00:00'
    }
    It 'Get-FlowRows keeps the row of a run, DONE for a task not needed, LEFT for one not reached' {
        $steps = @((New-HVStep -Id 'a' -Needed $false), (New-HVStep -Id 'b'), (New-HVStep -Id 'c'))
        $ran = [pscustomobject]@{ Id = 'b'; Name = 'Test task'; Result = 'FAIL'; Seconds = 4; Detail = 'x' }
        $rows = @(Get-FlowRows -Steps $steps -Rows @($ran))
        @($rows | ForEach-Object { $_.Result }) | Should -Be @('DONE', 'FAIL', 'LEFT')
        $rows[1].Detail | Should -Be 'x'
    }
}
