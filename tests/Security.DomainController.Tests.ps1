# Security (C6 of 2.0.1): a domain controller in the link. When the account of a node, of this host or of the cluster itself
# carries the flag 0x2000 (a server trust account) or the flag 0x4000000 (a read-only domain controller), phase 2 prints the FAIL
# line and ends with exit code 1: no dry run, no question about the steps, no write. The INFO line after it names the cluster's
# node list only when a node is among them; otherwise it is about the account of this host or of the cluster.
# Phase 3 with the same cluster still scans. An account with 0x80000 only still gets its WARN and the link goes on. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:NodeAdvice = 'INFO If that computer is not a node of this cluster, the cluster named a computer that does not belong to it: ' +
        'have the cluster looked at before anything else.'
}
AfterAll { Restore-HVEnvironment }

Describe 'Phase 2 refuses a link with a domain controller' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Install-HVMocksRealPrinting
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
    }

    It 'a node whose account carries <Flags> ends the phase: exit 1, the FAIL line names it, nothing is written' -ForEach @(
        @{ Flags = '0x2000'; Uac = (4096 -bor 0x2000) }, @{ Flags = '0x2000 and 0x80000'; Uac = (0x2000 -bor 0x80000) }
        @{ Flags = 'the flags of a real domain controller (532480)'; Uac = 532480 }
        @{ Flags = '0x2000 and the any-protocol flag (0x1000000)'; Uac = (0x2000 -bor 0x1000000) }
        @{ Flags = 'the flag of a read-only domain controller (0x4000000)'; Uac = (4096 -bor 0x4000000) }
        @{ Flags = 'the flags of a real read-only domain controller (0x5001000)'; Uac = 0x5001000 }
        @{ Flags = 'both flags of a domain controller (0x2000 and 0x4000000)'; Uac = (0x2000 -bor 0x4000000) }
    ) {
        $global:HVWorld.AD['AZL-N2'].Uac = [int64]$Uac
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD is not made: AZL-N2 is a domain controller\.').Count | Should -Be 1
        (Get-HVLineMatch '^INFO If that computer is not a node of this cluster').Count | Should -Be 1
        @($global:HVAdCalls).Count | Should -Be 0
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-record.json') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt') | Should -BeFalse
    }
    It 'the dry run is not shown and no question about the steps is asked' {
        $global:HVWorld.AD['AZL-N2'].Uac = [int64]532480
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVConsoleMatch 'Dry run first').Count | Should -Be 0
        (Get-HVConsoleMatch '^  (TODO|OK) +2\.[0-6]').Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Get-HVCallCount 'Confirm-PhaseSteps' | Should -Be 0
    }
    It 'the FAIL line and the INFO line come after the CLUSTER table' {
        $global:HVWorld.AD['AZL-N2'].Uac = [int64]532480
        Invoke-HVLinkRun | Should -Be 1
        $all = @($global:HVConsole)
        $table = @(0..($all.Count - 1) | Where-Object { $all[$_] -match '^==== CLUSTER AZL-OLD' })[0]
        $fail = @(0..($all.Count - 1) | Where-Object { $all[$_] -match '^  FAIL  The link with AZL-OLD is not made' })[0]
        $info = @(0..($all.Count - 1) | Where-Object { $all[$_] -match '^  INFO  If that computer is not a node' })[0]
        $table | Should -BeLessThan $fail
        $fail | Should -BeLessThan $info
        $info | Should -Be ($all.Count - 1)
    }
    It 'this host alone as <Label> ends the phase too: the FAIL line names the host, and the advice is about its own account, not the cluster' -ForEach @(
        @{ Label = 'a domain controller (532480)'; Uac = 532480 }, @{ Label = 'a read-only domain controller (0x5001000)'; Uac = 0x5001000 }) {
        $global:HVWorld.AD['HV-NODE-01'].Uac = [int64]$Uac
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD is not made: HV-NODE-01 is a domain controller\.').Count | Should -Be 1
        $global:HVLines[-1] | Should -BeExactly 'INFO Have a domain administrator look at why the account of this host is marked as a domain controller.'
        (Get-HVLineMatch '^INFO ').Count | Should -Be 1
        (Get-HVLineMatch 'the cluster named a computer|have the cluster looked at').Count | Should -Be 0
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        (Get-HVConsoleMatch 'Dry run first').Count | Should -Be 0
    }
    It 'this host and a node together: one FAIL line names both, and the advice is the one for a node' {
        $global:HVWorld.AD['HV-NODE-01'].Uac = [int64]532480
        $global:HVWorld.AD['AZL-N3'].Uac = [int64]532480
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD is not made: HV-NODE-01, AZL-N3 is a domain controller\.').Count | Should -Be 1
        $global:HVLines[-1] | Should -BeExactly $script:NodeAdvice
        (Get-HVLineMatch 'account of this host is marked').Count | Should -Be 0
    }
    It 'a node alone: the advice names the cluster, and not the account of this host' {
        $global:HVWorld.AD['AZL-N1'].Uac = [int64]0x5001000
        Invoke-HVLinkRun | Should -Be 1
        $global:HVLines[-1] | Should -BeExactly $script:NodeAdvice
        (Get-HVLineMatch '^INFO ').Count | Should -Be 1
        (Get-HVLineMatch 'account of this host is marked').Count | Should -Be 0
    }
    It 'two nodes at once: both are named' {
        $global:HVWorld.AD['AZL-N1'].Uac = [int64]532480
        $global:HVWorld.AD['AZL-N3'].Uac = [int64]0x2000
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD is not made: AZL-N1, AZL-N3 is a domain controller\.').Count | Should -Be 1
    }
    It 'a link that is complete already is refused all the same: nothing is refreshed' {
        Set-HVLinkDone -W $global:HVWorld
        $global:HVWorld.AD['AZL-N2'].Uac = [int64]($global:HVWorld.AD['AZL-N2'].Uac -bor 0x2000)
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD is not made: AZL-N2 is a domain controller\.').Count | Should -Be 1
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 0
    }
    It 'the FAIL line says what a domain controller means and that nothing was written' {
        $global:HVWorld.AD['AZL-N2'].Uac = [int64]532480
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch 'reaches the whole domain\. Nothing was written\.$').Count | Should -Be 1
        (Get-HVLineMatch '^WARN .*(domain controller|ANY service)').Count | Should -Be 0 -Because 'the stop comes before the notes'
    }
    It 'an account with 0x80000 only gets its WARN and the link goes on: exit 0, four accounts written' {
        $global:HVWorld.AD['AZL-N2'].Uac = [int64](4096 -bor 0x80000)
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch '^WARN AZL-N2 is trusted for delegation to ANY service already').Count | Should -Be 1
        (Get-HVLineMatch 'is a domain controller').Count | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 4
    }
    It 'an account with neither flag: no note and the link goes on' {
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch 'ANY service|is a domain controller').Count | Should -Be 0
    }
    It 'a read-only domain controller: no dry run, no record entry, no commands file, and its account keeps its flags' {
        $global:HVWorld.AD['AZL-N2'].Uac = [int64]0x5001000
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVConsoleMatch 'Dry run first').Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVNodeTrace -Node 'AZL-N2').Names | Should -Be 0
        (Get-HVNodeTrace -Node 'AZL-N2').Recorded | Should -Be 0
        [int64]$global:HVWorld.AD['AZL-N2'].Uac | Should -Be 0x5001000
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt') | Should -BeFalse
    }
    It 'Get-LinkDomainControllers: an account with <Label> counts as a domain controller: <Named>' -ForEach @(
        @{ Label = '0x2000 (a domain controller)'; Uac = 0x2000; Named = $true }
        @{ Label = '0x4000000 (a read-only domain controller)'; Uac = 0x4000000; Named = $true }
        @{ Label = '0x1000 (a member server)'; Uac = 0x1000; Named = $false }
        @{ Label = '0x1000000 (any authentication protocol) on a member server'; Uac = (0x1000 -bor 0x1000000); Named = $false }
        @{ Label = '0x80000 (trusted for any service) on a member server'; Uac = (0x1000 -bor 0x80000); Named = $false }
        @{ Label = '0x2000000, the flag between the two'; Uac = 0x2000000; Named = $false }) {
        $link = @{ HostName = 'H'; HostUac = [int64]0x1000; Nodes = @([pscustomobject]@{ Name = 'A'; Uac = [int64]$Uac }) }
        (@(Get-LinkDomainControllers -Link $link) -join ',') | Should -BeExactly $(if ($Named) { 'A' } else { '' })
        $own = @{ HostName = 'H'; HostUac = [int64]$Uac; Nodes = @([pscustomobject]@{ Name = 'A'; Uac = [int64]0x1000 }) }
        (@(Get-LinkDomainControllers -Link $own) -join ',') | Should -BeExactly $(if ($Named) { 'H' } else { '' })
        $cluster = @{ HostName = 'H'; HostUac = [int64]0x1000; Cluster = @{ Name = 'CL' }; ClusterUac = [int64]$Uac
            Nodes = @([pscustomobject]@{ Name = 'A'; Uac = [int64]0x1000 }) }
        (@(Get-LinkDomainControllers -Link $cluster) -join ',') | Should -BeExactly $(if ($Named) { 'CL' } else { '' })
    }
    It "the cluster's own account carries <Flags>: exit 1, the FAIL line names it, the advice is about that account, nothing written" -ForEach @(
        @{ Flags = '0x2000'; Uac = (4096 -bor 0x2000) }, @{ Flags = 'the flag of a read-only domain controller'; Uac = (4096 -bor 0x4000000) }) {
        $global:HVWorld.AD['AZL-OLD'].Uac = [int64]$Uac
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD is not made: AZL-OLD is a domain controller\.').Count | Should -Be 1
        $advice = 'INFO Have a domain administrator look at why the account of the cluster AZL-OLD is marked as a domain controller.'
        $global:HVLines[-1] | Should -BeExactly $advice
        (Get-HVLineMatch 'the cluster named a computer').Count | Should -Be 0
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-record.json') | Should -BeFalse
    }
}

Describe 'Phase 3 with the same cluster still scans' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        Set-HVAnswers @('n')
    }

    It 'a node that is a domain controller does not stop the scan: exit 0 or 1 and the scan file is saved' {
        $global:HVWorld.AD['AZL-N2'].Uac = [int64]532480
        Invoke-HVTestScan | Should -BeIn @(0, 1)
        (Get-HVLineMatch 'is a domain controller').Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.scan.json') | Should -BeTrue
    }
}
