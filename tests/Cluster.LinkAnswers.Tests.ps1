# The link between this host and the cluster after every node was asked itself (Cluster/Link.ps1, Cluster/NodeAnswer.ps1): a change
# is planned only for a node that confirmed; a node that could not be asked gets no change of its account and none of its names on
# this host's account (it is "left out" while it still lacks something); a node that says no is the error of the whole link.
# Fictional names only. ASCII only.

BeforeDiscovery {
    $unasked = @(
        @{ Kind = 'Port'; Why = 'it does not answer on Windows Remote Management (TCP 5985)' }
        @{ Kind = 'Down'; Why = 'it does not answer on Windows Remote Management (TCP 5985)' }
        @{ Kind = 'Refused'; Why = 'it refuses the account CORP\hvadmin, which must be an administrator there' }
        @{ Kind = 'TimeOut'; Why = 'the question failed: The WinRM client cannot complete the operation within the time specified.' }
        @{ Kind = 'Empty'; Why = 'its answer names no cluster' }
        @{ Kind = 'NoName'; Why = 'its computer account carries no full name in Active Directory, and a node is asked only under that name' }
        @{ Kind = 'Kerberos'; Why = ('it could not be asked with Kerberos, and the wizard asks no other way: WinRM cannot process the request. ' +
            'The following error with errorcode 0x80090322 occurred while using Kerberos authentication: An unknown security error occurred.') }
    )
}

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { $global:HVTestAnswer = $null; Restore-HVEnvironment }

Describe 'Get-ClusterLink: every node is asked itself' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
    }

    It 'every node confirms: no node is unasked or left out, and the four changes are planned as before' {
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Error | Should -BeExactly ''
        @($l.Nodes | Where-Object { $_.Unasked -or $_.LeftOut }).Count | Should -Be 0
        @($l.Nodes | ForEach-Object { "$($_.Unasked)" } | Sort-Object -Unique) | Should -Be @('')
        @($l.Changes | ForEach-Object Account) | Should -Be @('HV-NODE-01', 'AZL-N1', 'AZL-N2', 'AZL-N3')
        @(Get-LinkLeftOut -Link $l).Count | Should -Be 0
        @(Get-LinkHostWaits -Link $l).Count | Should -Be 0
    }
    It 'each node is asked once, over one Kerberos session that is removed again, and its port 5985 is tried once: the facts are read with that answer' {
        $null = Get-ClusterLink -Cfg $script:Cfg -Running $true
        foreach ($f in 'azl-n1.corp.example', 'azl-n2.corp.example', 'azl-n3.corp.example') {
            Should -Invoke Test-TcpPort -Times 1 -Exactly -ParameterFilter { $ComputerName -eq $f -and $Port -eq 5985 } -Because $f
            Should -Invoke New-CimSession -Times 1 -Exactly -ParameterFilter { "$ComputerName" -eq $f -and $Authentication -eq 'Kerberos' } -Because $f
            $s = @(Get-HVCimSessions $f)
            $s.Count | Should -Be 1 -Because $f
            $s[0].Asked | Should -Be @('MSCluster_Cluster', 'Win32_ComputerSystem') -Because $f
            $s[0].Removed | Should -BeTrue -Because $f
        }
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { $ClassName -eq 'MSCluster_Cluster' -and $ComputerName }
        Get-HVCallCount 'New-CimSession' | Should -Be 4 -Because 'the cluster itself first (its own session), then each of the three nodes'
        Get-HVCallCount 'Remove-CimSession' | Should -Be 4
        $first = @($global:HVWorld.CimSessions)[0]
        $first.ComputerName, $first.Authentication, $first.Removed | Should -Be @('azl-old.corp.example', 'Kerberos', $true)
        $first.Asked | Should -Be @('MSCluster_Cluster', 'MSCluster_Node')
        Get-HVCallCount 'Test-TcpPort' | Should -Be 9 -Because 'three ports for each of the three nodes: 5985, 6600 and 445'
    }
    It 'a node is asked under the full name of its account, never under the name that the cluster gave' {
        foreach ($row in $global:HVWorld.ClusterResult.Nodes) { $row.Fqdn = "$($row.Name.ToLower()).wrong.example" }
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        @($l.Changes).Count | Should -Be 4
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { "$ComputerName" -like '*.wrong.example' }
        Should -Invoke New-CimSession -Times 0 -Exactly -ParameterFilter { "$ComputerName" -like '*.wrong.example' }
        Should -Invoke Test-TcpPort -Times 0 -Exactly -ParameterFilter { "$ComputerName" -like '*.wrong.example' }
        Should -Invoke New-CimSession -Times 1 -Exactly -ParameterFilter { "$ComputerName" -eq 'azl-n1.corp.example' -and $Authentication -eq 'Kerberos' }
        @(Get-HVCimSessions 'azl-n1.corp.example')[0].Asked | Should -Be @('MSCluster_Cluster', 'Win32_ComputerSystem')
    }
    It 'an account without a full name is not asked under the name the cluster gave either: the node is left out' {
        $global:HVWorld.AD['AZL-N1'].Dns = ''
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n1.corp.example' -and $ClassName -eq 'MSCluster_Cluster' }
        Should -Invoke New-CimSession -Times 0 -Exactly -ParameterFilter { "$ComputerName" -eq 'azl-n1.corp.example' }
        $l.Nodes[0].LeftOut | Should -BeTrue
        @($l.Changes | ForEach-Object Account) | Should -Be @('HV-NODE-01', 'AZL-N2', 'AZL-N3')
    }
}

Describe 'Get-ClusterLink: a node that could not be asked' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
    }

    It '<Kind>: its row says why, it is left out, no change is planned for its account and none of its names for this host' -ForEach $unasked {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind $Kind
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Error | Should -BeExactly ''
        $l.Nodes[1].Unasked | Should -Be $Why
        @($l.Nodes | Where-Object { $_.LeftOut } | ForEach-Object Name) | Should -Be @('AZL-N2')
        @($l.Changes | ForEach-Object Account) | Should -Be @('HV-NODE-01', 'AZL-N1', 'AZL-N3')
        @($l.Changes[0].Add).Count | Should -Be 8
        @($l.Changes | ForEach-Object { @($_.Add) } | Where-Object { $_ -match '(?i)azl-n2' }).Count | Should -Be 0
        $l.Changes[0].What | Should -Match '^gets constrained delegation to AZL-N1, AZL-N3 \(cifs and '
        $l.Changes[0].To | Should -BeExactly 'AZL-N1, AZL-N3'
        $l.Nodes[1].Retry | Should -BeExactly $(if ($Kind -eq 'Kerberos') { 'Kerberos' } else { '' })
    }
    It '<Kind>: what is missing for it is still read, so the tables and the readiness list show it' -ForEach $unasked {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind $Kind
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        @($l.Nodes[1].ToNodeMissing).Count | Should -Be 4
        @($l.Nodes[1].FromNodeMissing).Count | Should -Be 4
        $l.Nodes[1].NodeFlag | Should -BeFalse
        $shown = @(Get-LinkAccountLines -Link $l | ForEach-Object { $_.'May delegate to' })
        $shown | Should -Be @('0 of 12 name(s)', '0 of 4 name(s)', '0 of 4 name(s)', '0 of 4 name(s)')
    }
    It 'it has all it needs already: it is not left out, and nothing is planned' {
        Set-HVLinkDone -W $global:HVWorld
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Port'
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Nodes[1].Unasked | Should -Be 'it does not answer on Windows Remote Management (TCP 5985)'
        $l.Nodes[1].LeftOut | Should -BeFalse
        @($l.Changes).Count | Should -Be 0
        @(Get-LinkLeftOut -Link $l).Count | Should -Be 0
    }
    It 'it lacks only <Lacks>: it is left out, and still nothing is planned for it' -ForEach @(
        @{ Lacks = 'its names on the account of this host' }, @{ Lacks = 'the names of this host on its account' }, @{ Lacks = 'its own setting' }) {
        $W = $global:HVWorld
        Set-HVLinkDone -W $W
        if ($Lacks -like 'its names*') { $W.AD['HV-NODE-01'].Targets = @($W.AD['HV-NODE-01'].Targets | Where-Object { $_ -notmatch '(?i)azl-n2' }) }
        if ($Lacks -like 'the names*') { $W.AD['AZL-N2'].Targets = @() }
        if ($Lacks -like 'its own*') { $W.AD['AZL-N2'].Uac = [int64]4096 }
        Set-HVNodeUnasked -W $W -Node 'AZL-N2' -Kind 'Refused'
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        @(Get-LinkLeftOut -Link $l | ForEach-Object Name) | Should -Be @('AZL-N2')
        @($l.Changes).Count | Should -Be 0
    }
    It 'no node could be asked: nothing at all is planned, not even the setting of this host, and every node is left out' {
        foreach ($n in 'AZL-N1', 'AZL-N2', 'AZL-N3') { Set-HVNodeUnasked -W $global:HVWorld -Node $n -Kind 'Port' }
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Error | Should -BeExactly ''
        @($l.Changes).Count | Should -Be 0
        $l.HostFlag | Should -BeFalse
        @(Get-LinkLeftOut -Link $l | ForEach-Object Name) | Should -Be @('AZL-N1', 'AZL-N2', 'AZL-N3')
        @(Get-LinkHostWaits -Link $l) | Should -Be @('AZL-N1', 'AZL-N2', 'AZL-N3')
    }
    It 'no node could be asked and only the setting of this host is missing: it is not planned, and every node is left out for it' {
        Set-HVLinkDone -W $global:HVWorld
        $global:HVWorld.AD['HV-NODE-01'].Uac = [int64]4096
        foreach ($n in 'AZL-N1', 'AZL-N2', 'AZL-N3') { Set-HVNodeUnasked -W $global:HVWorld -Node $n -Kind 'Port' }
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        @($l.Changes).Count | Should -Be 0
        @(Get-LinkLeftOut -Link $l).Count | Should -Be 3
        @(Get-LinkHostWaits -Link $l) | Should -Be @('AZL-N1', 'AZL-N2', 'AZL-N3')
    }
    It 'one node confirmed and only the setting of this host is missing: the setting is planned, and nobody is left out' {
        Set-HVLinkDone -W $global:HVWorld
        $global:HVWorld.AD['HV-NODE-01'].Uac = [int64]4096
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Port'
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N3' -Kind 'Refused'
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        @($l.Changes | ForEach-Object Account) | Should -Be @('HV-NODE-01')
        @($l.Changes[0].Add).Count | Should -Be 0
        $l.Changes[0].Flag | Should -BeTrue
        @(Get-LinkLeftOut -Link $l).Count | Should -Be 0
    }
    It 'Get-LinkHostWaits: empty while a change of this host is planned; the left-out nodes whose names it lacks when none is' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Port'
        @(Get-LinkHostWaits -Link (Get-ClusterLink -Cfg $script:Cfg -Running $true)).Count | Should -Be 0
        $names = @(Get-MoveSpns -Short 'AZL-N1' -Fqdn 'azl-n1.corp.example') + @(Get-MoveSpns -Short 'AZL-N3' -Fqdn 'azl-n3.corp.example')
        $global:HVWorld.AD['HV-NODE-01'].Targets = $names
        $global:HVWorld.AD['HV-NODE-01'].Uac = [int64](4096 -bor 0x1000000)
        @(Get-LinkHostWaits -Link (Get-ClusterLink -Cfg $script:Cfg -Running $true)) | Should -Be @('AZL-N2')
    }
}

Describe 'Get-ClusterLink: a node that says no, and an answer that is no yes' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
    }

    It '<Label>: the error of the whole link, with no row and no change; the node after it is neither looked up nor asked' -ForEach @(
        @{ Label = 'it names another cluster'; Says = "it is a node of the cluster 'OTHER-CL'" }
        @{ Label = 'it has no failover cluster'; Says = 'it has no failover cluster' }) {
        if ($Label -like '*another*') { Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Cluster 'OTHER-CL' }
        else { Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -NoCluster }
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Error | Should -Be (Get-NodeDenialError -Node 'AZL-N2' -Fqdn 'azl-n2.corp.example' -Cluster 'AZL-OLD' -Why $Says)
        @($l.Nodes).Count | Should -Be 0
        @($l.Changes).Count | Should -Be 0
        Should -Invoke Get-DirectoryComputer -Times 0 -Exactly -ParameterFilter { $Name -eq 'AZL-N3' }
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n3.corp.example' }
        Should -Invoke New-CimSession -Times 0 -Exactly -ParameterFilter { "$ComputerName" -eq 'azl-n3.corp.example' }
        Should -Invoke Test-TcpPort -Times 0 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n3.corp.example' }
    }
    It 'a node that the cluster shows as <State> and <Label>: left out with its answer as the reason, the others are planned' -ForEach @(
        @{ State = 'Down'; Code = '1'; Label = 'has no failover cluster'; Says = 'it has no failover cluster' }
        @{ State = 'Down'; Code = '1'; Label = 'names another cluster'; Says = "it is a node of the cluster 'OTHER-CL'" }
        @{ State = 'Paused'; Code = '2'; Label = 'has no failover cluster'; Says = 'it has no failover cluster' }
        @{ State = 'Joining'; Code = '3'; Label = 'names another cluster'; Says = "it is a node of the cluster 'OTHER-CL'" }) {
        Add-HVCluster -W $global:HVWorld -States @('0', $Code, '0')
        $global:HVWorld.Ports.Remove('azl-n2.corp.example:5985')
        if ($Label -like '*another*') { Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Cluster 'OTHER-CL' }
        else { Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -NoCluster }
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Error | Should -BeExactly ''
        $l.Nodes[1].State | Should -Be $State
        $l.Nodes[1].Unasked | Should -BeExactly "the cluster shows it as $State, and it answers that $Says"
        $l.Nodes[1].Retry | Should -BeExactly 'Up'
        @(Get-LinkLeftOut -Link $l | ForEach-Object Name) | Should -Be @('AZL-N2')
        @($l.Changes | ForEach-Object Account) | Should -Be @('HV-NODE-01', 'AZL-N1', 'AZL-N3')
        @($l.Changes | ForEach-Object { @($_.Add) } | Where-Object { $_ -match '(?i)azl-n2' }).Count | Should -Be 0
        Should -Invoke New-CimSession -Times 1 -Exactly -ParameterFilter { "$ComputerName" -eq 'azl-n2.corp.example' } -Because 'it was asked'
    }
    It 'the same answers from a node that is Up stay the error of the whole link (the state the cluster gives itself counts)' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -NoCluster
        $global:HVWorld.ClusterResult.Nodes[1].State = 'Down'
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Error | Should -Match '^the cluster AZL-OLD names AZL-N2 as one of its nodes, but that computer \(azl-n2\.corp\.example\) says itself'
        @($l.Changes).Count | Should -Be 0
    }
    It 'the first node says no: no other node is looked up, and the node itself is not read further (no port of a move, no facts)' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N1' -NoCluster
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Error | Should -Match '^the cluster AZL-OLD names AZL-N1 as one of its nodes'
        Get-HVCallCount 'Get-DirectoryComputer' | Should -Be 3 -Because "the cluster's own account, this host and the first node"
        Get-HVCallCount 'Test-TcpPort' | Should -Be 1 -Because 'only the port of the question'
        Get-HVCallCount 'Get-VMHost' | Should -Be 0
    }
    It 'only a yes counts: <Label> is no confirmation, and nothing is planned' -ForEach @(
        @{ Label = 'an answer without a word and without a reason'; Answer = @{ Open = $true; Said = ''; Why = '' } }
        @{ Label = 'another word'; Answer = @{ Open = $true; Said = 'maybe'; Why = '  ' } }
        @{ Label = 'no answer at all'; Answer = $null }) {
        $global:HVTestAnswer = $Answer
        Mock Get-NodeClusterAnswer { $global:HVTestAnswer }
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        @($l.Changes).Count | Should -Be 0
        @($l.Nodes | ForEach-Object Unasked | Sort-Object -Unique) | Should -Be @('it gave no answer')
        @(Get-LinkLeftOut -Link $l).Count | Should -Be 3
    }
}
