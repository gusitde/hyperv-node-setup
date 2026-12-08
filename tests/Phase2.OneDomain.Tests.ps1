# Phase 2 writes delegation only to the accounts of the nodes themselves, and only when the cluster's computers are in the
# Active Directory domain of this host. In another domain, or when the domain of the cluster cannot be read (Find-Cluster gives
# AdDomain), the phase stops before any account is looked up or written. Equal domain and another DNS suffix: linked normally.
# Get-ComputerAdDomain reads the domain of a computer. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Sentence = '^FAIL The link with AZL-OLD: the cluster AZL-OLD is in the domain hci\.example, this host in corp\.example: ' +
        'this kind of constrained delegation works only inside one domain$'
    # The nodes as the cluster names them (domain <Suffix>) and the accounts of corp.example under the same short names.
    $script:SetCluster = {
        param([string]$AdDomain, [string]$Suffix, [string]$AccountSuffix = 'corp.example')
        $W = $global:HVWorld
        $rows = @('AZL-N1', 'AZL-N2', 'AZL-N3') | ForEach-Object { [pscustomobject]@{ Name = $_; Fqdn = "$($_.ToLower()).$Suffix"; State = 'Up' } }
        $W.ClusterResult = @{ Error = ''; Name = 'AZL-OLD'; Fqdn = "azl-old.$Suffix"; Domain = $Suffix; AdDomain = $AdDomain; Nodes = $rows }
        foreach ($n in 'AZL-N1', 'AZL-N2', 'AZL-N3') { $W.AD[$n].Dns = "$($n.ToLower()).$AccountSuffix" }
    }
}
AfterAll { Clear-HVExtraReview; Restore-HVEnvironment }

Describe 'Phase 2: the cluster is in another Active Directory domain' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Install-HVMocksExtraReview
        Add-HVCluster -W $global:HVWorld
        & $script:SetCluster 'hci.example' 'hci.example'
        Set-HVDefaultAnswer 'yes'
    }

    It 'stops with the one-domain sentence: exit 1, nothing written, no question asked' {
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch $script:Sentence).Count | Should -Be 1
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^OK Phase 2 is complete').Count | Should -Be 0
    }
    It 'no account of a node is looked up before the stop: the accounts of corp.example under the same short names are not read' {
        Invoke-HVLinkRun | Should -Be 1
        Should -Invoke Get-DirectoryComputer -Times 0 -ParameterFilter { $Name -like 'AZL-N*' }
        Get-HVCallCount 'Get-DirectoryComputer' | Should -Be 0
    }
    It 'the accounts of corp.example keep their delegation and their flags' {
        Invoke-HVLinkRun | Should -Be 1
        foreach ($n in 'AZL-N1', 'AZL-N2', 'AZL-N3', 'HV-NODE-01') {
            @($global:HVWorld.AD[$n].Targets).Count | Should -Be 0 -Because $n
            [int64]$global:HVWorld.AD[$n].Uac | Should -Be 4096 -Because $n
        }
    }
    It 'Get-ClusterLink returns the sentence as its error, with no row and no change' {
        $link = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true
        $link.Error | Should -Match 'is in the domain hci\.example, this host in corp\.example'
        @($link.Nodes).Count | Should -Be 0
        @($link.Changes).Count | Should -Be 0
    }
    It 'the domain is compared without regard to case' {
        & $script:SetCluster 'CORP.Example' 'corp.example'
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 4
    }
}

Describe 'Phase 2: the Active Directory domain of the cluster cannot be read' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Install-HVMocksExtraReview
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        $script:Unread = '^FAIL The link with AZL-OLD: the Active Directory domain of the cluster AZL-OLD could not be read ' +
            '\(its computers did not say which domain they are in\)\. The link is made only when it is the domain of this host ' +
            '\(corp\.example\): nothing was looked up or written\. Choose phase 2 again; when it stays so, check that your account ' +
            'may read WMI on the cluster nodes$'
    }

    It 'whatever the names say, the phase stops: other suffix on the cluster side, exit 1, nothing looked up, nothing written' {
        & $script:SetCluster '' 'hci.example'
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch $script:Unread).Count | Should -Be 1
        Get-HVCallCount 'Get-DirectoryComputer' | Should -Be 0
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'the same full names on both sides do not help: the same line, exit 1, nothing written' {
        & $script:SetCluster '' 'corp.example'
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch $script:Unread).Count | Should -Be 1
        @($global:HVAdCalls).Count | Should -Be 0
        (Get-HVLineMatch '^OK Phase 2 is complete').Count | Should -Be 0
    }
    It 'no question is asked and the accounts keep their delegation and their flags' {
        & $script:SetCluster '' 'corp.example'
        Invoke-HVLinkRun | Should -Be 1
        foreach ($n in 'AZL-N1', 'AZL-N2', 'AZL-N3', 'HV-NODE-01') {
            @($global:HVWorld.AD[$n].Targets).Count | Should -Be 0 -Because $n
            [int64]$global:HVWorld.AD[$n].Uac | Should -Be 4096 -Because $n
        }
    }
}

Describe 'Phase 2: the same domain and another DNS suffix is linked normally' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Install-HVMocksExtraReview
        Add-HVCluster -W $global:HVWorld
        & $script:SetCluster 'corp.example' 'hci.corp.example'
        Set-HVDefaultAnswer 'yes'
    }

    It 'the domains are equal, the full names differ: no stop, four accounts written, exit 0' {
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 4
        (Get-HVLineMatch 'may belong to another computer').Count | Should -Be 0
        (Get-HVLineMatch '^OK Phase 2 is complete').Count | Should -Be 1
    }
    It 'the node is reached under the name its account gives (the checks go to the dNSHostName)' {
        $link = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true
        $link.Error | Should -BeExactly ''
        @($link.Nodes | ForEach-Object Fqdn) | Should -Be @('azl-n1.corp.example', 'azl-n2.corp.example', 'azl-n3.corp.example')
    }
}

Describe 'Get-ComputerAdDomain and Find-Cluster: the domain of the cluster computers' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Add-HVCluster -W $global:HVWorld
        Import-HVRealFunction -Name 'Find-Cluster'
    }
    AfterAll { Remove-Item 'function:global:Find-ClusterReal' -ErrorAction SilentlyContinue }

    It 'the domain of the computer, in lower case, read from Win32_ComputerSystem of that computer' {
        Mock Get-CimInstance { [pscustomobject]@{ Domain = 'HCI.Example' } } -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }
        Get-ComputerAdDomain -Name 'AZL-OLD' | Should -BeExactly 'hci.example'
        Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' -and $ComputerName -eq 'AZL-OLD' }
    }
    It 'a read that fails gives an empty text, not an error' {
        Mock Get-CimInstance { throw 'The RPC server is unavailable' } -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }
        Get-ComputerAdDomain -Name 'AZL-OLD' | Should -BeExactly ''
    }
    It 'Find-Cluster carries the domain of the cluster computers as AdDomain' {
        Mock Get-CimInstance { [pscustomobject]@{ Domain = 'HCI.Example' } } -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }
        $r = Find-ClusterReal -Name 'AZL-OLD'
        $r.AdDomain | Should -BeExactly 'hci.example'
        $r.Error | Should -BeExactly ''
    }
    It 'Find-Cluster with an unreadable domain gives AdDomain empty and still names the nodes' {
        Mock Get-CimInstance { throw 'The RPC server is unavailable' } -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }
        $r = Find-ClusterReal -Name 'AZL-OLD'
        $r.AdDomain | Should -BeExactly ''
        @($r.Nodes).Count | Should -Be 3
    }
}
