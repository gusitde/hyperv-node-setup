# Finding the cluster (read only): Get-ClusterReadError turns a failed read into a sentence an administrator can act on
# (the error id carries the number, so the answer is the same in every language of Windows), and the real Find-Cluster
# asks root\MSCluster, names the nodes and, after a DNS miss or a refused Kerberos, adds the Azure Local machines that
# Active Directory knows.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Give = "Give the cluster's network name (the one Failover Cluster Manager and Get-Cluster show, not its name in Azure), " +
        'or the name of one of its nodes.'
}
AfterAll { Restore-HVEnvironment }

Describe 'Get-ClusterReadError' {
    BeforeEach { Reset-HV; Install-HVMocks }

    It 'a name not found: <Msg>' -ForEach @(
        @{ Msg = 'The WinRM client cannot process the request because the server name cannot be resolved.' }
        @{ Msg = 'No such host is known' }, @{ Msg = 'name could not be resolved' }, @{ Msg = 'error 0x803381B9' }
        @{ Msg = 'Cannot find the computer AZL-X.' }, @{ Msg = 'error 0x80070035' }
    ) {
        Get-ClusterReadError -Name 'AZL-X' -Message $Msg | Should -Be "'AZL-X' was not found in DNS or Active Directory. $script:Give"
    }
    It 'the error id carries the number: <Id> gives the same answer with a message in another language' -ForEach @(
        @{ Id = '0x80070005'; Part = 'refuses the account CORP\\hvadmin' }
        @{ Id = '0x8004100E'; Part = 'is not a failover cluster' }
        @{ Id = '0x80070035'; Part = 'was not found in DNS or Active Directory' }
        @{ Id = '0x803381B9'; Part = 'was not found in DNS or Active Directory' }
    ) {
        $e = Get-ClusterReadError -Name 'AZL-X' -Message 'Der Zugriff wurde verweigert, bitte pruefen' -ErrorId "HRESULT $Id,Microsoft.Management"
        $e | Should -Match $Part
        $e | Should -Not -Match 'could not be read'
    }
    It 'access denied names the signed-in account' {
        $want = "'AZL-X' refuses the account CORP\hvadmin: it must be an administrator on the cluster nodes."
        Get-ClusterReadError -Name 'AZL-X' -Message 'Access is denied.' | Should -Be $want
        Get-ClusterReadError -Name 'AZL-X' -Message 'x 0x80070005' | Should -Match 'refuses the account'
    }
    It 'invalid namespace: not a failover cluster' {
        $want = "'AZL-X' answers, but it is not a failover cluster (no cluster service there)."
        Get-ClusterReadError -Name 'AZL-X' -Message 'Invalid namespace' | Should -Be $want
    }
    It 'an address as the name gives the sentence about a name' {
        $e = Get-ClusterReadError -Name '10.10.50.7' -Message 'anything'
        $e | Should -Be "'10.10.50.7' is an address: Windows Remote Management signs in by name only. $script:Give"
    }
    It 'TrustedHosts gives the sentence about the domain, with the first line of the message' {
        $e = Get-ClusterReadError -Name 'AZL-X' -Message "The TrustedHosts list does not contain it`nsecond line"
        $e | Should -Be ("This host cannot sign in to 'AZL-X' with Kerberos: is this host in the domain, " +
            'and are you signed in with a domain account? (The TrustedHosts list does not contain it)')
        Get-ClusterReadError -Name 'AZL-X' -Message 'the computer is not joined to a domain' | Should -Match '^This host cannot sign in to'
    }
    It 'WinRM / firewall problems say TCP 5985 and keep the message' {
        $e = Get-ClusterReadError -Name 'AZL-X' -Message 'WS-Management service cannot process the request'
        $e | Should -Match 'does not answer on Windows Remote Management \(TCP 5985\)'
        $e | Should -Match 'WS-Management service cannot process'
        Get-ClusterReadError -Name 'AZL-X' -Message 'x' -ErrorId '0x80338126' | Should -Match 'TCP 5985'
    }
    It 'anything else: could not be read with the first line only, cut at 300 characters' {
        Get-ClusterReadError -Name 'AZL-X' -Message "Strange fault`nsecond line" | Should -Be "'AZL-X' could not be read: Strange fault"
        (Get-ClusterReadError -Name 'AZL-X' -Message ('x' * 500)).Length | Should -Be ("'AZL-X' could not be read: ".Length + 300)
    }
}

Describe 'Find-Cluster (the real function)' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Add-HVCluster -W $global:HVWorld
        Import-HVRealFunction -Name 'Find-Cluster'
    }
    AfterAll { Remove-Item 'function:global:Find-ClusterReal' -ErrorAction SilentlyContinue }

    It 'asks MSCluster_Cluster and MSCluster_Node in root\MSCluster of the name given' {
        $r = Find-ClusterReal -Name 'AZL-OLD'
        $ns = 'root\MSCluster'
        foreach ($class in 'MSCluster_Cluster', 'MSCluster_Node') {
            Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter { $ClassName -eq $class -and $ComputerName -eq 'AZL-OLD' -and $Namespace -eq $ns }
        }
        $r.Error | Should -BeExactly ''
    }
    It 'name upper case, FQDN lower case, the domain, the nodes with their FQDN and state words' {
        $global:HVWorld.Cluster.Nodes = @(@{ Name = 'azl-n2'; State = 1 }, @{ Name = 'AZL-N1'; State = 0 }, @{ Name = 'AZL-N3'; State = 2 },
            @{ Name = 'AZL-N4'; State = 3 }, @{ Name = 'AZL-N5'; State = 9 })
        $r = Find-ClusterReal -Name 'azl-n1'
        $r.Name | Should -BeExactly 'AZL-OLD'
        $r.Fqdn | Should -BeExactly 'azl-old.corp.example'
        $r.Domain | Should -Be 'corp.example'
        @($r.Nodes | ForEach-Object Name) | Should -Be @('AZL-N1', 'AZL-N2', 'AZL-N3', 'AZL-N4', 'AZL-N5')
        @($r.Nodes | ForEach-Object State) | Should -Be @('Up', 'Down', 'Paused', 'Joining', 'Unknown')
        $r.Nodes[1].Fqdn | Should -Be 'azl-n2.corp.example'
    }
    It 'an error is mapped by Get-ClusterReadError; a DNS miss adds the Azure Local machines of Active Directory' {
        $global:HVWorld.ClusterCimThrow = 'No such host is known'
        $global:HVWorld.AdClusterMachines = @('AZL-N1', 'AZL-N2')
        $r = Find-ClusterReal -Name 'TYPO'
        $r.Error | Should -Match "^'TYPO' was not found in DNS or Active Directory\."
        $r.Error | Should -Match 'Azure Local machines that Active Directory knows: AZL-N1, AZL-N2\.$'
        $r.Nodes.Count | Should -Be 0
        $global:HVWorld.AdClusterMachines = @()
        (Find-ClusterReal -Name 'TYPO').Error | Should -Not -Match 'Active Directory knows'
        Get-HVCallCount 'Get-DirectoryClusterMachines' | Should -Be 2
        $global:HVWorld.ClusterCimThrow = 'Access is denied.'
        (Find-ClusterReal -Name 'AZL-OLD').Error | Should -Match 'refuses the account'
        Get-HVCallCount 'Get-DirectoryClusterMachines' | Should -Be 2 -Because 'an account that is refused needs no other name'
    }

    # S-FIND-1 A cluster that does not answer under its own name: the wizard says which name to type.
    #   Given   a cluster whose own network name refuses Kerberos (0x80090322), and two Azure Local machines in Active Directory,
    #   When    the wizard asks it under that name,
    #   Then    the sentence says why it did not answer, asks for the name of a node, and names those two machines,
    #   So that the person types a name that works and does not have to look for one,
    #   As measured by the sentence.
    It 'S-FIND-1: the own name of a cluster that refuses Kerberos gives the machines whose names can be typed instead' {
        $global:HVWorld.ClusterCimThrow = New-HVCimError -Message 'Ein Sicherheitsfehler' -ErrorId 'HRESULT 0x80090322,Cim'
        $global:HVWorld.AdClusterMachines = @('AZL-N1', 'AZL-N2')
        $e = (Find-ClusterReal -Name 'AZL-OLD').Error
        $e | Should -Match "^'AZL-OLD' could not be asked with Kerberos \(0x80090322\)"
        $e | Should -Match 'not every cluster answers under it: give the name of one of its nodes\.'
        $e | Should -Match 'Azure Local machines that Active Directory knows: AZL-N1, AZL-N2\.$'
        $e | Should -Not -Match 'always'
    }
    It 'a read error in another language is mapped by its error id: <Id>' -ForEach @(
        @{ Id = '0x80070035'; Part = "^'AZL-X' was not found in DNS or Active Directory\..*Active Directory knows: AZL-N1\.$" }
        @{ Id = '0x803381B9'; Part = "^'AZL-X' was not found in DNS or Active Directory\..*Active Directory knows: AZL-N1\.$" }
        @{ Id = '0x80070005'; Part = "^'AZL-X' refuses the account" }
        @{ Id = '0x8004100E'; Part = "^'AZL-X' answers, but it is not a failover cluster" }
    ) {
        $global:HVWorld.AdClusterMachines = @('AZL-N1')
        $global:HVWorld.ClusterCimThrow = New-HVCimError -Message 'Der Computer wurde nicht gefunden' -ErrorId "HRESULT $Id,Cim"
        (Find-ClusterReal -Name 'AZL-X').Error | Should -Match $Part
    }
    It '"Cannot find the computer" gives the DNS sentence and the machines that Active Directory knows' {
        $global:HVWorld.ClusterCimThrow = 'Cannot find the computer AZL-X.'
        $global:HVWorld.AdClusterMachines = @('AZL-N1', 'AZL-N2', 'AZL-N3')
        $e = (Find-ClusterReal -Name 'AZL-X').Error
        $e | Should -Be ("'AZL-X' was not found in DNS or Active Directory. $script:Give " +
            'Azure Local machines that Active Directory knows: AZL-N1, AZL-N2, AZL-N3.')
    }
    It 'an answer without nodes is an error' {
        $global:HVWorld.Cluster.Nodes = @()
        (Find-ClusterReal -Name 'AZL-OLD').Error | Should -Be "'AZL-OLD' answers, but named no cluster nodes."
    }
}
