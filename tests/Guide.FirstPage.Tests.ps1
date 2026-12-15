# The first page in the guide and in the wizard's own words (S-PAGE-1 to S-PAGE-6). Chapter 03 shows the list of the first
# page as the wizard prints it for a folder where no phase ran; the guide names an entry by the number that the page gives
# it; and the wizard names an entry that is no phase by its words, never by a number. Phase 6 took number 6 once, and the
# texts stayed one number behind: these tests keep them in step. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:EntryLine = '^ {4,5}([0-9]{1,2}|[A-Z])\) '
    # The list of the first page as the wizard prints it now: its lines from entry 0 to the last entry with a key of its own.
    function script:Get-PageList {
        Reset-HV
        Install-HVMocks
        Set-HVAnswers @('10')
        $null = Invoke-FirstPage -Cfg @{ Source = 'questions' }
        return @($global:HVConsole | ForEach-Object { "$_".TrimEnd() } | Where-Object { $_ -cmatch $script:EntryLine })
    }
    # What the page says after the key of an entry ('7', 'R' ...), or '' when the page has no such key.
    function script:Get-PageText {
        param([string[]]$Page, [string]$Key)
        $line = @($Page | Where-Object { $_ -cmatch ('^ *' + [regex]::Escape($Key) + '\) ') })
        if ($line.Count -ne 1) { return '' }
        return ($line[0] -replace '^ *[0-9A-Z]+\) ', '')
    }
    # The key of the entry of the page whose text starts with some words, or '' when there is not exactly one.
    function script:Get-PageKey {
        param([string[]]$Page, [string]$Words)
        $line = @($Page | Where-Object { ($_ -replace '^ *[0-9A-Z]+\) ', '').StartsWith($Words, [StringComparison]::Ordinal) })
        if ($line.Count -ne 1) { return '' }
        return ($line[0] -replace '^ *([0-9A-Z]+)\) .*$', '$1')
    }
    function script:Get-Chapter {
        param([string]$Name)
        return [System.IO.File]::ReadAllText((Join-Path $global:HVRoot "source/guide/$Name")).Replace("`r`n", "`n")
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'The first page in the guide' {
    BeforeAll {
        $script:Page = @(Get-PageList)
        $script:Chapters = @([System.IO.Directory]::GetFiles((Join-Path $global:HVRoot 'source/guide'), '*.md') | ForEach-Object { Split-Path -Leaf $_ })
    }
    It 'S-PAGE-1: chapter 03 shows the list as the wizard prints it for a folder where no phase ran' {
        $script:Page.Count | Should -BeGreaterThan 11
        $text = Get-Chapter '03-start-the-wizard-the-first-page.md'
        $block = [regex]::Match($text, '(?s)-- First page -+\n(.*?)\n```').Groups[1].Value
        $shown = @($block -split "`n" | ForEach-Object { $_.TrimEnd() } | Where-Object { $_ -cmatch $script:EntryLine })
        $shown | Should -Be $script:Page
    }
    It 'S-PAGE-2: the table of chapter 03 has a row for every entry of the page, under the number or the letter of the page' {
        $text = Get-Chapter '03-start-the-wizard-the-first-page.md'
        $rows = @([regex]::Matches($text, '(?m)^\| ([0-9]{1,2}|[A-Z]) (?!to )([^|]+?) \|') | ForEach-Object { , @($_.Groups[1].Value, $_.Groups[2].Value) })
        $rows.Count | Should -BeGreaterThan 9
        $wrong = @($rows | Where-Object { -not (Get-PageText -Page $script:Page -Key $_[0]).StartsWith($_[1], [StringComparison]::Ordinal) })
        @($wrong | ForEach-Object { "$($_[0]) $($_[1])" }) | Should -BeNullOrEmpty
        $keys = @($script:Page | ForEach-Object { $_ -replace '^ *([0-9A-Z]+)\) .*$', '$1' } | Where-Object { @('1', '2', '3', '4') -notcontains $_ })
        $keys.Count | Should -BeGreaterThan 9
        @($keys | Where-Object { @($rows | ForEach-Object { $_[0] }) -notcontains $_ }) | Should -BeNullOrEmpty
        $text | Should -Match '(?m)^\| 1 to 4 \|'
    }
    It 'S-PAGE-3: every entry that the guide names in bold as "number) words" is the entry of the page with that number' {
        $said = @($script:Chapters | ForEach-Object {
                $name = $_
                [regex]::Matches((Get-Chapter $name), '\*\*([0-9]{1,2})\) ([^*]+)\*\*') | ForEach-Object { , @($name, $_.Groups[1].Value, $_.Groups[2].Value) }
            })
        $said.Count | Should -BeGreaterThan 6
        $wrong = @($said | Where-Object { -not (Get-PageText -Page $script:Page -Key $_[1]).StartsWith($_[2], [StringComparison]::Ordinal) })
        @($wrong | ForEach-Object { "$($_[0]): $($_[1])) $($_[2])" }) | Should -BeNullOrEmpty
    }
    It 'S-PAGE-4: the chapter on the test VM names its two entries by the numbers of the page' {
        $text = Get-Chapter '09-check-and-prepare-the-test-vm.md'
        $check = Get-PageKey -Page $script:Page -Words 'Check the test VM'
        $prepare = Get-PageKey -Page $script:Page -Words 'Prepare the test VM for a move'
        $check | Should -Match '^[0-9]+$'
        $prepare | Should -Match '^[0-9]+$'
        $text | Should -Match "(?m)^### Prepare the test VM for a move \(entry $prepare\)$"
        $text | Should -Match "(?m)^### Check the test VM \(entry $check\)$"
        $text | Should -Match "Entry $prepare needs the VM to exist\."
        $text | Should -Match "Entry $check runs without the VM too:"
        $numbers = @([regex]::Matches($text, '(?i)\bentry ([0-9]+)') | ForEach-Object { $_.Groups[1].Value })
        @($numbers | Where-Object { @($check, $prepare) -notcontains $_ }) | Should -BeNullOrEmpty
    }
}

# No stand-in is installed here: the first test asks one function that reads nothing, the second reads the files of the module.
Describe 'The first page in the words of the wizard' {
    It 'S-PAGE-5: a failed check "No ISO attached" names "Prepare the test VM for a move" by its words, without a number' {
        $said = Get-ReadinessFixText -Row @{ Check = 'No ISO attached' } -Cfg @{} -State @{ GuestDue = $false }
        $said | Should -Be 'choose "Prepare the test VM for a move" on the first page: the ISO leaves the VM'
    }
    It 'S-PAGE-6: a text of the wizard names an entry by a number only for a phase, whose number on the page is its own' {
        $files = @([System.IO.Directory]::GetFiles((Join-Path $global:HVRoot 'HyperVNode'), '*.ps1', [System.IO.SearchOption]::AllDirectories))
        $files.Count | Should -BeGreaterThan 100
        $lines = @($files | ForEach-Object {
                $file = Split-Path -Leaf $_
                [System.IO.File]::ReadAllLines($_) | Where-Object { $_ -match '\(entry [0-9]+\)' } | ForEach-Object { "${file}: $_" }
            })
        $lines.Count | Should -BeGreaterThan 0
        $once = { param($l) @([regex]::Matches($l, '\(entry [0-9]+\)')).Count -eq 1 }
        @($lines | Where-Object { $_ -notmatch '(?i)phase ([0-9]+) \(entry \1\)' -or -not (& $once $_) }) | Should -BeNullOrEmpty
    }
}
