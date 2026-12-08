# Security, round 3: the cluster is asked itself before any node (Cluster/ClusterAnswer.ps1). The name that was given asks
# a computer which cluster it belongs to; that first answer names a cluster and its nodes. The cluster it names must have
# its own computer account in Active Directory with a full name, must answer itself over a session that demands Kerberos
# under that full name, with the same name and computer names for its nodes, and must list every node of the first answer.
# The name that was given must be that cluster or one of the nodes it lists. Otherwise the link ends: no node is looked up
# or asked, nothing is written, no record entry and no commands file is made. The review's attack (the answer under AZL-OLD
# names the cluster DAG01 and one of its real nodes, EXCH01) is one of the cases. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Nodes3 = @(@{ Name = 'AZL-N1'; State = 0 }, @{ Name = 'AZL-N2'; State = 0 }, @{ Name = 'AZL-N3'; State = 0 })
    # One phase 2 run under the name $Name (Invoke-HVLinkRun gives AZL-OLD only).
    function script:Invoke-SwapRun {
        param([string]$Name = 'AZL-OLD')
        Clear-HVRun
        return (Get-HVExit (Invoke-PhaseLink -Cfg (New-HVCfg -Extra @{ ClusterName = $Name })))
    }
    # The review's world: the answer under AZL-OLD (the CIM answer of the world) names DAG01 with AZL-N1 (the attacker's node,
    # made to say DAG01) and EXCH01, a real node of DAG01 that truthfully says so. -Real: DAG01 is a real cluster with its own
    # account, and asked itself it lists its real nodes EXCH01 and EXCH02.
    function script:Set-SwapWorld {
        param($W, [switch]$Real)
        $W.Cluster.Name = 'DAG01'
        $W.Cluster.Fqdn = 'dag01.corp.example'
        $W.Cluster.Nodes = @(@{ Name = 'AZL-N1'; State = 0 }, @{ Name = 'EXCH01'; State = 0 })
        foreach ($n in 'EXCH01', 'EXCH02') {
            $W.AD[$n] = New-HVAdAccount -Name $n -Dns "$($n.ToLower()).corp.example"
            $W.Nodes["$($n.ToLower()).corp.example"] = New-HVClusterNode
            Set-HVNodeSays -W $W -Node $n -Cluster 'DAG01'
        }
        Set-HVNodeSays -W $W -Node 'AZL-N1' -Cluster 'DAG01'
        if (-not $Real) { return }
        $W.AD['DAG01'] = New-HVAdAccount -Name 'DAG01' -Dns 'dag01.corp.example'
        Set-HVClusterSelf -W $W -Fqdn 'dag01.corp.example' -Name 'DAG01' -Nodes @(@{ Name = 'EXCH01'; State = 0 }, @{ Name = 'EXCH02'; State = 0 })
    }
    # What every refusal leaves: exit 1, its one FAIL line, no node looked up or asked, nothing written, no record entry, no
    # commands file, no question asked. The cluster itself may have been asked (a session to $ClusterFqdn), no other computer.
    # $ClusterFqdn: the full name of the cluster's account ('' when no session may be made at all); its short name is the one
    # account that may be looked up besides the cluster of the first answer.
    function script:Assert-SwapRefused {
        param([int]$Code, [string]$Fail, [string]$ClusterFqdn = '')
        $script:SwapFqdn = $ClusterFqdn
        $script:SwapAccount = ($ClusterFqdn -split '\.')[0]
        $Code | Should -Be 1
        @($global:HVLines | Where-Object { $_ -ceq "FAIL The link with $Fail" }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -match '^FAIL ' }).Count | Should -Be 1
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        @(Get-HVRecord).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt') | Should -BeFalse
        Should -Invoke Get-DirectoryComputer -Times 0 -Exactly -ParameterFilter { $Name -match '(?i)^(AZL-N|EXCH|HV-NODE)' -and $Name -ne $script:SwapAccount }
        Should -Invoke Test-TcpPort -Times 0 -Exactly -ParameterFilter { $ComputerName -match '(?i)^(azl-n|exch)' }
        @($global:HVWorld.CimSessions | Where-Object { $_.ComputerName -ne $ClusterFqdn }).Count | Should -Be 0
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { $CimSession -and @($CimSession)[0].ComputerName -ne $script:SwapFqdn }
        @($global:HVPrompts).Count | Should -Be 0
    }
}
AfterAll {
    Remove-Item 'function:global:Find-ClusterReal' -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The review attack: the answer under AZL-OLD names the cluster DAG01 and its real node EXCH01' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Install-HVMocksRealFindCluster
        Set-HVDefaultAnswer 'yes'
        Set-SwapWorld -W $global:HVWorld
    }

    It 'as the review ran it (DAG01 has no account here): refused, EXCH01 gets nothing, AD refusing the writer saves no file' {
        $global:HVWorld.AdFail = '*'
        $code = Invoke-HVLinkRun
        $fail = 'AZL-OLD: the cluster DAG01: no computer account named DAG01 was found in Active Directory. The wizard links only a ' +
            'cluster that Active Directory knows under its name: nothing is written.'
        Assert-SwapRefused -Code $code -Fail $fail
        $trace = Get-HVNodeTrace -Node 'EXCH01'
        $trace.Writes, $trace.Own, $trace.Names, $trace.Recorded, $trace.Commands | Should -Be @(0, 0, 0, 0, 0)
        $trace.Flag | Should -BeFalse
        @($global:HVWorld.AD['HV-NODE-01'].Targets).Count | Should -Be 0
    }
    It 'DAG01 is a real cluster: asked itself over Kerberos it lists EXCH01 and EXCH02, and AZL-OLD is neither: refused, both named' {
        Set-SwapWorld -W $global:HVWorld -Real
        $global:HVWorld.AdFail = '*'
        $code = Invoke-HVLinkRun
        $fail = "AZL-OLD: 'AZL-OLD' was asked, and the cluster DAG01 answered: asked itself under the full name of its account " +
            "(dag01.corp.example), DAG01 names its nodes EXCH01, EXCH02, and 'AZL-OLD' is neither that cluster nor one of its nodes. " +
            "The wizard links only the cluster that was named: nothing is written. Have the computer that answers under 'AZL-OLD' looked at " +
            'before anything else.'
        Assert-SwapRefused -Code $code -Fail $fail -ClusterFqdn 'dag01.corp.example'
        $s = @(Get-HVCimSessions 'dag01.corp.example')
        $s.Count | Should -Be 1
        $s[0].Authentication | Should -BeExactly 'Kerberos'
        $s[0].OperationTimeoutSec | Should -Be 30
        $s[0].Asked | Should -Be @('MSCluster_Cluster', 'MSCluster_Node')
        $s[0].Removed | Should -BeTrue
        (Get-HVNodeTrace -Node 'EXCH01').Writes | Should -Be 0
    }
    It 'the administrator typed the name of the attacker node (AZL-N1), which answers DAG01: refused, both named' {
        Set-SwapWorld -W $global:HVWorld -Real
        $code = Invoke-SwapRun -Name 'AZL-N1'
        $fail = "AZL-N1: 'AZL-N1' was asked, and the cluster DAG01 answered: asked itself under the full name of its account " +
            "(dag01.corp.example), DAG01 names its nodes EXCH01, EXCH02, and 'AZL-N1' is neither that cluster nor one of its nodes. " +
            "The wizard links only the cluster that was named: nothing is written. Have the computer that answers under 'AZL-N1' looked at " +
            'before anything else.'
        Assert-SwapRefused -Code $code -Fail $fail -ClusterFqdn 'dag01.corp.example'
    }
    It 'the answer names the computer account of EXCH01 as the cluster: asked itself under it, EXCH01 is a node of DAG01: refused' {
        $global:HVWorld.Cluster.Name = 'EXCH01'
        $global:HVWorld.Cluster.Fqdn = 'exch01.corp.example'
        $code = Invoke-HVLinkRun
        $fail = "AZL-OLD: 'AZL-OLD' answers as the cluster EXCH01, but the cluster EXCH01, asked itself under the full name of its account " +
            "(exch01.corp.example), answers as the cluster 'DAG01'. The wizard links only a cluster that answers under its own account: " +
            "nothing is written. Have the computer that answers under 'AZL-OLD' looked at before anything else."
        Assert-SwapRefused -Code $code -Fail $fail -ClusterFqdn 'exch01.corp.example'
    }
    It 'the answer names the real cluster AZL-OLD with EXCH01 added: AZL-OLD asked itself does not list EXCH01: refused, EXCH01 named' {
        $W = $global:HVWorld
        $W.Cluster.Name = 'AZL-OLD'
        $W.Cluster.Fqdn = 'azl-old.corp.example'
        $W.Cluster.Nodes = @($script:Nodes3) + @(@{ Name = 'EXCH01'; State = 0 })
        Set-HVClusterSelf -W $W -Name 'AZL-OLD' -Nodes $script:Nodes3
        $code = Invoke-HVLinkRun
        $fail = "AZL-OLD: 'AZL-OLD' names EXCH01 among the nodes of the cluster AZL-OLD, but AZL-OLD, asked itself under the full name of " +
            'its account (azl-old.corp.example), does not list it (its nodes: AZL-N1, AZL-N2, AZL-N3). So that answer named a computer ' +
            "that does not belong to the cluster: nothing is written. Have the computer that answers under 'AZL-OLD' looked at before anything else."
        Assert-SwapRefused -Code $code -Fail $fail -ClusterFqdn 'azl-old.corp.example'
    }
}

Describe 'The cluster asked itself: a name that belongs to it is linked' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Install-HVMocksRealFindCluster
        Set-HVDefaultAnswer 'yes'
    }

    It 'the name given is <Name>: the cluster confirms itself, then every node is asked, exit 0, four accounts written' -ForEach @(
        @{ Name = 'AZL-OLD' }, @{ Name = 'azl-old' }, @{ Name = 'AZL-OLD.corp.example' }, @{ Name = 'AZL-N1' }, @{ Name = 'azl-n2.corp.example' }
        @{ Name = 'Azl-N3' }) {
        Invoke-SwapRun -Name $Name | Should -Be 0
        @($global:HVAdCalls) | Should -Be @('HV-NODE-01 +12 flag=True', 'AZL-N1 +4 flag=True', 'AZL-N2 +4 flag=True', 'AZL-N3 +4 flag=True')
        $all = @($global:HVWorld.CimSessions)
        $all[0].ComputerName | Should -Be 'azl-old.corp.example' -Because 'the cluster is asked before any node'
        $all[4].ComputerName | Should -Be 'azl-old.corp.example' -Because 'and again first in the second reading (2.6)'
        @(Get-HVCimSessions 'azl-old.corp.example').Count | Should -Be 2
        @($all | Where-Object { $_.Authentication -cne 'Kerberos' -or -not $_.Removed }).Count | Should -Be 0
        (Get-HVLineMatch '^FAIL |^WARN ').Count | Should -Be 0
    }
    It 'the cluster is looked up in Active Directory under its name first, before this host and any node, once per reading' {
        $global:SwapLooked = New-Object System.Collections.ArrayList
        Mock Get-DirectoryComputer { [void]$global:SwapLooked.Add("$Name"); $global:HVWorld.AD[(Get-HVShortName -Name $Name)] }
        Invoke-HVLinkRun | Should -Be 0
        @($global:SwapLooked)[0] | Should -Be 'AZL-OLD'
        @($global:SwapLooked | Where-Object { $_ -eq 'AZL-OLD' }).Count | Should -Be 2
        $global:SwapLooked = $null
    }
    It 'names that differ only in case: the cluster gives its name and its nodes in small letters: linked, exit 0' {
        $small = @(@{ Name = 'azl-n1'; State = 0 }, @{ Name = 'Azl-N2'; State = 0 }, @{ Name = 'azl-N3'; State = 0 })
        Set-HVClusterSelf -W $global:HVWorld -Name 'azl-old' -Nodes $small
        Invoke-SwapRun -Name 'aZl-oLd' | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 4
        (Get-HVLineMatch '^OK 2\.1 Find: AZL-OLD \(azl-old\.corp\.example\) answers; 3 node\(s\) mapped: AZL-N1, AZL-N2, AZL-N3$').Count | Should -Be 1
    }
    It 'the cluster itself lists a node that the first answer did not: the link has it too, it is asked and written' {
        $W = $global:HVWorld
        $W.AD['AZL-N4'] = New-HVAdAccount -Name 'AZL-N4' -Dns 'azl-n4.corp.example'
        $W.Nodes['azl-n4.corp.example'] = New-HVClusterNode
        Set-HVClusterSelf -W $W -Name 'AZL-OLD' -Nodes (@($script:Nodes3) + @(@{ Name = 'AZL-N4'; State = 0 }))
        Invoke-SwapRun | Should -Be 0
        @($global:HVAdCalls) | Should -Contain 'AZL-N4 +4 flag=True'
        @($global:HVAdCalls)[0] | Should -Be 'HV-NODE-01 +16 flag=True'
        (Get-HVLineMatch '^OK 2\.1 Find: AZL-OLD \(azl-old\.corp\.example\) answers; 4 node\(s\) mapped: AZL-N1, AZL-N2, AZL-N3, AZL-N4$').Count |
            Should -Be 1
    }
    It 'the state of a node is the one the cluster gives itself: the first answer says Up, the cluster itself says Down' {
        Set-HVClusterSelf -W $global:HVWorld -Name 'AZL-OLD' -Nodes @($script:Nodes3[0], @{ Name = 'AZL-N2'; State = 1 }, $script:Nodes3[2])
        $link = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true
        $link.Error | Should -BeExactly ''
        @($link.Nodes | ForEach-Object State) | Should -Be @('Up', 'Down', 'Up')
        $link.Cluster.Fqdn | Should -Be 'azl-old.corp.example'
    }
    It 'the full name of the cluster is the one of its account in Active Directory, not the one of the first answer' {
        $global:HVWorld.Cluster.Fqdn = 'azl-old.elsewhere.example'
        $link = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true
        $link.Error | Should -BeExactly ''
        $link.Cluster.Fqdn | Should -Be 'azl-old.corp.example'
        $link.Cluster.Domain | Should -Be 'corp.example'
        @(Get-HVCimSessions 'azl-old.elsewhere.example').Count | Should -Be 0
    }
}

Describe 'The cluster asked itself: every refusal ends the link before any node' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Install-HVMocksRealFindCluster
        Set-HVDefaultAnswer 'yes'
        $global:HVWorld.AdFail = '*'
        $script:Kerberos = 'it could not be asked with Kerberos, and the wizard asks no other way: WinRM cannot process the request. The ' +
            'following error with errorcode 0x80090322 occurred while using Kerberos authentication: An unknown security error occurred.'
        $script:Own = "the cluster AZL-OLD, asked itself under the full name of its account (azl-old.corp.example),"
        $script:Asked = "the cluster AZL-OLD could not be asked itself under the full name of its account, azl-old.corp.example"
        $script:Only = 'The wizard links only a cluster that it has asked itself, with Kerberos: nothing is written.'
    }

    It '<Label>: exit 1, the FAIL line, no node looked up or asked, nothing written, no record, no commands file' -ForEach @(
        @{ Label = 'the cluster has no account in Active Directory'; Session = ''; Set = { $global:HVWorld.AD.Remove('AZL-OLD') }
            Fail = 'the cluster AZL-OLD: no computer account named AZL-OLD was found in Active Directory. The wizard links only a cluster ' +
                'that Active Directory knows under its name: nothing is written.' }
        @{ Label = 'its account has no full name'; Session = ''; Set = { $global:HVWorld.AD['AZL-OLD'].Dns = '' }
            Fail = 'the cluster AZL-OLD: its computer account carries no full name in Active Directory, and the cluster is asked only under ' +
                'that name. The wizard links only a cluster that Active Directory knows under its name: nothing is written.' }
        @{ Label = 'no session with Kerberos can be made to it'; Session = 'azl-old.corp.example'
            Set = { Set-HVClusterSelf -W $global:HVWorld -NoKerberos (New-HVKerberosError) }
            Fail = '{Asked} ({Kerberos}). {Only} Check that azl-old.corp.example resolves to AZL-OLD itself, that the clocks of this host and ' +
                'AZL-OLD agree, and that no account other than AZL-OLD holds the name HTTP/azl-old.corp.example ' +
                '(setspn -Q HTTP/azl-old.corp.example).' }
        @{ Label = 'the read over the session is refused'; Session = 'azl-old.corp.example'
            Set = { Set-HVClusterSelf -W $global:HVWorld -Throws (New-HVCimError -Message 'Zugriff verweigert' -ErrorId 'HRESULT 0x80070005,x') }
            Fail = '{Asked} (it refuses the account CORP\hvadmin, which must be an administrator there). {Only}' }
        @{ Label = 'the computer of that account has no failover cluster'; Session = 'azl-old.corp.example'
            Set = { Set-HVClusterSelf -W $global:HVWorld -Throws (New-HVCimError -Message 'Ungueltiger Namespace' -ErrorId 'HRESULT 0x8004100e,x') }
            Fail = '{Asked} (it has no failover cluster). {Only}' }
        @{ Label = 'no session is handed back'; Session = 'azl-old.corp.example'; Set = { $global:HVWorld.CimSessionGone = $true }
            Fail = '{Asked} (the question failed: no session to it was made). {Only}' }
        @{ Label = 'the cluster itself names another cluster'; Session = 'azl-old.corp.example'
            Set = { Set-HVClusterSelf -W $global:HVWorld -Name 'AZL-NEW' -Nodes $script:Nodes3 }
            Fail = "'AZL-OLD' answers as the cluster AZL-OLD, but {Own} answers as the cluster 'AZL-NEW'. The wizard links only a cluster " +
                "that answers under its own account: nothing is written. Have the computer that answers under 'AZL-OLD' looked at before anything else." }
        @{ Label = 'the cluster itself lists fewer nodes than the first answer'; Session = 'azl-old.corp.example'
            Set = { Set-HVClusterSelf -W $global:HVWorld -Name 'AZL-OLD' -Nodes @($script:Nodes3[0], $script:Nodes3[1]) }
            Fail = "'AZL-OLD' names AZL-N3 among the nodes of the cluster AZL-OLD, but AZL-OLD, asked itself under the full name of its " +
                'account (azl-old.corp.example), does not list it (its nodes: AZL-N1, AZL-N2). So that answer named a computer that does ' +
                "not belong to the cluster: nothing is written. Have the computer that answers under 'AZL-OLD' looked at before anything else." }
        @{ Label = 'the cluster itself names no node'; Session = 'azl-old.corp.example'
            Set = { Set-HVClusterSelf -W $global:HVWorld -Name 'AZL-OLD' -Nodes @() }
            Fail = '{Own} answers, but names no cluster nodes: nothing is written.' }
        @{ Label = 'the cluster itself names a node that is no computer name'; Session = 'azl-old.corp.example'
            Set = { Set-HVClusterSelf -W $global:HVWorld -Name 'AZL-OLD' -Nodes @($script:Nodes3[0], @{ Name = "AZL-N3.x'+(calc)+'"; State = 0 }) }
            Fail = "'azl-old.corp.example' answers with a name that is not a computer name ('AZL-N3.x'+(calc)+''). Nothing more is read from " +
                'it, and nothing is written.' }) {
        & $Set
        $text = $Fail.Replace('{Asked}', $script:Asked).Replace('{Kerberos}', $script:Kerberos).Replace('{Only}', $script:Only)
        Assert-SwapRefused -Code (Invoke-SwapRun) -Fail ('AZL-OLD: ' + $text.Replace('{Own}', $script:Own)) -ClusterFqdn $Session
        Should -Invoke New-CimSession -Times 0 -Exactly -ParameterFilter { $Authentication -ne 'Kerberos' }
        @($global:HVWorld.CimSessions | Where-Object { -not $_.Removed -and $_.Asked.Count -gt 0 }).Count | Should -Be 0
    }
    It 'the cluster itself lists this host as one of its nodes (the first answer did not): there is nothing to link, no node asked' {
        Set-HVClusterSelf -W $global:HVWorld -Name 'AZL-OLD' -Nodes (@($script:Nodes3) + @(@{ Name = 'HV-NODE-01'; State = 0 }))
        $code = Invoke-SwapRun
        $fail = 'AZL-OLD: this host is itself a node of the cluster AZL-OLD: there is nothing to link'
        Assert-SwapRefused -Code $code -Fail $fail -ClusterFqdn 'azl-old.corp.example'
    }
    It 'the name given is a computer that answers for the cluster but is neither the cluster nor a node: refused, both named' {
        $code = Invoke-SwapRun -Name 'MGMT01'
        $fail = "MGMT01: 'MGMT01' was asked, and the cluster AZL-OLD answered: asked itself under the full name of its account " +
            "(azl-old.corp.example), AZL-OLD names its nodes AZL-N1, AZL-N2, AZL-N3, and 'MGMT01' is neither that cluster nor one of its " +
            "nodes. The wizard links only the cluster that was named: nothing is written. Have the computer that answers under 'MGMT01' " +
            'looked at before anything else.'
        Assert-SwapRefused -Code $code -Fail $fail -ClusterFqdn 'azl-old.corp.example'
    }
    It 'phase 3 and the readiness list read the same refusal: no node is asked there either' {
        $global:HVWorld.AD.Remove('AZL-OLD')
        $link = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true
        $link.Error | Should -Match '^the cluster AZL-OLD: no computer account named AZL-OLD'
        @($link.Nodes).Count | Should -Be 0
        @($link.Changes).Count | Should -Be 0
        @($global:HVWorld.CimSessions).Count | Should -Be 0
    }
}

Describe 'Test-ClusterNameIn: names compared without regard to case, and only as they are' {
    It '<Name> in <List>: <Want>' -ForEach @(
        @{ Name = 'azl-n1'; List = @('AZL-N1', 'AZL-N2'); Want = $true }
        @{ Name = 'AZL-OLD'; List = @('azl-old'); Want = $true }
        @{ Name = 'AZL-N4'; List = @('AZL-N1', 'AZL-N2'); Want = $false }
        @{ Name = 'AZL-N1 '; List = @('AZL-N1'); Want = $false }
        @{ Name = ([string][char]0x212A + 'X1'); List = @('KX1'); Want = $false }
        @{ Name = ([string][char]0x0130 + 'X1'); List = @('iX1'); Want = $false }
        @{ Name = ''; List = @(); Want = $false }) {
        Test-ClusterNameIn -Name $Name -Names $List | Should -Be $Want
    }
}
