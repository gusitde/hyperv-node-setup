# Security (C4 of 2.0.1): Active Directory. The real Get-DirectoryComputer and Add-DirectoryDelegation with a stand-in searcher
# (New-DirectoryComputerSearcher is mocked and counted): a name that is no computer name is never searched, an account whose full
# name does not fit it is not found, and a write that is not one of the two services of a computer throws before the search. ASCII only.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'Helpers/Extra.Security.ps1')
    $lf = [string][char]0x0A
    $hostile = [ordered]@{
        'a line break at the end' = "AZL-N1$lf"; 'a line break inside' = "AZL${lf}N1"; 'a quote' = "AZL'N1"; 'a space' = 'AZL N1'
        'a semicolon' = 'AZL;N1'; 'a subexpression' = 'AZL$(calc)'; 'a curved quote' = (Join-SecText 'AZL' 0x2019 'N1')
        'an escape character' = (Join-SecText 'AZL' 0x1B '[2J'); 'an empty name' = ''; '64 characters' = ('a' * 64); 'a star' = 'AZL*'
        'a bracket' = 'AZL)(objectClass=*'
    }
    $names = @($hostile.GetEnumerator() | ForEach-Object { @{ Label = $_.Key; Value = $_.Value } })
    $dns = @(
        @{ Label = 'another first part'; Dns = 'azl-n2.corp.example' }
        @{ Label = 'a first part that only starts like the account'; Dns = 'azl-n10.corp.example' }
        @{ Label = 'no dot'; Dns = 'azl-n1' }, @{ Label = 'a line break at the end'; Dns = "azl-n1.corp.example$lf" }
        @{ Label = 'a quote'; Dns = "azl-n1.corp'x.example" }, @{ Label = 'a semicolon'; Dns = 'azl-n1.corp.example;calc' }
        @{ Label = 'a subexpression'; Dns = 'azl-n1.$(calc).example' }, @{ Label = 'a curved quote'; Dns = (Join-SecText 'azl-n1.corp' 0x2019 'x') }
        @{ Label = 'an escape character'; Dns = (Join-SecText 'azl-n1.corp.example' 0x1B) }, @{ Label = 'a space'; Dns = 'azl-n1.corp example' }
        @{ Label = 'two dots'; Dns = 'azl-n1..corp.example' }
        @{ Label = 'a name of 254 characters'; Dns = ('azl-n1.' + (('b' * 63) + '.') * 3 + ('c' * 55)) }
    )
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    Initialize-SecDirectoryTypes
}
AfterAll {
    foreach ($n in 'Get-DirectoryComputerReal', 'Add-DirectoryDelegationReal') { Remove-Item "function:global:$n" -ErrorAction SilentlyContinue }
    Restore-HVEnvironment
}

Describe 'Get-DirectoryComputer (the real function)' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Import-HVRealFunction -Name 'Get-DirectoryComputer'
        $global:SecSearched = 0
        $global:SecAnswer = (New-SecFound)
        Mock New-DirectoryComputerSearcher { $global:SecSearched++; New-SecSearcher -Found $global:SecAnswer }
    }

    It 'does not search for a name with <Label>' -ForEach $names {
        $r = Get-DirectoryComputerReal -Name $Value -Domain 'corp.example'
        $global:SecSearched | Should -Be 0
        $r.Found | Should -BeFalse
        $r.Error | Should -Match 'is not a computer name: it was not looked up in Active Directory$'
        $r.Error | Should -Not -Match '[\x00-\x1F\x7F-\x9F]'
        $r.Name | Should -Be ''
    }
    It 'cuts the refused name in the error at 60 characters' {
        $r = Get-DirectoryComputerReal -Name ('a' * 400)
        $r.Error | Should -Be ("'" + ('a' * 60) + "...' is not a computer name: it was not looked up in Active Directory")
    }
    It 'does not search for a full name whose first part is no computer name: <Label>' -ForEach @(
        @{ Label = 'a quote'; Name = "a'b.corp.example" }, @{ Label = 'a subexpression'; Name = 'a$(calc).corp.example' }
        @{ Label = 'an empty first part'; Name = '.corp.example' }) {
        (Get-DirectoryComputerReal -Name $Name).Found | Should -BeFalse
        $global:SecSearched | Should -Be 0
    }
    It 'searches the first part of a full name, and says nothing of the rest' {
        $r = Get-DirectoryComputerReal -Name "azl-n1.x'y.example" -Domain 'corp.example'
        $global:SecSearched | Should -Be 1
        $r.Found | Should -BeTrue
        $r.Name | Should -Be 'AZL-N1'
    }
    It 'does not find an account whose full name has <Label>, and says why' -ForEach $dns {
        $global:SecAnswer = New-SecFound -Dns $Dns
        $r = Get-DirectoryComputerReal -Name 'AZL-N1' -Domain 'corp.example'
        $r.Found | Should -BeFalse
        $r.Dns | Should -Be ''
        @($r.Targets).Count | Should -Be 0
        $r.Error | Should -Match '^the computer account AZL-N1 carries a full name in Active Directory that does not fit it'
        $r.Error | Should -Not -Match '[\x00-\x1F\x7F-\x9F]'
        $r.Error.Length | Should -BeLessThan 200
    }
    It 'finds a fitting account: its full name in lower case, its flags and targets' {
        $global:SecAnswer = New-SecFound -Dns 'AZL-N1.Corp.Example'
        $global:SecAnswer.Properties['msds-allowedtodelegateto'] = @('cifs/HV-NODE-01')
        $r = Get-DirectoryComputerReal -Name 'AZL-N1' -Domain 'corp.example'
        $r.Found | Should -BeTrue
        $r.Dns | Should -Be 'azl-n1.corp.example'
        $r.Uac | Should -Be 4096
        @($r.Targets) | Should -Be @('cifs/HV-NODE-01')
        $r.Error | Should -Be ''
    }
    It 'finds an account that has no full name in the directory' {
        $global:SecAnswer = New-SecFound -Dns ''
        (Get-DirectoryComputerReal -Name 'AZL-N1').Found | Should -BeTrue
    }
    It 'says no account when the search finds none' {
        $global:SecAnswer = $null
        $r = Get-DirectoryComputerReal -Name 'AZL-N1'
        $r.Found | Should -BeFalse
        $r.Error | Should -Be 'no computer account named AZL-N1 was found in Active Directory'
    }
    It 'reads adminCount <Label> as <Want>' -ForEach @(
        @{ Label = '1 (a protected account)'; Value = @(1); Want = 1 }, @{ Label = '0'; Value = @(0); Want = 0 }
        @{ Label = 'that is not set'; Value = $null; Want = 0 }, @{ Label = 'that is empty'; Value = @(); Want = 0 }) {
        if ($null -ne $Value) { $global:SecAnswer.Properties['admincount'] = $Value }
        $r = Get-DirectoryComputerReal -Name 'AZL-N1' -Domain 'corp.example'
        $r.Found | Should -BeTrue
        $r.AdminCount | Should -Be $Want
        $r.AdminCount | Should -BeOfType [int]
    }
    It 'does not take an account whose <Label> cannot be read: not found, with the reason' -ForEach @(
        @{ Label = 'adminCount'; Key = 'admincount' }, @{ Label = 'account flags'; Key = 'useraccountcontrol' }) {
        $global:SecAnswer.Properties[$Key] = @('not a number')
        $r = Get-DirectoryComputerReal -Name 'AZL-N1' -Domain 'corp.example'
        $r.Found | Should -BeFalse -Because 'an account that was read in part must not pass as an ordinary account'
        $r.Error | Should -Match '^Active Directory could not be read for AZL-N1: '
    }
}

Describe 'A computer whose name is longer than 15 characters (the real Get-DirectoryComputer)' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Import-HVRealFunction -Name 'Get-DirectoryComputer'
        $global:SecSearched = 0
        $global:SecAnswer = (New-SecFound)
        Mock New-DirectoryComputerSearcher { $global:SecSearched++; New-SecSearcher -Found $global:SecAnswer }
    }

    It 'finds <Short> (15 characters) under the full name <Dns>' -ForEach @(
        @{ Short = 'HV-NODE-AMSTERD'; Dns = 'hv-node-amsterdam-01.corp.example' }, @{ Short = 'hv-node-amsterd'; Dns = 'HV-NODE-AMSTERDAM-01.Corp.Example' }
        @{ Short = 'HV-NODE-AMSTERD'; Dns = 'hv-node-amsterd.corp.example' }, @{ Short = 'HV-NODE-AMSTERD'; Dns = 'hv-node-amsterda.corp.example' }
        @{ Short = 'ABCDEFGHIJKLMNO'; Dns = ('abcdefghijklmno' + ('p' * 48) + '.corp.example') }) {
        $global:SecAnswer = New-SecFound -Dns $Dns
        $r = Get-DirectoryComputerReal -Name $Short -Domain 'corp.example'
        $r.Found | Should -BeTrue
        $r.Error | Should -Be ''
        $r.Dns | Should -Be $Dns.ToLowerInvariant()
        $r.Name | Should -Be $Short.ToUpperInvariant()
    }
    It 'does not find <Short> under <Dns>: <Label>' -ForEach @(
        @{ Label = 'a short name of 14 characters is never cut'; Short = 'HV-NODE-AMSTER'; Dns = 'hv-node-amsterdam-01.corp.example' }
        @{ Label = 'a short name of 16 characters is no cut name'; Short = 'HV-NODE-AMSTERDA'; Dns = 'hv-node-amsterdam-01.corp.example' }
        @{ Label = 'the first part does not start with the short name'; Short = 'HV-NODE-AMSTERD'; Dns = 'hv-node-rotterdam-01.corp.example' }
        @{ Label = 'the first part differs in its last cut character'; Short = 'HV-NODE-AMSTERD'; Dns = 'hv-node-amsterx-01.corp.example' }
        @{ Label = 'the short name comes after another start'; Short = 'HV-NODE-AMSTERD'; Dns = 'x-hv-node-amsterd.corp.example' }
        @{ Label = 'the short name is a later part of the full name'; Short = 'HV-NODE-AMSTERD'; Dns = 'dc01.hv-node-amsterdam-01.example' }
        @{ Label = 'a first part of 64 characters'; Short = 'ABCDEFGHIJKLMNO'; Dns = ('abcdefghijklmno' + ('p' * 49) + '.corp.example') }
        @{ Label = 'a quote after the cut'; Short = 'HV-NODE-AMSTERD'; Dns = "hv-node-amsterdam'x.corp.example" }
        @{ Label = 'a dot is the end of the first part'; Short = 'HV-NODE-AMSTERD'; Dns = 'hv-node-amster.dam-01.corp.example' }
        @{ Label = 'no domain after the first part'; Short = 'HV-NODE-AMSTERD'; Dns = 'hv-node-amsterdam-01' }) {
        $global:SecAnswer = New-SecFound -Dns $Dns
        $r = Get-DirectoryComputerReal -Name $Short -Domain 'corp.example'
        $r.Found | Should -BeFalse
        $r.Dns | Should -Be ''
        $r.Error | Should -Match "^the computer account $($Short.ToUpperInvariant()) carries a full name in Active Directory that does not fit it"
    }
    It 'Test-AccountFullName: only a short name of exactly 15 characters may be the start of a longer first part' {
        Test-AccountFullName -Short 'HV-NODE-AMSTERD' -Dns 'hv-node-amsterdam-01.corp.example' | Should -BeTrue
        Test-AccountFullName -Short 'HV-NODE-AMSTER' -Dns 'hv-node-amsterdam-01.corp.example' | Should -BeFalse
        Test-AccountFullName -Short 'HV-NODE-AMSTERDA' -Dns 'hv-node-amsterdam-01.corp.example' | Should -BeFalse
        Test-AccountFullName -Short 'AZL-N1' -Dns 'azl-n10.corp.example' | Should -BeFalse
        Test-AccountFullName -Short '' -Dns 'azl-n1.corp.example' | Should -BeFalse
    }
}

Describe 'Test-AccountFullName and Test-MoveSpn' {
    BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }

    It 'a full name <Dns> does not fit the account AZL-N1' -ForEach $dns { Test-AccountFullName -Short 'AZL-N1' -Dns $Dns | Should -BeFalse }
    It 'a full name <Dns> fits the account <Short>' -ForEach @(@{ Dns = 'azl-n1.corp.example'; Short = 'AZL-N1' },
        @{ Dns = 'AZL-N1.CORP.EXAMPLE'; Short = 'azl-n1' }) { Test-AccountFullName -Short $Short -Dns $Dns | Should -BeTrue }
    It 'passes the write <Spn>' -ForEach @(@{ Spn = 'cifs/AZL-N1' }, @{ Spn = 'cifs/azl-n1.corp.example' },
        @{ Spn = 'Microsoft Virtual System Migration Service/AZL-N1' },
        @{ Spn = 'Microsoft Virtual System Migration Service/azl-n1.corp.example' }) { Test-MoveSpn $Spn | Should -BeTrue }
    It 'refuses the write <Label>' -ForEach @(
        @{ Label = 'another service'; Spn = 'host/AZL-N1' }, @{ Label = 'ldap'; Spn = 'ldap/dc01.corp.example' }
        @{ Label = 'a service in capitals'; Spn = 'CIFS/AZL-N1' }, @{ Label = 'a quote'; Spn = "cifs/a'b" }
        @{ Label = 'a space'; Spn = 'cifs/x y' }, @{ Label = 'nothing after the slash'; Spn = 'cifs/' }
        @{ Label = 'no slash'; Spn = 'cifs' }, @{ Label = 'the service alone'; Spn = 'Microsoft Virtual System Migration Service' }
        @{ Label = 'a line break at the end'; Spn = ("cifs/AZL-N1" + [char]10) }, @{ Label = 'a line break at the start'; Spn = ([char]10 + 'cifs/AZL-N1') }
        @{ Label = 'a second slash'; Spn = 'cifs/a/b' }, @{ Label = 'a port'; Spn = 'cifs/AZL-N1:445' }
        @{ Label = 'a dot at the end'; Spn = 'cifs/AZL-N1.' }, @{ Label = 'a space before the service'; Spn = ' cifs/AZL-N1' }
        @{ Label = 'a space before the slash'; Spn = 'cifs /AZL-N1' }, @{ Label = 'an empty text'; Spn = '' }
        @{ Label = 'a name of 64'; Spn = ('cifs/' + ('a' * 64)) }, @{ Label = 'a curved quote'; Spn = ('cifs/a' + [char]0x2019 + 'b') }
        @{ Label = 'an escape'; Spn = ('cifs/a' + [char]0x1B) }, @{ Label = 'a subexpression'; Spn = 'cifs/$(calc)' }
        @{ Label = 'two names'; Spn = 'cifs/a,cifs/b' }, @{ Label = 'a wildcard'; Spn = 'cifs/*' }
    ) { Test-MoveSpn $Spn | Should -BeFalse }
    It 'refuses a missing write' { Test-MoveSpn $null | Should -BeFalse }
}
