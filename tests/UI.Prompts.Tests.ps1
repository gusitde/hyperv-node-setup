# The prompts of the wizard: yes or no, the typed yes, the numbered list, and the printing helpers; the banner.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Read-YesNo' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'the answer "<Answer>" is yes' -ForEach @(
        @{ Answer = 'y' }, @{ Answer = 'yes' }, @{ Answer = 'Y' }, @{ Answer = 'YES' }, @{ Answer = ' Yes ' }
    ) {
        Set-HVAnswers @($Answer)
        Read-YesNo -Question 'Go?' | Should -BeTrue
        Get-HVCallCount 'Read-Answer' | Should -Be 1
    }
    It 'the answer "<Answer>" is no, also when the default is yes' -ForEach @(
        @{ Answer = 'n' }, @{ Answer = 'no' }, @{ Answer = 'N' }, @{ Answer = 'NO' }
    ) {
        Set-HVAnswers @($Answer)
        Read-YesNo -Question 'Go?' -DefaultYes $true | Should -BeFalse
        Get-HVCallCount 'Read-Answer' | Should -Be 1
    }
    It 'Enter takes the default: no without a default, yes with DefaultYes' {
        Set-HVAnswers @('', '')
        Read-YesNo -Question 'Go?' | Should -BeFalse
        Read-YesNo -Question 'Go?' -DefaultYes $true | Should -BeTrue
    }
    It 'the hint in the prompt shows the default: y/N, or Y/n' {
        Set-HVAnswers @('', '')
        $null = Read-YesNo -Question 'Go?'
        $null = Read-YesNo -Question 'Go?' -DefaultYes $true
        @($global:HVPrompts) | Should -Be @('  > [y/N]', '  > [Y/n]')
    }
    It 'the question and its explanation lines are printed' {
        Set-HVAnswers @('y')
        $null = Read-YesNo -Question 'Make the switch?' -Why @('It is needed.', 'It is quick.')
        (Get-HVConsoleMatch '^  Make the switch\?$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  It is needed\.$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  It is quick\.$').Count | Should -Be 1
    }
    It 'an answer that is neither y nor n is asked again; the second answer counts' {
        Set-HVAnswers @('maybe', 'y')
        Read-YesNo -Question 'Go?' | Should -BeTrue
        Get-HVCallCount 'Read-Answer' | Should -Be 2
        (Get-HVLineMatch '^WARN Answer y or n\.').Count | Should -Be 1
    }
    It 'three answers that are neither y nor n end as no, after three questions' {
        Set-HVAnswers @('x', 'maybe', 'ja', 'y')
        Read-YesNo -Question 'Go?' -DefaultYes $true | Should -BeFalse
        Get-HVCallCount 'Read-Answer' | Should -Be 3
        (Get-HVLineMatch '^WARN Answer y or n\.').Count | Should -Be 3
        $global:HVAnswers.Count | Should -Be 1 -Because 'the fourth answer is never asked for'
    }
    It 'in a session that cannot ask an empty answer never confirms, also with the default yes' {
        Set-HVCanAsk $false
        Set-HVAnswers @('', '')
        Read-YesNo -Question 'Go?' -DefaultYes $true | Should -BeFalse
        Read-YesNo -Question 'Go?' | Should -BeFalse
    }
}

Describe 'Read-TypedYes' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'the answer "<Answer>" confirms (the whole word yes, any case, spaces around it)' -ForEach @(
        @{ Answer = 'yes' }, @{ Answer = 'YES' }, @{ Answer = 'Yes' }, @{ Answer = 'yEs' }, @{ Answer = '  yes  ' }
    ) {
        Set-HVAnswers @($Answer)
        Read-TypedYes -Question 'Erase?' | Should -BeTrue
    }
    It 'the answer "<Answer>" does not confirm and is not asked again' -ForEach @(
        @{ Answer = 'y' }, @{ Answer = 'yess' }, @{ Answer = 'no' }, @{ Answer = '' }, @{ Answer = 'ja' }, @{ Answer = 'yes please' }
    ) {
        Set-HVAnswers @($Answer)
        Read-TypedYes -Question 'Erase?' | Should -BeFalse
        Get-HVCallCount 'Read-Answer' | Should -Be 1
    }
    It 'it prints the question, its explanation, and asks to type yes' {
        Set-HVAnswers @('yes')
        $null = Read-TypedYes -Question 'Erase disk 1?' -Why @('All data goes.')
        (Get-HVConsoleMatch '^  Erase disk 1\?$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  All data goes\.$').Count | Should -Be 1
        @($global:HVPrompts)[0] | Should -Match 'Type yes'
    }
}

Describe 'Read-Choice' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'the number "<Answer>" gives the index <Index>' -ForEach @(
        @{ Answer = '1'; Index = 0 }, @{ Answer = '2'; Index = 1 }, @{ Answer = '3'; Index = 2 }, @{ Answer = ' 2 '; Index = 1 }
    ) {
        Set-HVAnswers @($Answer)
        Read-Choice -Question 'Which?' -Options @('a', 'b', 'c') | Should -Be $Index
    }
    It 'Enter with a default takes the default; the prompt shows it from 1' {
        Set-HVAnswers @('')
        Read-Choice -Question 'Which?' -Options @('a', 'b', 'c') -Default 1 | Should -Be 1
        @($global:HVPrompts)[0] | Should -Be '    choice # [2]'
    }
    It 'Enter without a default is asked again, three times, and gives -1' {
        Set-HVAnswers @('', '', '', '1')
        Read-Choice -Question 'Which?' -Options @('a', 'b') | Should -Be -1
        Get-HVCallCount 'Read-Answer' | Should -Be 3
        @($global:HVPrompts)[0] | Should -Be '    choice #'
    }
    It 'the answer "<Answer>" is out of range: three times gives -1 and a WARN each time' -ForEach @(
        @{ Answer = '0' }, @{ Answer = '4' }, @{ Answer = 'x' }, @{ Answer = '-1' }, @{ Answer = '1.5' }
    ) {
        Set-HVDefaultAnswer $Answer
        Read-Choice -Question 'Which?' -Options @('a', 'b', 'c') | Should -Be -1
        Get-HVCallCount 'Read-Answer' | Should -Be 3
        (Get-HVLineMatch '^WARN Choose 1 to 3\.').Count | Should -Be 3
    }
    It 'a wrong answer and then a good one: the good one counts' {
        Set-HVAnswers @('9', '2')
        Read-Choice -Question 'Which?' -Options @('a', 'b', 'c') | Should -Be 1
        (Get-HVLineMatch '^WARN Choose 1 to 3\.').Count | Should -Be 1
    }
    It 'it prints the question and the numbered options' {
        Set-HVAnswers @('1')
        $null = Read-Choice -Question 'Which?' -Options @('first', 'second')
        (Get-HVConsoleMatch '^  Which\?$').Count | Should -Be 1
        (Get-HVConsoleMatch '^     1\) first$').Count | Should -Be 1
        (Get-HVConsoleMatch '^     2\) second$').Count | Should -Be 1
    }
    It 'numbers of ten and more keep their column' {
        Set-HVAnswers @('10')
        $options = 1..10 | ForEach-Object { "option $_" }
        Read-Choice -Question 'Which?' -Options $options | Should -Be 9
        (Get-HVConsoleMatch '^    10\) option 10$').Count | Should -Be 1
    }
}

Describe 'Write-Title, Write-Explain and Clear-PendingInput' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'Write-Title prints a blank line, then the title with a rule that fills to column 78' {
        Write-Title 'Phase 1'
        $global:HVConsole[0] | Should -Be ''
        $global:HVConsole[1] | Should -Be ('-- Phase 1 ' + ('-' * 67))
        $global:HVConsole[1].Length | Should -Be 78
    }
    It 'Write-Title of a long text keeps a rule of at least two characters' {
        $text = 'x' * 80
        Write-Title $text
        $global:HVConsole[1] | Should -Be ("-- $text --")
    }
    It 'Write-Explain prints each line indented by two spaces, and nothing for no text' {
        Write-Explain 'one', 'two'
        Write-Explain @()
        @($global:HVConsole) | Should -Be @('  one', '  two')
    }
    It 'Clear-PendingInput never throws (redirected input or no console) and returns nothing' {
        { Clear-PendingInput } | Should -Not -Throw
        Clear-PendingInput | Should -BeNullOrEmpty
    }
}

Describe 'The banner' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'prints the product name and the version of Core/Version.ps1' {
        $versionText = [System.IO.File]::ReadAllText((Join-Path $global:HVRoot 'HyperVNode/Core/Version.ps1'))
        $version = [regex]::Match($versionText, "ScriptVersion\s*=\s*'([^']+)'").Groups[1].Value
        $version | Should -Not -BeNullOrEmpty
        Write-Banner
        (Get-HVConsoleMatch 'HYPER-V NODE SETUP').Count | Should -Be 1
        (Get-HVConsoleMatch ('^V ' + [regex]::Escape($version) + '$')).Count | Should -Be 1
    }
    It 'prints the stages and tells that nothing is changed without asking' {
        Write-Banner
        (Get-HVConsoleMatch 'set up .* link .* scan .* report .* move').Count | Should -Be 1
        (Get-HVConsoleMatch 'Nothing is changed without').Count | Should -Be 1
    }
    It 'its source file is ASCII only: the block characters come from code numbers' {
        $bytes = [System.IO.File]::ReadAllBytes((Join-Path $global:HVRoot 'HyperVNode/UI/Banner.ps1'))
        @($bytes | Where-Object { $_ -gt 127 }).Count | Should -Be 0
    }
    It 'Get-Glyph gives the block and line characters by name' {
        [int][char](Get-Glyph 'Full') | Should -Be 0x2588
        [int][char](Get-Glyph 'Line') | Should -Be 0x2500
    }
}
