# Phase 2, the end: the tickets (2.5) and the proof (2.6): everything is read again, shown as the table of the accounts,
# one line per node and the replication line, and the phase is done when the proof says so.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 2: the proof (2.6)' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
    }

    It 'the table has one line per account (this host first), then one line per node' {
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVConsoleMatch '(?m)^HV-NODE-01 +12 of 12 name\(s\) +yes\s*$').Count | Should -Be 1
        foreach ($n in 'AZL-N1', 'AZL-N2', 'AZL-N3') {
            (Get-HVConsoleMatch "(?m)^$n +4 of 4 name\(s\) +yes\s*$").Count | Should -Be 1 -Because $n
            $ok = 'up, TCP 6600 and 445 open, delegation both ways, live migration on with Kerberos, switch and version 10.0 present'
            (Get-HVLineMatch "^PASS Node ${n}: $ok$").Count | Should -Be 1 -Because $n
        }
    }
    It 'Get-LinkAccountLines before the change: nothing of the names is there, no protocol' {
        $link = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true
        $lines = @(Get-LinkAccountLines -Link $link)
        $lines.Count | Should -Be 4
        @($lines | ForEach-Object Account) | Should -Be @('HV-NODE-01', 'AZL-N1', 'AZL-N2', 'AZL-N3')
        $lines[0].'May delegate to' | Should -Be '0 of 12 name(s)'
        $lines[1].'May delegate to' | Should -Be '0 of 4 name(s)'
        @($lines | ForEach-Object { $_.'Any protocol' } | Sort-Object -Unique) | Should -Be @('NO')
    }
    It 'a node that is down and answers itself is a WARN line "not checked", a closed port a WARN; the delegation decides the exit code' {
        Add-HVCluster -W $global:HVWorld -States @('0', '1', '0')
        $global:HVWorld.Ports.Remove('azl-n2.corp.example:5985')
        $global:HVWorld.Ports['azl-n3.corp.example:445'] = $false
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch '^WARN Node AZL-N2: Down: not checked$').Count | Should -Be 1
        (Get-HVLineMatch '^WARN Node AZL-N3: TCP 445 does not answer from this host').Count | Should -Be 1
        (Get-HVLineMatch '^PASS Node AZL-N1: ').Count | Should -Be 1
        @($global:HVAdCalls).Count | Should -Be 4 -Because 'the node confirmed that it is a node of the cluster, so its account is written too'
    }
    It 'a node that is down and does not answer is left out: the same lines of the nodes, and the phase is not complete (exit 1)' {
        Add-HVCluster -W $global:HVWorld -States @('0', '1', '0')
        $global:HVWorld.Ports['azl-n3.corp.example:445'] = $false
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^WARN Node AZL-N2: Down: not checked$').Count | Should -Be 1
        (Get-HVLineMatch '^WARN Node AZL-N3: TCP 445 does not answer from this host').Count | Should -Be 1
        (Get-HVLineMatch '^PASS Node AZL-N1: ').Count | Should -Be 1
        @($global:HVAdCalls) | Should -Be @('HV-NODE-01 +8 flag=True', 'AZL-N1 +4 flag=True', 'AZL-N3 +4 flag=True')
        (Get-HVConsoleMatch '(?m)^AZL-N2 +0 of 4 name\(s\) +NO\s*$').Count | Should -Be 1
        $proof = '^OK checked: constrained delegation is set both ways for 2 of 3 node\(s\); left out: AZL-N2 ' +
            '\(a node that could not be asked gets nothing written\)$'
        (Get-HVLineMatch $proof).Count | Should -Be 1
        (Get-HVLineMatch '^WARN Phase 2 is not complete for AZL-N2: ').Count | Should -Be 1
    }
    It 'a node whose live migration is off is a FAIL line, and the phase still ends by the delegation: exit 0' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Host.VirtualMachineMigrationEnabled = $false
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch '^FAIL Node AZL-N1: live migration is off there$').Count | Should -Be 1
    }
    It 'the link that cannot be read again fails 2.6 with the reason, exit 3' {
        Mock Get-ClusterLink { @{ Error = 'the boom'; Nodes = @(); Changes = @() } }
        { Read-LinkProof -Ctx @{ Cfg = (New-HVCfg); Done = @(); After = $null } } | Should -Throw 'the link could not be read again: the boom'
    }
    It 'Test-LinkProof: still to change is named, complete is counted' {
        $open = @{ After = @{ Changes = @([pscustomobject]@{ Account = 'AZL-N1' }, [pscustomobject]@{ Account = 'AZL-N3' }); Nodes = @(1, 2, 3) } }
        (Test-LinkProof -Ctx $open).Text | Should -Be 'the link is NOT complete yet: still to change: AZL-N1, AZL-N3'
        $done = @{ After = @{ Changes = @(); Nodes = @(1, 2, 3) } }
        (Test-LinkProof -Ctx $done).Text | Should -Be 'constrained delegation is set both ways for all 3 node(s)'
    }
}

Describe 'Phase 2: the replication line' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
    }

    It 'another domain controller has the change: OK' {
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch '^OK The domain controller dc02\.corp\.example has the change too\.$').Count | Should -Be 1
    }
    It 'another domain controller has not got it yet: INFO with the way to refresh the tickets again' {
        $global:HVStaleDc = $true
        Invoke-HVLinkRun | Should -Be 0
        $text = '^INFO The domain controller dc02\.corp\.example has not got the change yet: Active Directory copies it within minutes\. ' +
            'Until then a move can fail with a sign-in error; if it still does afterwards, refresh the tickets of this host again ' +
            '\(klist\.exe -li 0x3e7 purge\)\.$'
        (Get-HVLineMatch $text).Count | Should -Be 1
    }
    It 'no other domain controller: no line' {
        Mock Get-OtherDomainController { '' }
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch 'The domain controller dc02').Count | Should -Be 0
    }
    It 'nothing was written in this run: no line (the link was complete already)' {
        Set-HVLinkDone -W $global:HVWorld
        Save-PhaseResult -Phase 2 -Code 0
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch 'The domain controller dc02').Count | Should -Be 0
    }
}

Describe 'Phase 2: the tickets (2.5)' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
    }

    It 'the step is explained: what, why, the klist command, and marked as a change of this server' {
        $null = Invoke-HVLinkRun
        (Get-HVConsoleMatch '^  STEP 6/7  2\.5  Tickets  \[CHANGES THIS SERVER\]$').Count | Should -Be 1
        (Get-HVConsoleMatch "^      What: throws away the Kerberos tickets of this server's system account\. They come back by themselves\.$").Count |
            Should -Be 1
        (Get-HVConsoleMatch '^      Command: klist\.exe -li 0x3e7 purge$').Count | Should -Be 1
        (Get-HVLineMatch "^OK this host's Kerberos tickets are refreshed$").Count | Should -Be 1
    }
    It 'the tickets are purged after the accounts and before the proof' {
        $null = Invoke-HVLinkRun
        Test-HVCallOrder @('Add-DirectoryDelegation', 'Invoke-TicketPurge') | Should -BeTrue
        $console = @($global:HVConsole)
        $purge = $console.IndexOf(@($console | Where-Object { $_ -match '^  OK    this host''s Kerberos tickets are refreshed$' })[0])
        $proof = $console.IndexOf(@($console | Where-Object { $_ -match '^  STEP 7/7  2\.6  Verify' })[0])
        $purge | Should -BeLessThan $proof
    }
    It 'a purge that does not work fails the step: the step engine fails a step that throws, exit 3' {
        Mock Invoke-TicketPurge { Add-HVCall 'Invoke-TicketPurge'; $false }
        Invoke-HVLinkRun | Should -Be 3
        $text = '^FAIL Step 2\.5 Tickets failed: klist\.exe -li 0x3e7 purge did not work: run it yourself, or restart this host, before the first move$'
        (Get-HVLineMatch $text).Count | Should -Be 1
        @($global:HVAdCalls).Count | Should -Be 4 -Because 'the accounts were written before'
    }
    It 'a no to the tickets skips the step, the proof still runs, exit 0' {
        Set-HVAnswers @('y', 'y', 'y', 'y', 'y', 'n')
        Invoke-HVLinkRun | Should -Be 0
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 0
        (Get-HVConsoleMatch '^  2\.5 +Tickets +SKIP ').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: constrained delegation is set both ways').Count | Should -Be 1
    }
}
