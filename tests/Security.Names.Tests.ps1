# Security (C2, C3 of 2.0.1): the checks of names that come from outside. Test-ComputerName, Test-ComputerFqdn,
# Get-RefusedNameText and ConvertTo-QuotedLiteral, each with a table of hostile and of good values. The literal is also read
# back by PowerShell's own parser (never run): it must be one string constant that equals the text. ASCII only.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'Helpers/Extra.Security.ps1')
    $lf = [string][char]0x0A
    $cases = [ordered]@{
        'empty' = ''; 'a space' = ' '; 'a space inside' = 'AZL N1'; 'a line break at the end' = "AZL-N1$lf"
        'a carriage return at the end' = (Join-SecText 'AZL-N1' 0x0D); 'a line break at the start' = "${lf}AZL-N1"
        'a line break inside' = "AZL${lf}N1"; 'a dot' = 'AZL.N1'; 'a semicolon' = 'AZL;N1'; 'a subexpression' = 'AZL$(calc)'
        'a single quote' = "AZL'N1"; 'a double quote' = 'AZL"N1'; 'a back tick' = 'AZL`N1'; 'a curved quote' = (Join-SecText 'AZL' 0x2019 'N1')
        'a curved quote 2018' = (Join-SecText 'AZL' 0x2018 'N1'); 'an escape character' = (Join-SecText 'AZL' 0x1B '[2J')
        'a bell' = (Join-SecText 'AZL' 0x07); 'a nul' = (Join-SecText 'AZL' 0x00 'N1'); 'a tab' = (Join-SecText 'AZL' 0x09 'N1')
        'a C1 control' = (Join-SecText 'AZL' 0x9B 'N1'); 'a no-break space' = (Join-SecText 'AZL' 0xA0 'N1')
        'a full width letter' = (Join-SecText 'AZL' 0xFF21); 'an accented letter' = (Join-SecText 'AZL' 0xE9)
        'a hyphen first' = '-AZL'; 'an underscore first' = '_AZL'; 'a slash' = 'AZL/N1'; 'a backslash' = 'AZL\N1'
        'a star' = 'AZL*'; 'a bracket' = 'AZL(N1)'; 'a comma' = 'AZL,N1'; 'an equals sign' = 'AZL=N1'; 'a colon' = 'AZL:N1'
        '64 characters' = ('a' * 64)
    }
    $bad = @($cases.GetEnumerator() | ForEach-Object { @{ Label = $_.Key; Value = $_.Value } })
    $good = @(@{ Name = 'A' }, @{ Name = 'a1' }, @{ Name = 'AZL-N1' }, @{ Name = 'node_1' }, @{ Name = '1abc' }, @{ Name = ('a' * 15) },
        @{ Name = ('b' * 63) })
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Lf = [string][char]0x0A
}
AfterAll { Restore-HVEnvironment }

Describe 'Test-ComputerName' {
    It 'refuses <Label>' -ForEach $bad { Test-ComputerName $Value | Should -BeFalse }
    It 'refuses a missing name' { Test-ComputerName $null | Should -BeFalse }
    It 'passes <Name>' -ForEach $good { Test-ComputerName $Name | Should -BeTrue }
    It 'refuses a name of one character more than 63 and passes 63' {
        Test-ComputerName ('a' * 63) | Should -BeTrue
        Test-ComputerName ('a' * 64) | Should -BeFalse
    }
    It 'refuses the Kelvin sign U+212A, which is no letter of a computer name' {
        Test-ComputerName (Join-SecText 'AZL-' 0x212A) | Should -BeFalse -Because 'U+212A matches [A-Za-z] under -match (case folding)'
    }
    It 'refuses the dotted capital I U+0130, which is no letter of a computer name' {
        Test-ComputerName (Join-SecText 'AZL-' 0x0130) | Should -BeFalse -Because 'U+0130 matches [A-Za-z] under -match (case folding)'
    }
    It 'refuses the Kelvin sign in a full name too' {
        Test-ComputerFqdn (Join-SecText 'azl-' 0x212A '.corp.example') | Should -BeFalse
    }
    It 'refuses a sign that only looks like a letter: U+<Code>, in a short and in a full name' -ForEach @(
        @{ Code = '212A' }, @{ Code = '0130' }, @{ Code = '0131' }, @{ Code = '017F' }, @{ Code = '212B' }) {
        $c = [string][char][Convert]::ToInt32($Code, 16)
        Test-ComputerName "AZL${c}N1" | Should -BeFalse
        Test-ComputerName "${c}ZL" | Should -BeFalse
        Test-ComputerFqdn "azl-n1.cor${c}.example" | Should -BeFalse
    }
    It 'passes names in capitals, small letters and both, as before' {
        Test-ComputerName 'AZL-N1' | Should -BeTrue
        Test-ComputerName 'azl-n1' | Should -BeTrue
        Test-ComputerName 'Azl-N1_k' | Should -BeTrue
        Test-ComputerFqdn 'AZL-N1.Corp.EXAMPLE' | Should -BeTrue
    }
}

Describe 'Test-ComputerFqdn' {
    It 'passes <Name>' -ForEach @(@{ Name = 'a.b' }, @{ Name = 'azl-n1.corp.example' }, @{ Name = 'a_b.c-d.e1' },
        @{ Name = ((('a' * 63) + '.') * 3) + ('a' * 61) }) { Test-ComputerFqdn $Name | Should -BeTrue }
    It 'refuses <Label>' -ForEach @(
        @{ Label = 'a short name'; Value = 'azl-n1' }, @{ Label = 'empty'; Value = '' }, @{ Label = 'a dot at the end'; Value = 'a.b.' }
        @{ Label = 'a dot at the start'; Value = '.a.b' }, @{ Label = 'two dots'; Value = 'a..b' }, @{ Label = 'a space'; Value = 'a b.c' }
        @{ Label = 'a line break at the end'; Value = ("a.b" + [char]10) }, @{ Label = 'a quote'; Value = "a.b'c" }
        @{ Label = 'a semicolon'; Value = 'a.b;c' }, @{ Label = 'a subexpression'; Value = 'a.$(x)' }
        @{ Label = 'a curved quote'; Value = ('a.b' + [char]0x2019 + 'c') }, @{ Label = 'an escape'; Value = ('a.b' + [char]0x1B) }
        @{ Label = 'a label of 64'; Value = ('a.' + ('b' * 64)) }, @{ Label = 'a name of 254 characters'; Value = ((('a' * 63) + '.') * 3) + ('a' * 62) }
        @{ Label = 'a hyphen at the start of a label'; Value = 'a.-b' }
    ) { Test-ComputerFqdn $Value | Should -BeFalse }
    It 'refuses a missing name' { Test-ComputerFqdn $null | Should -BeFalse }
    It 'passes exactly 253 characters' {
        $name = ((('a' * 63) + '.') * 3) + ('a' * 61)
        $name.Length | Should -Be 253
        Test-ComputerFqdn $name | Should -BeTrue
    }
}

Describe 'Get-RefusedNameText' {
    It 'shows a plain name as it is' { Get-RefusedNameText 'AZL.x' | Should -Be 'AZL.x' }
    It 'turns a line break, an escape and a C1 control into a question mark' {
        $name = Join-SecText 'A' 0x0A 'B' 0x1B 'C' 0x9B 'D' 0x0D
        Get-RefusedNameText $name | Should -Be 'A?B?C?D?'
    }
    It 'leaves 60 characters as they are and cuts 61 to 60 and three dots' {
        Get-RefusedNameText ('x' * 60) | Should -Be ('x' * 60)
        Get-RefusedNameText ('x' * 61) | Should -Be (('x' * 60) + '...')
        Get-RefusedNameText ('x' * 5000) | Should -Be (('x' * 60) + '...')
    }
    It 'cuts after the control characters are gone, so that no control character is left in the text' {
        $text = Get-RefusedNameText ((Join-SecText 0x1B) * 100)
        $text | Should -Be (('?' * 60) + '...')
        $text | Should -Not -Match '[\x00-\x1F\x7F-\x9F]'
    }
    It 'gives nothing for a missing name' { Get-RefusedNameText $null | Should -Be '' }
}

Describe 'ConvertTo-QuotedLiteral' {
    It 'puts a plain text between single quotes' { ConvertTo-QuotedLiteral 'AZL-N1$' | Should -Be "'AZL-N1`$'" }
    It 'doubles a single quote' { ConvertTo-QuotedLiteral "a'b" | Should -Be "'a''b'" }
    It 'doubles the curved single quote U+<Code>' -ForEach @(@{ Code = '2018' }, @{ Code = '2019' }, @{ Code = '201A' }, @{ Code = '201B' }) {
        $c = [string][char][Convert]::ToInt32($Code, 16)
        ConvertTo-QuotedLiteral "a${c}b" | Should -Be "'a${c}${c}b'"
    }
    It 'turns every control character into a question mark, a line break too' {
        ConvertTo-QuotedLiteral (Join-SecText 'a' 0x0A 'b' 0x0D 'c' 0x1B 'd' 0x07 'e' 0x9B 'f' 0x09 'g') | Should -Be "'a?b?c?d?e?f?g'"
    }
    It 'gives two quotes for an empty or a missing text' {
        ConvertTo-QuotedLiteral '' | Should -Be "''"
        ConvertTo-QuotedLiteral $null | Should -Be "''"
    }
    It 'is read back by the parser as one string constant: <Label>' -ForEach @(
        @{ Label = 'a quote'; Text = "a'b" }, @{ Label = 'a closing quote and a command'; Text = "'; Start-Process calc; '" }
        @{ Label = 'a quote alone'; Text = "'" }, @{ Label = 'two quotes'; Text = "''" }, @{ Label = 'a subexpression'; Text = 'a$(Start-Process calc)b' }
        @{ Label = 'a variable'; Text = '$env:USERNAME' }, @{ Label = 'a back tick'; Text = 'a`nb' }, @{ Label = 'double quotes'; Text = 'a "b" c' }
        @{ Label = 'a hash'; Text = 'a # b' }, @{ Label = 'a curved quote 2019'; Text = ('a' + [char]0x2019 + '; calc; ' + [char]0x2019) }
        @{ Label = 'a curved quote 2018'; Text = ([string][char]0x2018 + '+(calc)+' + [char]0x2018) }
        @{ Label = 'a curved quote 201A'; Text = ([string][char]0x201A + ';calc;' + [char]0x201A) }
        @{ Label = 'a curved quote 201B'; Text = ([string][char]0x201B + ';calc;' + [char]0x201B) }
        @{ Label = 'a quote after a curved quote'; Text = ([string][char]0x2019 + "'" + [char]0x2018 + "'") }
        @{ Label = 'a plain name'; Text = 'AZL-N1$' }, @{ Label = 'a long text'; Text = ("a'" * 500) }
    ) {
        $literal = ConvertTo-QuotedLiteral $Text
        Test-SecOneConstant -Text $literal -Expected $Text | Should -BeTrue -Because $literal
    }
    It 'is read back as one constant also when a control character was in the text: the control becomes a question mark' {
        $text = Join-SecText "x'" 0x0A 'Start-Process calc' 0x1B
        $literal = ConvertTo-QuotedLiteral $text
        $literal | Should -Not -Match '[\x00-\x1F\x7F-\x9F]'
        Test-SecOneConstant -Text $literal -Expected "x''?Start-Process calc?" | Should -BeFalse -Because 'the doubled quote reads back as one quote'
        Test-SecOneConstant -Text $literal -Expected "x'?Start-Process calc?" | Should -BeTrue
    }
    It 'a literal never holds a command, whatever the text' {
        $texts = @("'; Start-Process calc #", (Join-SecText "'" 0x2019 '; calc; ' 0x2018), (Join-SecText "x" 0x0A "'; calc; '"))
        foreach ($t in $texts) { Get-SecCommandNames (ConvertTo-QuotedLiteral $t) | Should -Be @() }
    }
}
