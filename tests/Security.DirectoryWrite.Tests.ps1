# Security (C4 of 2.0.1): the last gate before a write to Active Directory. The real Add-DirectoryDelegation throws before the
# searcher is asked when an account is no computer name or when one of the names to write is not one of the two services of a
# computer; a fitting write goes through. ASCII only.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'Helpers/Extra.Security.ps1')
    $lf = [string][char]0x0A
    $spns = @(
        @{ Label = 'another service'; Spn = 'host/AZL-N1' }, @{ Label = 'a quote'; Spn = "cifs/a'b" }, @{ Label = 'a space'; Spn = 'cifs/x y' }
        @{ Label = 'nothing after the slash'; Spn = 'cifs/' }, @{ Label = 'no slash'; Spn = 'cifs' }
        @{ Label = 'a line break at the end'; Spn = "cifs/AZL-N1$lf" }, @{ Label = 'a line break inside'; Spn = "cifs/AZL${lf}N1" }
        @{ Label = 'a subexpression'; Spn = 'cifs/$(calc)' }, @{ Label = 'a curved quote'; Spn = (Join-SecText 'cifs/a' 0x2019 'b') }
        @{ Label = 'an escape'; Spn = (Join-SecText 'cifs/a' 0x1B) }, @{ Label = 'a name of 64'; Spn = ('cifs/' + ('a' * 64)) }
        @{ Label = 'a service in capitals'; Spn = 'CIFS/AZL-N1' }, @{ Label = 'a second service name'; Spn = 'cifs/AZL-N1/x' }
    )
    $accounts = @(
        @{ Label = 'a line break at the end'; Name = "AZL-N1$lf" }, @{ Label = 'a quote'; Name = "AZL'N1" }, @{ Label = 'a space'; Name = 'AZL N1' }
        @{ Label = 'a semicolon'; Name = 'AZL;N1' }, @{ Label = 'a subexpression'; Name = 'AZL$(calc)' }
        @{ Label = 'a curved quote'; Name = (Join-SecText 'AZL' 0x2019 'N1') }, @{ Label = 'an escape'; Name = (Join-SecText 'AZL' 0x1B) }
        @{ Label = 'an empty name'; Name = '' }, @{ Label = '64 characters'; Name = ('a' * 64) }, @{ Label = 'a filter'; Name = 'AZL)(cn=*' }
    )
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    Initialize-SecDirectoryTypes
}
AfterAll {
    Remove-Item 'function:global:Add-DirectoryDelegationReal' -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Add-DirectoryDelegation (the real function)' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Import-HVRealFunction -Name 'Add-DirectoryDelegation'
        $global:SecSearched = 0
        $global:SecEntry = New-Object SecDirEntry
        $global:SecEntry.Properties['userAccountControl'].Value = 4096
        $global:SecAnswer = (New-SecFound -Entry $global:SecEntry)
        Mock New-DirectoryComputerSearcher { $global:SecSearched++; New-SecSearcher -Found $global:SecAnswer }
        $script:Why = 'what was to be written is not the file service or the migration service of a computer: nothing was written'
    }

    It 'throws before the search for the write <Label>' -ForEach $spns {
        { Add-DirectoryDelegationReal -Name 'AZL-N1' -Domain 'corp.example' -Spns @('cifs/HV-NODE-01', $Spn) -Flag $true } | Should -Throw "*$script:Why*"
        $global:SecSearched | Should -Be 0
        $global:SecEntry.Commits | Should -Be 0
    }
    It 'throws before the search when the only write is <Label>' -ForEach $spns {
        { Add-DirectoryDelegationReal -Name 'AZL-N1' -Spns @($Spn) -Flag $false } | Should -Throw "*$script:Why*"
        $global:SecSearched | Should -Be 0
    }
    It 'throws before the search for an account with <Label>' -ForEach $accounts {
        { Add-DirectoryDelegationReal -Name $Name -Spns @('cifs/HV-NODE-01') -Flag $true } | Should -Throw "*$script:Why*"
        $global:SecSearched | Should -Be 0
        $global:SecEntry.Commits | Should -Be 0
    }
    It 'throws before the search for an account whose first part before a dot is no computer name' {
        { Add-DirectoryDelegationReal -Name "a'b.corp.example" -Spns @('cifs/HV-NODE-01') -Flag $true } | Should -Throw "*$script:Why*"
        $global:SecSearched | Should -Be 0
    }
    It 'writes the two services of a computer, by short and by full name, and sets the flag' {
        $spns = @(Get-MoveSpns -Short 'HV-NODE-01' -Fqdn 'hv-node-01.corp.example')
        $r = Add-DirectoryDelegationReal -Name 'AZL-N1' -Domain 'corp.example' -Spns $spns -Flag $true
        $global:SecSearched | Should -Be 1
        @($r.Added).Count | Should -Be 4
        $r.FlagSet | Should -BeTrue
        $global:SecEntry.Commits | Should -Be 1
        @($global:SecEntry.Properties['msDS-AllowedToDelegateTo']) | Should -Contain 'cifs/HV-NODE-01'
        (([int]$global:SecEntry.Properties['userAccountControl'].Value) -band 0x1000000) | Should -Not -Be 0
    }
    It 'writes a name that is not there yet and keeps one that is' {
        $null = $global:SecEntry.Properties['msDS-AllowedToDelegateTo'].Add('CIFS/hv-node-01')
        $r = Add-DirectoryDelegationReal -Name 'AZL-N1' -Spns @('cifs/HV-NODE-01', 'cifs/hv-node-01.corp.example') -Flag $false
        @($r.Added) | Should -Be @('cifs/hv-node-01.corp.example')
    }
    It 'does not look at a full name after the first dot of the account name: the short name is searched' {
        $r = Add-DirectoryDelegationReal -Name 'azl-n1.corp.example' -Spns @('cifs/HV-NODE-01') -Flag $false
        $global:SecSearched | Should -Be 1
        @($r.Added).Count | Should -Be 1
    }
}
