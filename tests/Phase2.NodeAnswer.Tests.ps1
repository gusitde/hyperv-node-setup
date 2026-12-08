# Phase 2 and a node that answers and does not confirm: it names another cluster, or it has no failover cluster at all. The cluster
# then named a computer that does not belong to it, and the whole link is refused: exit code 1 before the dry run, nothing more is
# looked up, nothing is written for any account, no record entry, no commands file. Fictional names only. ASCII only.

BeforeDiscovery {
    $denials = @(
        @{ Label = 'a node names another cluster'; Kind = 'Other'; Says = "it is a node of the cluster 'OTHER-CL'" }
        @{ Label = 'a node has no failover cluster'; Kind = 'None'; Says = 'it has no failover cluster' }
    )
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The node AZL-N2 answers and does not confirm, in one of the two ways.
    function script:Set-Denial {
        param([string]$Kind, [string]$Node = 'AZL-N2')
        if ($Kind -eq 'Other') { Set-HVNodeSays -W $global:HVWorld -Node $Node -Cluster 'OTHER-CL' }
        else { Set-HVNodeSays -W $global:HVWorld -Node $Node -NoCluster }
    }
    $script:Tail = ' So the cluster named a computer that does not belong to it: nothing more is read from this cluster, and nothing is written. ' +
        'Have the cluster looked at before anything else.'
}
AfterAll { Restore-HVEnvironment }

Describe 'Phase 2: a node that answers and does not confirm ends the phase before its dry run' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        $script:Files = @('HyperV-Node.delegation-record.json', 'HyperV-Node.delegation-commands.txt')
    }

    It '<Label>: exit 1, and the FAIL line names the computer, what it answered and what to do' -ForEach $denials {
        Set-Denial -Kind $Kind
        Invoke-HVLinkRun | Should -Be 1
        $line = 'FAIL The link with AZL-OLD: the cluster AZL-OLD names AZL-N2 as one of its nodes, but that computer (azl-n2.corp.example) ' +
            "says itself that $Says.$script:Tail"
        @($global:HVLines | Where-Object { $_ -ceq $line }).Count | Should -Be 1
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 1
    }
    It '<Label>: no call of Add-DirectoryDelegation, no record entry, no commands file, no ticket is refreshed' -ForEach $denials {
        Set-Denial -Kind $Kind
        Invoke-HVLinkRun | Should -Be 1
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        @(Get-HVRecord).Count | Should -Be 0
        foreach ($f in $script:Files) { Test-Path -LiteralPath (Join-Path (Get-HVFolder) $f) | Should -BeFalse -Because $f }
        foreach ($a in 'HV-NODE-01', 'AZL-N1', 'AZL-N2', 'AZL-N3') {
            @($global:HVWorld.AD[$a].Targets).Count | Should -Be 0 -Because $a
            [int64]$global:HVWorld.AD[$a].Uac | Should -Be 4096 -Because $a
        }
    }
    It '<Label>: no CLUSTER table, no dry run, no question, and the node after it is not looked up' -ForEach $denials {
        Set-Denial -Kind $Kind
        Invoke-HVLinkRun | Should -Be 1
        Should -Invoke Write-Section -Times 0 -Exactly
        (Get-HVConsoleMatch 'Dry run first').Count | Should -Be 0
        (Get-HVLineMatch '^(TODO|OK|WARN|INFO) 2\.[1-6]').Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Should -Invoke Get-DirectoryComputer -Times 0 -Exactly -ParameterFilter { $Name -eq 'AZL-N3' }
        Get-HVCallCount 'Get-DirectoryComputer' | Should -Be 4 -Because "the cluster's own account, this host, AZL-N1 and AZL-N2"
    }
    It 'the last node of three says no: the two before it were asked and confirmed, and still nothing is written for them' {
        Set-Denial -Kind 'None' -Node 'AZL-N3'
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD: the cluster AZL-OLD names AZL-N3 as one of its nodes').Count | Should -Be 1
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        @(Get-HVRecord).Count | Should -Be 0
    }
    It 'a link that is complete already is refused all the same, and nothing is refreshed' {
        Set-HVLinkDone -W $global:HVWorld
        Set-Denial -Kind 'Other'
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch "says itself that it is a node of the cluster 'OTHER-CL'\.").Count | Should -Be 1
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 0
        (Get-HVLineMatch 'Phase 2 is complete').Count | Should -Be 0
    }
    It 'a computer that is a domain controller and has no failover cluster is refused by its own answer: nothing is written' {
        $global:HVWorld.AD['AZL-N2'].Uac = [int64]532480
        Set-Denial -Kind 'None'
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch 'names AZL-N2 as one of its nodes, but that computer \(azl-n2\.corp\.example\) says itself that it has no failover cluster\.').Count |
            Should -Be 1
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
    }
    It 'in a session that cannot ask the phase ends at once with exit 1 and shows no dry run' {
        Set-HVCanAsk $false
        Set-Denial -Kind 'Other'
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD: the cluster AZL-OLD names AZL-N2').Count | Should -Be 1
        (Get-HVLineMatch 'DRY RUN').Count | Should -Be 0
    }
    It 'a cluster name that was typed is asked again as for any error of the link (three tries), and the name is not saved' {
        Set-Denial -Kind 'None'
        Set-HVDefaultAnswer ''
        Set-HVAnswers @('AZL-OLD', 'AZL-OLD', 'AZL-OLD', 'AZL-OLD')
        $read = Read-PhaseLink -Cfg (New-HVCfgAsked)
        $read.Code | Should -Be 1
        $read.Link | Should -BeNullOrEmpty
        $global:HVPrompts.Count | Should -Be 3
        (Get-HVLineMatch '^FAIL The link with AZL-OLD: the cluster AZL-OLD names AZL-N2').Count | Should -Be 3
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.answers.json') | Should -BeFalse
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
    }
}

Describe 'Phase 2: the link is read again for the proof (2.6)' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
    }

    It 'a node that says no at the second reading fails step 2.6 (exit 3), and the accounts that this run wrote before are named' {
        # The answer of AZL-N2 changes after the accounts were written: at the tickets step, just before the proof.
        Mock Invoke-TicketPurge { Add-HVCall 'Invoke-TicketPurge'; Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -NoCluster; $true }
        Invoke-HVLinkRun | Should -Be 3
        @($global:HVAdCalls).Count | Should -Be 4
        $fail = '^FAIL Step 2\.6 Verify failed: the link could not be read again \(what this run wrote before stays written: ' +
            'HV-NODE-01, AZL-N1, AZL-N2, AZL-N3\): the cluster AZL-OLD names AZL-N2 as one of its nodes, but that computer ' +
            '\(azl-n2\.corp\.example\) says itself that it has no failover cluster\.'
        (Get-HVLineMatch $fail).Count | Should -Be 1
        (Get-HVLineMatch 'Phase 2 is complete').Count | Should -Be 0
        $recorded = @(Get-HVRecord | ForEach-Object account)
        $recorded | Should -Be @('HV-NODE-01', 'AZL-N1', 'AZL-N2', 'AZL-N3') -Because 'the record is what the undo of the guide reads'
    }
    It 'Get-LinkWrittenNote: nothing without a write of this run, the accounts in their order with one' {
        Get-LinkWrittenNote -Ctx @{ Done = @() } | Should -BeExactly ''
        Get-LinkWrittenNote -Ctx @{ Done = @('HV-NODE-01', 'AZL-N1') } | Should -Be ' (what this run wrote before stays written: HV-NODE-01, AZL-N1)'
    }
    It 'a second reading that fails after a write names the accounts before the reason' {
        Mock Get-ClusterLink { @{ Error = 'the boom'; Nodes = @(); Changes = @() } }
        $ctx = @{ Cfg = (New-HVCfg); Done = @('HV-NODE-01'); After = $null }
        { Read-LinkProof -Ctx $ctx } | Should -Throw 'the link could not be read again (what this run wrote before stays written: HV-NODE-01): the boom'
    }
}
