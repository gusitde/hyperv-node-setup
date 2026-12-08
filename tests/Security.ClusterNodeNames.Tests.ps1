# Security: the cluster's own list of nodes holds node computers only (Cluster/ClusterAnswer.ps1, Cluster/NodeAnswer.ps1),
# and a cluster whose own account is a domain controller or protected is refused before anything else is read (Cluster/Link.ps1).
# A list that holds the cluster's own name ends the link. Each node says over its Kerberos session which computer it is
# (Win32_ComputerSystem): a network name of the cluster or of one of its roles (FS01 here) is answered by a node of another name,
# and that is a "no" of the node: a node that is Up ends the link, one that is not Up is left out. Nothing is written for it.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Nodes3 = @(@{ Name = 'AZL-N1'; State = 0 }, @{ Name = 'AZL-N2'; State = 0 }, @{ Name = 'AZL-N3'; State = 0 })
    # FS01: the network name of a role of AZL-OLD. Its computer account and its full name exist; the node AZL-N1 answers under it.
    function script:Add-RoleName {
        param($W, [int]$State = 0)
        $W.AD['FS01'] = New-HVAdAccount -Name 'FS01' -Dns 'fs01.corp.example'
        $W.Nodes['fs01.corp.example'] = New-HVClusterNode
        $W.Nodes['fs01.corp.example'].ComputerName = 'AZL-N1'
        Set-HVClusterSelf -W $W -Name 'AZL-OLD' -Nodes (@($script:Nodes3) + @(@{ Name = 'FS01'; State = $State }))
    }
    # Nothing written and nothing left: no write, no record entry, no commands file (Active Directory refuses, so a write would make one).
    function script:Assert-NothingWritten {
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        @(Get-HVRecord).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt') | Should -BeFalse
        @($global:HVPrompts).Count | Should -Be 0
    }
    # No node and not this host looked up or asked: the cluster itself is the one computer that was asked.
    function script:Assert-NoNodeAsked {
        Should -Invoke Get-DirectoryComputer -Times 0 -Exactly -ParameterFilter { $Name -match '(?i)^(AZL-N|HV-NODE|FS01)' }
        Should -Invoke Test-TcpPort -Times 0 -Exactly
        @($global:HVWorld.CimSessions | Where-Object { $_.ComputerName -ne 'azl-old.corp.example' }).Count | Should -Be 0
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { $CimSession -and @($CimSession)[0].ComputerName -ne 'azl-old.corp.example' }
    }
}
AfterAll {
    Remove-Item 'function:global:Find-ClusterReal' -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe "The cluster's own list holds node computers only" {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Install-HVMocksRealFindCluster
        Set-HVDefaultAnswer 'yes'
        $global:HVWorld.AdFail = '*'
        $global:HVAdRefusal = 'Access is denied'
        $script:Self = "FAIL The link with AZL-OLD: the cluster AZL-OLD, asked itself under the full name of its account (azl-old.corp.example), " +
            'names itself among its nodes. The name of a cluster is no node, and the wizard writes delegation only for the computers that ' +
            'are its nodes: nothing is written. Have the cluster looked at before anything else.'
    }

    It 'the cluster lists its own name as <Label>: exit 1, the FAIL line says so, no node asked, nothing written' -ForEach @(
        @{ Label = 'AZL-OLD, in its own list only'; Own = 'AZL-OLD'; First = $false }
        @{ Label = 'azl-old, in small letters'; Own = 'azl-old'; First = $false }
        @{ Label = 'AZL-OLD, in its own list and in the first answer'; Own = 'AZL-OLD'; First = $true }) {
        $W = $global:HVWorld
        if ($First) { $W.Cluster.Nodes = @($script:Nodes3) + @(@{ Name = 'AZL-OLD'; State = 0 }) }
        Set-HVClusterSelf -W $W -Name 'AZL-OLD' -Nodes (@($script:Nodes3) + @(@{ Name = $Own; State = 0 }))
        Invoke-HVLinkRun | Should -Be 1
        @($global:HVLines | Where-Object { $_ -ceq $script:Self }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -match '^FAIL ' }).Count | Should -Be 1
        Assert-NothingWritten
        Assert-NoNodeAsked
    }
    It 'Get-ClusterLink carries the same error, marked as a refusal of the identity check, with no node and no change' {
        Set-HVClusterSelf -W $global:HVWorld -Name 'AZL-OLD' -Nodes (@($script:Nodes3) + @(@{ Name = 'AZL-OLD'; State = 1 }))
        $link = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true
        "FAIL The link with AZL-OLD: $($link.Error)" | Should -BeExactly $script:Self
        $link.Refused | Should -BeTrue
        @($link.Nodes).Count | Should -Be 0
        @($link.Changes).Count | Should -Be 0
    }
}

Describe 'Each node says which computer it is: a network name of a role is answered by a node of another name' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Install-HVMocksRealFindCluster
        Set-HVDefaultAnswer 'yes'
        $script:Role = "it is the computer 'AZL-N1', not FS01: so FS01 is a network name of another computer (the cluster and its roles " +
            'have such names), not a node'
    }

    It 'FS01 is Up: the link ends with the FAIL line of a node that refused, nothing is written for anyone' {
        Add-RoleName -W $global:HVWorld
        $global:HVWorld.AdFail = '*'
        $global:HVAdRefusal = 'Access is denied'
        Invoke-HVLinkRun | Should -Be 1
        $fail = "FAIL The link with AZL-OLD: the cluster AZL-OLD names FS01 as one of its nodes, but that computer (fs01.corp.example) says " +
            "itself that $script:Role. So the cluster named a computer that does not belong to it: nothing more is read from this cluster, " +
            'and nothing is written. Have the cluster looked at before anything else.'
        @($global:HVLines | Where-Object { $_ -ceq $fail }).Count | Should -Be 1
        Assert-NothingWritten
        $t = Get-HVNodeTrace -Node 'FS01'
        $t.Writes, $t.Own, $t.Names, $t.Recorded, $t.Commands | Should -Be @(0, 0, 0, 0, 0)
        @(Get-HVCimSessions 'fs01.corp.example')[0].Asked | Should -Be @('MSCluster_Cluster', 'Win32_ComputerSystem')
    }
    It 'FS01 is Down: it is left out with its own reason, the real nodes are written, FS01 gets nothing, exit 1' {
        Add-RoleName -W $global:HVWorld -State 1
        Invoke-HVLinkRun | Should -Be 1
        @($global:HVAdCalls) | Should -Be @('HV-NODE-01 +12 flag=True', 'AZL-N1 +4 flag=True', 'AZL-N2 +4 flag=True', 'AZL-N3 +4 flag=True')
        $why = [regex]::Escape("FS01 could not be asked whether it is a node of AZL-OLD (the cluster shows it as Down, and it answers that $script:Role)")
        (Get-HVLineMatch "^WARN 2\.4d Account FS01: $why\. Nothing is written for it until the cluster shows it as Up and it confirms").Count |
            Should -Be 1
        (Get-HVLineMatch '^WARN Phase 2 is not complete for FS01: ').Count | Should -Be 1
        $t = Get-HVNodeTrace -Node 'FS01'
        $t.Writes, $t.Own, $t.Names, $t.Recorded, $t.Commands | Should -Be @(0, 0, 0, 0, 0)
        $t.Flag | Should -BeFalse
    }
    It 'a node that answers with its own name in small letters, or with its host name only, is that node: exit 0' {
        $global:HVWorld.Nodes['azl-n2.corp.example'].ComputerName = 'azl-n2'
        $global:HVWorld.Nodes['azl-n3.corp.example'].ComputerName = 'AZL-N3-LONGNAME'
        $global:HVWorld.Nodes['azl-n3.corp.example'].HostName = 'azl-n3'
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 4
    }
    It 'Get-NodeClusterAnswer under the full name of the cluster account: the node that holds that name answers, so it is no node' {
        Set-HVClusterSelf -W $global:HVWorld -Name 'AZL-OLD' -Nodes $script:Nodes3
        $a = Get-NodeClusterAnswer -Fqdn 'azl-old.corp.example' -Cluster 'AZL-OLD' -Node 'AZL-OLD'
        $a.Said | Should -Be 'no'
        $a.Why | Should -BeExactly ("it is the computer 'AZL-N1', not AZL-OLD: so AZL-OLD is a network name of another computer (the cluster " +
            'and its roles have such names), not a node')
    }
    It 'an answer without a computer name confirms nothing: no yes and no no' {
        Mock Test-TcpPort { $true }
        Mock Read-NodeOwnCluster { @{ Cluster = 'AZL-OLD'; Computer = ''; Dns = 'azl-n2' } }
        $a = Get-NodeClusterAnswer -Fqdn 'azl-n2.corp.example' -Cluster 'AZL-OLD' -Node 'AZL-N2'
        $a.Said | Should -BeExactly ''
        $a.Why | Should -BeExactly 'its answer names no computer'
    }
    It 'Test-NodeOwnComputer: <Computer> / <Dns> for the node <Node>: <Want>' -ForEach @(
        @{ Computer = 'AZL-N2'; Dns = 'azl-n2'; Node = 'AZL-N2'; Want = $true }, @{ Computer = 'azl-n2'; Dns = ''; Node = 'AZL-N2'; Want = $true }
        @{ Computer = 'AZL-N2-TRUNC'; Dns = 'azl-n2'; Node = 'AZL-N2'; Want = $true }
        @{ Computer = 'AZL-N1'; Dns = 'azl-n1'; Node = 'FS01'; Want = $false }, @{ Computer = 'AZL-N1'; Dns = 'azl-n1'; Node = 'AZL-OLD'; Want = $false }
        @{ Computer = ''; Dns = ''; Node = ''; Want = $false }, @{ Computer = 'AZL-N2 '; Dns = ''; Node = 'AZL-N2'; Want = $false }
        @{ Computer = ([string][char]0x212A + 'X1'); Dns = ''; Node = 'KX1'; Want = $false }) {
        Test-NodeOwnComputer -Own @{ Computer = $Computer; Dns = $Dns } -Node $Node | Should -Be $Want
    }
}

Describe "Phase 2 stops at the cluster's own account before this host or any node is looked up or asked" {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Install-HVMocksRealFindCluster
        Set-HVDefaultAnswer 'yes'
        $global:HVWorld.AdFail = '*'
        $global:HVAdRefusal = 'Access is denied'
        $script:Dc = 'FAIL The link with AZL-OLD is not made: AZL-OLD is a domain controller. The wizard never sets delegation to or from a ' +
            'domain controller: after the link, whoever controls one side can act as any user on the other, and on a domain controller ' +
            'that reaches the whole domain. Nothing was written.'
        $script:Protected = 'FAIL The link with AZL-OLD is not made: AZL-OLD is a protected account of the domain. Active Directory marks ' +
            'such an account with adminCount 1, as it does for the members of groups like Domain Admins. The wizard sets no delegation to ' +
            'or from such an account. Nothing was written.'
    }

    It "the cluster's account <Label>: exit 1, its FAIL and INFO lines, no CLUSTER table, no host or node asked, nothing written" -ForEach @(
        @{ Label = 'is a domain controller (0x2000)'; Uac = 0x2000; Admin = 0; Fail = 'Dc'; Is = 'is marked as a domain controller' }
        @{ Label = 'is a read-only domain controller (0x4000000)'; Uac = 0x4000000; Admin = 0; Fail = 'Dc'; Is = 'is marked as a domain controller' }
        @{ Label = 'is protected (adminCount 1)'; Uac = 0; Admin = 1; Fail = 'Protected'; Is = 'is protected' }) {
        $global:HVWorld.AD['AZL-OLD'].Uac = [int64]4096 -bor $Uac
        $global:HVWorld.AD['AZL-OLD'].AdminCount = $Admin
        Invoke-HVLinkRun | Should -Be 1
        $fail = $(if ($Fail -eq 'Dc') { $script:Dc } else { $script:Protected })
        @($global:HVLines | Where-Object { $_ -match '^FAIL ' }) | Should -Be @($fail)
        $global:HVLines[-1] | Should -BeExactly "INFO Have a domain administrator look at why the account of the cluster AZL-OLD $Is."
        Should -Invoke Write-Section -Times 0 -Exactly -ParameterFilter { $Title -like 'CLUSTER*' }
        Assert-NothingWritten
        Assert-NoNodeAsked
        @(Get-HVCimSessions 'azl-old.corp.example').Count | Should -Be 1 -Because 'the cluster itself was asked, once, before the stop'
    }
    It 'Get-ClusterLink for phase 2 (ForWrite) stops there: Stop, no error, no host and no node; for phase 3 it reads the nodes as before' {
        $global:HVWorld.AD['AZL-OLD'].Uac = [int64]4096 -bor 0x2000
        $cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
        $link = Get-ClusterLink -Cfg $cfg -Running $true -ForWrite $true
        $link.Stop | Should -BeExactly 'DomainController'
        $link.Error | Should -BeExactly ''
        $link.HostFqdn | Should -BeExactly ''
        @($link.Nodes).Count | Should -Be 0
        Assert-NoNodeAsked
        $read = Get-ClusterLink -Cfg $cfg -Running $true
        $read.Stop | Should -BeExactly ''
        @($read.Nodes | ForEach-Object Name) | Should -Be @('AZL-N1', 'AZL-N2', 'AZL-N3')
    }
    It 'Get-ClusterLinkStop: <Uac> and adminCount <Admin>: <Want>' -ForEach @(
        @{ Uac = 0x1000; Admin = 0; Want = '' }, @{ Uac = 0x2000; Admin = 1; Want = 'DomainController' }
        @{ Uac = 0x4000000; Admin = 0; Want = 'DomainController' }, @{ Uac = 0x1000; Admin = 1; Want = 'Protected' }
        @{ Uac = 0x80000; Admin = 0; Want = '' }) {
        Get-ClusterLinkStop -Link @{ ClusterUac = [int64]$Uac; ClusterAdminCount = $Admin } | Should -BeExactly $Want
    }
}
