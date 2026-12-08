# The undo script of the guide (chapter 17, undo of phase 2, step 1), taken out of the guide's own text and proven against the
# names that the wizard writes. The record that the wizard keeps (HyperV-Node.delegation-record.json) holds account names and
# service names; the script skips an entry that does not fit its patterns, and a skipped entry is not undone. So the patterns
# must pass every name that Get-MoveSpns makes (an underscore, a short name of 15 characters) and refuse what the wizard never
# writes. Stand-ins for Set-ADComputer and Set-ADAccountControl count the calls. Fictional names only. ASCII only.

BeforeDiscovery {
    $kelvin = [string][char]0x212A
    $script:Computers = @(
        @{ Short = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }
        @{ Short = 'AZL_N4'; Fqdn = 'azl_n4.corp.example' }
        @{ Short = 'node_1'; Fqdn = 'node_1.corp.example' }
        @{ Short = 'ABCDEFGHIJKLMNO'; Fqdn = 'abcdefghijklmno.corp.example' }
        @{ Short = 'HV-NODE-01'; Fqdn = 'hv-node-01.corp.example' }
        @{ Short = '1node'; Fqdn = '1node.sub.corp.example' }
        @{ Short = 'A'; Fqdn = 'a.corp.example' })
    $script:BadNames = @(
        @{ Label = 'a space'; Name = 'cifs/AZL N1' }
        @{ Label = 'a semicolon'; Name = 'cifs/AZL;N1' }
        @{ Label = 'a single quote'; Name = "cifs/AZL'N1" }
        @{ Label = 'a subexpression'; Name = 'cifs/AZL$(calc)' }
        @{ Label = 'another service'; Name = 'host/AZL-N1' }
        @{ Label = 'no service'; Name = 'AZL-N1' }
        @{ Label = 'a service in other letters'; Name = 'CIFS/AZL-N1' }
        @{ Label = 'no computer'; Name = 'cifs/' }
        @{ Label = 'a dot first'; Name = 'cifs/.azl-n1' }
        @{ Label = 'a back slash'; Name = 'cifs/AZL\N1' }
        @{ Label = 'the Kelvin sign'; Name = "cifs/AZL-N$kelvin" }
    )
    $script:BadAccounts = @(
        @{ Label = 'a space'; Account = 'AZL N1' }
        @{ Label = 'a dot'; Account = 'AZL.N1' }
        @{ Label = 'a single quote'; Account = "AZL'N1" }
        @{ Label = 'a semicolon'; Account = 'AZL;N1' }
        @{ Label = 'a hyphen first'; Account = '-AZL' }
        @{ Label = 'an underscore first'; Account = '_AZL' }
        @{ Label = '16 characters'; Account = ('a' * 16) }
        @{ Label = 'nothing'; Account = '' }
    )
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # Stand-ins for the two commands of the ActiveDirectory module: they only take the parameters that the script gives.
    function global:Set-ADComputer { param($Identity, $Remove, [switch]$WhatIf) }
    function global:Set-ADAccountControl { param($Identity, $TrustedToAuthForDelegation, [switch]$WhatIf) }
    $text = [System.IO.File]::ReadAllText((Join-Path $global:HVRoot 'source/guide/17-undo-per-phase.md'))
    $block = [regex]::Matches($text, '(?s)```powershell\r?\n(.*?)```') | ForEach-Object { $_.Groups[1].Value } |
        Where-Object { $_ -match '\$nameOk' } | Select-Object -First 1
    $script:Block = "$block"
    $script:NamePattern = ([regex]::Match($script:Block, '\$nameOk = ''([^'']*)''')).Groups[1].Value
    $script:AccountPattern = ([regex]::Match($script:Block, '\$\(\$e\.account\)" -notmatch ''([^'']*)''')).Groups[1].Value
    # A record as the wizard writes it: one entry for an account, with the names that Get-MoveSpns makes.
    $script:Entry = {
        param([string]$Account, [string[]]$Names, [bool]$Flag = $true)
        [ordered]@{ account = $Account; added = @($Names); flagSet = $Flag; at = '2026-12-08 10:00:00'; by = 'CORP\hvadmin'
            server = 'dc01.corp.example' }
    }
    # Runs the script block of the guide in a folder that holds the record. $Real: the guide's step 3 (the first line becomes $w = @{}).
    $script:Undo = {
        param($Entries, [bool]$Real = $false)
        $folder = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $folder
        ConvertTo-Json -InputObject @($Entries) -Depth 4 | Set-Content -LiteralPath (Join-Path $folder 'HyperV-Node.delegation-record.json')
        $code = $script:Block
        if ($Real) { $code = $code -replace '\$w = @\{ WhatIf = \$true \}', '$w = @{}' }
        Push-Location -LiteralPath $folder
        try { $warnings = @(& ([scriptblock]::Create($code)) 3>&1 | ForEach-Object { "$_" }) } finally { Pop-Location }
        return $warnings
    }
}
AfterAll {
    Remove-Item -LiteralPath Function:\Set-ADComputer, Function:\Set-ADAccountControl -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The undo script of the guide: the text it is taken from' {
    It 'chapter 17 holds the script block with its two patterns' {
        $script:Block | Should -Not -BeNullOrEmpty
        $script:NamePattern | Should -Not -BeNullOrEmpty
        $script:AccountPattern | Should -Not -BeNullOrEmpty
    }
}

Describe 'The undo script of the guide: the patterns against what the wizard writes' {
    It 'passes every name that Get-MoveSpns makes for <Short>, and so does the check of the wizard' -ForEach $script:Computers {
        $names = @(Get-MoveSpns -Short $Short -Fqdn $Fqdn)
        $names.Count | Should -Be 4
        foreach ($n in $names) {
            Test-MoveSpn $n | Should -BeTrue -Because "the wizard writes $n"
            $n -cmatch $script:NamePattern | Should -BeTrue -Because "the undo must take $n back"
        }
    }
    It 'passes the account <Short>, the name that the wizard records for a computer' -ForEach $script:Computers {
        Test-ComputerName $Short | Should -BeTrue
        $Short -match $script:AccountPattern | Should -BeTrue
    }
    It 'refuses the name with <Label>' -ForEach $script:BadNames {
        $Name -cmatch $script:NamePattern | Should -BeFalse
    }
    It 'refuses the account with <Label>' -ForEach $script:BadAccounts {
        $Account -match $script:AccountPattern | Should -BeFalse
    }
}

Describe 'The undo script of the guide, run on a record of the wizard' {
    BeforeEach {
        Mock Set-ADComputer { }
        Mock Set-ADAccountControl { }
    }
    It 'with -WhatIf: every entry gets its calls, an underscore and a name of 15 characters too, and nothing is skipped' {
        $nodes = @('AZL-N1', 'AZL_N4') | ForEach-Object { Get-MoveSpns -Short $_ -Fqdn "$($_.ToLower()).corp.example" }
        $host1 = & $script:Entry 'HV-NODE-01' $nodes
        $n4 = & $script:Entry 'AZL_N4' (Get-MoveSpns -Short 'HV-NODE-01' -Fqdn 'hv-node-01.corp.example')
        $long = & $script:Entry 'ABCDEFGHIJKLMNO' (Get-MoveSpns -Short 'HV-NODE-01' -Fqdn 'hv-node-01.corp.example') $false
        $warnings = & $script:Undo @($host1, $n4, $long)
        $warnings.Count | Should -Be 0
        Should -Invoke Set-ADComputer -Times 3 -Exactly
        Should -Invoke Set-ADComputer -Times 1 -Exactly -ParameterFilter {
            $Identity -ceq 'HV-NODE-01$' -and $Remove['msDS-AllowedToDelegateTo'].Count -eq 8 -and $WhatIf }
        Should -Invoke Set-ADComputer -Times 1 -Exactly -ParameterFilter { $Identity -ceq 'AZL_N4$' -and $Remove['msDS-AllowedToDelegateTo'].Count -eq 4 }
        Should -Invoke Set-ADComputer -Times 1 -Exactly -ParameterFilter { $Identity -ceq 'ABCDEFGHIJKLMNO$' }
        Should -Invoke Set-ADAccountControl -Times 2 -Exactly
        Should -Invoke Set-ADAccountControl -Times 0 -Exactly -ParameterFilter { $Identity -ceq 'ABCDEFGHIJKLMNO$' }
    }
    It 'one account with an underscore does not make the entry of this host skip: all its names are taken back' {
        $names = @('AZL-N1', 'AZL-N2', 'AZL-N3', 'AZL_N4') | ForEach-Object { Get-MoveSpns -Short $_ -Fqdn "$($_.ToLower()).corp.example" }
        $warnings = & $script:Undo @(& $script:Entry 'HV-NODE-01' $names)
        $warnings.Count | Should -Be 0
        Should -Invoke Set-ADComputer -Times 1 -Exactly -ParameterFilter { @($Remove['msDS-AllowedToDelegateTo']).Count -eq 16 }
        Should -Invoke Set-ADAccountControl -Times 1 -Exactly -ParameterFilter { $TrustedToAuthForDelegation -eq $false }
    }
    It 'for real (the first line changed as step 3 says): the calls come without -WhatIf' {
        $entry = & $script:Entry 'AZL_N4' (Get-MoveSpns -Short 'HV-NODE-01' -Fqdn 'hv-node-01.corp.example')
        $null = & $script:Undo @($entry) $true
        Should -Invoke Set-ADComputer -Times 1 -Exactly -ParameterFilter { $Identity -ceq 'AZL_N4$' -and -not $WhatIf }
        Should -Invoke Set-ADAccountControl -Times 1 -Exactly -ParameterFilter { $Identity -ceq 'AZL_N4$' -and -not $WhatIf }
    }
    It 'an entry that does not fit is shown as a warning and skipped, and the entries that fit still run' -ForEach @(
        @{ Label = 'a name with a quote'; Account = 'AZL-N1'; Names = @("cifs/AZL'N1") }
        @{ Label = 'another service'; Account = 'AZL-N1'; Names = @('host/AZL-N1') }
        @{ Label = 'an account of 16 characters'; Account = ('a' * 16); Names = @('cifs/HV-NODE-01') }
        @{ Label = 'an account with a dot'; Account = 'AZL.N1'; Names = @('cifs/HV-NODE-01') }) {
        $good = & $script:Entry 'AZL_N4' (Get-MoveSpns -Short 'HV-NODE-01' -Fqdn 'hv-node-01.corp.example')
        $bad = & $script:Entry $Account $Names
        $warnings = & $script:Undo @($bad, $good)
        @($warnings | Where-Object { $_ -match '^Skipped, does not fit: account ' }).Count | Should -Be 1
        Should -Invoke Set-ADComputer -Times 1 -Exactly
        Should -Invoke Set-ADComputer -Times 1 -Exactly -ParameterFilter { $Identity -ceq 'AZL_N4$' }
    }
}
