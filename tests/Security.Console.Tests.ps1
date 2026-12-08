# Security (C1 of 2.0.1): what reaches the console. ConvertTo-ShownText with a table, and the printing functions of the product (the
# real ones, not the mocks that only record text) with names that carry an escape character (0x1B), a bell (0x07) or a C1 control
# (0x9B): a VM, a switch, a node, a question, a step text. No console line holds such a character as it came. After the second
# review: the characters that reorder or hide text, every cell of a table, the FAILED line, the prompt and the marked lists too.
# ASCII only.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'Helpers/Extra.Security.ps1')
    $chars = @(@{ Label = 'an escape'; Code = 0x1B }, @{ Label = 'a bell'; Code = 0x07 }, @{ Label = 'a C1 control'; Code = 0x9B })
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:Get-SecHostile { param([int]$Code) return (Join-SecText 'AZ' $Code '[2J' $Code 'L') }
}
AfterAll {
    foreach ($n in 'Write-LineReal', 'Write-SectionReal', 'Write-TableReal', 'Read-AnswerReal') {
        Remove-Item "function:global:$n" -ErrorAction SilentlyContinue
    }
    Restore-HVEnvironment
}

Describe 'ConvertTo-ShownText' {
    It 'keeps a plain text as it is' { ConvertTo-ShownText 'AZL-N1: 2 VM(s), 1,730 GB' | Should -Be 'AZL-N1: 2 VM(s), 1,730 GB' }
    It 'turns U+<Code> into a question mark, also with -KeepBreaks' -ForEach @(
        @{ Code = '0000' }, @{ Code = '0007' }, @{ Code = '001B' }, @{ Code = '001F' }, @{ Code = '007F' }, @{ Code = '0080' }, @{ Code = '008D' }
        @{ Code = '009B' }, @{ Code = '009F' }, @{ Code = '0008' }, @{ Code = '000E' }) {
        $c = [string][char][Convert]::ToInt32($Code, 16)
        ConvertTo-ShownText "a${c}b" | Should -Be 'a?b'
        ConvertTo-ShownText "a${c}b" -KeepBreaks | Should -Be 'a?b'
    }
    It 'turns a tab, a line feed and a carriage return into a question mark, and keeps them with -KeepBreaks' -ForEach @(
        @{ Code = 0x09 }, @{ Code = 0x0A }, @{ Code = 0x0D }) {
        $c = [string][char]$Code
        ConvertTo-ShownText "a${c}b" | Should -Be 'a?b'
        ConvertTo-ShownText "a${c}b" -KeepBreaks | Should -Be "a${c}b"
    }
    It 'turns a vertical tab and a form feed into a question mark even with -KeepBreaks' -ForEach @(@{ Code = 0x0B }, @{ Code = 0x0C }) {
        $c = [string][char]$Code
        ConvertTo-ShownText "a${c}b" -KeepBreaks | Should -Be 'a?b'
    }
    It 'leaves the no-break space, a letter with an accent and a CJK character alone' {
        $text = Join-SecText 'a' 0xA0 'b' 0xE9 'c' 0x4E2D
        ConvertTo-ShownText $text | Should -Be $text
    }
    It 'gives an empty text for no text' {
        ConvertTo-ShownText $null | Should -Be ''
        ConvertTo-ShownText '' | Should -Be ''
    }
    It 'turns a whole escape sequence into question marks and letters: nothing is left that a terminal would act on' {
        $shown = ConvertTo-ShownText (Join-SecText 0x1B '[2J' 0x1B '[1;1H' 0x1B ']0;title' 0x07)
        $shown | Should -Be '?[2J?[1;1H?]0;title?'
    }
    It 'turns a bidirectional override and an isolate into a question mark: they reorder what a line shows' {
        $text = Join-SecText 'OK' 0x202E 'LAIF' 0x2066
        ConvertTo-ShownText $text | Should -Not -Match '[\u202A-\u202E\u2066-\u2069]' -Because 'U+202E is no control character (Cc) and passes'
    }
    It 'turns U+<Code>, which reorders or hides text, into a question mark, also with -KeepBreaks' -ForEach @(
        @{ Code = '202A' }, @{ Code = '202B' }, @{ Code = '202C' }, @{ Code = '202D' }, @{ Code = '202E' }, @{ Code = '2066' }, @{ Code = '2067' }
        @{ Code = '2068' }, @{ Code = '2069' }, @{ Code = '200B' }, @{ Code = '200C' }, @{ Code = '200D' }, @{ Code = '200E' }, @{ Code = '200F' }
        @{ Code = 'FEFF' }, @{ Code = '00AD' }) {
        $c = [string][char][Convert]::ToInt32($Code, 16)
        ConvertTo-ShownText "a${c}b" | Should -BeExactly 'a?b'
        ConvertTo-ShownText "a${c}b" -KeepBreaks | Should -BeExactly 'a?b'
    }
    It 'leaves the signs next to them alone: U+<Code>' -ForEach @(@{ Code = '2010' }, @{ Code = '2029' }, @{ Code = '2065' }, @{ Code = '206A' },
        @{ Code = '00AC' }, @{ Code = '00AE' }, @{ Code = '200A' }, @{ Code = 'FEFE' }) {
        $c = [string][char][Convert]::ToInt32($Code, 16)
        ConvertTo-ShownText "a${c}b" | Should -BeExactly "a${c}b"
    }
}

Describe 'ConvertTo-ShownCell and ConvertTo-ShownRow: the cells of a table' {
    It 'a text is cleaned; a number, a yes or no and nothing keep their type' {
        ConvertTo-ShownCell -Value (Join-SecText 'A' 0x0D 'B' 0x202E 'C') | Should -BeExactly 'A?B?C'
        (ConvertTo-ShownCell -Value 16).GetType().Name | Should -Be 'Int32'
        (ConvertTo-ShownCell -Value ([int64]5)).GetType().Name | Should -Be 'Int64'
        (ConvertTo-ShownCell -Value 2.5).GetType().Name | Should -Be 'Double'
        ConvertTo-ShownCell -Value $true | Should -BeTrue
        ConvertTo-ShownCell -Value $null | Should -BeNullOrEmpty
    }
    It 'a sign alone ([char]) and every text of a list are cleaned; a list stays a list' {
        ConvertTo-ShownCell -Value ([char]0x1B) | Should -BeExactly '?'
        $list = ConvertTo-ShownCell -Value @('a', (Join-SecText 'b' 0x0D), 'c')
        $list.GetType().IsArray | Should -BeTrue
        @($list) | Should -Be @('a', 'b?', 'c')
    }
    It 'a row keeps its columns and their order' {
        $row = ConvertTo-ShownRow -Row ([pscustomobject][ordered]@{ Node = (Join-SecText 'N' 0x0D); State = 'Up'; '#' = 3 })
        @($row.PSObject.Properties.Name) | Should -Be @('Node', 'State', '#')
        $row.Node | Should -BeExactly 'N?'
        $row.'#' | Should -Be 3
    }
}

Describe 'The printing functions show no control character' {
    BeforeEach { Reset-HV; Install-HVMocks; Install-HVMocksRealPrinting }

    It 'Write-Line, Write-Section, Write-Title and Write-Explain with <Label>' -ForEach $chars {
        $text = Get-SecHostile $Code
        Write-Line 'INFO' $text
        Write-Section $text
        Write-Title $text
        Write-Explain $text, $text
        Get-SecControlLines | Should -Be @()
        (Get-HVConsoleMatch 'AZ\?\[2J\?L').Count | Should -Be 5
    }
    It 'Write-Table with a name that has <Label> in a cell' -ForEach $chars {
        Write-Table @([pscustomobject]@{ side = 'cluster'; name = (Get-SecHostile $Code); flags = 'x' })
        Get-SecControlLines | Should -Be @()
        (Get-HVConsoleMatch 'AZ\?\[2J\?L').Count | Should -Be 1
    }
    It 'Write-Table keeps no carriage return of a cell: it could write over the line' {
        Write-Table @([pscustomobject]@{ side = 'cluster'; name = (Join-SecText 'AAA' 0x0D 'FAKE'); flags = 'x' })
        Get-SecBreakLines | Should -Be @()
    }
    It 'Write-Table cleans the cell before the table is made: the carriage return stands as a question mark in its row' {
        Write-Table @([pscustomobject]@{ side = 'cluster'; name = (Join-SecText 'AAA' 0x0D 'FAKE'); flags = 'x' })
        (Get-HVConsoleMatch 'cluster +AAA\?FAKE +x').Count | Should -Be 1
    }
    It 'Write-Table with a text that reorders the line in a cell: a question mark' {
        Write-Table @([pscustomobject]@{ side = 'cluster'; name = (Join-SecText 'VM' 0x202E 'LIAF'); flags = 'x' })
        (Get-HVConsoleMatch 'cluster +VM\?LIAF +x').Count | Should -Be 1
    }
    It 'Write-Table keeps the table of plain rows as Format-Table makes it' {
        $rows = @([pscustomobject]@{ '#' = 1; Name = 'Port1'; Speed = '25 Gbps' }, [pscustomobject]@{ '#' = 12; Name = 'Port12'; Speed = '1 Gbps' })
        Write-Table $rows
        $plain = ($rows | Format-Table -Property * -AutoSize -Wrap | Out-String -Width 220).TrimEnd()
        @($global:HVConsole)[-1] | Should -BeExactly $plain
    }
    It 'the FAILED line of an error that nothing else caught shows no control character: <Label>' -ForEach $chars {
        $global:SecMessage = 'cannot read ' + (Get-SecHostile $Code)
        Mock Invoke-HyperVNode { throw $global:SecMessage }
        Mock Start-RunLog { $false }
        Start-HyperVNode -Bound @{} -ScriptRoot '' | Should -Be 3
        Get-SecControlLines | Should -Be @()
        (Get-HVConsoleMatch '^FAILED: cannot read AZ\?\[2J\?L$').Count | Should -Be 1
    }
    It 'the prompt of Read-Answer, which can carry a saved value, shows no control character: <Label>' -ForEach $chars {
        Import-HVRealFunction -Name 'Read-Answer'
        $global:SecPrompts = New-Object System.Collections.ArrayList
        Mock Read-Host { [void]$global:SecPrompts.Add("$Prompt"); 'x' }
        Read-AnswerReal -Prompt ('  Name of the switch [' + (Get-SecHostile $Code) + ']') | Should -Be 'x'
        @($global:SecPrompts) | Should -Be @('  Name of the switch [AZ?[2J?L]')
    }
    It 'the question of Read-YesNo, Read-TypedYes and Read-Choice with <Label>' -ForEach $chars {
        $text = Get-SecHostile $Code
        $null = Read-YesNo -Question $text -Why $text
        $null = Read-TypedYes -Question $text -Why $text
        $null = Read-Choice -Question $text -Options @($text, 'two') -Default 1
        Get-SecControlLines | Should -Be @()
        (Get-HVConsoleMatch 'AZ\?\[2J\?L').Count | Should -Be 6
    }
    It 'the head and the texts of a step with <Label> in its name, marks, what, why and command' -ForEach $chars {
        $text = Get-SecHostile $Code
        $step = New-FlowStep -Id '9.9' -Name $text -Changes 'server' -Marks @($text) -What @($text, $text) -Why @($text) -Command $text
        Write-StepHead -Step $step -Number 1 -Total 2
        Get-SecControlLines | Should -Be @()
        (Get-HVConsoleMatch 'AZ\?\[2J\?L').Count | Should -Be 5
    }
    It 'the marked list of the console shows a line with <Label> without it' -ForEach $chars {
        Write-MarkList -Lines @((Get-SecHostile $Code)) -Keys @('1') -Marked @() -Max 1
        Get-SecControlLines | Should -Be @() -Because 'Write-MarkList prints the lines (disk and adapter names) without ConvertTo-ShownText'
    }
    It 'the marked list of the console shows the cleaned line in its place' {
        Write-MarkList -Lines @('Port1', (Join-SecText 'Port' 0x202E '2')) -Keys @('1', '2') -Marked @(1) -Max 2
        (Get-HVConsoleMatch '^  \[ \] 1  Port1$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  \[x\] 2  Port\?2$').Count | Should -Be 1
    }
    It 'the window with check boxes cleans its lines before they are listed and measured (read in the code: no window here)' {
        $code = (Get-Command -Name New-MarkDialogList -CommandType Function).ScriptBlock.ToString()
        $code | Should -Match ([regex]::Escape('$shown = @($Lines | ForEach-Object { ConvertTo-ShownText "$_" })'))
        $code | Should -Match ([regex]::Escape('foreach ($l in $shown) { $null = $list.Items.Add($l) }'))
        $code | Should -Not -Match '\$list\.Items\.Add\(\$Lines'
    }
}

Describe 'Phase 3 with names that carry a control character' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Install-HVMocksRealPrinting
        # The hostile name stands in the first answer of the cluster only. Since 2.0.1 the cluster is asked itself and
        # such a name ends the link there (tests/Security.ClusterSwap.Tests.ps1). This test is about what the console
        # shows when such a name does get as far as a line, so the cluster is taken as it was given.
        Install-HVClusterAsGiven
        Initialize-HVScanWorld
        Set-HVAnswers @('n')
    }

    It 'a VM named with <Label>: its row in the table shows no such character' -ForEach $chars {
        $vm = New-HVClusterVm -Name (Get-SecHostile $Code)
        $global:HVWorld.Nodes['azl-n1.corp.example'].VMs = @($vm)
        Invoke-HVTestScan | Should -BeIn @(0, 1)
        Get-SecControlLines | Should -Be @()
        (Get-HVConsoleMatch 'AZ\?\[2J\?L').Count | Should -BeGreaterThan 0
    }
    It 'a VM on a switch named with <Label>: the finding in the table shows no such character' -ForEach $chars {
        $vm = New-HVClusterVm -Name 'APP01' -Switch (Get-SecHostile $Code)
        $global:HVWorld.Nodes['azl-n1.corp.example'].VMs = @($vm)
        Invoke-HVTestScan | Should -BeIn @(0, 1)
        Get-SecControlLines | Should -Be @()
        (Get-HVConsoleMatch "no switch 'AZ\?\[2J\?L'").Count | Should -Be 1
    }
    It 'a node whose name carries <Label>: the INFO line of its VMs shows no such character' -ForEach $chars {
        $name = Get-SecHostile $Code
        $global:HVWorld.ClusterResult.Nodes[0].Name = $name
        $global:HVWorld.AD[$name.ToUpper()] = New-HVAdAccount -Name 'AZL-N1' -Dns 'azl-n1.corp.example'
        Invoke-HVTestScan | Should -BeIn @(0, 1)
        Get-SecControlLines | Should -Be @()
        (Get-HVConsoleMatch 'AZ\?\[2J\?L').Count | Should -BeGreaterThan 0 -Because 'the name is shown, in its safe form'
    }
}
