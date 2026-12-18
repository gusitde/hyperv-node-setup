# How a step of chapter 2 ends when one of its tasks ends with STOP (S-C2STOP-1 to S-C2STOP-3): by a check of the task,
# by a question that nobody could answer, or by an answer. The tasks are made up for the test: the rule is that of
# the step, whatever its tasks are. No test reaches a server. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll { Restore-HVEnvironment }

Describe 'A step of chapter 2 that a task stopped: who stopped it decides how it ends' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        # Two tasks that would change something when they are answered with yes: the step ends at the first.
        $script:Asked = @((New-HVStep -Id '90.1' -Name 'First change'), (New-HVStep -Id '90.2' -Name 'Second change'))
    }

    # Given a task that only reads, and whose check finds what stops the step; When the step runs; Then the row of
    # the task is STOP, its line says what the check found, the task after it is not reached, and the step ends
    # with 1; So that the first page says "not complete" for a step that nobody stopped; As measured by the exit,
    # the rows and the line.
    It 'S-C2STOP-1: a check of a task that stops the step ends it with 1 (not complete), never with 2' {
        $reads = New-FlowStep -Id '90.1' -Name 'A read' -Action { param($c, $s) Add-HVCall 'Action:90.1' } -Check {
            param($c, $s) return (New-StepCheck -Ok $true -Good 'the server still has 2 VM(s)' -Stops)
        }
        $run = Invoke-ChapterTwoSteps -Steps @($reads, $script:Asked[1])
        $run.Exit | Should -Be 1
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('STOP', 'LEFT')
        (Get-HVLineMatch '^STOP checked: the server still has 2 VM\(s\)$').Count | Should -Be 1
        (Get-HVLineMatch 'by your answer|nobody can answer').Count | Should -Be 0
        Get-HVStepCalls | Should -Be @('Action:90.1')
    }

    # Given a task that asks before it changes something, in a session where nobody can answer; When the step
    # runs; Then the task is not done and says "nobody can answer", nothing is changed, and the step ends with 1;
    # So that a run without a person is never counted as stopped by one; As measured by the exit, the rows, the
    # line and the calls.
    It 'S-C2STOP-2: a question that nobody could answer ends the step with 1, and nothing was changed' {
        Set-HVCanAsk $false
        $run = Invoke-ChapterTwoSteps -Steps $script:Asked
        $run.Exit | Should -Be 1
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('STOP', 'LEFT')
        (Get-HVLineMatch '^INFO 90\.1 First change: not done, nobody can answer\. Nothing was changed by this task\.$').Count | Should -Be 1
        (Get-HVLineMatch 'by your answer').Count | Should -Be 0
        Get-HVStepCalls | Should -Be @()
    }

    # Given the same task and a person who answers no; When the step runs; Then the task is not done "by your
    # answer", nothing is changed, and the step ends with 2; So that "stopped by you" is said only when a person
    # stopped the step; As measured by the exit, the rows, the line and the calls.
    It 'S-C2STOP-3: an answer of no ends the step with 2 (stopped by you), and nothing was changed' {
        Set-HVDefaultAnswer 'n'
        $run = Invoke-ChapterTwoSteps -Steps $script:Asked
        $run.Exit | Should -Be 2
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('STOP', 'LEFT')
        (Get-HVLineMatch '^INFO 90\.1 First change: not done, by your answer\. Nothing was changed by this task\.$').Count | Should -Be 1
        Get-HVStepCalls | Should -Be @()
    }
}
