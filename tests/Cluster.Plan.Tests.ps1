# What the nodes of a link still need on their own side (Cluster/NodeNeeds.ps1): the one list of needs, each with a level,
# a short text and a long sentence, and the commands for a domain administrator (Cluster/Commands.ps1).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-ClusterNeeds: one need per node-side gap, each with a level' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $facts = { param($mig, $auth, $vers, $sw) @{ Known = $true; Error = ''; MigEnabled = $mig; Auth = $auth; Versions = $vers; Switches = $sw } }
        $nodes = @(
            [pscustomobject]@{ Name = 'N-DOWN'; State = 'Down'; Port6600 = $false; Port445 = $false; Facts = @{ Known = $false; Error = 'not read' } },
            [pscustomobject]@{ Name = 'N-PORTS'; State = 'Up'; Port6600 = $false; Port445 = $false; Facts = (& $facts $true 'Kerberos' @('12.0') @('SW-X')) },
            [pscustomobject]@{ Name = 'N-UNK'; State = 'Up'; Port6600 = $true; Port445 = $true; Facts = @{ Known = $false; Error = 'Access is denied' } },
            [pscustomobject]@{ Name = 'N-BAD'; State = 'Up'; Port6600 = $true; Port445 = $true; Facts = (& $facts $false 'CredSSP' @('10.0') @('Other')) },
            [pscustomobject]@{ Name = 'N-OK'; State = 'Up'; Port6600 = $true; Port445 = $true; Facts = (& $facts $true 'Kerberos' @('12.0') @('SW-X')) })
        $script:Link = @{ Nodes = $nodes }
        $script:Cfg = New-HVCfg -Extra @{ TargetVersion = '12.0'; SwitchName = 'SW-X' }
    }

    It 'names each gap once, in the order of the nodes' {
        $w = @((Get-ClusterNeeds -Cfg $script:Cfg -Link $script:Link) | ForEach-Object { $_.Long })
        $w.Count | Should -Be 8
        $w[0] | Should -Be 'N-DOWN is Down: it can be linked in Active Directory, but it could not be checked'
        $w[3] | Should -Be 'N-UNK could not be read (Access is denied): its live-migration settings are not checked'
        $w[4] | Should -Be "live migration is off on N-BAD: it does not send its VMs until the cluster's administrator turns it on"
        $w[6] | Should -Be 'N-BAD does not run VMs of configuration version 12.0 (it runs 10.0)'
        @($w | Where-Object { $_ -match 'N-OK' }).Count | Should -Be 0
    }
    It 'a node that is not up and is left out is not said to be linkable: its account line of the dry run says why nothing is written' {
        $script:Link.Nodes[0] | Add-Member -NotePropertyName LeftOut -NotePropertyValue $true
        $w = @((Get-ClusterNeeds -Cfg $script:Cfg -Link $script:Link) | ForEach-Object { $_.Long })
        $w.Count | Should -Be 8
        $w[0] | Should -Be 'N-DOWN is Down: it could not be checked'
        @(Get-ClusterNeeds -Cfg $script:Cfg -Link $script:Link)[0].Short | Should -Be 'Down: not checked'
    }
    It 'live migration switched off is the one need of level FAIL; every other need is a WARN' {
        $n = @(Get-ClusterNeeds -Cfg $script:Cfg -Link $script:Link)
        @($n | Where-Object { $_.Level -eq 'FAIL' }).Count | Should -Be 1
        @($n | Where-Object { $_.Level -eq 'FAIL' })[0].Short | Should -Be 'live migration is off there'
        @($n | Where-Object { $_.Level -eq 'WARN' }).Count | Should -Be 7
    }
    It 'each need has the three parts, Level, Short and Long, and the short text is shorter than the sentence' {
        foreach ($need in @(Get-ClusterNeeds -Cfg $script:Cfg -Link $script:Link)) {
            $need.Level | Should -BeIn @('WARN', 'FAIL')
            $need.Short | Should -Not -BeNullOrEmpty
            $need.Long.Length | Should -BeGreaterThan $need.Short.Length -Because $need.Short
        }
    }
    It 'a port that does not answer says what it matters for: a move back to the cluster, not one to this host' {
        $w = @((Get-ClusterNeeds -Cfg $script:Cfg -Link $script:Link) | ForEach-Object { $_.Long })
        $w[1] | Should -Match '^N-PORTS does not answer on TCP 6600 from this host: a move from this host back to the cluster would not connect'
        $w[1] | Should -Match '\(a move from the cluster to this host does not need it\)\. On Azure Local the cluster takes live migrations'
        $w[1] | Should -Match 'on its own networks only'
        $w[1] | Should -Match '\(Network ATC decides which\)$'
        $w[2] | Should -Match '^N-PORTS does not answer on TCP 445 \(SMB\) from this host: a move from this host back to the cluster would not connect'
    }
    It 'another sign-in and a missing switch say who changes it and what Hyper-V does' {
        $w = @((Get-ClusterNeeds -Cfg $script:Cfg -Link $script:Link) | ForEach-Object { $_.Long })
        $w[5] | Should -Match '^N-BAD signs in to live migration with CredSSP: a move from it works only when started while signed in on N-BAD itself;'
        $w[5] | Should -Match "for a move started from elsewhere the cluster's administrator sets Kerberos there$"
        $w[7] | Should -Match "^N-BAD has no virtual switch named 'SW-X' \(it has: Other\): Hyper-V refuses a move to it until a switch of that name is there,"
    }
}

Describe 'The commands for a domain administrator' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Link = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true
    }

    It 'Get-DelegationCommands: Set-ADComputer per account with names, Set-ADAccountControl for the flag, the way back at the end' {
        $c = @(Get-DelegationCommands -Link $script:Link -Changes $script:Link.Changes)
        $c[0] | Should -Match '^# Constrained delegation for Hyper-V live migration between HV-NODE-01 and the cluster AZL-OLD, both ways\.'
        $n1 = "Set-ADComputer -Identity 'AZL-N1`$' -Add @{ 'msDS-AllowedToDelegateTo' = 'Microsoft Virtual System Migration Service/HV-NODE-01', *"
        @($c | Where-Object { $_ -like $n1 }).Count | Should -Be 1
        @($c | Where-Object { $_ -like "Set-ADAccountControl -Identity '*`$' -TrustedToAuthForDelegation `$true" }).Count | Should -Be 4
        $c[-2] | Should -Be '# Then, on HV-NODE-01: start Setup-HyperVNode.ps1 and choose phase 2 again.'
        $c[-1] | Should -Match '^# It reads every account back, refreshes the Kerberos tickets of that host and checks each node\.$'
    }
    It 'only the changes that are given are in the file' {
        $open = @($script:Link.Changes | Where-Object { $_.Account -in 'AZL-N2', 'AZL-N3' })
        $c = @(Get-DelegationCommands -Link $script:Link -Changes $open)
        @($c | Where-Object { $_ -like "Set-ADComputer -Identity 'AZL-N2`$'*" }).Count | Should -Be 1
        @($c | Where-Object { $_ -like "Set-ADComputer -Identity 'AZL-N3`$'*" }).Count | Should -Be 1
        @($c | Where-Object { $_ -like '*HV-NODE-01$*' -or $_ -like "*'AZL-N1`$'*" }).Count | Should -Be 0
        @($c | Where-Object { $_ -like 'Set-ADAccountControl*' }).Count | Should -Be 2
    }
    It 'a change with a flag only has the Set-ADAccountControl line and no names' {
        $flagOnly = [pscustomobject]@{ Account = 'AZL-N2'; Add = @(); Flag = $true; What = ''; Widens = $false }
        @(Get-DelegationCommandLines -Change $flagOnly) | Should -Be @("Set-ADAccountControl -Identity 'AZL-N2`$' -TrustedToAuthForDelegation `$true")
    }
    It 'Save-DelegationCommands writes HyperV-Node.delegation-commands.txt next to the answers file' {
        $f = Save-DelegationCommands -Link $script:Link -Changes $script:Link.Changes
        $f | Should -Be (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt')
        (Get-Content -LiteralPath $f -Raw) | Should -Match 'choose phase 2 again'
    }
}
