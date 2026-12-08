# Phase 2, the words of an account step: what the change does (Get-LinkWhat), why it is needed and what it allows
# (Get-LinkWhy), and the list of the names (Get-LinkNameLines).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The words of an account step' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Link = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true
        $script:HostChange = $script:Link.Changes[0]
        $script:NodeChange = $script:Link.Changes[1]
    }

    It 'Get-LinkWhy for this host says what it allows: the system account may act for any domain user, towards two services on those nodes' {
        $why = @(Get-LinkWhy -Link $script:Link -Change $script:HostChange)
        $why[0] | Should -Be "a move is started by an administrator, but HV-NODE-01 then talks to the node in that administrator's name."
        $allows = @($why | Where-Object { $_ -like 'What it allows:*' })
        $allows.Count | Should -Be 1
        $allows[0] | Should -Be 'What it allows: the system account of HV-NODE-01 may then act for any domain user that is not marked sensitive, also one'
        ($why -join ' ') | Should -Match 'who is not signed in, towards these two services on those nodes, and towards nothing else\. '
        ($why -join ' ') | Should -Match 'A live migration needs exactly this\.$'
    }
    It 'Get-LinkWhy for a node says what it allows: towards two services on this host' {
        $why = @(Get-LinkWhy -Link $script:Link -Change $script:NodeChange)
        $why[0] | Should -Be 'the same in the other direction: in a move from the cluster to this host, AZL-N1 talks to this host'
        $allows = @($why | Where-Object { $_ -like 'What it allows:*' })
        $allows.Count | Should -Be 1
        $allows[0] | Should -Be 'What it allows: the system account of AZL-N1 may then act for any domain user that is not marked sensitive towards'
        ($why -join ' ') | Should -Match 'these two services on this host, and towards nothing else\.$'
    }
    It 'Get-LinkWhat for this host names the nodes, the flag and the domain controller it is written on' {
        $what = @(Get-LinkWhat -Link $script:Link -Change $script:HostChange)
        $what[0] | Should -Be 'adds 12 name(s) to the list "may delegate to" of the computer account HV-NODE-01:'
        $what[1] | Should -Be 'the file service (cifs) and the migration service of AZL-N1, AZL-N2, AZL-N3, by short and by full name.'
        $what | Should -Contain 'Sets "use any authentication protocol" on HV-NODE-01.'
        $what | Should -Contain 'Nothing is removed; nothing else on the account changes.'
        $what | Should -Contain 'Written on the domain controller dc01.corp.example, as CORP\hvadmin, through ADSI (no extra module is needed).'
    }
    It 'Get-LinkWhat for a node names this host as the other side' {
        $what = @(Get-LinkWhat -Link $script:Link -Change $script:NodeChange)
        $what[0] | Should -Be 'adds 4 name(s) to the list "may delegate to" of the computer account AZL-N1:'
        $what[1] | Should -Be 'the file service (cifs) and the migration service of HV-NODE-01, by short and by full name.'
    }
    It 'without a named domain controller the change is written "on Active Directory"; a flag-only change has no names' {
        $script:Link.Server = ''
        $flagOnly = [pscustomobject]@{ Account = 'AZL-N2'; Add = @(); Flag = $true; What = ''; Widens = $true }
        $what = @(Get-LinkWhat -Link $script:Link -Change $flagOnly)
        $what | Should -Contain 'Written on Active Directory, as CORP\hvadmin, through ADSI (no extra module is needed).'
        $what | Should -Contain 'That account is trusted for other services today as "Kerberos only": the setting then holds for those too.'
        ($what -join ' ') | Should -Not -Match 'adds \d+ name'
        $what | Should -Not -Contain 'The names:'
    }
    It 'a change without the flag says nothing about the protocol' {
        $change = [pscustomobject]@{ Account = 'AZL-N2'; Add = @('cifs/HV-NODE-01'); Flag = $false; What = ''; Widens = $false }
        ($(Get-LinkWhat -Link $script:Link -Change $change) -join ' ') | Should -Not -Match 'authentication protocol'
    }
}

Describe 'Get-LinkNameLines' {
    It 'no names: no lines' {
        @(Get-LinkNameLines -Change ([pscustomobject]@{ Add = @() })).Count | Should -Be 0
    }
    It 'twelve names or fewer are all listed, indented, after "The names:"' {
        $lines = @(Get-LinkNameLines -Change ([pscustomobject]@{ Add = @('cifs/A', 'cifs/B') }))
        $lines | Should -Be @('The names:', '  cifs/A', '  cifs/B')
    }
    It 'more than twelve: twelve are listed and the rest is counted' {
        $names = 1..14 | ForEach-Object { "cifs/N$_" }
        $lines = @(Get-LinkNameLines -Change ([pscustomobject]@{ Add = $names }))
        $lines.Count | Should -Be 14
        $lines[12] | Should -Be '  cifs/N12'
        $lines[13] | Should -Be '  and 2 more of the same two services (all are in the log)'
    }
}
