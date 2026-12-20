# The notes of the first page: the result of the last run of each step, kept in HyperV-Node.phases.json.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll {
    Remove-HVExtraFlow
    Restore-HVEnvironment
}

Describe 'Saving and reading the notes' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'there is no file: the state is empty' {
        (Read-PhaseState).Count | Should -Be 0
    }
    It 'a saved result is read back with its code and the time' {
        Save-PhaseResult -Phase 1 -Code 10
        $state = Read-PhaseState
        $state['1'].code | Should -Be 10
        $state['1'].at | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d$'
        Test-Path -LiteralPath $global:HVPhaseStatePath | Should -BeTrue
    }
    It 'a second step is added, the first stays; a new run of a step replaces its note' {
        Save-PhaseResult -Phase 1 -Code 0
        Save-PhaseResult -Phase 3 -Code 2
        Save-PhaseResult -Phase 1 -Code 3
        $state = Read-PhaseState
        @($state.Keys | Sort-Object) | Should -Be @('1', '3')
        $state['1'].code | Should -Be 3
        $state['3'].code | Should -Be 2
    }
    It 'the file names the computer and carries a note for the reader' {
        Save-PhaseResult -Phase 2 -Code 0
        $json = Get-Content -LiteralPath $global:HVPhaseStatePath -Raw | ConvertFrom-Json
        $json._computer | Should -Be 'HV-NODE-01'
        $json._note | Should -Match 'first page'
    }
    It 'a file written by another computer is ignored' {
        Save-PhaseResult -Phase 1 -Code 0
        $env:COMPUTERNAME = 'OTHER-HOST'
        (Read-PhaseState).Count | Should -Be 0
        $env:COMPUTERNAME = 'HV-NODE-01'
        (Read-PhaseState).Count | Should -Be 1
    }
    It 'an unreadable file gives an empty state, and a new save starts again' {
        Set-Content -LiteralPath $global:HVPhaseStatePath -Value 'this is { not json'
        (Read-PhaseState).Count | Should -Be 0
        Save-PhaseResult -Phase 4 -Code 0
        (Read-PhaseState)['4'].code | Should -Be 0
    }
    It 'only the numbers of steps are taken from the file: 1 to 17, and no other key' {
        $text = ('{ "_computer": "HV-NODE-01", "0": { "code": 0, "at": "x" }, "1": { "code": 0, "at": "x" }, "5": { "code": 1, "at": "y" }, ' +
            '"6": { "code": 0, "at": "x" }, "7": { "code": 0, "at": "x" }, "18": { "code": 0, "at": "x" }, "55": { "code": 0, "at": "x" }, "abc": 1 }')
        Set-Content -LiteralPath $global:HVPhaseStatePath -Value $text
        @((Read-PhaseState).Keys | Sort-Object { [int]$_ }) | Should -Be @('1', '5', '6', '7')
        (Read-PhaseState)['5'].code | Should -Be 1
    }
    It 'a saved result of step 5 is read back with its code and the time' {
        Save-PhaseResult -Phase 5 -Code 3
        $state = Read-PhaseState
        $state['5'].code | Should -Be 3
        $state['5'].at | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d$'
    }
    It 'a note that cannot be written is left out without an error' {
        $global:HVPhaseStatePath = Join-Path (Join-Path (Get-HVFolder) 'no-such-folder') 'HyperV-Node.phases.json'
        { Save-PhaseResult -Phase 1 -Code 0 } | Should -Not -Throw
        (Read-PhaseState).Count | Should -Be 0
    }
}

Describe 'What the first page says about a step' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'the code <Code> reads "<Words>"' -ForEach @(
        @{ Code = 0; Words = 'done' }, @{ Code = 1; Words = 'not complete' }, @{ Code = 2; Words = 'stopped by you' }
        @{ Code = 3; Words = 'a task failed' }, @{ Code = 10; Words = 'waits for the restart of Windows' }
    ) {
        $state = @{ '2' = [pscustomobject]@{ code = $Code; at = '2026-12-07 09:30' } }
        Get-PhaseStateText -State $state -Phase 2 | Should -Be "$Words (step ended 2026-12-07 09:30)"
    }
    It 'an unknown code says "ended with code n"' {
        $state = @{ '1' = [pscustomobject]@{ code = 7; at = '2026-12-07 09:30' } }
        Get-PhaseStateText -State $state -Phase 1 | Should -Be 'ended with code 7 (step ended 2026-12-07 09:30)'
    }
    It 'a step without a note is "not run yet"' {
        Get-PhaseStateText -State @{} -Phase 3 | Should -Be 'not run yet'
        Get-PhaseStateText -State @{} -Phase 5 | Should -Be 'not run yet'
    }
    It 'step 5 reads the same words as the others: the code <Code> reads "<Words>"' -ForEach @(
        @{ Code = 0; Words = 'done' }, @{ Code = 1; Words = 'not complete' }, @{ Code = 2; Words = 'stopped by you' }, @{ Code = 3; Words = 'a task failed' }
    ) {
        $state = @{ '5' = [pscustomobject]@{ code = $Code; at = '2026-12-08 11:00' } }
        Get-PhaseStateText -State $state -Phase 5 | Should -Be "$Words (step ended 2026-12-08 11:00)"
    }
}

Describe 'The next step to do' {
    BeforeEach { $script:Done = [pscustomobject]@{ code = 0; at = 'x' } }

    It 'nothing run yet: step 1' {
        Get-NextPhase -State @{} | Should -Be 1
    }
    It 'the first step that is not done: 1 done gives 2, 1 and 2 done give 3' {
        Get-NextPhase -State @{ '1' = $script:Done } | Should -Be 2
        Get-NextPhase -State @{ '1' = $script:Done; '2' = $script:Done } | Should -Be 3
    }
    It 'a step that ended with a code other than 0 is offered again' {
        $failed = [pscustomobject]@{ code = 10; at = 'x' }
        Get-NextPhase -State @{ '1' = $failed; '2' = $script:Done } | Should -Be 1
    }
    It 'a step not done after a later one that is: the first gap wins' {
        Get-NextPhase -State @{ '1' = $script:Done; '3' = $script:Done } | Should -Be 2
    }
    It 'all four done: step 4' {
        $all = @{ '1' = $script:Done; '2' = $script:Done; '3' = $script:Done; '4' = $script:Done }
        Get-NextPhase -State $all | Should -Be 4
    }
    It 'step 5 is never the next step, whatever the notes say: <Label>' -ForEach @(
        @{ Label = 'nothing run'; Keys = @() }, @{ Label = '1 to 4 done'; Keys = @('1', '2', '3', '4') }
        @{ Label = '1 to 4 done and 5 done'; Keys = @('1', '2', '3', '4', '5') }, @{ Label = 'only 5 done'; Keys = @('5') }
        @{ Label = '1 to 3 done'; Keys = @('1', '2', '3') }
    ) {
        $state = @{}
        foreach ($k in $Keys) { $state[$k] = $script:Done }
        Get-NextPhase -State $state | Should -BeIn @(1, 2, 3, 4)
        Get-NextPhase -State $state | Should -Not -Be 5
    }
    It 'step 5 that ended with a code other than 0 does not make Enter offer step 5 either' {
        $all = @{ '1' = $script:Done; '2' = $script:Done; '3' = $script:Done; '4' = $script:Done; '5' = [pscustomobject]@{ code = 3; at = 'x' } }
        Get-NextPhase -State $all | Should -Be 4
    }
}

Describe 'Invoke-Phase' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraFlowMove
        $script:Cfg = @{ Source = 'a test' }
    }

    It 'step <Number> runs only <Name>, with the settings, and returns its code' -ForEach @(
        @{ Number = 1; Name = 'Invoke-PhaseSetup' }, @{ Number = 2; Name = 'Invoke-PhaseLink' }
        @{ Number = 3; Name = 'Invoke-PhaseScan' }, @{ Number = 4; Name = 'Invoke-PhaseReport' }, @{ Number = 5; Name = 'Invoke-PhaseMove' }
        @{ Number = 6; Name = 'Invoke-PhaseMigration' }
    ) {
        Set-HVFakeCode $Name 3
        Invoke-Phase -Number $Number -Cfg $script:Cfg | Should -Be 3
        @($global:HVCalls) | Should -Be @($Name)
        Should -Invoke $Name -Times 1 -Exactly -ParameterFilter { $Cfg.Source -eq 'a test' }
    }
    It 'in a session that can ask every step is noted with its code' -ForEach @(
        @{ Number = 1 }, @{ Number = 2 }, @{ Number = 3 }, @{ Number = 4 }, @{ Number = 5 }
    ) {
        $null = Invoke-Phase -Number $Number -Cfg $script:Cfg
        (Read-PhaseState)["$Number"].code | Should -Be 0
    }
    It 'in a session that cannot ask, step <Number> is NOT noted (a dry run says nothing about it)' -ForEach @(
        @{ Number = 1 }, @{ Number = 2 }, @{ Number = 5 }
    ) {
        Set-HVCanAsk $false
        $null = Invoke-Phase -Number $Number -Cfg $script:Cfg
        (Read-PhaseState).Count | Should -Be 0
        Test-Path -LiteralPath $global:HVPhaseStatePath | Should -BeFalse
    }
    It 'in a session that cannot ask, step <Number> IS noted (it reads, it does its work)' -ForEach @(
        @{ Number = 3 }, @{ Number = 4 }
    ) {
        Set-HVCanAsk $false
        Set-HVFakeCode (@('', '', '', 'Invoke-PhaseScan', 'Invoke-PhaseReport')[$Number]) 1
        $null = Invoke-Phase -Number $Number -Cfg $script:Cfg
        (Read-PhaseState)["$Number"].code | Should -Be 1
    }
    It 'step <Number>, that could ask at its start and could not on the way, is NOT noted: it says nothing about the step' -ForEach @(
        @{ Number = 1; Name = 'Invoke-PhaseSetup' }, @{ Number = 2; Name = 'Invoke-PhaseLink' }, @{ Number = 5; Name = 'Invoke-PhaseMove' }
    ) {
        Mock -CommandName $Name -MockWith { Add-HVCall 'ran'; Set-HVCanAsk $false; 1 }
        Invoke-Phase -Number $Number -Cfg $script:Cfg | Should -Be 1
        Get-HVCallCount 'ran' | Should -Be 1
        (Read-PhaseState).Count | Should -Be 0
        Test-Path -LiteralPath $global:HVPhaseStatePath | Should -BeFalse
    }
    It 'step 5 in a session that cannot ask keeps the note of its earlier run as it was' {
        Save-PhaseResult -Phase 5 -Code 3
        Set-HVCanAsk $false
        Set-HVFakeCode 'Invoke-PhaseMove' 0
        $null = Invoke-Phase -Number 5 -Cfg $script:Cfg
        (Read-PhaseState)['5'].code | Should -Be 3
    }
}
