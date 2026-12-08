# The names of a move and the changes to a computer account (Cluster/Directory.ps1): which names a move needs, which
# are missing, what one change says, and how a value is written into an Active Directory search filter.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The names of a move' {
    It 'Get-MoveSpns: four names, migration service and cifs, short upper-case and full lower-case' {
        $want = @('Microsoft Virtual System Migration Service/AZL-N1', 'Microsoft Virtual System Migration Service/azl-n1.corp.example',
            'cifs/AZL-N1', 'cifs/azl-n1.corp.example')
        @(Get-MoveSpns -Short 'azl-n1' -Fqdn 'AZL-N1.Corp.Example') | Should -Be $want
    }
    It 'without a full name (or the same as the short one) only the short names' {
        @(Get-MoveSpns -Short 'N1' -Fqdn '').Count | Should -Be 2
        @(Get-MoveSpns -Short 'N1' -Fqdn 'n1').Count | Should -Be 2
    }
    It 'Get-MissingSpns compares without case' {
        $have = @('CIFS/azl-n1', 'cifs/AZL-N1.CORP.EXAMPLE')
        @(Get-MissingSpns -Have $have -Need @('cifs/AZL-N1', 'cifs/azl-n1.corp.example', 'cifs/other')) | Should -Be @('cifs/other')
        @(Get-MissingSpns -Have @() -Need @('a', 'b')).Count | Should -Be 2
        @(Get-MissingSpns -Have @('a') -Need @()).Count | Should -Be 0
    }
    It 'the flag is 0x1000000 (use any authentication protocol)' { $script:UacAnyProtocol | Should -Be 0x1000000 }
}

Describe 'New-DelegationChange' {
    BeforeEach { $script:Ad = @{ Name = 'AZL-N1'; Targets = @('cifs/x', 'cifs/y') } }

    It 'targets to add and no flag yet: the flag is set, and Widens because the account has targets but not the flag' {
        $c = New-DelegationChange -Ad $script:Ad -Add @('cifs/HV') -HasFlag $false -To 'HV-NODE-01'
        $c.Account | Should -Be 'AZL-N1'
        $c.To | Should -BeExactly 'HV-NODE-01' -Because 'the step of the change names the same computers as its plan line'
        $c.Flag | Should -BeTrue
        $c.Widens | Should -BeTrue
        $c.What | Should -Match 'gets constrained delegation to HV-NODE-01'
        $c.What | Should -Match "'Kerberos only' to 'any authentication protocol' \(also for the 2 service\(s\)"
    }
    It 'an account without targets does not widen' {
        $c = New-DelegationChange -Ad @{ Name = 'N'; Targets = @() } -Add @('cifs/HV') -HasFlag $false -To 'HV'
        $c.Widens | Should -BeFalse
        $c.Flag | Should -BeTrue
        $c.What | Should -Match "with 'any authentication protocol'"
    }
    It 'the flag already set: no flag in the change, no widening, no word about the protocol' {
        $c = New-DelegationChange -Ad $script:Ad -Add @('cifs/HV') -HasFlag $true -To 'HV'
        $c.Flag | Should -BeFalse
        $c.Widens | Should -BeFalse
        $c.What | Should -Not -Match 'authentication protocol'
    }
}

Describe 'ConvertTo-LdapValue' {
    It 'writes the characters of a search filter as their codes' {
        ConvertTo-LdapValue 'A*(B)\C' | Should -Be 'A\2a\28B\29\5cC'
        ConvertTo-LdapValue "A$([char]0)B" | Should -Be 'A\00B'
        ConvertTo-LdapValue 'HV-NODE-01' | Should -Be 'HV-NODE-01'
    }
}
