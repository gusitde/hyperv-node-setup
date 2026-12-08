# The first page: eight entries, the choice, what each entry calls, and what ends the page.
# The phases, the readiness list, the preparation and the settings page are faked here (Install-HVMocksExtraFlow).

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

    It 'there are eight, in order: four phases, check, prepare, settings, exit' {
        $entries = @(Get-FirstPageEntries -State @{})
        $entries.Count | Should -Be 8
        @($entries | Select-Object -First 4 | ForEach-Object { $_.Phase }) | Should -Be @(1, 2, 3, 4)
        @($entries | Select-Object -Last 4 | ForEach-Object { $_.Action }) | Should -Be @('check', 'prepare', 'settings', 'exit')
        @($entries | Select-Object -Last 4 | ForEach-Object { $_.Phase }) | Should -Be @(0, 0, 0, 0)
    }
    It 'the phases carry their title and the state of their last run' {
        $state = @{ '1' = [pscustomobject]@{ code = 10; at = '2026-12-07 09:00' }; '3' = [pscustomobject]@{ code = 0; at = '2026-12-07 09:05' } }
        $entries = @(Get-FirstPageEntries -State $state)
        $entries[0].Text | Should -Match '^Phase 1 - Set up this node +waits for the restart of Windows \(2026-12-07 09:00\)$'
        $entries[1].Text | Should -Match '^Phase 2 - Link with the cluster +not run yet$'
        $entries[2].Text | Should -Match '^Phase 3 - Scan both sides +done \(2026-12-07 09:05\)$'
        $entries[3].Text | Should -Match '^Phase 4 - Create the report +not run yet$'
    }
    It 'the other four are worded as in the help text of the launcher' {
        $texts = @(Get-FirstPageEntries -State @{} | Select-Object -Last 4 | ForEach-Object { $_.Text })
        $texts[0] | Should -Be 'Check the test VM: is it ready to move?'
        $texts[1] | Should -Be 'Prepare the test VM for a move (the ISO leaves it)'
        $texts[2] | Should -Be 'Settings: show them, or have the questions asked again'
        $texts[3] | Should -Be 'Exit'
    }
    It 'the page prints the list with numbers, where the settings come from, and offers the next phase' {
        Set-HVAnswers @('8')
        $cfg = @{ Source = 'a test source' }
        Invoke-FirstPage -Cfg $cfg | Should -Be 0
        (Get-HVConsoleMatch '^-- First page ').Count | Should -Be 1
        (Get-HVLineMatch '^INFO Settings from: a test source$').Count | Should -Be 1
        (Get-HVConsoleMatch '^     1\) Phase 1 - Set up this node +not run yet$').Count | Should -Be 1
        (Get-HVConsoleMatch '^     8\) Exit$').Count | Should -Be 1
        @($global:HVPrompts)[0] | Should -Be '    choice # [1]'
    }
    It 'the default is the next phase to do: after phase 1 is done, 2; after 1 to 4 are done, 4' {
        Save-PhaseResult -Phase 1 -Code 0
        Set-HVAnswers @('8')
        $null = Invoke-FirstPage -Cfg @{ Source = 'x' }
        @($global:HVPrompts)[0] | Should -Be '    choice # [2]'
        foreach ($n in 2, 3, 4) { Save-PhaseResult -Phase $n -Code 0 }
        Set-HVAnswers @('8')
        $null = Invoke-FirstPage -Cfg @{ Source = 'x' }
        @($global:HVPrompts)[-1] | Should -Be '    choice # [4]'
    }
}

Describe 'What each entry calls' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraFlow
        $script:Cfg = @{ Source = 'a test' }
    }

    It 'the answer <Number> calls only <Name> with the settings, then the page comes back, then Exit' -ForEach @(
        @{ Number = '1'; Name = 'Invoke-PhaseSetup' }, @{ Number = '2'; Name = 'Invoke-PhaseLink' }
        @{ Number = '3'; Name = 'Invoke-PhaseScan' }, @{ Number = '4'; Name = 'Invoke-PhaseReport' }
        @{ Number = '5'; Name = 'Invoke-CheckReady' }, @{ Number = '6'; Name = 'Invoke-PrepareMove' }
        @{ Number = '7'; Name = 'Show-Settings' }
    ) {
        Set-HVAnswers @($Number, '', '8')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        @($global:HVCalls | Where-Object { $_ -ne 'Read-Answer' }) | Should -Be @($Name)
        Should -Invoke $Name -Times 1 -Exactly -ParameterFilter { $Cfg.Source -eq 'a test' }
        Get-HVCallCount 'Read-Answer' | Should -Be 3 -Because 'the choice, "back to the first page", the choice'
        (Get-HVConsoleMatch 'Enter = back to the first page').Count | Should -Be 1
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'Exit alone calls nothing and ends with 0' {
        Set-HVAnswers @('8')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        @($global:HVCalls | Where-Object { $_ -ne 'Read-Answer' }).Count | Should -Be 0
    }
    It 'Exit ends with the code of the last thing that ran' {
        Set-HVFakeCode 'Invoke-PhaseScan' 3
        Set-HVAnswers @('3', '', '8')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 3
    }
    It 'the last thing that ran wins: a failed phase and then a good one end with 0' {
        Set-HVFakeCode 'Invoke-PhaseScan' 3
        Set-HVAnswers @('3', '', '4', '', '8')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
    }
    It 'a phase is noted on the page: the next visit shows its result' {
        Set-HVFakeCode 'Invoke-PhaseSetup' 2
        Set-HVAnswers @('1', '', '8')
        $null = Invoke-FirstPage -Cfg $script:Cfg
        (Get-HVConsoleMatch '^     1\) Phase 1 - Set up this node +stopped by you \(').Count | Should -Be 1
        (Read-PhaseState)['1'].code | Should -Be 2
    }
}

Describe 'What ends the first page' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraFlow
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
        (Get-HVLineMatch '^WARN Choose 1 to 8\.').Count | Should -Be 3
        @($global:HVPrompts | Where-Object { $_ -match 'choice #' })[0] | Should -Match '\[1\]'
        @($global:HVPrompts | Where-Object { $_ -match 'choice #' })[1] | Should -Not -Match '\['
    }
    It 'nobody answers: the next phase ran once, not again and again, and its code is returned' {
        Set-HVFakeCode 'Invoke-PhaseSetup' 1
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 1
        Get-HVCallCount 'Invoke-PhaseSetup' | Should -Be 1
    }
    It 'after a round in which something was typed, Enter takes the next phase again' {
        Set-HVAnswers @('1', '', '', '', '8')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        Get-HVCallCount 'Invoke-PhaseSetup' | Should -Be 1
        Get-HVCallCount 'Invoke-PhaseLink' | Should -Be 1 -Because 'typed 1, then Enter took the next phase to do, which is phase 2 now'
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'three wrong choices end the page with the code of the last thing (0 here), after three questions' {
        Set-HVAnswers @('x', '99', '0', '8')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 3
        (Get-HVLineMatch '^WARN Choose 1 to 8\.').Count | Should -Be 3
        @($global:HVCalls | Where-Object { $_ -ne 'Read-Answer' }).Count | Should -Be 0
    }
    It 'a session that cannot ask never shows the page' {
        Set-HVCanAsk $false
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
}
