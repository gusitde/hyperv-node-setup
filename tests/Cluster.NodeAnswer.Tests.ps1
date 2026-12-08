# Each node says itself which cluster it is a node of (Cluster/NodeAnswer.ps1). Get-NodeClusterAnswer asks one node under the full
# name of its computer account (TCP 5985 first, then root\MSCluster over a session that demands Kerberos) and tells three answers
# apart: it confirms, it answers and does not confirm, it could not be asked. Only a yes is a confirmation. The session itself:
# Cluster.NodeKerberos.Tests.ps1. Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-NodeClusterAnswer: it confirms' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Ask = { Get-NodeClusterAnswer -Fqdn 'azl-n2.corp.example' -Cluster 'AZL-OLD' -Node 'AZL-N2' }
    }

    It 'yes, without a reason: asked once over a Kerberos session to its full name, in root\MSCluster and its name, after its port 5985 answered' {
        $a = & $script:Ask
        $a.Said | Should -Be 'yes'
        $a.Why | Should -Be ''
        $a.Open | Should -BeTrue
        Should -Invoke Test-TcpPort -Times 1 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n2.corp.example' -and $Port -eq 5985 }
        $made = { (@($ComputerName) -join '|') -eq 'azl-n2.corp.example' -and $Authentication -eq 'Kerberos' -and $OperationTimeoutSec -eq 30 }
        Should -Invoke New-CimSession -Times 1 -Exactly -ParameterFilter $made
        $asked = { -not $ComputerName -and @($CimSession)[0].ComputerName -eq 'azl-n2.corp.example' -and $Namespace -eq 'root\MSCluster' -and
            $ClassName -eq 'MSCluster_Cluster' }
        Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter $asked
        $name = { -not $ComputerName -and @($CimSession)[0].ComputerName -eq 'azl-n2.corp.example' -and $Namespace -eq 'root\cimv2' -and
            $ClassName -eq 'Win32_ComputerSystem' }
        Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter $name -Because 'the computer says its own name over the same session'
        foreach ($c in 'Test-TcpPort', 'New-CimSession', 'Remove-CimSession') { Get-HVCallCount $c | Should -Be 1 -Because $c }
        Get-HVCallCount 'Get-CimInstance' | Should -Be 2
        Test-HVCallOrder @('Test-TcpPort', 'New-CimSession', 'Get-CimInstance', 'Remove-CimSession') | Should -BeTrue
        $s = @(Get-HVCimSessions 'azl-n2.corp.example')
        $s.Count | Should -Be 1
        $s[0].Asked | Should -Be @('MSCluster_Cluster', 'Win32_ComputerSystem')
        $s[0].Removed | Should -BeTrue
    }
    It 'the name of the cluster is compared without regard to case: the node says <Says>' -ForEach @(@{ Says = 'azl-old' }, @{ Says = 'Azl-Old' }) {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Cluster $Says
        (& $script:Ask).Said | Should -Be 'yes'
    }
    It 'Set-HVNodeSays -Confirms brings the default back' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Cluster 'OTHER-CL'
        (& $script:Ask).Said | Should -Be 'no'
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Confirms
        (& $script:Ask).Said | Should -Be 'yes'
    }
}

Describe 'Get-NodeClusterAnswer: it answers and does not confirm' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Ask = { Get-NodeClusterAnswer -Fqdn 'azl-n2.corp.example' -Cluster 'AZL-OLD' -Node 'AZL-N2' }
    }

    It 'another cluster: no, and the reason says which' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Cluster 'OTHER-CL'
        $a = & $script:Ask
        $a.Said | Should -Be 'no'
        $a.Why | Should -Be "it is a node of the cluster 'OTHER-CL'"
        $a.Open | Should -BeTrue
    }
    It 'a name that only looks like the name of the cluster is another cluster: <Label>' -ForEach @(
        @{ Label = 'a soft hyphen at its end'; Code = 0xAD }, @{ Label = 'a zero-width space at its end'; Code = 0x200B }
        @{ Label = 'a line feed at its end'; Code = 0x0A }, @{ Label = 'one more letter'; Code = 0x58 }) {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Cluster ('AZL-OLD' + [string][char]$Code)
        $a = & $script:Ask
        $a.Said | Should -Be 'no'
        $a.Why | Should -Not -Match '[\x00-\x1F\x7F-\x9F]'
    }
    It 'what it answered is shown without control characters and cut at 60 characters' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Cluster (Join-SecText 'X' 0x1B '[2J' ('Z' * 200))
        $a = & $script:Ask
        $a.Said | Should -Be 'no'
        $a.Why | Should -Be ("it is a node of the cluster 'X?[2J" + ('Z' * 55) + "...'")
    }
    It 'no failover cluster there, told by the error number of a namespace that is not there (the text is not English): no' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -NoCluster
        $a = & $script:Ask
        $a.Said | Should -Be 'no'
        $a.Why | Should -Be 'it has no failover cluster'
        $a.Open | Should -BeTrue
    }
    It 'no failover cluster there, told by the English text alone: no' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Refuses -Message 'Invalid namespace '
        $a = & $script:Ask
        $a.Said | Should -Be 'no'
        $a.Why | Should -Be 'it has no failover cluster'
    }
    It 'asked for a cluster without a name, a node that names one does not confirm' {
        (Get-NodeClusterAnswer -Fqdn 'azl-n2.corp.example' -Cluster '' -Node 'AZL-N2').Said | Should -Be 'no'
    }
}

Describe 'Get-NodeClusterAnswer: it could not be asked' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Ask = { Get-NodeClusterAnswer -Fqdn 'azl-n2.corp.example' -Cluster 'AZL-OLD' -Node 'AZL-N2' }
    }

    It 'its port 5985 does not answer: no yes and no no, and the question is not sent' {
        $global:HVWorld.Ports['azl-n2.corp.example:5985'] = $false
        $a = & $script:Ask
        $a.Said | Should -BeExactly ''
        $a.Open | Should -BeFalse
        $a.Why | Should -Be 'it does not answer on Windows Remote Management (TCP 5985)'
        Get-HVCallCount 'Get-CimInstance' | Should -Be 0
        Get-HVCallCount 'New-CimSession' | Should -Be 0
    }
    It 'access refused, told by its error number (the text is not English): the reason names the account' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Refuses
        $a = & $script:Ask
        $a.Said | Should -BeExactly ''
        $a.Open | Should -BeTrue
        $a.Why | Should -Be 'it refuses the account CORP\hvadmin, which must be an administrator there'
    }
    It 'access refused, told by the English text alone' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Refuses -Message 'Access is denied.'
        (& $script:Ask).Why | Should -Be 'it refuses the account CORP\hvadmin, which must be an administrator there'
    }
    It 'a time-out or another failure: the reason is the first line of the failure' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Refuses -Message "The operation timed out.`nsecond line"
        $a = & $script:Ask
        $a.Said | Should -BeExactly ''
        $a.Why | Should -Be 'the question failed: The operation timed out.'
    }
    It 'a very long failure is cut at 200 characters' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Refuses -Message ('x' * 500)
        $a = & $script:Ask
        $a.Said | Should -BeExactly ''
        $a.Why | Should -Be ('the question failed: ' + ('x' * 200))
    }
    It 'an answer that names no cluster is no yes and no no' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Cluster ''
        $a = & $script:Ask
        $a.Said | Should -BeExactly ''
        $a.Why | Should -Be 'its answer names no cluster'
        $empty = Get-NodeClusterAnswer -Fqdn 'azl-n2.corp.example' -Cluster '' -Node 'AZL-N2'
        $empty.Said | Should -BeExactly '' -Because 'two empty names are no confirmation'
    }
    It 'no full name from Active Directory: it is not asked at all, under no other name' {
        $a = Get-NodeClusterAnswer -Fqdn '' -Cluster 'AZL-OLD' -Node 'AZL-N2'
        $a.Said | Should -BeExactly ''
        $a.Open | Should -BeNullOrEmpty
        $a.Why | Should -Be 'its computer account carries no full name in Active Directory, and a node is asked only under that name'
        Get-HVCallCount 'Test-TcpPort' | Should -Be 0
        Get-HVCallCount 'Get-CimInstance' | Should -Be 0
        Get-HVCallCount 'New-CimSession' | Should -Be 0
    }
}

Describe 'The words about a node that did not confirm' {
    It 'Get-NodeDenialError names the cluster, the node, the computer that was asked and what it answered, and says what to do' {
        $text = Get-NodeDenialError -Node 'AZL-N2' -Fqdn 'azl-n2.corp.example' -Cluster 'AZL-OLD' -Why 'it has no failover cluster'
        $text | Should -Be ('the cluster AZL-OLD names AZL-N2 as one of its nodes, but that computer (azl-n2.corp.example) says itself that it has ' +
            'no failover cluster. So the cluster named a computer that does not belong to it: nothing more is read from this cluster, and nothing ' +
            'is written. Have the cluster looked at before anything else.')
    }
    It 'Get-LinkLeftOutText says who could not be asked what, and why' {
        $link = @{ Cluster = @{ Name = 'AZL-OLD' } }
        $node = [pscustomobject]@{ Name = 'AZL-N2'; Unasked = 'it does not answer on Windows Remote Management (TCP 5985)' }
        Get-LinkLeftOutText -Link $link -Node $node |
            Should -Be 'AZL-N2 could not be asked whether it is a node of AZL-OLD (it does not answer on Windows Remote Management (TCP 5985))'
    }
    It 'Get-NodeAskFault: <Label>' -ForEach @(
        @{ Label = 'the number of access refused'; Id = 'HRESULT 0x80070005,x'; Message = 'Zugriff verweigert'
            Want = 'it refuses the account CORP\hvadmin, which must be an administrator there' }
        @{ Label = 'another number'; Id = 'HRESULT 0x80338126,x'; Message = 'WinRM kann nicht'; Want = 'the question failed: WinRM kann nicht' }
        @{ Label = 'no message at all'; Id = 'x'; Message = ''; Want = 'the question failed: ' }) {
        Mock Get-CurrentAccount { 'CORP\hvadmin' }
        Get-NodeAskFault -Problem (New-HVCimError -Message $Message -ErrorId $Id) | Should -Be $Want
    }
}
