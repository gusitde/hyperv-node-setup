# The first page in chapters (S-CHAP-1 to S-CHAP-9). Chapter 1 is every entry the page always had, under the number
# or the letter it always had. Chapter 2 is the folder AzureLocalCluster next to the folder HyperVNode: its entries
# stand under the numbers 20 and up, are started by their number, and never by Enter.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The first page in chapters' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Cfg = @{ Source = 'a test source' }
    }

    It 'S-CHAP-1: the page has two headings, chapter 1 over the entries 0 to 10 and chapter 2 over the entries 20 to 30' {
        Set-HVAnswers @('10')
        $null = Read-FirstPageChoice -Cfg $script:Cfg
        $text = $global:HVConsole -join "`n"
        $one = $text.IndexOf('  Chapter 1 - The loaner: prepare it, scan the workloads, move the first workloads')
        $two = $text.IndexOf('  Chapter 2 - The new cluster: free one node, build the cluster on it, bring the others over')
        $one | Should -BeGreaterThan 0
        $two | Should -BeGreaterThan $one
        foreach ($n in 0..10) { [regex]::Match($text, "(?m)^\s+$n\) ").Index | Should -BeLessThan $two -Because "entry $n is of chapter 1" }
        foreach ($n in 20..30) { [regex]::Match($text, "(?m)^\s+$n\) ").Index | Should -BeGreaterThan $two -Because "entry $n is of chapter 2" }
        foreach ($key in 'R', '12', 'L', 'U', 'I') { [regex]::Match($text, "(?m)^\s+$key\) ").Index | Should -BeGreaterThan $two }
        $text | Should -Match '(?m)^\s+20\) Requirements and rights: is everything there before the work starts\?$'
    }

    It 'S-CHAP-2: every key of chapter 1 still gives the entry it gave: the numbers, and R, 12, L, U and I' {
        $want = [ordered]@{ '0' = 'storage'; '7' = 'check'; '8' = 'prepare'; '9' = 'settings'; 'R' = 'rights'; '12' = 'fix'; 'L' = 'logs'
            'U' = 'update'; 'I' = 'import' }
        foreach ($key in $want.Keys) {
            Set-HVAnswers @($key)
            (Read-FirstPageChoice -Cfg $script:Cfg).Action | Should -Be $want[$key] -Because "key $key"
        }
        foreach ($phase in 1..6) {
            Set-HVAnswers @("$phase")
            (Read-FirstPageChoice -Cfg $script:Cfg).Phase | Should -Be $phase
        }
        Set-HVAnswers @('10')
        Read-FirstPageChoice -Cfg $script:Cfg | Should -BeNullOrEmpty
    }

    It 'S-CHAP-3: a number of chapter 2 gives that entry, and choosing it runs the entry in this run' {
        # Entry 30 is the last entry that will get real steps: until then it shows what a dry run of a whole entry is.
        Set-HVAnswers @('30')
        $entry = Read-FirstPageChoice -Cfg $script:Cfg
        $entry.Action | Should -Be 'chapter2'
        $entry.Key | Should -Be 30
        Set-HVCanAsk $false
        Invoke-FirstPageEntry -Entry $entry -Cfg $script:Cfg | Should -Be 0
        ($global:HVConsole -join "`n") | Should -Match 'Entry 30 - Take down the old cluster and remove everything it left \(dry run\)'
        ($global:HVConsole -join "`n") | Should -Match 'totals: 0 done, 0 failed, 0 not done; 8 shown as a dry run: nothing was changed'
    }

    It 'S-CHAP-4: Enter takes the next phase of chapter 1 or nothing, and never an entry of chapter 2' {
        Set-HVAnswers @('')
        $picked = Read-FirstPageChoice -Cfg $script:Cfg -OfferNext $true
        "$($picked.Action)" | Should -Not -Be 'chapter2'
        $picked.Phase | Should -BeIn 1, 2, 3, 4
        Set-HVAnswers @('', '', '')
        Read-FirstPageChoice -Cfg $script:Cfg -OfferNext $false | Should -BeNullOrEmpty
    }

    It 'S-CHAP-5: the first page and the page of chapter 2 show the same lines for the entries of chapter 2' {
        $onFirst = @(Get-ChapterTwoPageEntries | ForEach-Object { "$($_.Key)) $($_.Text)" })
        foreach ($part in @(Get-ChapterTwoParts)) { . $part }
        $onOwn = @(Get-ChapterTwoEntries | ForEach-Object { "$($_.Key)) $($_.Page)" })
        $onFirst | Should -Be $onOwn
        $onFirst.Count | Should -Be 11
    }

    It 'S-CHAP-6: a kit without chapter 2 shows the first page as it always was: no heading, no entry from 20 on' {
        Mock Get-ChapterTwoFolder { Join-Path $global:HVTempFolder 'no-such-folder' }
        Set-HVAnswers @('10')
        $null = Read-FirstPageChoice -Cfg $script:Cfg
        $text = $global:HVConsole -join "`n"
        $text | Should -Not -Match 'Chapter [12] - '
        $text | Should -Not -Match '(?m)^\s+2\d\) '
        @([regex]::Matches($text, '(?m)^\s+(R|12|L|U|I)\) ')).Count | Should -Be 5
        Set-HVAnswers @('R')
        (Read-FirstPageChoice -Cfg $script:Cfg).Action | Should -Be 'rights'
    }

    It 'S-CHAP-7: a folder of chapter 2 that is not as the zip holds it stops that entry with a sentence, and chapter 1 goes on' {
        Mock Get-ChapterTwoParts { throw 'the folder AzureLocalCluster is not as the zip holds it (missing: Flow/Entry.ps1).' }
        $entry = @{ Text = 'x'; Phase = 0; Action = 'chapter2'; Key = 24 }
        Invoke-FirstPageEntry -Entry $entry -Cfg $script:Cfg | Should -Be 1
        $said = @($global:HVLines | Where-Object { $_ -like 'FAIL Chapter 2 cannot start: the folder AzureLocalCluster is not as the zip holds it*' })
        $said.Count | Should -Be 1
        Set-HVAnswers @('9')
        (Read-FirstPageChoice -Cfg $script:Cfg).Action | Should -Be 'settings'
    }

    It 'S-CHAP-8: a data file of chapter 2 that cannot be read stops only its own entry: the page is shown and the others run' {
        Mock Import-PowerShellDataFile { throw 'the file is cut short' } -ParameterFilter { "$LiteralPath" -like '*Entry24.psd1' }
        Set-HVAnswers @('9')
        (Read-FirstPageChoice -Cfg $script:Cfg).Action | Should -Be 'settings'
        $text = $global:HVConsole -join "`n"
        $text | Should -Match '(?m)^\s+24\) Entry 24 of chapter 2: its file cannot be read \(copy the folder AzureLocalCluster from the zip again\)$'
        foreach ($n in 0..10) { $text | Should -Match "(?m)^\s+$n\) " }
        $text | Should -Match '(?m)^\s+25\) Hand the paused node to the new cluster \(it stays paused in the old one\)$'
        Set-HVCanAsk $false
        Invoke-FirstPageEntry -Entry @{ Text = 'x'; Phase = 0; Action = 'chapter2'; Key = 24 } -Cfg $script:Cfg | Should -Be 1
        $said = @($global:HVLines | Where-Object { $_ -like 'FAIL Entry 24 of chapter 2 cannot start: its steps cannot be read*' })
        $said.Count | Should -Be 1
        Invoke-FirstPageEntry -Entry @{ Text = 'x'; Phase = 0; Action = 'chapter2'; Key = 25 } -Cfg $script:Cfg | Should -Be 0
    }

    It 'S-CHAP-9: a page offers the numbers that chapter 2 itself knows, and no other file of its folder' {
        $steps = Join-Path (Join-Path $global:HVTempFolder 'kit-with-one-more') 'Steps'
        $null = [System.IO.Directory]::CreateDirectory($steps)
        $real = Join-Path $global:HVRoot 'AzureLocalCluster/Steps'
        [System.IO.File]::Copy((Join-Path $real 'Entry20.psd1'), (Join-Path $steps 'Entry20.psd1'), $true)
        [System.IO.File]::Copy((Join-Path $real 'Entry30.psd1'), (Join-Path $steps 'Entry31.psd1'), $true)
        Mock Get-ChapterTwoFolder { Join-Path $global:HVTempFolder 'kit-with-one-more' }
        @(Get-ChapterTwoPageEntries | ForEach-Object { $_.Key }) | Should -Be @(20)
        @($script:ChapterTwoKeys) | Should -Be @(20..30)
    }
}
