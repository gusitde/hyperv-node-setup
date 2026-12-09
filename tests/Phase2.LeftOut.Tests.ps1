# Phase 2 and a node that could not be asked (it does not answer on TCP 5985, the cluster shows it as Down, access is refused, the
# question fails, its answer names nothing, its account has no full name, no session with Kerberos can be made to it, the cluster
# shows it as Down and it answers that it has no failover cluster): nothing is written FOR that node. The other accounts are
# written and read back, the node's step is shown and not asked, the proof and the last line name the node, and the phase ends with
# exit code 1. No call of Add-DirectoryDelegation for it, no record entry, no line of a commands file. Until: until when nothing is
# written for it (the dry run); Again: what to do before phase 2 is chosen again (its step and the last line). ASCII only.

BeforeDiscovery {
    $wait = @{ Until = 'it answers'; Again = 'choose phase 2 again when it answers' }
    $checks = 'check that azl-n2.corp.example resolves to AZL-N2 itself, that the clocks of this host and AZL-N2 agree, and that no ' +
        'account other than AZL-N2 holds the name HTTP/azl-n2.corp.example (setspn -Q HTTP/azl-n2.corp.example); then choose phase 2 again'
    $kerberos = 'it could not be asked with Kerberos, and the wizard asks no other way: WinRM cannot process the request. ' +
        'The following error with errorcode 0x80090322 occurred while using Kerberos authentication: An unknown security error occurred.'
    $notUp = @{ Kind = 'DownNo'; Why = 'the cluster shows it as Down, and it answers that it has no failover cluster'
        Until = 'the cluster shows it as Up and it confirms'
        Again = 'wait until the cluster shows AZL-N2 as Up, or no longer lists it; then choose phase 2 again' }
    $unasked = @(
        (@{ Kind = 'Port'; Why = 'it does not answer on Windows Remote Management (TCP 5985)' } + $wait)
        (@{ Kind = 'Down'; Why = 'it does not answer on Windows Remote Management (TCP 5985)' } + $wait)
        (@{ Kind = 'Refused'; Why = 'it refuses the account CORP\hvadmin, which must be an administrator there' } + $wait)
        (@{ Kind = 'TimeOut'; Why = 'the question failed: The WinRM client cannot complete the operation within the time specified.' } + $wait)
        (@{ Kind = 'Empty'; Why = 'its answer names no cluster' } + $wait)
        (@{ Kind = 'NoName'; Why = 'its computer account carries no full name in Active Directory, and a node is asked only under that name' } + $wait)
        @{ Kind = 'Kerberos'; Until = 'it can be asked with Kerberos'; Again = $checks; Why = $kerberos }
        $notUp
    )
}

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 2: one node could not be asked, the others are written' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
    }

    It '<Kind>: exit 1, and the three other accounts are written in order, this host with the names of the two confirmed nodes only' -ForEach $unasked {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind $Kind
        Invoke-HVLinkRun | Should -Be 1
        @($global:HVAdCalls) | Should -Be @('HV-NODE-01 +8 flag=True', 'AZL-N1 +4 flag=True', 'AZL-N3 +4 flag=True')
        $want = @(Get-MoveSpns -Short 'AZL-N1' -Fqdn 'azl-n1.corp.example') + @(Get-MoveSpns -Short 'AZL-N3' -Fqdn 'azl-n3.corp.example')
        @($global:HVWorld.AD['HV-NODE-01'].Targets) | Should -Be $want
        Get-HVCallCount 'Read-Answer' | Should -Be 5 -Because 'the go question, 2.3, 2.4a, 2.4c and 2.5: the step of the node is not asked'
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 1
    }
    It '<Kind>: no call of Add-DirectoryDelegation for the node, no name of it anywhere, no record entry, no commands file' -ForEach $unasked {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind $Kind
        Invoke-HVLinkRun | Should -Be 1
        Should -Invoke Add-DirectoryDelegation -Times 0 -Exactly -ParameterFilter { "$Name" -match '(?i)azl-n2' }
        Should -Invoke Add-DirectoryDelegation -Times 0 -Exactly -ParameterFilter { @($Spns | Where-Object { $_ -match '(?i)azl-n2' }).Count -gt 0 }
        $trace = Get-HVNodeTrace -Node 'AZL-N2'
        $trace.Writes | Should -Be 0
        $trace.Own | Should -Be 0
        $trace.Flag | Should -BeFalse
        $trace.Names | Should -Be 0
        $trace.Recorded | Should -Be 0
        @(Get-HVRecord | ForEach-Object account) | Should -Be @('HV-NODE-01', 'AZL-N1', 'AZL-N3')
        @(Get-HVRecord)[0].added.Count | Should -Be 8
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt') | Should -BeFalse
    }
    It '<Kind>: the dry run has a WARN line for the node that says why and that nothing is written until <Until>' -ForEach $unasked {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind $Kind
        Invoke-HVLinkRun | Should -Be 1
        $warn = "WARN 2.4b Account AZL-N2: AZL-N2 could not be asked whether it is a node of AZL-OLD ($Why). " +
            "Nothing is written for it until $Until`: no change of its account, and none of its names on HV-NODE-01."
        @($global:HVLines | Where-Object { $_ -ceq $warn }).Count | Should -Be 1
        $todo = "TODO 2.3 Account HV-NODE-01: gets constrained delegation to AZL-N1, AZL-N3 (cifs and Microsoft Virtual System Migration Service), " +
            "with 'any authentication protocol'"
        @($global:HVLines | Where-Object { $_ -ceq $todo }).Count | Should -Be 1
        (Get-HVLineMatch '^TODO 2\.4[ac] Account AZL-N[13]: gets constrained delegation to HV-NODE-01').Count | Should -Be 2
        (Get-HVLineMatch '^TODO 2\.4b').Count | Should -Be 0
        (Get-HVLineMatch '^OK 2\.3 and 2\.4 Accounts').Count | Should -Be 0
    }
    It '<Kind>: the step of the node is shown with the reason, not asked, and it is SKIP in the results table' -ForEach $unasked {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind $Kind
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVConsoleMatch '^  STEP 4/7  2\.4b  Account AZL-N2$').Count | Should -Be 1 -Because 'the head carries no mark of a change'
        (Get-HVConsoleMatch '^      What: nothing in this run: AZL-N2 could not be asked whether it is a node of AZL-OLD$').Count | Should -Be 1
        @($global:HVConsole | Where-Object { $_ -ceq "            ($Why)." }).Count | Should -Be 1
        (Get-HVConsoleMatch '^      Why:  the cluster says which computers are its nodes\. Each of them must say so itself before the wizard writes').Count |
            Should -Be 1
        $info = "INFO 2.4b Account AZL-N2: not done, AZL-N2 could not be asked whether it is a node of AZL-OLD ($Why); " +
            "$Again. Nothing was changed by this step."
        @($global:HVLines | Where-Object { $_ -ceq $info }).Count | Should -Be 1
        (Get-HVConsoleMatch 'Make this change on AZL-N2 in Active Directory\?').Count | Should -Be 0
        (Get-HVConsoleMatch '^  2\.4b +Account AZL-N2 +SKIP ').Count | Should -Be 1
        (Get-HVConsoleMatch '^  2\.(3|4a|4c|5|6) +.* OK ').Count | Should -Be 5
    }
    It '<Kind>: the proof counts the nodes that are linked and names the one left out, and the last line says to choose phase 2 again' -ForEach $unasked {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind $Kind
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVConsoleMatch '(?m)^HV-NODE-01 +8 of 12 name\(s\) +yes\s*$').Count | Should -Be 1
        (Get-HVConsoleMatch '(?m)^AZL-N2 +0 of 4 name\(s\) +NO\s*$').Count | Should -Be 1
        $proof = 'OK checked: constrained delegation is set both ways for 2 of 3 node(s); left out: AZL-N2 ' +
            '(a node that could not be asked gets nothing written)'
        @($global:HVLines | Where-Object { $_ -ceq $proof }).Count | Should -Be 1
        $last = 'WARN Phase 2 is not complete for AZL-N2: a node that could not be asked whether it belongs to AZL-OLD gets nothing written. ' +
            "$($Again.Substring(0, 1).ToUpperInvariant())$($Again.Substring(1))."
        $global:HVLines[-1] | Should -BeExactly $last
        (Get-HVLineMatch '^OK Phase 2 is complete').Count | Should -Be 0
        (Get-HVLineMatch 'some accounts are still to change').Count | Should -Be 0
    }
}

Describe 'Phase 2: what the lists say about a node that could not be asked' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
    }

    It 'a node that the cluster shows as Down: the 2.2 line no longer says that it can be linked, and its proof line stays "not checked"' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Down'
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^WARN 2\.2 Nodes: AZL-N2 is Down: it could not be checked$').Count | Should -Be 1
        (Get-HVLineMatch 'it can be linked in Active Directory').Count | Should -Be 0
        (Get-HVLineMatch '^WARN Node AZL-N2: Down: not checked$').Count | Should -Be 1
    }
    It 'a node that is up and does not answer on TCP 5985: the 2.2 line says that it could not be read, the proof line that the delegation is missing' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Port'
        Invoke-HVLinkRun | Should -Be 1
        $read = '^WARN 2\.2 Nodes: AZL-N2 could not be read \(it does not answer on Windows Remote Management \(TCP 5985\)\): ' +
            'its live-migration settings are not checked$'
        (Get-HVLineMatch $read).Count | Should -Be 1
        $node = '^FAIL Node AZL-N2: constrained delegation from this host to AZL-N2 is missing \(phase 2\); constrained delegation from AZL-N2 ' +
            'to this host is missing \(phase 2\); its settings could not be read \(it does not answer on Windows Remote Management \(TCP 5985\)\)$'
        (Get-HVLineMatch $node).Count | Should -Be 1
        (Get-HVConsoleMatch 'AZL-N2 +Up +open +open +not read +to set +to set').Count | Should -Be 1 -Because 'the CLUSTER table keeps its row'
    }
    It 'the words of the step of this host name only the nodes that are written' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Refused'
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVConsoleMatch '^      What: adds 8 name\(s\) to the list "may delegate to" of the computer account HV-NODE-01:$').Count | Should -Be 1
        (Get-HVConsoleMatch '^            the file service \(cifs\) and the migration service of AZL-N1, AZL-N3, by short and by full name\.$').Count |
            Should -Be 1
        (Get-HVConsoleMatch '^              cifs: AZL-N1, azl-n1\.corp\.example, AZL-N3, azl-n3\.corp\.example$').Count | Should -Be 1
        @($global:HVConsole | Where-Object { $_ -match '^ {12,}' -and $_ -match '(?i)azl-n2\.corp\.example' }).Count | Should -Be 0
    }
    It 'a no at another account step and a node left out: both are said, each with its own line' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Port'
        Set-HVDefaultAnswer ''
        Set-HVAnswers @('y', 'y', 'n', 'y', 'y')
        Invoke-HVLinkRun | Should -Be 1
        @($global:HVAdCalls) | Should -Be @('HV-NODE-01 +8 flag=True', 'AZL-N3 +4 flag=True')
        $proof = 'OK checked: the link is NOT complete yet: still to change: AZL-N1; left out: AZL-N2 ' +
            '(a node that could not be asked gets nothing written)'
        @($global:HVLines | Where-Object { $_ -ceq $proof }).Count | Should -Be 1
        (Get-HVLineMatch '^WARN Phase 2 is not complete: some accounts are still to change\. Choose phase 2 again when you are ready\.$').Count | Should -Be 1
        (Get-HVLineMatch '^WARN Phase 2 is not complete for AZL-N2: ').Count | Should -Be 1
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'Test-LinkProof: <Label>' -ForEach @(
        @{ Label = 'one of three left out'; Left = @('B'); Open = @()
            Want = 'constrained delegation is set both ways for 2 of 3 node(s); left out: B (a node that could not be asked gets nothing written)' }
        @{ Label = 'all three left out'; Left = @('A', 'B', 'C'); Open = @()
            Want = 'constrained delegation is set both ways for 0 of 3 node(s); left out: A, B, C (a node that could not be asked gets nothing written)' }
        @{ Label = 'one still to change and one left out'; Left = @('C'); Open = @('A')
            Want = 'the link is NOT complete yet: still to change: A; left out: C (a node that could not be asked gets nothing written)' }) {
        $nodes = @('A', 'B', 'C' | ForEach-Object { [pscustomobject]@{ Name = $_; LeftOut = ($Left -contains $_) } })
        $after = @{ Changes = @($Open | ForEach-Object { [pscustomobject]@{ Account = $_ } }); Nodes = $nodes }
        $check = Test-LinkProof -Ctx @{ After = $after }
        $check.Text | Should -Be $Want
        $check.Ok | Should -BeTrue -Because 'the check of 2.6 never fails the step: the exit code 1 of the phase says it'
    }
}
