# The marks of the first page (S-MARK-1 to S-MARK-11). A phase, or an entry of chapter 2, that has run carries a sign in the left
# margin of its line: the check mark when it is done, ! when it ended any other way, ~ for an entry of chapter 2 that has steps
# which are a dry run in this version. The lines under the list say what the signs mean and how far each chapter is. A line
# without a note looks as it always did. Fictional names only. ASCII only: the check mark is built from its number.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Check = [string][char]0x221A
    $script:Cfg = @{ Source = 'a test source' }
    # The first page as it is shown for the notes that are there, as one text. Nothing shown before it is in the text.
    function script:Get-MarkPage {
        $global:HVConsole.Clear()
        Set-HVAnswers @('10')
        $null = Read-FirstPageChoice -Cfg $script:Cfg
        return ($global:HVConsole -join "`n")
    }
    $script:EntryTwenty = @{ Text = 'x'; Phase = 0; Action = 'chapter2'; Key = 20 }
}
AfterAll { Restore-HVEnvironment }

Describe 'The marks of the first page' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'S-MARK-1: a phase that is done carries the check mark, one that ended any other way carries !, and no other line has a sign' {
        foreach ($n in 1, 2, 3, 4, 6) { Save-PhaseResult -Phase $n -Code 0 }
        Save-PhaseResult -Phase 5 -Code 2
        $text = Get-MarkPage
        foreach ($n in 1, 2, 3, 4, 6) { $text | Should -Match "(?m)^ $($script:Check)   $n\) Phase $n - .+ done \(phase ended " }
        $text | Should -Match '(?m)^ !   5\) Phase 5 - Move VMs\s+stopped by you \(phase ended '
        foreach ($key in @('0', '7', '8', '9', '10') + @(20..30) + @('R', '12', 'L', 'U', 'I')) { $text | Should -Match "(?m)^ {4,5}$key\) " }
        @([regex]::Matches($text, "(?m)^ [$($script:Check)!~] ")).Count | Should -Be 6
        $text | Should -Match "(?m)^  Marks: $($script:Check) done   ! not complete, stopped or failed   ~ has dry-run steps   no mark: not run yet$"
        $text | Should -Match '(?m)^  Status: chapter 1: 5 of 6 phases done; chapter 2: 0 of 11 entries done$'
    }

    It 'S-MARK-2: with no note at all no line carries a sign, every line is as it always was, and the status counts nothing as done' {
        $text = Get-MarkPage
        @([regex]::Matches($text, "(?m)^ [$($script:Check)!~] ")).Count | Should -Be 0
        foreach ($n in 1..6) { $text | Should -Match "(?m)^     $n\) Phase $n - .+ not run yet$" }
        $text | Should -Match '(?m)^    20\) Requirements and rights: is everything there before the work starts\?$'
        $text | Should -Match '(?m)^  Status: chapter 1: 0 of 6 phases done; chapter 2: 0 of 11 entries done$'
    }

    It 'S-MARK-3: an entry of chapter 2 that only showed its steps carries ~, never the check mark, and is counted as shown' {
        Invoke-FirstPageEntry -Entry $script:EntryTwenty -Cfg $script:Cfg | Should -Be 0
        $note = (Read-PhaseState)['20']
        $note.code | Should -Be 0
        $note.dry | Should -BeTrue
        $text = Get-MarkPage
        $text | Should -Match '(?m)^ ~  20\) Requirements and rights: '
        $text | Should -Not -Match "(?m)^ $($script:Check)  2\d\) "
        $text | Should -Match '(?m)^  Status: chapter 1: 0 of 6 phases done; chapter 2: 0 of 11 entries done, 1 with dry-run steps$'
    }

    It 'S-MARK-10: an entry of chapter 2 that read a line as missing or not checked carries !, not ~: it is not complete' {
        Mock Invoke-ChapterTwoEntry { 1 }
        Invoke-FirstPageEntry -Entry $script:EntryTwenty -Cfg $script:Cfg | Should -Be 1
        $note = (Read-PhaseState)['20']
        $note.code | Should -Be 1
        [bool]$note.dry | Should -BeFalse
        $text = Get-MarkPage
        $text | Should -Match '(?m)^ !  20\) Requirements and rights: '
        $text | Should -Match '(?m)^  Status: chapter 1: 0 of 6 phases done; chapter 2: 0 of 11 entries done, 1 not complete$'
    }

    # Given entries of chapter 2 that ran and have dry-run steps, one of them after its real steps changed something, and
    # an entry that is not complete; When the first page is shown; Then ~ says "has dry-run steps" and never "only shown",
    # and the status has one line per chapter; So that nobody takes a real change for a dry run, and no line under the
    # list breaks in a word; As measured by the legend, the two status lines and their length.
    It 'S-MARK-11: ~ says that an entry has dry-run steps, never that it was only shown; a long status has one line per chapter' {
        Save-PhaseResult -Phase 20 -Code 0 -Dry
        Save-PhaseResult -Phase 21 -Code 2 -Dry
        Save-PhaseResult -Phase 24 -Code 3
        $text = Get-MarkPage
        $text | Should -Match '(?m)^ ~  21\) Give the person who does the work the rights for it '
        $text | Should -Match '(?m)^  Marks: .+ ~ has dry-run steps   no mark: not run yet$'
        $text | Should -Not -Match 'only shown as a dry run'
        $text | Should -Match '(?m)^  Status: chapter 1: 0 of 6 phases done$'
        $text | Should -Match '(?m)^          chapter 2: 0 of 11 entries done, 2 with dry-run steps, 1 not complete$'
        @($text -split "`r?`n" | Where-Object { $_ -match '^\s+(Marks:|Status:|chapter 2:)' -and $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    It 'S-MARK-4: an entry of chapter 2 that is done carries the check mark and is counted; one that ended any other way carries !' {
        Save-PhaseResult -Phase 22 -Code 0
        Save-PhaseResult -Phase 24 -Code 3
        $text = Get-MarkPage
        $text | Should -Match "(?m)^ $($script:Check)  22\) The parameters of the new cluster: "
        $text | Should -Match '(?m)^ !  24\) Pause one node of the old cluster '
        $text | Should -Match '(?m)^    23\) Plan and fit: '
        $text | Should -Match '(?m)^  Status: chapter 1: 0 of 6 phases done; chapter 2: 1 of 11 entries done, 1 not complete$'
    }

    It 'S-MARK-5: a phase noted done whose line says that it has work again carries !, not the check mark' {
        Save-PhaseResult -Phase 1 -Code 0
        Save-PhaseResult -Phase 5 -Code 0
        $state = Read-PhaseState
        $again = @{ '1' = 'has work again: the test VM VM01 is not on this server'; '5' = 'broken off: the move by copy of VM-A did not end' }
        $entries = @(Get-FirstPageEntries -State $state -Live $again)
        $entries[1].Mark | Should -Be 'stopped'
        $entries[5].Mark | Should -Be 'stopped'
        # the line that only adds where the wizard's own move took the test VM leaves the note standing
        $moved = @{ '1' = 'done (phase ended then); the test VM is on AZL-N1: phase 5 moved it'; NoWork = @('1') }
        $entries = @(Get-FirstPageEntries -State $state -Live $moved)
        $entries[1].Mark | Should -Be 'done'
        $entries[5].Mark | Should -Be 'done'
        $entries[2].Mark | Should -Be ''
    }

    It 'S-MARK-6: an entry of chapter 2 that ran in a session that cannot ask leaves no note: its line stays without a sign' {
        Set-HVCanAsk $false
        Invoke-FirstPageEntry -Entry $script:EntryTwenty -Cfg $script:Cfg | Should -Be 0
        (Read-PhaseState).ContainsKey('20') | Should -BeFalse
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

    It 'S-MARK-8: the page of chapter 2 alone shows the same signs and its own status line' {
        Save-PhaseResult -Phase 20 -Code 0 -Dry
        Save-PhaseResult -Phase 22 -Code 0
        Set-HVAnswers @('X')
        Read-ChapterTwoChoice | Should -Be 0
        $text = $global:HVConsole -join "`n"
        $text | Should -Match '(?m)^ ~  20\) Requirements and rights: '
        $text | Should -Match "(?m)^ $($script:Check)  22\) The parameters of the new cluster: "
        $text | Should -Match '(?m)^    21\) Give the person who does the work the rights for it'
        $text | Should -Match '(?m)^  Status: 1 of 11 entries done, 1 with dry-run steps$'
    }

    It 'S-MARK-9: the notes of chapter 2 and of the phases share one file: a later run of a phase keeps them, and no other number is read' {
        Save-PhaseResult -Phase 20 -Code 0 -Dry
        Save-PhaseResult -Phase 3 -Code 0
        Save-PhaseResult -Phase 30 -Code 2
        $state = Read-PhaseState
        @($state.Keys | Sort-Object { [int]$_ }) | Should -Be @('3', '20', '30')
        $state['20'].dry | Should -BeTrue
        $state['3'].PSObject.Properties['dry'] | Should -BeNullOrEmpty
        $file = Get-Content -LiteralPath $global:HVPhaseStatePath -Raw | ConvertFrom-Json
        $file | Add-Member -NotePropertyName '7' -NotePropertyValue ([pscustomobject]@{ code = 0; at = 'then' })
        $file | Add-Member -NotePropertyName '31' -NotePropertyValue ([pscustomobject]@{ code = 0; at = 'then' })
        ConvertTo-Json -InputObject $file -Depth 3 | Set-Content -LiteralPath $global:HVPhaseStatePath -Encoding UTF8
        @((Read-PhaseState).Keys | Sort-Object { [int]$_ }) | Should -Be @('3', '20', '30')
    }
}
