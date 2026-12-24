# The first page in three groups (S-CHAP-1 to S-CHAP-9). The helpers stand first, under their letters. The steps are
# numbered straight through: chapter 1 is the steps 1 to 6, chapter 2 the steps 7 to 18. Chapter 2 is the folder
# AzureLocalCluster next to the folder HyperVNode: its steps are started by their number, and never by Enter.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The first page in three groups' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Cfg = @{ Source = 'a test source' }
    }

    It 'S-CHAP-1: the page has three headings: Helpers over the letters, chapter 1 over the steps 1 to 6, chapter 2 over 7 to 18' {
        Set-HVAnswers @('X')
        $null = Read-FirstPageChoice -Cfg $script:Cfg
        $text = $global:HVConsole -join "`n"
        $help = $text.IndexOf("`n  Helpers`n")
        $one = $text.IndexOf('  Chapter 1 - The loaner: prepare it, scan the workloads, move the first workloads')
        $two = $text.IndexOf('  Chapter 2 - The new cluster: free one node, build the cluster on it, bring the others over')
        $help | Should -BeGreaterThan 0
        $one | Should -BeGreaterThan $help
        $two | Should -BeGreaterThan $one
        foreach ($key in 'R', 'D', 'T', 'P', 'F', 'S', 'L', 'U', 'I', 'C', 'X') {
            $at = [regex]::Match($text, "(?m)^\s+$key\) ").Index
            $at | Should -BeGreaterThan $help -Because "helper $key stands under Helpers"
            $at | Should -BeLessThan $one -Because "helper $key stands before chapter 1"
        }
        foreach ($n in 1..6) {
            $at = [regex]::Match($text, "(?m)^\s+$n\) Step $n - ").Index
            $at | Should -BeGreaterThan $one -Because "step $n is of chapter 1"
            $at | Should -BeLessThan $two -Because "step $n is of chapter 1"
        }
        foreach ($n in 7..18) { [regex]::Match($text, "(?m)^\s+$n\) Step $n - ").Index | Should -BeGreaterThan $two -Because "step $n is of chapter 2" }
        $text | Should -Match '(?m)^\s+7\) Step 7 - Check the requirements\s+not run yet$'
        $text | Should -Not -Match '(?i)\bphase\b|\bentry\b|\bentries\b'
    }

    It 'S-CHAP-2: every letter gives its helper, in capitals or not; the numbers 1 to 6 give the steps of chapter 1; X gives nothing' {
        $want = [ordered]@{ 'R' = 'rights'; 'D' = 'storage'; 'T' = 'check'; 'P' = 'prepare'; 'F' = 'fix'; 'S' = 'settings'; 'L' = 'logs'
            'U' = 'update'; 'I' = 'import'; 'C' = 'catchup' }
        foreach ($key in $want.Keys) {
            foreach ($typed in "$key", "$key".ToLower()) {
                Set-HVAnswers @($typed)
                (Read-FirstPageChoice -Cfg $script:Cfg).Action | Should -Be $want[$key] -Because "key $typed"
            }
        }
        foreach ($step in 1..6) {
            Set-HVAnswers @("$step")
            (Read-FirstPageChoice -Cfg $script:Cfg).Phase | Should -Be $step
        }
        foreach ($out in 'X', 'x') {
            Set-HVAnswers @($out)
            Read-FirstPageChoice -Cfg $script:Cfg | Should -BeNullOrEmpty
        }
    }

    It 'S-CHAP-3: a number of chapter 2 gives that step, and choosing it runs the step in this run' {
        # Step 17 is the last step that will get real tasks: until then it shows what a dry run of a whole step is.
        Set-HVAnswers @('17')
        $entry = Read-FirstPageChoice -Cfg $script:Cfg
        $entry.Action | Should -Be 'chapter2'
        $entry.Key | Should -Be 17
        Set-HVCanAsk $false
        Invoke-FirstPageEntry -Entry $entry -Cfg $script:Cfg | Should -Be 0
        ($global:HVConsole -join "`n") | Should -Match 'Step 17 - Take down the old cluster \(dry run\)'
        ($global:HVConsole -join "`n") | Should -Match 'totals: 0 done, 0 failed, 0 not done; 8 shown as a dry run: nothing was changed'
    }

    It 'S-CHAP-4: Enter takes the next step of chapter 1 or nothing, and never a step of chapter 2' {
        Set-HVAnswers @('')
        $picked = Read-FirstPageChoice -Cfg $script:Cfg -OfferNext $true
        "$($picked.Action)" | Should -Not -Be 'chapter2'
        $picked.Phase | Should -BeIn 1, 2, 3, 4
        foreach ($n in 1..6) { Save-PhaseResult -Phase $n -Code 0 }
        Set-HVAnswers @('')
        (Read-FirstPageChoice -Cfg $script:Cfg -OfferNext $true).Phase | Should -Be 4 -Because 'with chapter 1 done, Enter still offers step 4, never step 7'
        Set-HVAnswers @('', '', '')
        Read-FirstPageChoice -Cfg $script:Cfg -OfferNext $false | Should -BeNullOrEmpty
    }

    It 'S-CHAP-5: the first page and the page of chapter 2 show the same lines for the steps of chapter 2' {
        $onFirst = @(Get-ChapterTwoPageEntries | ForEach-Object { "$($_.Key)) $($_.Text)" })
        foreach ($part in @(Get-ChapterTwoParts)) { . $part }
        $fromData = @(Get-ChapterTwoEntries | ForEach-Object { "$($_.Key)) " + (Get-StepPageLine -Number $_.Key -Title $_.Title -Said 'not run yet') })
        $onFirst | Should -Be $fromData
        $onFirst.Count | Should -Be 12
        Set-HVAnswers @('X')
        Read-ChapterTwoChoice | Should -Be 0
        $own = $global:HVConsole -join "`n"
        foreach ($line in $onFirst) { $own | Should -Match ('(?m)^\s+' + [regex]::Escape($line) + '$') }
    }

    It 'S-CHAP-6: a kit without chapter 2 shows the first page without it: the helpers and chapter 1, no step from 7 on' {
        Mock Get-ChapterTwoFolder { Join-Path $global:HVTempFolder 'no-such-folder' }
        Set-HVAnswers @('X')
        $null = Read-FirstPageChoice -Cfg $script:Cfg
        $text = $global:HVConsole -join "`n"
        $text | Should -Match '(?m)^  Helpers$'
        $text | Should -Match '(?m)^  Chapter 1 - '
        $text | Should -Not -Match 'Chapter 2 - '
        $text | Should -Not -Match '(?m)^\s+([7-9]|1\d)\) '
        @([regex]::Matches($text, '(?m)^\s+[A-Z]\) ')).Count | Should -Be 10 -Because 'the catch-up (C) is a part of chapter 2'
        $text | Should -Match '(?m)^  Status: chapter 1: 0 of 6 steps done$'
        Set-HVAnswers @('7', 'R')
        (Read-FirstPageChoice -Cfg $script:Cfg).Action | Should -Be 'rights'
        (Get-HVLineMatch '^WARN Choose 1 to 6, or R, D, T, P, F, S, L, U, I or X\.$').Count | Should -Be 1
    }

    It 'S-CHAP-7: a folder of chapter 2 that is not as the zip holds it stops that step with a sentence, and the rest goes on' {
        Mock Get-ChapterTwoParts { throw 'the folder AzureLocalCluster is not as the zip holds it (missing: Flow/Entry.ps1).' }
        $entry = @{ Text = 'x'; Phase = 0; Action = 'chapter2'; Key = 11 }
        Invoke-FirstPageEntry -Entry $entry -Cfg $script:Cfg | Should -Be 1
        $said = @($global:HVLines | Where-Object { $_ -like 'FAIL Chapter 2 cannot start: the folder AzureLocalCluster is not as the zip holds it*' })
        $said.Count | Should -Be 1
        Set-HVAnswers @('S')
        (Read-FirstPageChoice -Cfg $script:Cfg).Action | Should -Be 'settings'
    }

    It 'S-CHAP-8: a data file of chapter 2 that cannot be read stops only its own step: the page is shown and the others run' {
        Mock Import-PowerShellDataFile { throw 'the file is cut short' } -ParameterFilter { "$LiteralPath" -like '*Step11.psd1' }
        Set-HVAnswers @('S')
        (Read-FirstPageChoice -Cfg $script:Cfg).Action | Should -Be 'settings'
        $text = $global:HVConsole -join "`n"
        $text | Should -Match '(?m)^\s+11\) Step 11 of chapter 2: its file cannot be read \(copy the folder AzureLocalCluster from the zip again\)$'
        foreach ($n in @(1..10) + @(12..17)) { $text | Should -Match "(?m)^\s+$n\) Step $n - " }
        $text | Should -Match '(?m)^\s+12\) Step 12 - Hand over the paused node\s+not run yet$'
        Set-HVCanAsk $false
        Invoke-FirstPageEntry -Entry @{ Text = 'x'; Phase = 0; Action = 'chapter2'; Key = 11 } -Cfg $script:Cfg | Should -Be 1
        $said = @($global:HVLines | Where-Object { $_ -like 'FAIL Step 11 of chapter 2 cannot start: its tasks cannot be read*' })
        $said.Count | Should -Be 1
        Invoke-FirstPageEntry -Entry @{ Text = 'x'; Phase = 0; Action = 'chapter2'; Key = 12 } -Cfg $script:Cfg | Should -Be 0
    }

    It 'S-CHAP-9: a page offers the numbers 7 to 18 and no other file of the folder; a step whose file is gone keeps its number' {
        $steps = Join-Path (Join-Path $global:HVTempFolder 'kit-with-one-more') 'Steps'
        $null = [System.IO.Directory]::CreateDirectory($steps)
        $real = Join-Path $global:HVRoot 'AzureLocalCluster/Steps'
        [System.IO.File]::Copy((Join-Path $real 'Step7.psd1'), (Join-Path $steps 'Step7.psd1'), $true)
        [System.IO.File]::Copy((Join-Path $real 'Step18.psd1'), (Join-Path $steps 'Step19.psd1'), $true)
        Mock Get-ChapterTwoFolder { Join-Path $global:HVTempFolder 'kit-with-one-more' }
        $entries = @(Get-ChapterTwoPageEntries)
        @($entries | ForEach-Object { $_.Key }) | Should -Be @(7..18)
        $entries[0].Text | Should -Match '^Step 7 - Check the requirements +not run yet$'
        foreach ($entry in @($entries | Select-Object -Skip 1)) {
            $entry.Text | Should -Be "Step $($entry.Key) of chapter 2: its file cannot be read (copy the folder AzureLocalCluster from the zip again)"
        }
        @($entries | Where-Object { $_.Text -match '19' }).Count | Should -Be 0
        @($script:ChapterTwoKeys) | Should -Be @(7..18)
    }
}
