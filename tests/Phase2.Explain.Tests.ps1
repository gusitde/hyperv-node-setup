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

    It 'Get-LinkWhy for this host says what it allows in effect: any domain user, also one not signed in, full control of the nodes' {
        $why = @(Get-LinkWhy -Link $script:Link -Change $script:HostChange)
        $why[0] | Should -Be "a move is started by an administrator, but HV-NODE-01 then talks to the node in that administrator's name."
        $why[1] | Should -Be 'Active Directory allows that only towards the services on this list. A live migration needs exactly this.'
        $allows = @($why | Where-Object { $_ -like 'What it allows in effect:*' })
        $allows.Count | Should -Be 1
        $allows[0] | Should -Be 'What it allows in effect: whoever controls HV-NODE-01 (its system account) can then act on those nodes as any domain'
        ($why -join ' ') | Should -Match 'an administrator too, and also one who is not signed in\. On the file service that is full control of each'
        ($why -join ' ') | Should -Match 'Accounts marked sensitive, or in the group Protected Users, are not reached\.$'
    }
    It 'Get-LinkWhy for a node says what it allows in effect: any domain user, full control of this host' {
        $why = @(Get-LinkWhy -Link $script:Link -Change $script:NodeChange)
        $why[0] | Should -Be 'the same in the other direction: in a move from the cluster to this host, AZL-N1 talks to this host'
        $why[1] | Should -Be "in the administrator's name."
        $allows = @($why | Where-Object { $_ -like 'What it allows in effect:*' })
        $allows.Count | Should -Be 1
        $allows[0] | Should -Be 'What it allows in effect: whoever controls AZL-N1 (its system account) can then act on this host as any domain'
        ($why -join ' ') | Should -Match 'an administrator too: on the file service that is full control of this host\.$'
    }
    It 'Get-LinkWhat for this host names the nodes, the flag and the domain controller it is written on' {
        $what = @(Get-LinkWhat -Link $script:Link -Change $script:HostChange)
        $what[0] | Should -Be 'adds 12 name(s) to the list "may delegate to" of the computer account HV-NODE-01:'
        $what[1] | Should -Be 'the file service (cifs) and the migration service of AZL-N1, AZL-N2, AZL-N3, by short and by full name.'
        $what | Should -Contain 'Sets "use any authentication protocol" on HV-NODE-01.'
        $what | Should -Contain 'Nothing is removed; nothing else on the account changes.'
        $what | Should -Contain 'Written on the domain controller dc01.corp.example, as CORP\hvadmin, through ADSI (no extra module is needed).'
    }
    It 'Get-LinkWhat for this host names the nodes of its change (To), not every node of the link' {
        $change = [pscustomobject]@{ Account = 'HV-NODE-01'; Add = @('cifs/AZL-N2', 'cifs/azl-n2.corp.example'); Flag = $false; Widens = $false
            To = 'AZL-N2' }
        $what = @(Get-LinkWhat -Link $script:Link -Change $change)
        $what[0] | Should -Be 'adds 2 name(s) to the list "may delegate to" of the computer account HV-NODE-01:'
        $what[1] | Should -Be 'the file service (cifs) and the migration service of AZL-N2, by short and by full name.'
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
    It 'a few names are all listed, grouped by service, after the heading that says how they are written' {
        $lines = @(Get-LinkNameLines -Change ([pscustomobject]@{ Add = @('cifs/A', 'cifs/B') }))
        $lines | Should -Be @('The names, each written as service/computer:', '  cifs: A, B')
    }
    It 'more than twelve names: every one is listed, none is left out and no "and n more" line is written' {
        $names = 1..14 | ForEach-Object { "cifs/N$_" }
        $lines = @(Get-LinkNameLines -Change ([pscustomobject]@{ Add = $names }))
        $lines.Count | Should -Be 2
        $lines[1] | Should -Be '  cifs: N1, N2, N3, N4, N5, N6, N7, N8, N9, N10, N11, N12, N13, N14'
        ($lines -join ' ') | Should -Not -Match ' more '
    }
    It 'two services are two groups; a long group wraps under its first name and keeps every name' {
        $svc = 'Microsoft Virtual System Migration Service'
        $add = @(1..14 | ForEach-Object { "$svc/AZL-N$_" }) + @(1..2 | ForEach-Object { "cifs/AZL-N$_" })
        $lines = @(Get-LinkNameLines -Change ([pscustomobject]@{ Add = $add }))
        $lines.Count | Should -Be 4
        $lines[1] | Should -Be "  $($svc): AZL-N1, AZL-N2, AZL-N3, AZL-N4, AZL-N5, AZL-N6, AZL-N7, AZL-N8,"
        $lines[2] | Should -Be ((' ' * "  $($svc): ".Length) + 'AZL-N9, AZL-N10, AZL-N11, AZL-N12, AZL-N13, AZL-N14')
        $lines[3] | Should -Be '  cifs: AZL-N1, AZL-N2'
    }
}
