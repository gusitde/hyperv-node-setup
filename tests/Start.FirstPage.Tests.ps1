# The first page: eleven helpers under their letters, then the steps under their numbers (chapter 1: 1 to 6, chapter 2:
# 7 to 18), the choice, what each line calls, and what ends the page.
# The steps (step 5 too), the readiness list, the preparation and the settings page are faked here (Install-HVMocksExtraFlowMove).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll {
    Remove-HVExtraFlow
    Restore-HVEnvironment
}

Describe 'The lines of the first page' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'the helpers are eleven, each under its letter, in order: R D T P F S L U I C X' {
        $helpers = @($script:FirstPageHelpers)
        @($helpers | ForEach-Object { $_.Key }) | Should -Be @('R', 'D', 'T', 'P', 'F', 'S', 'L', 'U', 'I', 'C', 'X')
        $actions = @('rights', 'storage', 'check', 'prepare', 'fix', 'settings', 'logs', 'update', 'import', 'catchup', 'exit')
        @($helpers | ForEach-Object { $_.Action }) | Should -Be $actions
        @($helpers | ForEach-Object { $_.Phase } | Sort-Object -Unique) | Should -Be @(0)
    }
    It 'the steps are numbered straight through: the six of chapter 1, then the twelve of chapter 2' {
        $entries = @(Get-FirstPageEntries -State @{})
        $entries.Count | Should -Be 18
        @($entries | Select-Object -First 6 | ForEach-Object { $_.Phase }) | Should -Be @(1, 2, 3, 4, 5, 6)
        @($entries | Select-Object -First 6 | ForEach-Object { $_.Action }) | Should -Be @('', '', '', '', '', '')
        @($entries | Select-Object -Skip 6 | ForEach-Object { $_.Action } | Sort-Object -Unique) | Should -Be @('chapter2')
        @($entries | Select-Object -Skip 6 | ForEach-Object { $_.Key }) | Should -Be @(7..18)
    }
    It 'the steps carry their number, their name and the state of their last run' {
        $state = @{ '1' = [pscustomobject]@{ code = 10; at = '2026-12-07 09:00' }; '3' = [pscustomobject]@{ code = 0; at = '2026-12-07 09:05' }
            '5' = [pscustomobject]@{ code = 2; at = '2026-12-08 11:20' } }
        $entries = @(Get-FirstPageEntries -State $state)
        $entries[0].Text | Should -Match '^Step 1 - Set up this node +waits for the restart of Windows \(step ended 2026-12-07 09:00\)$'
        $entries[1].Text | Should -Match '^Step 2 - Link with the cluster +not run yet$'
        $entries[2].Text | Should -Match '^Step 3 - Scan both sides +done \(step ended 2026-12-07 09:05\)$'
        $entries[3].Text | Should -Match '^Step 4 - Create the report +not run yet$'
        $entries[4].Text | Should -Match '^Step 5 - Move VMs +stopped by you \(step ended 2026-12-08 11:20\)$'
        $entries[5].Text | Should -Match '^Step 6 - Migration report +not run yet$'
        $entries[6].Text | Should -Match '^Step 7 - Check the requirements +not run yet$'
        $entries[16].Text | Should -Match '^Step 17 - Take down the old cluster +not run yet$'
    }
    It 'the state of every step stands in one column' {
        $entries = @(Get-FirstPageEntries -State @{})
        @($entries | ForEach-Object { $_.Text.IndexOf('not run yet') } | Sort-Object -Unique) | Should -Be @(37)
    }
    It 'step 5 is a line of its own, number 5, with its name and "not run yet" before its first run' {
        $entry = @(Get-FirstPageEntries -State @{})[4]
        $entry.Text | Should -Match '^Step 5 - Move VMs +not run yet$'
        $entry.Phase | Should -Be 5
    }
    It 'the helpers are worded as in the help text of the launcher' {
        $help = [System.IO.File]::ReadAllText((Join-Path $global:HVRoot 'Setup-HyperVNode.ps1'))
        foreach ($helper in @($script:FirstPageHelpers)) {
            $help | Should -Match ("(?m)^      $($helper.Key)  " + [regex]::Escape($helper.Text) + '\r?$')
        }
        @($script:FirstPageHelpers | Where-Object { $_.Key -eq 'T' })[0].Text | Should -Be 'Check the test VM: is it ready to move?'
        @($script:FirstPageHelpers | Where-Object { $_.Key -eq 'X' })[0].Text | Should -Be 'Exit'
    }
    It 'the page prints three groups in order: the helpers by letter, chapter 1, chapter 2; and offers the next step' {
        Set-HVAnswers @('X')
        $cfg = @{ Source = 'a test source' }
        Invoke-FirstPage -Cfg $cfg | Should -Be 0
        (Get-HVConsoleMatch '^-- First page ').Count | Should -Be 1
        (Get-HVLineMatch '^INFO Settings from: a test source$').Count | Should -Be 1
        $text = $global:HVConsole -join "`n"
        $at = @('  Helpers', '     R) Day 0: ', '     D) Storage: make a RAID drive for the VMs (before step 1, only where it is needed)',
            '     T) Check the test VM: is it ready to move?', '     P) Prepare the test VM for a move (the ISO leaves it)', '     F) Fix issues: ',
            '     S) Settings: show them, or have the questions asked again', '     L) Logs: ', '     U) Update: ', '     I) Import: ',
            '     C) Catch up: read a cluster that was built without this wizard', '     X) Exit',
            '  Chapter 1 - The loaner: ', '     1) Step 1 - Set up this node', '     6) Step 6 - Migration report', '  Chapter 2 - The new cluster: ',
            '     7) Step 7 - Check the requirements', '    17) Step 17 - Take down the old cluster') | ForEach-Object { $text.IndexOf($_) }
        @($at | Where-Object { $_ -lt 0 }).Count | Should -Be 0 -Because 'every line is on the page'
        ($at -join ' ') | Should -Be (@($at | Sort-Object) -join ' ') -Because 'the lines stand in this order'
        $text | Should -Not -Match '(?i)\bphase\b'
        @($global:HVPrompts)[0] | Should -Be '    choice # [1]'
    }
    It 'the default is the next step to do: after step 1 is done, 2; after 1 to 4 are done, 4 (never 5)' {
        Save-PhaseResult -Phase 1 -Code 0
        Set-HVAnswers @('X')
        $null = Invoke-FirstPage -Cfg @{ Source = 'x' }
        @($global:HVPrompts)[0] | Should -Be '    choice # [2]'
        foreach ($n in 2, 3, 4) { Save-PhaseResult -Phase $n -Code 0 }
        Set-HVAnswers @('X')
        $null = Invoke-FirstPage -Cfg @{ Source = 'x' }
        @($global:HVPrompts)[-1] | Should -Be '    choice # [4]'
    }
    It 'step 5 is never offered by Enter: with the steps 1 to 4 done and step 5 not run, or run, the default stays 4' {
        foreach ($n in 1, 2, 3, 4) { Save-PhaseResult -Phase $n -Code 0 }
        Set-HVAnswers @('X')
        $null = Invoke-FirstPage -Cfg @{ Source = 'x' }
        Save-PhaseResult -Phase 5 -Code 1
        Set-HVAnswers @('X')
        $null = Invoke-FirstPage -Cfg @{ Source = 'x' }
        @($global:HVPrompts) | Should -Be @('    choice # [4]', '    choice # [4]')
    }
    It 'step 5 done, but step 2 not: Enter offers step 2 (step 5 does not count for the next step)' {
        Save-PhaseResult -Phase 1 -Code 0
        Save-PhaseResult -Phase 5 -Code 0
        Set-HVAnswers @('X')
        $null = Invoke-FirstPage -Cfg @{ Source = 'x' }
        @($global:HVPrompts)[0] | Should -Be '    choice # [2]'
    }
}

Describe 'What each line calls' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraFlowMove
        $script:Cfg = @{ Source = 'a test' }
    }

    It 'the answer <Answer> calls only <Name> with the settings, then the page comes back, then X' -ForEach @(
        @{ Answer = '1'; Name = 'Invoke-PhaseSetup' }, @{ Answer = '2'; Name = 'Invoke-PhaseLink' }
        @{ Answer = '3'; Name = 'Invoke-PhaseScan' }, @{ Answer = '4'; Name = 'Invoke-PhaseReport' }
        @{ Answer = '5'; Name = 'Invoke-PhaseMove' }, @{ Answer = '6'; Name = 'Invoke-PhaseMigration' }
        @{ Answer = 'T'; Name = 'Invoke-CheckReady' }, @{ Answer = 'P'; Name = 'Invoke-PrepareMove' }
        @{ Answer = 'S'; Name = 'Show-Settings' }, @{ Answer = 'D'; Name = 'Invoke-StoragePage' }
        @{ Answer = 't'; Name = 'Invoke-CheckReady' }, @{ Answer = 'd'; Name = 'Invoke-StoragePage' }
    ) {
        Set-HVAnswers @($Answer, '', 'X')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        @($global:HVCalls | Where-Object { $_ -ne 'Read-Answer' }) | Should -Be @($Name)
        Should -Invoke $Name -Times 1 -Exactly -ParameterFilter { $Cfg.Source -eq 'a test' }
        Get-HVCallCount 'Read-Answer' | Should -Be 3 -Because 'the choice, "back to the first page", the choice'
        (Get-HVConsoleMatch 'Enter = back to the first page').Count | Should -Be 1
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'X alone calls nothing and ends with 0' {
        Set-HVAnswers @('X')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        @($global:HVCalls | Where-Object { $_ -ne 'Read-Answer' }).Count | Should -Be 0
    }
    It 'X ends with the code of the last thing that ran' {
        Set-HVFakeCode 'Invoke-PhaseScan' 3
        Set-HVAnswers @('3', '', 'x')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 3
    }
    It 'step 5 ends the run with its own code when it is the last thing that ran' {
        Set-HVFakeCode 'Invoke-PhaseMove' 3
        Set-HVAnswers @('5', '', 'X')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 3
    }
    It 'the last thing that ran wins: a failed step and then a good one end with 0' {
        Set-HVFakeCode 'Invoke-PhaseScan' 3
        Set-HVAnswers @('3', '', '4', '', 'X')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
    }
    It 'a step is noted on the page: the next visit shows its result' {
        Set-HVFakeCode 'Invoke-PhaseSetup' 2
        Set-HVAnswers @('1', '', 'X')
        $null = Invoke-FirstPage -Cfg $script:Cfg
        # the line of a step that ended any other way than done carries ! in its margin (the marks of the page)
        (Get-HVConsoleMatch '^ !   1\) Step 1 - Set up this node +stopped by you \(').Count | Should -Be 1
        (Read-PhaseState)['1'].code | Should -Be 2
    }
    It 'step 5 is noted after a run that could ask: the next visit shows its result on its line' -ForEach @(
        @{ Code = 0; Words = 'done' }, @{ Code = 1; Words = 'not complete' }, @{ Code = 2; Words = 'stopped by you' }, @{ Code = 3; Words = 'a task failed' }
    ) {
        Set-HVFakeCode 'Invoke-PhaseMove' $Code
        Set-HVAnswers @('5', '', 'X')
        $null = Invoke-FirstPage -Cfg $script:Cfg
        # the second visit shows the mark of the result in the margin: the check mark for done, ! for any other end
        $sign = '!'
        if ($Code -eq 0) { $sign = [string][char]0x221A }
        (Get-HVConsoleMatch "^ $sign   5\) Step 5 - Move VMs +$Words \(step ended \d{4}-\d\d-\d\d \d\d:\d\d").Count | Should -Be 1 -Because 'the second visit'
        (Get-HVConsoleMatch '^     5\) Step 5 - Move VMs +not run yet$').Count | Should -Be 1 -Because 'the first visit'
        (Read-PhaseState)['5'].code | Should -Be $Code
    }
    It 'the result of step 5 does not change what Enter offers: the page after a run of step 5 still offers step 1' {
        Set-HVFakeCode 'Invoke-PhaseMove' 0
        Set-HVAnswers @('5', '', 'X')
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
        $script:Choose = '^WARN Choose 1 to 18, or R, D, T, P, F, S, L, U, I, C or X\.'
    }

    It 'the exit code 10 ends the loop at once: no "back to the first page", no second choice' {
        Set-HVFakeCode 'Invoke-PhaseSetup' 10
        Set-HVAnswers @('1', 'x', 'x')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 10
        Get-HVCallCount 'Read-Answer' | Should -Be 1
        $global:HVAnswers.Count | Should -Be 2
    }
    It 'nobody answers (only empty answers): one round at most, then a letter or a number must be typed, and the page ends' {
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 5 -Because 'the choice, back to the page, then three tries without a default'
        (Get-HVLineMatch $script:Choose).Count | Should -Be 3
        @($global:HVPrompts | Where-Object { $_ -match 'choice #' })[0] | Should -Match '\[1\]'
        @($global:HVPrompts | Where-Object { $_ -match 'choice #' })[1] | Should -Not -Match '\['
    }
    It 'nobody answers: the next step ran once, not again and again, and its code is returned' {
        Set-HVFakeCode 'Invoke-PhaseSetup' 1
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 1
        Get-HVCallCount 'Invoke-PhaseSetup' | Should -Be 1
    }
    It 'after a round in which something was typed, Enter takes the next step again' {
        Set-HVAnswers @('1', '', '', '', 'X')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        Get-HVCallCount 'Invoke-PhaseSetup' | Should -Be 1
        Get-HVCallCount 'Invoke-PhaseLink' | Should -Be 1 -Because 'typed 1, then Enter took the next step to do, which is step 2 now'
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'three wrong choices end the page with the code of the last thing (0 here), after three questions' {
        Set-HVAnswers @('q', '99', '19', 'X')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 3
        (Get-HVLineMatch $script:Choose).Count | Should -Be 3
        @($global:HVCalls | Where-Object { $_ -ne 'Read-Answer' }).Count | Should -Be 0
    }
    It 'the numbers 0 and 19 are no choice, and neither is 12.1: the page asks again' {
        Set-HVAnswers @('0', '19', 'X')
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        (Get-HVLineMatch $script:Choose).Count | Should -Be 2
        @($global:HVCalls | Where-Object { $_ -ne 'Read-Answer' }).Count | Should -Be 0
    }
    It 'a session that cannot ask never shows the page' {
        Set-HVCanAsk $false
        Invoke-FirstPage -Cfg $script:Cfg | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
}
