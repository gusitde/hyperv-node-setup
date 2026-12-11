# Security: the commands file for a domain administrator. Hostile accounts and names go through
# Get-DelegationCommandLines and Get-DelegationCommands directly, and through phase 2 with an account that Active Directory
# refuses (world key AdFail). The file must parse without an error and its only commands are Set-ADComputer and
# Set-ADAccountControl (the syntax tree is walked, nothing is run). ASCII only.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'Helpers/Extra.Security.ps1')
    $lf = [string][char]0x0A
    $texts = [ordered]@{
        'a closing quote and a command' = "x'; Start-Process calc; '"; 'a quote and a plus' = "x'+(Start-Process calc)+'"
        'a line break and a command' = "AZL-N3${lf}Start-Process calc #"; 'a carriage return' = (Join-SecText 'AZL' 0x0D 'Start-Process calc')
        'a curved quote 2019' = (Join-SecText 'x' 0x2019 '; Start-Process calc; ' 0x2019); 'a curved quote 2018' = (Join-SecText 'x' 0x2018 '+(calc)+' 0x2018)
        'a curved quote 201A' = (Join-SecText 'x' 0x201A ';calc;' 0x201A); 'a curved quote 201B' = (Join-SecText 'x' 0x201B ';calc;' 0x201B)
        'a subexpression' = 'x$(Start-Process calc)'; 'a here-string start' = "x@'${lf}calc${lf}'@"; 'a back tick' = 'x`'
        'an escape character' = (Join-SecText 'x' 0x1B '[2J'); 'a line separator' = (Join-SecText 'x' 0x2028 'Start-Process calc')
        'a next line control' = (Join-SecText 'x' 0x85 'Start-Process calc'); 'a block comment' = 'x<#'; 'a hash' = 'x # y'
    }
    $hostile = @($texts.GetEnumerator() | ForEach-Object { @{ Label = $_.Key; Value = $_.Value } })
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Allowed = @('SET-ADACCOUNTCONTROL', 'SET-ADCOMPUTER')
}
AfterAll { Restore-HVEnvironment }

Describe 'Get-DelegationCommandLines with hostile values' {
    BeforeEach { Reset-HV; Install-HVMocks }

    It 'a hostile account with <Label> gives two lines that parse and call nothing but the two AD commands' -ForEach $hostile {
        $change = [pscustomobject]@{ Account = $Value; Add = @('cifs/HV-NODE-01'); Flag = $true }
        $text = @(Get-DelegationCommandLines -Change $change) -join [Environment]::NewLine
        @(Get-DelegationCommandLines -Change $change).Count | Should -Be 2
        Get-SecParseErrors $text | Should -Be @()
        @(Get-SecCommandNames $text | Sort-Object -Unique) | Should -Be $script:Allowed
        @(Get-SecCommandNames $text).Count | Should -Be 2
    }
    It 'a hostile name with <Label> among the names to add gives lines that parse and call nothing else' -ForEach $hostile {
        $change = [pscustomobject]@{ Account = 'AZL-N1'; Add = @('cifs/HV-NODE-01', "cifs/$Value", 'cifs/AZL-N1'); Flag = $false }
        $lines = @(Get-DelegationCommandLines -Change $change)
        $lines.Count | Should -Be 1
        Get-SecParseErrors $lines[0] | Should -Be @()
        @(Get-SecCommandNames $lines[0]) | Should -Be @('SET-ADCOMPUTER')
    }
    It 'a hostile account in a line without a flag change: the line holds no line break and no control character' -ForEach $hostile {
        $change = [pscustomobject]@{ Account = $Value; Add = @('cifs/HV-NODE-01'); Flag = $false }
        $lines = @(Get-DelegationCommandLines -Change $change)
        $lines.Count | Should -Be 1
        $lines[0] | Should -Not -Match '[\x00-\x1F\x7F-\x9F]'
    }
    It 'a quote in an account and in a name is doubled' {
        $change = [pscustomobject]@{ Account = "A'B"; Add = @("cifs/C'D"); Flag = $true }
        $lines = @(Get-DelegationCommandLines -Change $change)
        $lines[0] | Should -Be "Set-ADComputer -Identity 'A''B`$' -Add @{ 'msDS-AllowedToDelegateTo' = 'cifs/C''D' }"
        $lines[1] | Should -Be "Set-ADAccountControl -Identity 'A''B`$' -TrustedToAuthForDelegation `$true"
    }
    It 'a curved quote in a name is doubled as well' {
        $q = [string][char]0x2019
        $change = [pscustomobject]@{ Account = 'AZL-N1'; Add = @("cifs/C${q}D"); Flag = $false }
        (Get-DelegationCommandLines -Change $change) | Should -Be "Set-ADComputer -Identity 'AZL-N1`$' -Add @{ 'msDS-AllowedToDelegateTo' = 'cifs/C${q}${q}D' }"
    }
    It 'the lines for ordinary names are exactly the lines of 2.0.0' {
        $add = @('cifs/HV-NODE-01', 'cifs/hv-node-01.corp.example', 'Microsoft Virtual System Migration Service/HV-NODE-01')
        $lines = @(Get-DelegationCommandLines -Change ([pscustomobject]@{ Account = 'AZL-N1'; Add = $add; Flag = $true }))
        $lines[0] | Should -Be ("Set-ADComputer -Identity 'AZL-N1`$' -Add @{ 'msDS-AllowedToDelegateTo' = 'cifs/HV-NODE-01', " +
            "'cifs/hv-node-01.corp.example', 'Microsoft Virtual System Migration Service/HV-NODE-01' }")
        $lines[1] | Should -Be "Set-ADAccountControl -Identity 'AZL-N1`$' -TrustedToAuthForDelegation `$true"
        @(Get-DelegationCommandLines -Change ([pscustomobject]@{ Account = 'AZL-N1'; Add = @(); Flag = $false })).Count | Should -Be 0
    }
}

Describe 'Get-DelegationCommands: the whole file' {
    BeforeEach { Reset-HV; Install-HVMocks }

    It 'a host name and a cluster name with <Label> stay in their comment lines: the file parses and has only the AD commands' -ForEach $hostile {
        $link = [pscustomobject]@{ HostName = $Value; Cluster = [pscustomobject]@{ Name = $Value } }
        $change = [pscustomobject]@{ Account = 'AZL-N1'; Add = @('cifs/HV-NODE-01'); Flag = $true }
        $file = @(Get-DelegationCommands -Link $link -Changes @($change)) -join "`n"
        Get-SecParseErrors $file | Should -Be @()
        @(Get-SecCommandNames $file | Sort-Object -Unique) | Should -Be $script:Allowed
        @(Get-SecCommandNames $file).Count | Should -Be 2
    }
    It 'the file for ordinary names: the lines of 2.0.0, the three lines of the run that wrote it, and one new line of advice' {
        $link = [pscustomobject]@{ HostName = 'HV-NODE-01'; Cluster = [pscustomobject]@{ Name = 'AZL-OLD' } }
        $change = [pscustomobject]@{ Account = 'AZL-N1'; Add = @('cifs/HV-NODE-01'); Flag = $true }
        $lines = @(Get-DelegationCommands -Link $link -Changes @($change))
        $lines[0] | Should -Be '# Constrained delegation for Hyper-V live migration between HV-NODE-01 and the cluster AZL-OLD, both ways.'
        $lines[1] | Should -Match '^# Saved \d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d on HV-NODE-01 by phase 2, for the cluster AZL-OLD\.$'
        $lines[2] | Should -Be '# The nodes that confirmed themselves in that run as nodes of AZL-OLD: none.'
        $lines[3] | Should -Match '^# These commands hold for that run only: '
        $lines[4] | Should -Match '^# Run in PowerShell with the ActiveDirectory module'
        $lines[5] | Should -Be '# Read every line first: each one names the computer account it changes and the names it adds.'
        $lines[6] | Should -Be ''
        $lines[7] | Should -Be "Set-ADComputer -Identity 'AZL-N1`$' -Add @{ 'msDS-AllowedToDelegateTo' = 'cifs/HV-NODE-01' }"
        $lines[-2] | Should -Be '# Then, on HV-NODE-01: start Setup-HyperVNode.ps1 and choose phase 2 again.'
        $lines.Count | Should -Be 12
    }
    It 'a control character in a name never reaches a comment line as such' {
        $name = Join-SecText 'AZL' 0x1B '[2J' 0x07 0x9B
        $link = [pscustomobject]@{ HostName = $name; Cluster = [pscustomobject]@{ Name = $name } }
        $lines = @(Get-DelegationCommands -Link $link -Changes @())
        @($lines | Where-Object { $_ -match '[\x00-\x1F\x7F-\x9F]' }).Count | Should -Be 0
        $lines[0] | Should -Match 'between AZL\?\[2J\?\? and the cluster AZL\?\[2J\?\?, both ways\.$'
    }
}
