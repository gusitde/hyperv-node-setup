# Phase 2 and a protected account: a computer account that Active Directory marks with adminCount 1 (it is, or was, in a group like
# Domain Admins) is refused the same way as a domain controller, with a sentence of its own: exit code 1 before the dry run, nothing
# is written, no record entry, no commands file. With the real Get-DirectoryComputer the value comes from the directory. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Tail = ' of the domain. Active Directory marks such an account with adminCount 1, as it does for the members of groups like ' +
        'Domain Admins. The wizard sets no delegation to or from such an account. Nothing was written.'
    $script:NodeAdvice = 'INFO If that computer is not a node of this cluster, the cluster named a computer that does not belong to it: ' +
        'have the cluster looked at before anything else. If it is one, have a domain administrator look at why its account is protected.'
}
AfterAll {
    Remove-Item 'function:global:Get-DirectoryComputerReal' -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Phase 2 refuses a link with a protected account' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        $script:Files = @('HyperV-Node.delegation-record.json', 'HyperV-Node.delegation-commands.txt')
    }

    It 'a node with adminCount 1: exit 1, the FAIL line names it and says why, the INFO line says what to do' {
        $global:HVWorld.AD['AZL-N2'].AdminCount = 1
        Invoke-HVLinkRun | Should -Be 1
        $fail = "FAIL The link with AZL-OLD is not made: AZL-N2 is a protected account$script:Tail"
        @($global:HVLines | Where-Object { $_ -ceq $fail }).Count | Should -Be 1
        $global:HVLines[-1] | Should -BeExactly $script:NodeAdvice
    }
    It 'a node with adminCount 1: no call of Add-DirectoryDelegation, no record entry, no commands file, no ticket is refreshed' {
        $global:HVWorld.AD['AZL-N2'].AdminCount = 1
        Invoke-HVLinkRun | Should -Be 1
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        @(Get-HVRecord).Count | Should -Be 0
        foreach ($f in $script:Files) { Test-Path -LiteralPath (Join-Path (Get-HVFolder) $f) | Should -BeFalse -Because $f }
        foreach ($a in 'HV-NODE-01', 'AZL-N1', 'AZL-N2', 'AZL-N3') { @($global:HVWorld.AD[$a].Targets).Count | Should -Be 0 -Because $a }
    }
    It 'the stop comes after the CLUSTER table and before the dry run: no dry run, no question' {
        $global:HVWorld.AD['AZL-N2'].AdminCount = 1
        Invoke-HVLinkRun | Should -Be 1
        Should -Invoke Write-Section -Times 1 -Exactly -ParameterFilter { $Title -eq 'CLUSTER AZL-OLD' }
        (Get-HVConsoleMatch 'Dry run first').Count | Should -Be 0
        (Get-HVLineMatch '^(TODO|OK|WARN|INFO) 2\.[1-6]').Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'this host with adminCount 1: the FAIL line names it, and the advice is about its own account, not about the cluster' {
        $global:HVWorld.AD['HV-NODE-01'].AdminCount = 1
        Invoke-HVLinkRun | Should -Be 1
        $fail = "FAIL The link with AZL-OLD is not made: HV-NODE-01 is a protected account$script:Tail"
        @($global:HVLines | Where-Object { $_ -ceq $fail }).Count | Should -Be 1
        $global:HVLines[-1] | Should -BeExactly 'INFO Have a domain administrator look at why the account of this host is protected.'
        (Get-HVLineMatch 'the cluster named a computer').Count | Should -Be 0
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
    }
    It 'this host and a node together: one FAIL line names both, and the advice is the one for a node' {
        $global:HVWorld.AD['HV-NODE-01'].AdminCount = 1
        $global:HVWorld.AD['AZL-N3'].AdminCount = 1
        Invoke-HVLinkRun | Should -Be 1
        $fail = "FAIL The link with AZL-OLD is not made: HV-NODE-01, AZL-N3 are protected accounts$script:Tail"
        @($global:HVLines | Where-Object { $_ -ceq $fail }).Count | Should -Be 1
        $global:HVLines[-1] | Should -BeExactly $script:NodeAdvice
    }
    It 'a link that is complete already is refused all the same: nothing is refreshed' {
        Set-HVLinkDone -W $global:HVWorld
        $global:HVWorld.AD['AZL-N2'].AdminCount = 1
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD is not made: AZL-N2 is a protected account of the domain\.').Count | Should -Be 1
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 0
    }
    It 'a protected account that could not be asked is refused too, not left out' {
        $global:HVWorld.AD['AZL-N2'].AdminCount = 1
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Port'
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD is not made: AZL-N2 is a protected account of the domain\.').Count | Should -Be 1
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0 -Because 'the accounts of the other nodes are not written either'
    }
    It 'a domain controller is named as a domain controller, also when its account is protected as well' {
        $global:HVWorld.AD['AZL-N2'].Uac = [int64]532480
        $global:HVWorld.AD['AZL-N2'].AdminCount = 1
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD is not made: AZL-N2 is a domain controller\.').Count | Should -Be 1
        (Get-HVLineMatch 'protected account').Count | Should -Be 0
    }
    It 'adminCount <Value> is no protected account: the link goes on, four accounts written, exit 0' -ForEach @(
        @{ Value = 0 }, @{ Value = $null }) {
        $global:HVWorld.AD['AZL-N2'].AdminCount = $Value
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch 'protected account').Count | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 4
    }
    It 'Get-LinkProtectedAccounts names this host and the nodes whose adminCount is 1, in the order of the link' {
        $nodes = @([pscustomobject]@{ Name = 'A'; AdminCount = 1 }, [pscustomobject]@{ Name = 'B'; AdminCount = 0 }, [pscustomobject]@{ Name = 'C' })
        @(Get-LinkProtectedAccounts -Link @{ HostName = 'H'; HostAdminCount = 1; Nodes = $nodes }) | Should -Be @('H', 'A')
        @(Get-LinkProtectedAccounts -Link @{ HostName = 'H'; HostAdminCount = 0; Nodes = $nodes }) | Should -Be @('A')
        @(Get-LinkProtectedAccounts -Link @{ HostName = 'H'; Nodes = @($nodes[1], $nodes[2]) }).Count | Should -Be 0
        $cluster = @{ HostName = 'H'; HostAdminCount = 1; Cluster = @{ Name = 'CL' }; ClusterAdminCount = 1; Nodes = $nodes }
        @(Get-LinkProtectedAccounts -Link $cluster) | Should -Be @('H', 'CL', 'A') -Because "the cluster's own account comes after this host"
        $cluster.ClusterAdminCount = 0
        @(Get-LinkProtectedAccounts -Link $cluster) | Should -Be @('H', 'A')
    }
    It "the cluster's own account with adminCount 1: exit 1, the FAIL line names it, the advice is about that account, nothing written" {
        $global:HVWorld.AD['AZL-OLD'].AdminCount = 1
        Invoke-HVLinkRun | Should -Be 1
        $fail = "FAIL The link with AZL-OLD is not made: AZL-OLD is a protected account$script:Tail"
        @($global:HVLines | Where-Object { $_ -ceq $fail }).Count | Should -Be 1
        $global:HVLines[-1] | Should -BeExactly 'INFO Have a domain administrator look at why the account of the cluster AZL-OLD is protected.'
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        @(Get-HVRecord).Count | Should -Be 0
        foreach ($f in $script:Files) { Test-Path -LiteralPath (Join-Path (Get-HVFolder) $f) | Should -BeFalse -Because $f }
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It "this host and the cluster's own account: the stop at the cluster's account comes first, this host is not looked up" {
        $global:HVWorld.AD['HV-NODE-01'].AdminCount = 1
        $global:HVWorld.AD['AZL-OLD'].AdminCount = 1
        Invoke-HVLinkRun | Should -Be 1
        $fail = "FAIL The link with AZL-OLD is not made: AZL-OLD is a protected account$script:Tail"
        @($global:HVLines | Where-Object { $_ -ceq $fail }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -match '^FAIL ' }).Count | Should -Be 1
        $global:HVLines[-1] | Should -BeExactly 'INFO Have a domain administrator look at why the account of the cluster AZL-OLD is protected.'
        Should -Invoke Get-DirectoryComputer -Times 0 -Exactly -ParameterFilter { $Name -eq 'HV-NODE-01' }
    }
    It "the cluster's own account and a node: the stop at the cluster's account comes first, no node is looked up or asked" {
        $global:HVWorld.AD['AZL-OLD'].AdminCount = 1
        $global:HVWorld.AD['AZL-N1'].AdminCount = 1
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^FAIL The link with AZL-OLD is not made: AZL-OLD is a protected account of the domain\.').Count | Should -Be 1
        $global:HVLines[-1] | Should -BeExactly 'INFO Have a domain administrator look at why the account of the cluster AZL-OLD is protected.'
        Should -Invoke Get-DirectoryComputer -Times 0 -Exactly -ParameterFilter { $Name -match '^AZL-N' }
        @($global:HVWorld.CimSessions | Where-Object { $_.ComputerName -ne 'azl-old.corp.example' }).Count | Should -Be 0
    }
}

Describe 'Phase 2 with the real Get-DirectoryComputer: adminCount is read from the directory' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        Import-HVRealFunction -Name 'Get-DirectoryComputer'
        Mock Get-DirectoryComputer { Add-HVCall 'Get-DirectoryComputer'; Get-DirectoryComputerReal -Name $Name -Domain $Domain -Server $Server }
        $global:SecProtected = ''
        # The stand-in directory: every account under its own full name, the one named in SecProtected with adminCount 1.
        Mock New-DirectoryComputerSearcher {
            $found = New-SecFound -Dns "$("$Short".ToLower()).corp.example"
            if ("$Short" -ieq $global:SecProtected) { $found.Properties['admincount'] = @(1) }
            New-SecSearcher -Found $found
        }
    }

    It 'the account of <Account> carries adminCount 1 in the directory: exit 1, the FAIL line names it, nothing is written' -ForEach @(
        @{ Account = 'AZL-N3' }, @{ Account = 'HV-NODE-01' }, @{ Account = 'AZL-OLD' }) {
        $global:SecProtected = $Account
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch "^FAIL The link with AZL-OLD is not made: $Account is a protected account of the domain\.").Count | Should -Be 1
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-record.json') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt') | Should -BeFalse
    }
    It 'no account carries it: the dry run is shown and the four changes are planned' {
        Set-HVCanAsk $false
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch 'protected account').Count | Should -Be 0
        (Get-HVLineMatch '^TODO 2\.(3|4a|4b|4c) Account ').Count | Should -Be 4
    }
}
