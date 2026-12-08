# Phase 2 and nodes that could not be asked, over whole runs: every node left out, the next run after a node is up again (it writes
# the rest), a node that the cluster shows as Paused or Down and that answers and confirms (it is written), a node that could not be
# asked and has all it needs (it is not left out), Active Directory refusing while a node is left out (the commands file never names
# that node), and a session that cannot ask. Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 2: no node could be asked' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        foreach ($n in 'AZL-N1', 'AZL-N2', 'AZL-N3') { Set-HVNodeUnasked -W $global:HVWorld -Node $n -Kind 'Port' }
    }

    It 'exit 1, nothing is written to any account, nothing is recorded, no commands file, no ticket is refreshed, and nothing is asked' {
        Invoke-HVLinkRun | Should -Be 1
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        @(Get-HVRecord).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt') | Should -BeFalse
        Get-HVCallCount 'Read-Answer' | Should -Be 0 -Because 'there is no change to go through, and a step that is left out is not asked'
        foreach ($a in 'HV-NODE-01', 'AZL-N1', 'AZL-N2', 'AZL-N3') {
            @($global:HVWorld.AD[$a].Targets).Count | Should -Be 0 -Because $a
            [int64]$global:HVWorld.AD[$a].Uac | Should -Be 4096 -Because "$a keeps its setting: this host gets none while no node confirmed"
        }
    }
    It 'the dry run has a WARN line per node, no TODO line, no line that the accounts are set, and no tickets line' {
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^WARN 2\.4[abc] Account AZL-N[123]: AZL-N[123] could not be asked whether it is a node of AZL-OLD ').Count | Should -Be 3
        (Get-HVLineMatch '^TODO ').Count | Should -Be 0
        (Get-HVLineMatch '^OK 2\.3 and 2\.4 Accounts').Count | Should -Be 0
        (Get-HVLineMatch '^INFO 2\.6 Verify: ').Count | Should -Be 1
    }
    It 'the step of this host is not DONE: it says that nothing is written for the nodes that could not be asked' {
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVConsoleMatch '^  STEP 1/5  2\.3  Account HV-NODE-01$').Count | Should -Be 1
        $what = '^      What: nothing in this run: the wizard writes to HV-NODE-01 only for a node that has said itself that it is a node of$'
        (Get-HVConsoleMatch $what).Count | Should -Be 1
        (Get-HVConsoleMatch '^            AZL-OLD\. Could not be asked: AZL-N1, AZL-N2, AZL-N3\.$').Count | Should -Be 1
        $info = 'INFO 2.3 Account HV-NODE-01: not done, nothing is written to it for a node that could not be asked (AZL-N1, AZL-N2, AZL-N3); ' +
            'choose phase 2 again when they answer. Nothing was changed by this step.'
        @($global:HVLines | Where-Object { $_ -ceq $info }).Count | Should -Be 1
        (Get-HVConsoleMatch '^  2\.(3|4a|4b|4c) +Account \S+ +SKIP ').Count | Should -Be 4
        (Get-HVConsoleMatch '^  2\.3 +Account HV-NODE-01 +DONE').Count | Should -Be 0
        (Get-HVConsoleMatch '^  2\.5 +Tickets +DONE ').Count | Should -Be 1
        (Get-HVConsoleMatch '^  2\.6 +Verify +OK ').Count | Should -Be 1
    }
    It 'the proof says 0 of 3, and the last line names the three nodes' {
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVConsoleMatch '(?m)^HV-NODE-01 +0 of 12 name\(s\) +NO\s*$').Count | Should -Be 1
        $proof = 'OK checked: constrained delegation is set both ways for 0 of 3 node(s); left out: AZL-N1, AZL-N2, AZL-N3 ' +
            '(a node that could not be asked gets nothing written)'
        @($global:HVLines | Where-Object { $_ -ceq $proof }).Count | Should -Be 1
        $last = 'WARN Phase 2 is not complete for AZL-N1, AZL-N2, AZL-N3: a node that could not be asked whether it belongs to AZL-OLD ' +
            'gets nothing written. Choose phase 2 again when they answer.'
        $global:HVLines[-1] | Should -BeExactly $last
    }
    It 'only the setting of this host is missing: it is not written while no node confirmed, exit 1' {
        Set-HVLinkDone -W $global:HVWorld
        $global:HVWorld.AD['HV-NODE-01'].Uac = [int64]4096
        Invoke-HVLinkRun | Should -Be 1
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        [int64]$global:HVWorld.AD['HV-NODE-01'].Uac | Should -Be 4096
        (Get-HVConsoleMatch '(?m)^HV-NODE-01 +12 of 12 name\(s\) +NO\s*$').Count | Should -Be 1
        (Get-HVLineMatch '^WARN Phase 2 is not complete for AZL-N1, AZL-N2, AZL-N3: ').Count | Should -Be 1
    }
    It 'in a session that cannot ask: the same lines, exit 1, nothing changed' {
        Set-HVCanAsk $false
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^WARN 2\.4[abc] Account AZL-N[123]: ').Count | Should -Be 3
        (Get-HVLineMatch '^WARN Phase 2 is not complete for AZL-N1, AZL-N2, AZL-N3: ').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}

Describe 'Phase 2: the next run after the node is up writes the rest' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Port'
        $script:First = Invoke-HVLinkRun
    }

    It 'the node answers now: its names go onto this host, its account is written, exit 0, and the record holds both runs' {
        $script:First | Should -Be 1
        $global:HVWorld.Ports.Remove('azl-n2.corp.example:5985')
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVAdCalls) | Should -Be @('HV-NODE-01 +4 flag=False', 'AZL-N2 +4 flag=True')
        @($global:HVWorld.AD['HV-NODE-01'].Targets).Count | Should -Be 12
        @($global:HVWorld.AD['AZL-N2'].Targets).Count | Should -Be 4
        $todo = 'TODO 2.3 Account HV-NODE-01: gets constrained delegation to AZL-N2 (cifs and Microsoft Virtual System Migration Service)'
        @($global:HVLines | Where-Object { $_ -ceq $todo }).Count | Should -Be 1
        # The step that is asked says what the dry run said: the names of AZL-N2 only, not of every node.
        (Get-HVConsoleMatch '^      What: adds 4 name\(s\) to the list "may delegate to" of the computer account HV-NODE-01:$').Count | Should -Be 1
        (Get-HVConsoleMatch '^            the file service \(cifs\) and the migration service of AZL-N2, by short and by full name\.$').Count | Should -Be 1
        (Get-HVConsoleMatch 'migration service of AZL-N1').Count | Should -Be 0
        (Get-HVConsoleMatch '^  2\.(4a|4c) +.* DONE ').Count | Should -Be 2
        (Get-HVLineMatch '^OK checked: constrained delegation is set both ways for all 3 node\(s\)$').Count | Should -Be 1
        (Get-HVLineMatch '^OK Phase 2 is complete: this host and the cluster can move VMs to each other\. No cluster node was changed\.$').Count |
            Should -Be 1
        @(Get-HVRecord | ForEach-Object account) | Should -Be @('HV-NODE-01', 'AZL-N1', 'AZL-N3', 'HV-NODE-01', 'AZL-N2')
        @(Get-HVRecord | ForEach-Object { @($_.added).Count }) | Should -Be @(8, 4, 4, 4, 4)
    }
    It 'the node still does not answer: nothing more is written, no question, the steps of this host and of the node are SKIP, exit 1' {
        Invoke-HVLinkRun | Should -Be 1
        @($global:HVAdCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 0 -Because 'the run that writes the rest refreshes the tickets'
        (Get-HVLineMatch '^TODO ').Count | Should -Be 0
        (Get-HVConsoleMatch '^  2\.3 +Account HV-NODE-01 +SKIP ').Count | Should -Be 1
        (Get-HVConsoleMatch '^  2\.4b +Account AZL-N2 +SKIP ').Count | Should -Be 1
        (Get-HVConsoleMatch '^  2\.(4a|4c) +.* DONE ').Count | Should -Be 2
        $info = 'INFO 2.3 Account HV-NODE-01: not done, nothing is written to it for a node that could not be asked (AZL-N2); ' +
            'choose phase 2 again when it answers. Nothing was changed by this step.'
        @($global:HVLines | Where-Object { $_ -ceq $info }).Count | Should -Be 1
        (Get-HVLineMatch '^WARN Phase 2 is not complete for AZL-N2: ').Count | Should -Be 1
        @(Get-HVRecord).Count | Should -Be 3
    }
}

Describe 'Phase 2: a node that is not Up for the cluster, and a node that needs nothing' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
    }

    It 'a Paused node that answers and confirms is written like the others: four accounts, exit 0' {
        Add-HVCluster -W $global:HVWorld -States @('0', '2', '0')
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVAdCalls) | Should -Be @('HV-NODE-01 +12 flag=True', 'AZL-N1 +4 flag=True', 'AZL-N2 +4 flag=True', 'AZL-N3 +4 flag=True')
        (Get-HVLineMatch '^WARN 2\.2 Nodes: AZL-N2 is Paused: it can be linked in Active Directory, but it could not be checked$').Count | Should -Be 1
        (Get-HVLineMatch 'could not be asked').Count | Should -Be 0
        (Get-HVLineMatch '^OK checked: constrained delegation is set both ways for all 3 node\(s\)$').Count | Should -Be 1
    }
    It 'a node that the cluster shows as Down, but that answers and confirms, is written too' {
        Add-HVCluster -W $global:HVWorld -States @('0', '1', '0')
        $global:HVWorld.Ports.Remove('azl-n2.corp.example:5985')
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 4
        (Get-HVLineMatch '^WARN 2\.2 Nodes: AZL-N2 is Down: it can be linked in Active Directory, but it could not be checked$').Count | Should -Be 1
    }
    It 'a node that could not be asked and has all it needs is not left out: nothing to write, exit 0, no line about it' {
        Set-HVLinkDone -W $global:HVWorld
        Save-PhaseResult -Phase 2 -Code 0
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Port'
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        (Get-HVLineMatch '^OK 2\.3 and 2\.4 Accounts: constrained delegation is set both ways \(any authentication protocol\)$').Count | Should -Be 1
        (Get-HVLineMatch 'could not be asked|not complete').Count | Should -Be 0
        (Get-HVLineMatch '^OK checked: constrained delegation is set both ways for all 3 node\(s\)$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  2\.(3|4a|4b|4c) +.* DONE ').Count | Should -Be 4
    }
}

Describe 'Phase 2: a node left out, and Active Directory refuses or nobody can answer' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Refused'
    }

    It 'the commands file for a domain administrator holds the open changes of the confirmed nodes, and no line names the node left out' {
        $global:HVWorld.AdFail = '*'
        Invoke-HVLinkRun | Should -Be 3
        $file = Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt'
        $c = @(Get-Content -LiteralPath $file)
        $changed = @($c | Where-Object { $_ -like 'Set-ADComputer -Identity *' } | ForEach-Object { ($_ -split "'")[1] })
        $changed | Should -Be @('HV-NODE-01$', 'AZL-N1$', 'AZL-N3$')
        @($c | Where-Object { $_ -match '(?i)azl-n2' }).Count | Should -Be 0
        (Get-HVNodeTrace -Node 'AZL-N2').Commands | Should -Be 0
        $named = 'a node that is named is found: the two lines of its account, and its names for this host'
        (Get-HVNodeTrace -Node 'AZL-N1').Commands | Should -Be 3 -Because $named
        @(Get-HVRecord).Count | Should -Be 0
    }
    It 'a session that cannot ask shows the dry run with the WARN line and ends with exit 0: nothing changed' {
        Set-HVCanAsk $false
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch '^WARN 2\.4b Account AZL-N2: AZL-N2 could not be asked whether it is a node of AZL-OLD ').Count | Should -Be 1
        (Get-HVLineMatch '^INFO DRY RUN: nothing was changed\.').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        @(Get-HVRecord).Count | Should -Be 0
    }
}
