# The link between this host and the cluster, read only (Cluster/Link.ps1): Get-ClusterLink with its errors (each
# with nothing else read), the rows and the changes, and the CLUSTER section (Show-ClusterLink).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-ClusterLink: the errors, each with nothing else read' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
    }

    It 'this host is not in a domain' {
        $global:HVWorld.PartOfDomain = $false
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Error | Should -Be 'this host is not in a domain: constrained delegation needs this host and the cluster in Active Directory'
        Get-HVCallCount 'Find-Cluster' | Should -Be 0
        Get-HVCallCount 'Get-DirectoryComputer' | Should -Be 0
    }
    It 'a local account is signed in' {
        $global:HVWorld.Account = 'HV-NODE-01\admin'
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Error | Should -Match '^you are signed in with the local account HV-NODE-01\\admin\. Sign in with a domain account'
        $l.Error | Should -Match 'then choose phase 2 again$'
        Get-HVCallCount 'Find-Cluster' | Should -Be 0
    }
    It 'the cluster cannot be read: its error is the error' {
        $global:HVWorld.ClusterResult = @{ Error = "'AZL-OLD' refuses the account CORP\hvadmin: x"; Name = ''; Fqdn = ''; Domain = ''; Nodes = @() }
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Error | Should -Match 'refuses the account'
        Get-HVCallCount 'Get-DirectoryComputer' | Should -Be 0
    }
    It 'this host is itself a node of the cluster' {
        $env:COMPUTERNAME = 'azl-n2'
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Error | Should -Be 'this host is itself a node of the cluster AZL-OLD: there is nothing to link'
        Get-HVCallCount 'Get-DirectoryComputer' | Should -Be 0
    }
    It 'the computer account of this host is not found' {
        $global:HVWorld.AD.Remove('HV-NODE-01')
        (Get-ClusterLink -Cfg $script:Cfg -Running $true).Error | Should -Be 'no computer account named HV-NODE-01 was found in Active Directory'
    }
    It 'the computer account of a node is not found: the node is named, no node row is returned' {
        $global:HVWorld.AD.Remove('AZL-N3')
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Error | Should -Match "^the node AZL-N3: no computer account named AZL-N3 was found in Active Directory\. This kind of constrained"
        $l.Error | Should -Match "computer account is in the domain of this host \(corp\.example\)$"
        @($l.Nodes).Count | Should -Be 0
        @($l.Changes).Count | Should -Be 0
    }
    It 'the cluster is in another domain: its nodes have no account in the domain of this host' {
        $global:HVWorld.ClusterResult.Domain = 'other.example'
        foreach ($n in 'AZL-N1', 'AZL-N2', 'AZL-N3') { $global:HVWorld.AD.Remove($n) }
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Error | Should -Match '^the node AZL-N1: no computer account named AZL-N1 was found'
        $l.Error | Should -Match 'domain of this host \(corp\.example\)'
        @($l.Nodes).Count | Should -Be 0
    }
}

Describe 'Get-ClusterLink: the rows and the changes' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
    }

    It 'a fresh link: the host change first (12 names, the flag), then one change per node (the 4 names of this host, the flag)' {
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Error | Should -BeExactly ''
        $l.HostName | Should -Be 'HV-NODE-01'
        $l.HostFqdn | Should -Be 'hv-node-01.corp.example'
        $l.Domain | Should -Be 'corp.example'
        $l.Server | Should -Be 'dc01.corp.example'
        $l.HostFlag | Should -BeFalse
        @($l.Changes).Count | Should -Be 4
        @($l.Changes | ForEach-Object Account) | Should -Be @('HV-NODE-01', 'AZL-N1', 'AZL-N2', 'AZL-N3')
        @($l.Changes[0].Add).Count | Should -Be 12
        $l.Changes[0].Flag | Should -BeTrue
        $l.Changes[0].What | Should -Match 'gets constrained delegation to AZL-N1, AZL-N2, AZL-N3'
        foreach ($i in 1..3) {
            @($l.Changes[$i].Add).Count | Should -Be 4
            $l.Changes[$i].Flag | Should -BeTrue
            $l.Changes[$i].Widens | Should -BeFalse
        }
        @($l.Changes[1].Add) | Should -Contain 'cifs/hv-node-01.corp.example'
    }
    It 'a node row: name, FQDN from Active Directory, state, ports, what is missing, the node flag, the account flags, the facts' {
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $n = $l.Nodes[0]
        $n.Name | Should -Be 'AZL-N1'
        $n.Fqdn | Should -Be 'azl-n1.corp.example'
        $n.State | Should -Be 'Up'
        $n.Port6600 | Should -BeTrue
        $n.Port445 | Should -BeTrue
        @($n.ToNodeMissing).Count | Should -Be 4
        @($n.FromNodeMissing).Count | Should -Be 4
        $n.NodeFlag | Should -BeFalse
        $n.Uac | Should -Be 4096
        $l.HostUac | Should -Be 4096
        $n.Facts.Known | Should -BeTrue
        $n.Facts.MigEnabled | Should -BeTrue
        $n.Facts.Auth | Should -Be 'Kerberos'
        $n.Facts.Os | Should -Be 'Microsoft Azure Stack HCI'
        $n.Facts.Build | Should -Be '25398'
        @($n.Facts.Versions) | Should -Contain '10.0'
        @($n.Facts.Switches) | Should -Be @('ExtSwitch')
    }
    It 'a node that is not Up: it is asked on TCP 5985 like every node, but the ports of a move are not tested and no facts are read' {
        Add-HVCluster -W $global:HVWorld -States @('0', '1', '0')
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $d = $l.Nodes[1]
        $d.State | Should -Be 'Down'
        $d.Port6600 | Should -BeFalse
        $d.Port445 | Should -BeFalse
        $d.Facts.Known | Should -BeFalse
        Should -Invoke Test-TcpPort -Times 1 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n2.corp.example' -and $Port -eq 5985 }
        Should -Invoke Test-TcpPort -Times 0 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n2.corp.example' -and $Port -ne 5985 }
        Should -Invoke Get-VMHost -Times 0 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n2.corp.example' }
        foreach ($want in 5985, 6600, 445) {
            Should -Invoke Test-TcpPort -Times 1 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n1.corp.example' -and $Port -eq $want } -Because "$want"
        }
    }
    It 'a node that is not Up and answers (Paused): asked and confirmed, and still no port of a move is tested and no facts are read' {
        Add-HVCluster -W $global:HVWorld -States @('0', '2', '0')
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Nodes[1].State | Should -Be 'Paused'
        $l.Nodes[1].Unasked | Should -BeExactly ''
        $l.Nodes[1].Facts.Known | Should -BeFalse
        Should -Invoke Test-TcpPort -Times 0 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n2.corp.example' -and $Port -ne 5985 }
        @($l.Changes | ForEach-Object Account) | Should -Be @('HV-NODE-01', 'AZL-N1', 'AZL-N2', 'AZL-N3')
    }
    It 'facts are read only when Hyper-V runs here (Running false: not read)' {
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $false
        $l.Nodes[0].Facts.Known | Should -BeFalse
        Should -Invoke Get-VMHost -Times 0 -ParameterFilter { $ComputerName }
    }
    It 'a closed port is shown' {
        $global:HVWorld.Ports['azl-n3.corp.example:6600'] = $false
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Nodes[2].Port6600 | Should -BeFalse
        $l.Nodes[2].Port445 | Should -BeTrue
    }
    It 'a finished link has no change and every row set (names compared without case)' {
        Set-HVLinkDone -W $global:HVWorld
        $global:HVWorld.AD['AZL-N1'].Targets = @($global:HVWorld.AD['AZL-N1'].Targets | ForEach-Object { $_.ToUpper() })
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        @($l.Changes).Count | Should -Be 0
        $l.HostFlag | Should -BeTrue
        foreach ($n in $l.Nodes) {
            @($n.ToNodeMissing).Count | Should -Be 0
            @($n.FromNodeMissing).Count | Should -Be 0
            $n.NodeFlag | Should -BeTrue
        }
    }
    It 'only a node is missing its flag: one change for that node, with no names to add' {
        Set-HVLinkDone -W $global:HVWorld
        $global:HVWorld.AD['AZL-N2'].Uac = [int64]4096
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        @($l.Changes).Count | Should -Be 1
        $l.Changes[0].Account | Should -Be 'AZL-N2'
        @($l.Changes[0].Add).Count | Should -Be 0
        $l.Changes[0].Flag | Should -BeTrue
        $l.Changes[0].Widens | Should -BeTrue -Because 'AZL-N2 already holds delegation targets and gets the flag'
    }
    It 'a node account with old Kerberos-only targets widens' {
        $global:HVWorld.AD['AZL-N2'].Targets = @('cifs/azl-n1')
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        (@($l.Changes | Where-Object Account -eq 'AZL-N2')[0]).Widens | Should -BeTrue
        (@($l.Changes | Where-Object Account -eq 'AZL-N1')[0]).Widens | Should -BeFalse
    }
    It 'a node whose account has no dnshostname in Active Directory gets the FQDN of the cluster domain for its row, and is not asked under it' {
        $global:HVWorld.AD['AZL-N1'].Dns = ''
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.Nodes[0].Fqdn | Should -Be 'azl-n1.corp.example'
        $l.Nodes[0].Unasked | Should -Be 'its computer account carries no full name in Active Directory, and a node is asked only under that name'
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { $ClassName -eq 'MSCluster_Cluster' -and $ComputerName -eq 'azl-n1.corp.example' }
        Should -Invoke New-CimSession -Times 0 -Exactly -ParameterFilter { "$ComputerName" -eq 'azl-n1.corp.example' }
        $l.Nodes[0].Facts.Known | Should -BeTrue -Because 'the ports and the facts are still read under the name of the cluster domain'
    }
    It 'the account flags of the host and of the nodes are carried for the trust notes' {
        $global:HVWorld.AD['HV-NODE-01'].Uac = [int64](4096 -bor 0x2000)
        $global:HVWorld.AD['AZL-N2'].Uac = [int64](4096 -bor 0x80000)
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        $l.HostUac | Should -Be (4096 -bor 0x2000)
        $l.Nodes[1].Uac | Should -Be (4096 -bor 0x80000)
    }
}

Describe 'Show-ClusterLink' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
    }

    It 'prints one row per node with the words open, CLOSED, on, OFF, set, to set' {
        Add-HVCluster -W $global:HVWorld -States @('0', '0', '1')
        $global:HVWorld.Ports['azl-n2.corp.example:445'] = $false
        $global:HVWorld.Nodes['azl-n1.corp.example'].Host.VirtualMachineMigrationEnabled = $false
        Set-HVLinkDone -W $global:HVWorld
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $true
        Mock Write-Table { $global:HVTbl = @($Rows) }
        Show-ClusterLink $l
        $t = @($global:HVTbl)
        $t.Count | Should -Be 3
        $t[0].'Live migration' | Should -Be 'OFF, Kerberos'
        $t[0].'TCP 6600' | Should -Be 'open'
        $t[0].'This host to node' | Should -Be 'set'
        $t[0].'Node to this host' | Should -Be 'set'
        $t[1].'TCP 445' | Should -Be 'CLOSED'
        $t[2].State | Should -Be 'Down'
        $t[2].'TCP 6600' | Should -Be '-'
        $t[2].'Live migration' | Should -Be '-'
        $t[0].System | Should -Be 'Microsoft Azure Stack HCI (25398)'
    }
    It 'says to set what is missing and "not read" when the facts were not read' {
        $l = Get-ClusterLink -Cfg $script:Cfg -Running $false
        Mock Write-Table { $global:HVTbl = @($Rows) }
        Show-ClusterLink $l
        $global:HVTbl[0].'This host to node' | Should -Be 'to set'
        $global:HVTbl[0].'Live migration' | Should -Be 'not read'
    }
}
