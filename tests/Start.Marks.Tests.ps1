# The marks of the first page (S-MARK-1 to S-MARK-12). A step that has run carries a sign in the left margin of its line:
# the check mark when it is done, ! when it ended any other way, ~ for a step of chapter 2 that has tasks which are a dry
# run in this version. Its line says the same in words, and the lines under the list say what the signs mean and how far
# each chapter is. A line without a note says "not run yet". Fictional names only. ASCII only: the check mark is built
# from its number.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Check = [string][char]0x221A
    $script:Cfg = @{ Source = 'a test source' }
    # The first page as it is shown for the notes that are there, as one text. Nothing shown before it is in the text.
    function script:Get-MarkPage {
        $global:HVConsole.Clear()
        Set-HVAnswers @('X')
        $null = Read-FirstPageChoice -Cfg $script:Cfg
        return ($global:HVConsole -join "`n")
    }
    $script:StepSeven = @{ Text = 'x'; Phase = 0; Action = 'chapter2'; Key = 7 }
    # Step 17 stands for a step whose tasks are all a dry run (Install-HVDryMocks makes it one). Every task of step 7 does
    # its work: its reads are not stood in here, so it ends as not complete.
    $script:StepLast = @{ Text = 'x'; Phase = 0; Action = 'chapter2'; Key = 17 }
}
AfterAll { Restore-HVEnvironment }

Describe 'The marks of the first page' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVDryMocks -Like '17.*', '18.8'
    }

    It 'S-MARK-1: a step that is done carries the check mark, one that ended any other way carries !, and no other line has a sign' {
        foreach ($n in 1, 2, 3, 4, 6) { Save-PhaseResult -Phase $n -Code 0 }
        Save-PhaseResult -Phase 5 -Code 2
        $text = Get-MarkPage
        foreach ($n in 1, 2, 3, 4, 6) { $text | Should -Match "(?m)^ $($script:Check)   $n\) Step $n - .+ done \(step ended " }
        $text | Should -Match '(?m)^ !   5\) Step 5 - Move VMs\s+stopped by you \(step ended '
        foreach ($key in @('R', 'D', 'T', 'P', 'F', 'S', 'L', 'U', 'I', 'X') + @(7..17)) { $text | Should -Match "(?m)^ {4,5}$key\) " }
        @([regex]::Matches($text, "(?m)^ [$($script:Check)!~] ")).Count | Should -Be 6
        $text | Should -Match "(?m)^  Marks: $($script:Check) done   ! not complete, stopped or failed   ~ has dry-run tasks   no mark: not run yet$"
        $text | Should -Match '(?m)^  Status: chapter 1: 5 of 6 steps done; chapter 2: 0 of 12 steps done$'
    }

    It 'S-MARK-2: with no note at all no line carries a sign, every step says "not run yet", and the status counts nothing as done' {
        $text = Get-MarkPage
        @([regex]::Matches($text, "(?m)^ [$($script:Check)!~] ")).Count | Should -Be 0
        foreach ($n in 1..6) { $text | Should -Match "(?m)^     $n\) Step $n - .+ not run yet$" }
        $text | Should -Match '(?m)^     7\) Step 7 - Check the requirements\s+not run yet$'
        $text | Should -Match '(?m)^    17\) Step 17 - Take down the old cluster\s+not run yet$'
        $text | Should -Match '(?m)^  Status: chapter 1: 0 of 6 steps done; chapter 2: 0 of 12 steps done$'
    }

    It 'S-MARK-3: a step of chapter 2 that has dry-run tasks carries ~, never the check mark, and its line and the status say so' {
        Set-HVAnswers @('AZL-N1', 'AZL-OLD', 'AZL-OLD', 'AZL-OLD', 'AZL-OLD')
        Invoke-FirstPageEntry -Entry $script:StepLast -Cfg $script:Cfg | Should -Be 0
        $note = (Read-PhaseState)['17']
        $note.code | Should -Be 0
        $note.dry | Should -BeTrue
        $text = Get-MarkPage
        $text | Should -Match '(?m)^ ~  17\) Step 17 - Take down the old cluster\s+has dry-run tasks \(step ended '
        $text | Should -Not -Match "(?m)^ $($script:Check) +([7-9]|1[0-7])\) "
        $text | Should -Match '(?m)^  Status: chapter 1: 0 of 6 steps done; chapter 2: 0 of 12 steps done, 1 with dry-run tasks$'
        # a step with real tasks and dry ones is noted the same way: step 18, whose last task is a dry run here
        Mock Invoke-ChapterTwoEntry { 0 }
        Invoke-FirstPageEntry -Entry @{ Text = 'x'; Phase = 0; Action = 'chapter2'; Key = 18 } -Cfg $script:Cfg | Should -Be 0
        (Read-PhaseState)['18'].dry | Should -BeTrue
    }

    It 'S-MARK-10: a step of chapter 2 that read a line as missing or not checked carries !, not ~: it is not complete' {
        Mock Invoke-ChapterTwoEntry { 1 }
        Invoke-FirstPageEntry -Entry $script:StepSeven -Cfg $script:Cfg | Should -Be 1
        $note = (Read-PhaseState)['7']
        $note.code | Should -Be 1
        [bool]$note.dry | Should -BeFalse
        $text = Get-MarkPage
        $text | Should -Match '(?m)^ !   7\) Step 7 - Check the requirements\s+not complete \(step ended '
        $text | Should -Match '(?m)^  Status: chapter 1: 0 of 6 steps done; chapter 2: 0 of 12 steps done, 1 not complete$'
    }

    # Given steps of chapter 2 that ran and have dry-run tasks, one of them after its real tasks changed something, and
    # a step that is not complete; When the first page is shown; Then ~ says "has dry-run tasks" and never "only shown",
    # and the status has one line per chapter; So that nobody takes a real change for a dry run, and no line under the
    # list breaks in a word; As measured by the legend, the two status lines and their length.
    It 'S-MARK-11: ~ says that a step has dry-run tasks, never that it was only shown; a long status has one line per chapter' {
        Save-PhaseResult -Phase 7 -Code 0 -Dry
        Save-PhaseResult -Phase 8 -Code 2 -Dry
        Save-PhaseResult -Phase 11 -Code 3
        $text = Get-MarkPage
        $text | Should -Match '(?m)^ ~   8\) Step 8 - Give the rights\s+has dry-run tasks \(step ended '
        $text | Should -Match '(?m)^  Marks: .+ ~ has dry-run tasks   no mark: not run yet$'
        $text | Should -Not -Match 'only shown as a dry run'
        $text | Should -Match '(?m)^  Status: chapter 1: 0 of 6 steps done$'
        $text | Should -Match '(?m)^          chapter 2: 0 of 12 steps done, 2 with dry-run tasks, 1 not complete$'
        @($text -split "`r?`n" | Where-Object { $_ -match '^\s+(Marks:|Status:|chapter 2:)' -and $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    It 'S-MARK-4: a step of chapter 2 that is done carries the check mark and is counted; one that ended any other way carries !' {
        Save-PhaseResult -Phase 9 -Code 0
        Save-PhaseResult -Phase 11 -Code 3
        $text = Get-MarkPage
        $text | Should -Match "(?m)^ $($script:Check)   9\) Step 9 - Set the parameters\s+done \(step ended "
        $text | Should -Match '(?m)^ !  11\) Step 11 - Pause one node\s+a task failed \(step ended '
        $text | Should -Match '(?m)^    10\) Step 10 - Check the plan\s+not run yet$'
        $text | Should -Match '(?m)^  Status: chapter 1: 0 of 6 steps done; chapter 2: 1 of 12 steps done, 1 not complete$'
    }

    It 'S-MARK-5: a step noted done whose line says that it has work again carries !, not the check mark' {
        Save-PhaseResult -Phase 1 -Code 0
        Save-PhaseResult -Phase 5 -Code 0
        $state = Read-PhaseState
        $again = @{ '1' = 'has work again: the test VM VM01 is not on this server'; '5' = 'broken off: the move by copy of VM-A did not end' }
        $entries = @(Get-FirstPageEntries -State $state -Live $again)
        $entries[0].Mark | Should -Be 'stopped'
        $entries[4].Mark | Should -Be 'stopped'
        # the line that only adds where the wizard's own move took the test VM leaves the note standing
        $moved = @{ '1' = 'done (step ended then); the test VM is on AZL-N1: step 5 moved it'; NoWork = @('1') }
        $entries = @(Get-FirstPageEntries -State $state -Live $moved)
        $entries[0].Mark | Should -Be 'done'
        $entries[4].Mark | Should -Be 'done'
        $entries[1].Mark | Should -Be ''
    }

    It 'S-MARK-6: a step of chapter 2 that ran in a session that cannot ask leaves no note: its line stays without a sign' {
        Set-HVCanAsk $false
        Invoke-FirstPageEntry -Entry $script:StepLast -Cfg $script:Cfg | Should -Be 0
        (Read-PhaseState).ContainsKey('17') | Should -BeFalse
        Test-Path -LiteralPath $global:HVPhaseStatePath | Should -BeFalse
        # nor does a step that ends as not complete there: task 7.7 reads, and nothing answers its reads in this test
        Invoke-FirstPageEntry -Entry $script:StepSeven -Cfg $script:Cfg | Should -Be 1
        (Read-PhaseState).ContainsKey('7') | Should -BeFalse
        Test-Path -LiteralPath $global:HVPhaseStatePath | Should -BeFalse
    }

    It 'S-MARK-7: done with VMs left without the cluster''s care is done; waiting for the restart of Windows is not' {
        Get-PhaseMark -Note ([pscustomobject]@{ code = 1; at = 'then'; noCare = 2 }) | Should -Be 'done'
        Get-PhaseMark -Note ([pscustomobject]@{ code = 1; at = 'then' }) | Should -Be 'stopped'
        Get-PhaseMark -Note ([pscustomobject]@{ code = 10; at = 'then' }) | Should -Be 'stopped'
        Get-PhaseMark -Note ([pscustomobject]@{ code = 0; at = 'then'; dry = $true }) | Should -Be 'dry'
        Get-PhaseMark -Note ([pscustomobject]@{ code = 2; at = 'then'; dry = $true }) | Should -Be 'dry'
        Get-PhaseMark -Note $null | Should -Be ''
    }

    It 'S-MARK-8: the page of chapter 2 alone shows the same signs, the same lines and its own status line' {
        Save-PhaseResult -Phase 7 -Code 0 -Dry
        Save-PhaseResult -Phase 9 -Code 0
        Set-HVAnswers @('X')
        Read-ChapterTwoChoice | Should -Be 0
        $text = $global:HVConsole -join "`n"
        $text | Should -Match '(?m)^ ~   7\) Step 7 - Check the requirements\s+has dry-run tasks \(step ended '
        $text | Should -Match "(?m)^ $($script:Check)   9\) Step 9 - Set the parameters\s+done \(step ended "
        $text | Should -Match '(?m)^     8\) Step 8 - Give the rights\s+not run yet$'
        $text | Should -Match '(?m)^  Status: 1 of 12 steps done, 1 with dry-run tasks$'
    }

    It 'S-MARK-9: the notes of both chapters share one file: a later run of a step keeps them, and no other number is read' {
        Save-PhaseResult -Phase 7 -Code 0 -Dry
        Save-PhaseResult -Phase 3 -Code 0
        Save-PhaseResult -Phase 17 -Code 2
        $state = Read-PhaseState
        @($state.Keys | Sort-Object { [int]$_ }) | Should -Be @('3', '7', '17')
        $state['7'].dry | Should -BeTrue
        $state['3'].PSObject.Properties['dry'] | Should -BeNullOrEmpty
        $file = Get-Content -LiteralPath $global:HVPhaseStatePath -Raw | ConvertFrom-Json
        $note = [pscustomobject]@{ code = 0; at = 'then' }
        foreach ($other in '0', '19', '20', '31') { $file | Add-Member -NotePropertyName $other -NotePropertyValue $note }
        ConvertTo-Json -InputObject $file -Depth 3 | Set-Content -LiteralPath $global:HVPhaseStatePath -Encoding UTF8
        @((Read-PhaseState).Keys | Sort-Object { [int]$_ }) | Should -Be @('3', '7', '17')
    }

    # Given a notes file that an earlier version wrote, with the notes of chapter 2 under the numbers 20 to 30; When
    # the first page reads it; Then each note counts under the number its step has now (20 under 7, 29 under 18), a
    # note under a number of today wins over an old one of the same step, and the next save writes the numbers of
    # today alone; So that nobody loses the marks of the work that is done when the wizard is updated; As measured by
    # the notes that are read, the lines of the page and the numbers in the file after a save.
    It 'S-MARK-12: notes that an earlier version kept under 20 to 30 are read under 7 to 18, and saved under them' {
        Save-PhaseResult -Phase 1 -Code 0
        $file = Get-Content -LiteralPath $global:HVPhaseStatePath -Raw | ConvertFrom-Json
        $file | Add-Member -NotePropertyName '20' -NotePropertyValue ([pscustomobject]@{ code = 0; at = 'then'; dry = $true })
        $file | Add-Member -NotePropertyName '27' -NotePropertyValue ([pscustomobject]@{ code = 3; at = 'then' })
        $file | Add-Member -NotePropertyName '29' -NotePropertyValue ([pscustomobject]@{ code = 1; at = 'then' })
        $file | Add-Member -NotePropertyName '30' -NotePropertyValue ([pscustomobject]@{ code = 0; at = 'then' })
        $file.PSObject.Properties.Remove('_steps')
        $file | Add-Member -NotePropertyName '17' -NotePropertyValue ([pscustomobject]@{ code = 2; at = 'now' })
        ConvertTo-Json -InputObject $file -Depth 3 | Set-Content -LiteralPath $global:HVPhaseStatePath -Encoding UTF8
        $state = Read-PhaseState
        @($state.Keys | Sort-Object { [int]$_ }) | Should -Be @('1', '7', '14', '17', '18')
        $state['7'].dry | Should -BeTrue
        $state['14'].code | Should -Be 3
        $state['17'].at | Should -Be 'now' -Because 'the note of today wins over the one that was kept under 30'
        $text = Get-MarkPage
        $text | Should -Match '(?m)^ ~   7\) Step 7 - Check the requirements\s+has dry-run tasks \(step ended then\)$'
        $text | Should -Match '(?m)^ !  14\) Step 14 - Install a server\s+a task failed \(step ended then\)$'
        Save-PhaseResult -Phase 2 -Code 0
        $after = Get-Content -LiteralPath $global:HVPhaseStatePath -Raw | ConvertFrom-Json
        @($after.PSObject.Properties.Name | Where-Object { $_ -match '^\d+$' } | Sort-Object { [int]$_ }) | Should -Be @('1', '2', '7', '14', '17', '18')
    }

    # Given a notes file of version 2.7.0 or older, in which 16 is Add a server and 18 is Move VMs to Azure Local;
    # When the first page reads it, another step is noted, and the file is read again; Then each of the two notes
    # counts under the number that its step has now, both times; So that an update never shows the mark of one step
    # at the other; As measured by the two notes before and after the save, and the key _steps of the file.
    It 'S-MARK-14: the notes of steps 16 and 18 of an earlier version follow their steps to the new numbers, once' {
        $old = [ordered]@{ _computer = 'HV-NODE-01'; '16' = @{ code = 1; at = 'add' }; '18' = @{ code = 0; at = 'move' } }
        ConvertTo-Json -InputObject $old -Depth 3 | Set-Content -LiteralPath $global:HVPhaseStatePath -Encoding UTF8
        foreach ($round in 1, 2) {
            $state = Read-PhaseState
            @($state['16'].at, $state['18'].at) | Should -Be @('move', 'add') -Because "round $round"
            Save-PhaseResult -Phase 2 -Code 0
        }
        (Get-Content -LiteralPath $global:HVPhaseStatePath -Raw | ConvertFrom-Json)._steps | Should -Be 2
    }
}
