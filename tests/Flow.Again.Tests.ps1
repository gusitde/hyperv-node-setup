# The step engine: a failed step can be tried again in place (S-RETRY-01 to S-RETRY-04). Only the letter r does it;
# a step that changes something is offered it only when its action can be repeated as it is (Again); a session
# that cannot ask is never offered it. Steps are built in the test; they only record their calls. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # A step whose action fails the first $Fails times it runs, and counts its runs in HVTries.
    function script:New-FailingStep {
        param([int]$Fails, [string]$Changes = '', [switch]$Again, [string]$Id = '9.1')
        $step = @{ Id = $Id; Name = 'Probe'; Changes = $Changes; Again = [bool]$Again; Data = $Fails }
        $step.Action = { param($c, $s) $global:HVTries++; if ($global:HVTries -le [int]$s.Data) { throw "try $($global:HVTries) failed" } }
        $step.Check = { New-StepCheck -Ok $true -Good 'the probe is there' -Bad 'no' }
        return (New-FlowStep @step)
    }
    function script:Invoke-Probe {
        param($Step, [string[]]$Answers = @())
        if ($Answers.Count -gt 0) { Set-HVAnswers $Answers }
        return (Invoke-FlowSteps -Title 'Probe' -Steps @($Step) -Ctx @{ Exit = $null })
    }
    $script:AgainPrompt = '  > r = try this step again, Enter = stop here'
}
AfterAll { $global:HVTries = $null; Restore-HVEnvironment }

Describe 'A failed step can be tried again in place' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $global:HVTries = 0
    }

    It 'S-RETRY-01: a step that only reads fails once, the answer r runs it again, and the run ends as done' {
        $run = Invoke-Probe -Step (New-FailingStep -Fails 1) -Answers 'r'
        $run.Exit | Should -Be 0
        $global:HVTries | Should -Be 2
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be 'the probe is there'
        (Get-HVLineMatch '^FAIL Step 9\.1 Probe failed: try 1 failed$').Count | Should -Be 1
        (Get-HVLineMatch '^INFO 9\.1 Probe: trying again\.$').Count | Should -Be 1
        @($global:HVPrompts | Where-Object { $_ -ceq $script:AgainPrompt }).Count | Should -Be 1
    }
    It 'S-RETRY-01: it is asked after every failure, as often as the answer is r' {
        $run = Invoke-Probe -Step (New-FailingStep -Fails 2) -Answers 'r', 'R'
        $run.Exit | Should -Be 0
        $global:HVTries | Should -Be 3
        @($global:HVPrompts | Where-Object { $_ -ceq $script:AgainPrompt }).Count | Should -Be 2
    }
    It 'S-RETRY-02: <Label> leaves the step failed: exit 3, one run, the row says FAIL' -ForEach @(
        @{ Label = 'Enter'; Answer = '' }
        @{ Label = 'the answer y'; Answer = 'y' }
        @{ Label = 'the answer yes'; Answer = 'yes' }
        @{ Label = 'the answer retry'; Answer = 'retry' }
    ) {
        $run = Invoke-Probe -Step (New-FailingStep -Fails 1) -Answers $Answer
        $run.Exit | Should -Be 3
        $global:HVTries | Should -Be 1
        $run.Rows[0].Result | Should -Be 'FAIL'
        $run.Rows[0].Detail | Should -Be 'try 1 failed'
    }
    It 'S-RETRY-03: a step that changes something and is not marked Again is not offered it' {
        $run = Invoke-Probe -Step (New-FailingStep -Fails 1 -Changes 'server') -Answers 'y', 'r'
        $run.Exit | Should -Be 3
        $global:HVTries | Should -Be 1
        @($global:HVPrompts | Where-Object { $_ -ceq $script:AgainPrompt }).Count | Should -Be 0
    }
    It 'S-RETRY-03: a step that changes something and is marked Again is offered it, and is not asked its question a second time' {
        $run = Invoke-Probe -Step (New-FailingStep -Fails 1 -Changes 'server' -Again) -Answers 'y', 'r'
        $run.Exit | Should -Be 0
        $global:HVTries | Should -Be 2
        @($global:HVPrompts | Where-Object { $_ -ceq $script:AgainPrompt }).Count | Should -Be 1
        @($global:HVPrompts | Where-Object { $_ -like '*y/N*' }).Count | Should -Be 1
    }
    It 'S-RETRY-04: a session that cannot ask is never offered it' {
        $global:HVCanAsk = $false
        $run = Invoke-Probe -Step (New-FailingStep -Fails 1)
        $run.Exit | Should -Be 3
        $global:HVTries | Should -Be 1
        @($global:HVPrompts).Count | Should -Be 0
    }
    It 'a new step is not marked Again unless it says so' {
        (New-FlowStep -Id '1.1' -Name 'Ports').Again | Should -BeFalse
        (New-FlowStep -Id '1.1' -Name 'Ports' -Again).Again | Should -BeTrue
    }
    It 'the steps that can be repeated as they are say so: the account steps and the tickets of phase 2, the cluster commands' {
        Add-HVCluster -W $global:HVWorld
        $link = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true -ForWrite $true
        $steps = @(Get-LinkSteps -Link $link)
        @($steps | Where-Object { $_.Changes -eq 'directory' -and $_.Needed -and -not $_.Again }).Count | Should -Be 0
        @($steps | Where-Object { $_.Id -eq '2.5' })[0].Again | Should -BeTrue
        (New-ClusterToolsStep).Again | Should -BeTrue
    }
}
