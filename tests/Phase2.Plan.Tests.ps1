# Phase 2, the dry run (2.1 to 2.6 listed, nothing changed): what a session that cannot ask shows, which ids the
# account steps get, when the tickets (2.5) are offered, and the notes on accounts that are trusted more widely.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 2: the dry run in a session that cannot ask' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVCanAsk $false
    }

    It 'shows the CLUSTER section and 2.1 to 2.6 as lines, changes nothing, asks nothing, exit 0 with the DRY RUN line' {
        Invoke-HVLinkRun | Should -Be 0
        Should -Invoke Write-Section -Times 1 -ParameterFilter { $Title -eq 'CLUSTER AZL-OLD' }
        (Get-HVLineMatch '^OK 2\.1 Find: AZL-OLD \(azl-old\.corp\.example\) answers; 3 node\(s\) mapped: AZL-N1, AZL-N2, AZL-N3$').Count | Should -Be 1
        (Get-HVLineMatch '^OK 2\.2 Nodes: every node is up and ready on its side$').Count | Should -Be 1
        $what = 'gets constrained delegation to AZL-N1, AZL-N2, AZL-N3 (cifs and Microsoft Virtual System Migration Service), ' +
            "with 'any authentication protocol'"
        (Get-HVLineMatch "^TODO 2\.3 Account HV-NODE-01: $([regex]::Escape($what))").Count | Should -Be 1
        foreach ($id in '2.4a Account AZL-N1', '2.4b Account AZL-N2', '2.4c Account AZL-N3') {
            (Get-HVLineMatch "^TODO $id`: gets constrained delegation to HV-NODE-01").Count | Should -Be 1
        }
        $tickets = "^TODO 2\.5 Tickets: this host's Kerberos tickets are refreshed, so the setting in Active Directory is used at once$"
        (Get-HVLineMatch $tickets).Count | Should -Be 1
        (Get-HVLineMatch '^INFO 2\.6 Verify: every account is read back from Active Directory, and every node is checked$').Count | Should -Be 1
        (Get-HVLineMatch '^INFO DRY RUN: nothing was changed\. This session cannot ask').Count | Should -Be 1
        (Get-HVLineMatch '^OK Phase 2 is complete').Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVConsoleMatch 'AZL-N1 +Up +open').Count | Should -BeGreaterThan 0
    }
    It 'live migration off on a node is a FAIL line of 2.2 (it stops a move with that node), and the phase still ends with exit 0' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Host.VirtualMachineMigrationEnabled = $false
        Invoke-HVLinkRun | Should -Be 0
        $line = "^FAIL 2\.2 Nodes: live migration is off on AZL-N1: it does not send its VMs until the cluster's administrator turns it on$"
        (Get-HVLineMatch $line).Count | Should -Be 1
        (Get-HVLineMatch '^(OK|WARN) 2\.2 Nodes').Count | Should -Be 0
    }
    It 'a need that is only worth a look is a WARN line of 2.2' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Host.VirtualMachineMigrationAuthenticationType = 'CredSSP'
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch '^WARN 2\.2 Nodes: AZL-N1 signs in to live migration with CredSSP').Count | Should -Be 1
        (Get-HVLineMatch '^FAIL 2\.2 Nodes').Count | Should -Be 0
    }
    It 'Hyper-V not running yet: phase 1 first, exit 1, no link is read' {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVCanAsk $false
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL Hyper-V is not running on this host: phase 1 first\.$').Count | Should -Be 1
        Get-HVCallCount 'Find-Cluster' | Should -Be 0
    }
    It 'a cluster error ends the phase: FAIL with the cluster, exit 1, nothing changed ' {
        $global:HVWorld.PartOfDomain = $false
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD: this host is not in a domain').Count | Should -Be 1
        (Get-HVLineMatch 'Phase 2 is complete').Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'a finished link: one OK line for the accounts, no TODO of an account' {
        Set-HVLinkDone -W $global:HVWorld
        Save-PhaseResult -Phase 2 -Code 0
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch '^OK 2\.3 and 2\.4 Accounts: constrained delegation is set both ways \(any authentication protocol\)$').Count | Should -Be 1
        (Get-HVLineMatch '^TODO ').Count | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
    }
}

Describe 'Get-LinkStepId' {
    It 'this host is 2.3, one node is 2.4, three nodes are 2.4a, 2.4b, 2.4c in the order of the node list' {
        $one = @{ HostName = 'HV-NODE-01'; Nodes = @([pscustomobject]@{ Name = 'AZL-N1' }) }
        Get-LinkStepId -Link $one -Account 'HV-NODE-01' | Should -Be '2.3'
        Get-LinkStepId -Link $one -Account 'AZL-N1' | Should -Be '2.4'
        $nodes = @('AZL-N3', 'AZL-N1', 'AZL-N2') | ForEach-Object { [pscustomobject]@{ Name = $_ } }
        $three = @{ HostName = 'HV-NODE-01'; Nodes = $nodes }
        @('AZL-N3', 'AZL-N1', 'AZL-N2' | ForEach-Object { Get-LinkStepId -Link $three -Account $_ }) | Should -Be @('2.4a', '2.4b', '2.4c')
    }
    It 'the case of the account does not matter' {
        $nodes = @('AZL-N1', 'AZL-N2') | ForEach-Object { [pscustomobject]@{ Name = $_ } }
        $link = @{ HostName = 'HV-NODE-01'; Nodes = $nodes }
        Get-LinkStepId -Link $link -Account 'azl-n2' | Should -Be '2.4b'
        Get-LinkStepId -Link $link -Account 'hv-node-01' | Should -Be '2.3'
    }
}

Describe 'Get-LinkSteps: the dry run and the steps use the same ids' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Link = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true
    }

    It 'the steps are 2.1, 2.2, 2.3, 2.4a, 2.4b, 2.4c, 2.5, 2.6 and the account steps are needed' {
        $steps = @(Get-LinkSteps -Link $script:Link)
        @($steps | ForEach-Object Id) | Should -Be @('2.1', '2.2', '2.2a', '2.3', '2.4a', '2.4b', '2.4c', '2.5', '2.6')
        @($steps | Where-Object { $_.Needed } | ForEach-Object Id) | Should -Be @('2.2a', '2.3', '2.4a', '2.4b', '2.4c', '2.5', '2.6')
        $steps[2].Name | Should -Be 'Validate the account'
        $steps[3].Name | Should -Be 'Account HV-NODE-01'
    }
    It 'with one node the account step is 2.4' {
        $global:HVWorld.Cluster.Nodes = @($global:HVWorld.Cluster.Nodes[0])
        $global:HVWorld.ClusterResult.Nodes = @($global:HVWorld.ClusterResult.Nodes[0])
        $l = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true
        @(Get-LinkSteps -Link $l | ForEach-Object Id) | Should -Be @('2.1', '2.2', '2.2a', '2.3', '2.4', '2.5', '2.6')
    }
}

Describe 'Test-LinkTicketsDue and step 2.5' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
    }

    It 'true with changes, even when phase 2 ended as done before' {
        Save-PhaseResult -Phase 2 -Code 0
        Test-LinkTicketsDue -Link @{ Changes = @([pscustomobject]@{ Account = 'AZL-N1' }) } | Should -BeTrue
    }
    It 'true when the link is complete but phase 2 never ended as done here: no note, or a note with another code' {
        Test-LinkTicketsDue -Link @{ Changes = @() } | Should -BeTrue
        Save-PhaseResult -Phase 2 -Code 1
        Test-LinkTicketsDue -Link @{ Changes = @() } | Should -BeTrue
        Save-PhaseResult -Phase 2 -Code 3
        Test-LinkTicketsDue -Link @{ Changes = @() } | Should -BeTrue
    }
    It 'false when the note says done' {
        Save-PhaseResult -Phase 2 -Code 0
        Test-LinkTicketsDue -Link @{ Changes = @() } | Should -BeFalse
    }
    It 'a link that a domain administrator completed: 2.5 is in the dry run, asked, done once; the next run does not offer it' {
        Set-HVLinkDone -W $global:HVWorld
        Set-HVCanAsk $false
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch '^TODO 2\.5 Tickets').Count | Should -Be 1
        Set-HVCanAsk $true
        Set-HVDefaultAnswer 'yes'
        $cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
        Clear-HVRun
        Get-HVExit (Invoke-Phase -Number 2 -Cfg $cfg) | Should -Be 0
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 1
        (Get-HVLineMatch '^OK this host''s Kerberos tickets are refreshed$').Count | Should -Be 1
        @($global:HVAdCalls).Count | Should -Be 0
        Clear-HVRun
        Get-HVExit (Invoke-Phase -Number 2 -Cfg $cfg) | Should -Be 0
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 0
        (Get-HVLineMatch '^TODO 2\.5').Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0 -Because 'nothing is left to ask'
    }
    It 'a no to 2.5 skips it: the phase goes on and the ticket is not purged' {
        Set-HVLinkDone -W $global:HVWorld
        Set-HVAnswers @('y', 'n')
        Invoke-HVLinkRun | Should -Be 0
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 0
        (Get-HVConsoleMatch '^  2\.5 +Tickets +SKIP').Count | Should -Be 1
    }
}

Describe 'Notes on accounts that are trusted more widely than a move needs' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVCanAsk $false
    }

    It 'Get-LinkTrustNote knows only the account trusted for any service; a domain controller flag has its own stop' {
        $unconstrained = ('AZL-N2 is trusted for delegation to ANY service already ' +
            '(unconstrained). The wizard leaves that as it is; a move does not need it: review it.')
        Get-LinkTrustNote -Account 'AZL-N2' -Uac (4096 -bor 0x80000) | Should -Be $unconstrained
        Get-LinkTrustNote -Account 'AZL-N1' -Uac (4096 -bor 0x2000) | Should -Be ''
        Get-LinkTrustNote -Account 'AZL-N3' -Uac 4096 | Should -Be ''
        Get-LinkTrustNote -Account 'AZL-N2' -Uac (0x2000 -bor 0x80000) | Should -Be $unconstrained
    }
    It 'the dry run warns of an account trusted for any service, and of no other' {
        $global:HVWorld.AD['AZL-N2'].Uac = [int64](4096 -bor 0x80000)
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch '^WARN AZL-N2 is trusted for delegation to ANY service already').Count | Should -Be 1
        (Get-HVLineMatch '^WARN AZL-N[13] ').Count | Should -Be 0
        (Get-HVLineMatch 'is a domain controller|ANY service').Count | Should -Be 1
    }
    It 'a domain controller account on this host is no WARN note any more: the link is refused with exit code 1, nothing is written' {
        $global:HVWorld.AD['HV-NODE-01'].Uac = [int64](4096 -bor 0x2000)
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD is not made: HV-NODE-01 is a domain controller\.').Count | Should -Be 1
        (Get-HVLineMatch '^WARN .*(domain controller|ANY service)').Count | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
    }
    It 'an ordinary link gets no trust note' {
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch 'domain controller|ANY service').Count | Should -Be 0
    }
    It 'the signed-in account that can never be delegated is a WARN in the dry run' {
        $global:HVDelegationBlock = 'is a member of the group Protected Users'
        Invoke-HVLinkRun | Should -Be 0
        $warn = '^WARN The account CORP\\hvadmin is a member of the group Protected Users: Active Directory never lets a server act for it\.'
        (Get-HVLineMatch $warn).Count | Should -Be 1
    }
}
