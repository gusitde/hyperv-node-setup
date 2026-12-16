# The first page: nine entries, the choice, what each entry calls, and what ends the page.
# The phases (phase 5 too), the readiness list, the preparation and the settings page are faked here (Install-HVMocksExtraFlowMove).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll {
    Remove-HVExtraFlow
    Restore-HVEnvironment
}

Describe 'The entries of the first page' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'there are eleven, in order: the storage, six phases, check, prepare, settings, exit' {
        $entries = @(Get-FirstPageEntries -State @{})
        $entries.Count | Should -Be 11
        $entries[0].Action | Should -Be 'storage'
        $entries[0].Phase | Should -Be 0
        @($entries | Select-Object -Skip 1 -First 6 | ForEach-Object { $_.Phase }) | Should -Be @(1, 2, 3, 4, 5, 6)
        @($entries | Select-Object -Skip 1 -First 6 | ForEach-Object { $_.Action }) | Should -Be @('', '', '', '', '', '')
        @($entries | Select-Object -Last 4 | ForEach-Object { $_.Action }) | Should -Be @('check', 'prepare', 'settings', 'exit')
        @($entries | Select-Object -Last 4 | ForEach-Object { $_.Phase }) | Should -Be @(0, 0, 0, 0)
    }
    It 'the phases carry their title and the state of their last run' {
        $state = @{ '1' = [pscustomobject]@{ code = 10; at = '2026-12-07 09:00' }; '3' = [pscustomobject]@{ code = 0; at = '2026-12-07 09:05' }
            '5' = [pscustomobject]@{ code = 2; at = '2026-12-08 11:20' } }
        $entries = @(Get-FirstPageEntries -State $state)
        $entries[0].Text | Should -Be 'Storage - make a RAID drive for the VMs (before phase 1, only where it is needed)'
        $entries[1].Text | Should -Match '^Phase 1 - Set up this node +waits for the restart of Windows \(phase ended 2026-12-07 09:00\)$'
        $entries[2].Text | Should -Match '^Phase 2 - Link with the cluster +not run yet$'
        $entries[3].Text | Should -Match '^Phase 3 - Scan both sides +done \(phase ended 2026-12-07 09:05\)$'
        $entries[4].Text | Should -Match '^Phase 4 - Create the report +not run yet$'
        $entries[5].Text | Should -Match '^Phase 5 - Move VMs +stopped by you \(phase ended 2026-12-08 11:20\)$'
        $entries[6].Text | Should -Match '^Phase 6 - Migration report +not run yet$'
    }
    It 'phase 5 is a line of its own, number 5, with its title and "not run yet" before its first run' {
        $entry = @(Get-FirstPageEntries -State @{})[5]
        $entry.Text | Should -Match '^Phase 5 - Move VMs +not run yet$'
        $entry.Phase | Should -Be 5
    }
    It 'phase 6 is the last phase, number 6, with its title and "not run yet" before its first run' {
        $entry = @(Get-FirstPageEntries -State @{})[6]
        $entry.Text | Should -Match '^Phase 6 - Migration report +not run yet$'
        $entry.Phase | Should -Be 6
    }
    It 'the other four are worded as in the help text of the launcher' {
        $texts = @(Get-FirstPageEntries -State @{} | Select-Object -Last 4 | ForEach-Object { $_.Text })
        $texts[0] | Should -Be 'Check the test VM: is it ready to move?'
        $texts[1] | Should -Be 'Prepare the test VM for a move (the ISO leaves it)'
        $texts[2] | Should -Be 'Settings: show them, or have the questions asked again'
        $texts[3] | Should -Be 'Exit'
    }
    It 'the page prints the list with numbers, where the settings come from, and offers the next phase' {
        Set-HVAnswers @('10')
        $cfg = @{ Source = 'a test source' }
        Invoke-FirstPage -Cfg $cfg | Should -Be 0
        (Get-HVConsoleMatch '^-- First page ').Count | Should -Be 1
        (Get-HVLineMatch '^INFO Settings from: a test source$').Count | Should -Be 1
        (Get-HVConsoleMatch '^     0\) Storage - make a RAID drive for the VMs \(before phase 1, only where it is needed\)$').Count | Should -Be 1
        (Get-HVConsoleMatch '^     1\) Phase 1 - Set up this node +not run yet$').Count | Should -Be 1
        (Get-HVConsoleMatch '^     5\) Phase 5 - Move VMs +not run yet$').Count | Should -Be 1
        (Get-HVConsoleMatch '^     6\) Phase 6 - Migration report +not run yet$').Count | Should -Be 1
        (Get-HVConsoleMatch '^     7\) Check the test VM: is it ready to move\?$').Count | Should -Be 1
        (Get-HVConsoleMatch '^     8\) Prepare the test VM for a move \(the ISO leaves it\)$').Count | Should -Be 1
        (Get-HVConsoleMatch '^     9\) Settings: show them, or have the questions asked again$').Count | Should -Be 1
        (Get-HVConsoleMatch '^    10\) Exit$').Count | Should -Be 1
        @($global:HVPrompts)[0] | Should -Be '    choice # [1]'
    }
    It 'the default is the next phase to do: after phase 1 is done, 2; after 1 to 4 are done, 4 (never 5)' {
        Save-PhaseResult -Phase 1 -Code 0
        Set-HVAnswers @('10')
        $null = Invoke-FirstPage -Cfg @{ Source = 'x' }
        @($global:HVPrompts)[0] | Should -Be '    choice # [2]'
        foreach ($n in 2, 3, 4) { Save-PhaseResult -Phase $n -Code 0 }
        Set-HVAnswers @('10')
        $null = Invoke-FirstPage -Cfg @{ Source = 'x' }
        @($global:HVPrompts)[-1] | Should -Be '    choice # [4]'
    }
    It 'phase 5 is never offered by Enter: with the phases 1 to 4 done and phase 5 not run, or run, the default stays 4' {
        foreach ($n in 1, 2, 3, 4) { Save-PhaseResult -Phase $n -Code 0 }
        Set-HVAnswers @('10')
        $null = Invoke-FirstPage -Cfg @{ Source = 'x' }
        Save-PhaseResult -Phase 5 -Code 1
        Set-HVAnswers @('10')
        $null = Invoke-FirstPage -Cfg @{ Source = 'x' }
        @($global:HVPrompts) | Should -Be @('    choice # [4]', '    choice # [4]')
    }
    It 'phase 5 done, but phase 2 not: Enter offers phase 2 (phase 5 does not count for the next phase)' {
        Save-PhaseResult -Phase 1 -Code 0
        Save-PhaseResult -Phase 5 -Code 0
        Set-HVAnswers @('10')
        $null = Invoke-FirstPage -Cfg @{ Source = 'x' }
        @($global:HVPrompts)[0] | Should -Be '    choice # [2]'
    }
}

Describe 'What each entry calls' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraFlowMove
        $script:Cfg = @{ Source = 'a test' }
    }

    It 'the answer <Number> calls only <Name> with the settings, then the page comes back, then Exit' -ForEach @(
        @{ Number = '1'; Name = 'Invoke-PhaseSetup' }, @{ Number = '2'; Name = 'Invoke-PhaseLink' }
        @{ Number = '3'; Name = 'Invoke-PhaseScan' }, @{ Number = '4'; Name = 'Invoke-PhaseReport' }
        @{ Number = '5'; Name = 'Invoke-PhaseMove' }, @{ Number = '6'; Name = 'Invoke-PhaseMigration' }
        @{ Number = '7'; Name = 'Invoke-CheckReady' }, @{ Number = '8'; Name = 'Invoke-PrepareMove' }
        @{ Number = '9'; Name = 'Show-Settings' }, @{ Number = '0'; Name = 'Invoke-StoragePage' }
    ) {
        Set-HVAnswers @($Number, '', '10')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        @($global:HVCalls | Where-Object { $_ -ne 'Read-Answer' }) | Should -Be @($Name)
        Should -Invoke $Name -Times 1 -Exactly -ParameterFilter { $Cfg.Source -eq 'a test' }
        Get-HVCallCount 'Read-Answer' | Should -Be 3 -Because 'the choice, "back to the first page", the choice'
        (Get-HVConsoleMatch 'Enter = back to the first page').Count | Should -Be 1
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'Exit alone calls nothing and ends with 0' {
        Set-HVAnswers @('10')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        @($global:HVCalls | Where-Object { $_ -ne 'Read-Answer' }).Count | Should -Be 0
    }
    It 'Exit ends with the code of the last thing that ran' {
        Set-HVFakeCode 'Invoke-PhaseScan' 3
        Set-HVAnswers @('3', '', '10')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 3
    }
    It 'phase 5 ends the run with its own code when it is the last thing that ran' {
        Set-HVFakeCode 'Invoke-PhaseMove' 3
        Set-HVAnswers @('5', '', '10')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 3
    }
    It 'the last thing that ran wins: a failed phase and then a good one end with 0' {
        Set-HVFakeCode 'Invoke-PhaseScan' 3
        Set-HVAnswers @('3', '', '4', '', '10')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
    }
    It 'a phase is noted on the page: the next visit shows its result' {
        Set-HVFakeCode 'Invoke-PhaseSetup' 2
        Set-HVAnswers @('1', '', '10')
        $null = Invoke-FirstPage -Cfg $script:Cfg
        # the line of a phase that ended any other way than done carries ! in its margin (the marks of the page)
        (Get-HVConsoleMatch '^ !   1\) Phase 1 - Set up this node +stopped by you \(').Count | Should -Be 1
        (Read-PhaseState)['1'].code | Should -Be 2
    }
    It 'phase 5 is noted after a run that could ask: the next visit shows its result on its line' -ForEach @(
        @{ Code = 0; Words = 'done' }, @{ Code = 1; Words = 'not complete' }, @{ Code = 2; Words = 'stopped by you' }, @{ Code = 3; Words = 'a step failed' }
    ) {
        Set-HVFakeCode 'Invoke-PhaseMove' $Code
        Set-HVAnswers @('5', '', '10')
        $null = Invoke-FirstPage -Cfg $script:Cfg
        # the second visit shows the mark of the result in the margin: the check mark for done, ! for any other end
        $sign = '!'
        if ($Code -eq 0) { $sign = [string][char]0x221A }
        (Get-HVConsoleMatch "^ $sign   5\) Phase 5 - Move VMs +$Words \(phase ended \d{4}-\d\d-\d\d \d\d:\d\d").Count | Should -Be 1 -Because 'the second visit'
        (Get-HVConsoleMatch '^     5\) Phase 5 - Move VMs +not run yet$').Count | Should -Be 1 -Because 'the first visit'
        (Read-PhaseState)['5'].code | Should -Be $Code
    }
    It 'the result of phase 5 does not change what Enter offers: the page after a run of phase 5 still offers phase 1' {
        Set-HVFakeCode 'Invoke-PhaseMove' 0
        Set-HVAnswers @('5', '', '10')
        $null = Invoke-FirstPage -Cfg $script:Cfg
        @($global:HVPrompts | Where-Object { $_ -match 'choice #' }) | Should -Be @('    choice # [1]', '    choice # [1]')
    }
}

Describe 'What ends the first page' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraFlowMove
        $script:Cfg = @{ Source = 'a test' }
    }

    It 'the exit code 10 ends the loop at once: no "back to the first page", no second choice' {
        Set-HVFakeCode 'Invoke-PhaseSetup' 10
        Set-HVAnswers @('1', 'x', 'x')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 10
        Get-HVCallCount 'Read-Answer' | Should -Be 1
        $global:HVAnswers.Count | Should -Be 2
    }
    It 'nobody answers (only empty answers): one round at most, then a number must be typed, and the page ends' {
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 5 -Because 'the choice, back to the page, then three tries without a default'
        (Get-HVLineMatch '^WARN Choose 0 to 10, or 20 to 30 or R or 12 or L or U or I\.').Count | Should -Be 3
        @($global:HVPrompts | Where-Object { $_ -match 'choice #' })[0] | Should -Match '\[1\]'
        @($global:HVPrompts | Where-Object { $_ -match 'choice #' })[1] | Should -Not -Match '\['
    }
    It 'nobody answers: the next phase ran once, not again and again, and its code is returned' {
        Set-HVFakeCode 'Invoke-PhaseSetup' 1
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 1
        Get-HVCallCount 'Invoke-PhaseSetup' | Should -Be 1
    }
    It 'after a round in which something was typed, Enter takes the next phase again' {
        Set-HVAnswers @('1', '', '', '', '10')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        Get-HVCallCount 'Invoke-PhaseSetup' | Should -Be 1
        Get-HVCallCount 'Invoke-PhaseLink' | Should -Be 1 -Because 'typed 1, then Enter took the next phase to do, which is phase 2 now'
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'three wrong choices end the page with the code of the last thing (0 here), after three questions' {
        Set-HVAnswers @('x', '99', '11', '10')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 3
        (Get-HVLineMatch '^WARN Choose 0 to 10, or 20 to 30 or R or 12 or L or U or I\.').Count | Should -Be 3
        @($global:HVCalls | Where-Object { $_ -ne 'Read-Answer' }).Count | Should -Be 0
    }
    It 'the number 11 is no choice: the page asks again' {
        Set-HVAnswers @('11', '10')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        (Get-HVLineMatch '^WARN Choose 0 to 10, or 20 to 30 or R or 12 or L or U or I\.').Count | Should -Be 1
        @($global:HVCalls | Where-Object { $_ -ne 'Read-Answer' }).Count | Should -Be 0
    }
    It 'a session that cannot ask never shows the page' {
        Set-HVCanAsk $false
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
}
