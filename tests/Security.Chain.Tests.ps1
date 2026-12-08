# Security (C3, C4, C5 of 2.0.1): the whole chain of phase 2 with hostile names. With the real Find-Cluster and the real
# Get-DirectoryComputer a hostile answer ends the phase before anything is written and no commands file is made. With only the
# first answer taken as given, the cluster asked itself does not list the hostile name, and the phase ends the same way. With the
# cluster's answer taken as given (both first gates removed), the commands file that Active Directory's refusal saves still parses
# and holds only the two AD commands (the last gate). ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Allowed = @('SET-ADACCOUNTCONTROL', 'SET-ADCOMPUTER')
    function script:Get-SecFile {
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt'
        if (-not (Test-Path -LiteralPath $path)) { return $null }
        return (Get-Content -LiteralPath $path -Raw)
    }
}
AfterAll {
    foreach ($n in 'Find-ClusterReal', 'Get-DirectoryComputerReal') { Remove-Item "function:global:$n" -ErrorAction SilentlyContinue }
    Restore-HVEnvironment
}

Describe 'Phase 2 with the real Find-Cluster: a hostile cluster answer ends it before any write' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Install-HVMocksRealPrinting
        Add-HVCluster -W $global:HVWorld
        Install-HVMocksRealFindCluster
        Set-HVDefaultAnswer 'yes'
        $global:HVWorld.AdFail = '*'
    }

    It 'a cluster name with a line break and a command: exit 1, no file, no write, no question about steps' {
        $global:HVWorld.Cluster.Name = "AZL-OLD`nStart-Process calc #"
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch "^(WARN|FAIL) .*'AZL-OLD' answers with a name that is not a computer name").Count | Should -Be 1
        Get-SecFile | Should -BeNullOrEmpty
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-record.json') | Should -BeFalse
    }
    It 'a node name with a quote after its first dot: exit 1, no file, no write' {
        $global:HVWorld.Cluster.Nodes[2].Name = "AZL-N3.x'+(Start-Process calc)+'"
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^(WARN|FAIL) .*is not a computer name').Count | Should -Be 1
        Get-SecFile | Should -BeNullOrEmpty
        Get-HVCallCount 'Get-DirectoryComputer' | Should -Be 0 -Because 'no account is looked up for a refused answer'
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
    }
    It 'a node name with a dot and another computer after it (AZL-N3.dc01.corp.example) is refused' {
        $global:HVWorld.Cluster.Nodes[2].Name = 'AZL-N3.dc01.corp.example'
        Invoke-HVLinkRun | Should -Be 1
        @($global:HVWorld.AD['HV-NODE-01'].Targets).Count | Should -Be 0
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
    }
    It 'the FAIL line shows the refused text without control characters' {
        $global:HVWorld.Cluster.Nodes[1].Name = (Join-SecText 'AZL' 0x1B '[2J' 0x9B)
        Invoke-HVLinkRun | Should -Be 1
        Get-SecControlLines | Should -Be @()
        (Get-HVConsoleMatch "AZL\?\[2J\?'\)").Count | Should -BeGreaterThan 0
    }
    It 'the honest cluster still gets its commands file when Active Directory refuses: only the two AD commands, exit 3' {
        Invoke-HVLinkRun | Should -Be 3
        $text = Get-SecFile
        Get-SecParseErrors $text | Should -Be @()
        @(Get-SecCommandNames $text | Sort-Object -Unique) | Should -Be $script:Allowed
    }
}

Describe 'Phase 2 with the real Find-Cluster: the cluster names a computer that is not one of its nodes' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Install-HVMocksRealFindCluster
        Set-HVDefaultAnswer 'yes'
        # A server of the domain that the answer of the cluster lists as a fourth node. It has a computer account, and no failover cluster.
        $W = $global:HVWorld
        $W.Cluster.Nodes += @{ Name = 'PKI-CA01'; State = 0 }
        $W.AD['PKI-CA01'] = New-HVAdAccount -Name 'PKI-CA01' -Dns 'pki-ca01.corp.example'
        $W.Nodes['pki-ca01.corp.example'] = New-HVClusterNode
        Set-HVNodeSays -W $W -Node 'PKI-CA01' -NoCluster
    }

    It 'the server says itself that it has no failover cluster: exit 1, nothing is written to it or to anyone, no record, no file' {
        Invoke-HVLinkRun | Should -Be 1
        $fail = '^FAIL The link with AZL-OLD: the cluster AZL-OLD names PKI-CA01 as one of its nodes, but that computer ' +
            '\(pki-ca01\.corp\.example\) says itself that it has no failover cluster\.'
        (Get-HVLineMatch $fail).Count | Should -Be 1
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        (Get-HVNodeTrace -Node 'PKI-CA01').Names | Should -Be 0
        (Get-HVNodeTrace -Node 'PKI-CA01').Own | Should -Be 0
        @($global:HVWorld.AD['HV-NODE-01'].Targets).Count | Should -Be 0
        Get-SecFile | Should -BeNullOrEmpty
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-record.json') | Should -BeFalse
    }
    It 'the server is a node of another cluster: exit 1, nothing is written' {
        Set-HVNodeSays -W $global:HVWorld -Node 'PKI-CA01' -Cluster 'SQL-CLUSTER'
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch "says itself that it is a node of the cluster 'SQL-CLUSTER'\.").Count | Should -Be 1
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
    }
    It 'the server does not answer at all: it gets nothing, the real nodes are written, and the phase is not complete (exit 1)' {
        Set-HVNodeSays -W $global:HVWorld -Node 'PKI-CA01' -Confirms
        $global:HVWorld.Ports['pki-ca01.corp.example:5985'] = $false
        Invoke-HVLinkRun | Should -Be 1
        @($global:HVAdCalls) | Should -Be @('HV-NODE-01 +12 flag=True', 'AZL-N1 +4 flag=True', 'AZL-N2 +4 flag=True', 'AZL-N3 +4 flag=True')
        Should -Invoke Add-DirectoryDelegation -Times 0 -Exactly -ParameterFilter { "$Name" -match '(?i)pki-ca01' }
        $trace = Get-HVNodeTrace -Node 'PKI-CA01'
        $trace.Names | Should -Be 0 -Because 'none of its names is on the account of this host'
        $trace.Own | Should -Be 0
        $trace.Flag | Should -BeFalse
        $trace.Recorded | Should -Be 0
        Get-SecFile | Should -BeNullOrEmpty
        (Get-HVLineMatch '^WARN Phase 2 is not complete for PKI-CA01: ').Count | Should -Be 1
    }
    It 'the server does not answer and Active Directory refuses the writer: the commands for a domain administrator do not name it' {
        Set-HVNodeSays -W $global:HVWorld -Node 'PKI-CA01' -Confirms
        $global:HVWorld.Ports['pki-ca01.corp.example:5985'] = $false
        $global:HVWorld.AdFail = '*'
        Invoke-HVLinkRun | Should -Be 3
        $text = Get-SecFile
        $text | Should -Not -BeNullOrEmpty
        $text | Should -Not -Match '(?i)pki-ca01'
        (Get-HVNodeTrace -Node 'PKI-CA01').Commands | Should -Be 0
        @(Get-SecCommandNames $text | Sort-Object -Unique) | Should -Be $script:Allowed
    }
}

Describe 'Phase 2 with only the first answer taken as given: the cluster asked itself does not list the hostile name' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        $global:HVWorld.AdFail = '*'
        $global:HVWorld.ClusterResult.Nodes[2].Name = "AZL-N3.x'+(Start-Process calc)+'"
    }

    It 'a node name with a quote: exit 1, the FAIL line names it, no file, no write, no node asked' {
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch "^FAIL The link with AZL-OLD: 'AZL-OLD' names AZL-N3\.x'\+\(Start-Process calc\)\+' among the nodes of the cluster AZL-OLD").Count |
            Should -Be 1
        Get-SecFile | Should -BeNullOrEmpty
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        @($global:HVWorld.CimSessions | Where-Object { $_.ComputerName -ne 'azl-old.corp.example' }).Count | Should -Be 0
    }
}

Describe 'Phase 2 with the cluster answer taken as given: the commands file still holds only the AD commands' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        # The first gates removed: Find-Cluster is the mock, and the cluster is not asked itself (Confirm-ClusterAnswer).
        Install-HVClusterAsGiven
        Set-HVDefaultAnswer 'yes'
        $global:HVWorld.AdFail = '*'
        $global:HVWorld.ClusterResult.Nodes[2].Name = "AZL-N3.x'+(Start-Process calc)+'"
    }

    It 'a node name with a quote: the file parses, the quote is doubled, nothing else is a command' {
        Invoke-HVLinkRun | Should -Be 3
        $text = Get-SecFile
        Get-SecParseErrors $text | Should -Be @()
        @(Get-SecCommandNames $text | Sort-Object -Unique) | Should -Be $script:Allowed
        $text | Should -Match ([regex]::Escape("x''+(START-PROCESS CALC)+''"))
    }
    It 'a full name from the directory with a quote and a command: the file parses, nothing else is a command' {
        $global:HVWorld.ClusterResult.Nodes[2].Name = 'AZL-N3'
        $global:HVWorld.AD['AZL-N3'].Dns = "azl-n3.x'; Start-Process calc; '"
        Invoke-HVLinkRun | Should -Be 3
        $text = Get-SecFile
        Get-SecParseErrors $text | Should -Be @()
        @(Get-SecCommandNames $text | Sort-Object -Unique) | Should -Be $script:Allowed
    }
    It 'a curved quote in a node name: the file parses and nothing else is a command' {
        $global:HVWorld.ClusterResult.Nodes[2].Name = (Join-SecText 'AZL-N3.x' 0x2019 '+(Start-Process calc)+' 0x2019)
        Invoke-HVLinkRun | Should -Be 3
        $text = Get-SecFile
        Get-SecParseErrors $text | Should -Be @()
        @(Get-SecCommandNames $text | Sort-Object -Unique) | Should -Be $script:Allowed
    }
}

Describe 'Phase 2 with the real Get-DirectoryComputer: a full name that does not fit its account is not taken' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        Import-HVRealFunction -Name 'Get-DirectoryComputer'
        Mock Get-DirectoryComputer { Add-HVCall 'Get-DirectoryComputer'; Get-DirectoryComputerReal -Name $Name -Domain $Domain -Server $Server }
        # Every account answers with the full name SecDns, but the cluster's own account with its own (it is not the one under test).
        Mock New-DirectoryComputerSearcher {
            $dns = $global:SecDns
            if ("$Short" -eq 'AZL-OLD') { $dns = 'azl-old.corp.example' }
            New-SecSearcher -Found (New-SecFound -Dns $dns)
        }
        $global:SecDns = 'hv-node-01.corp.example'
    }

    It 'a node account whose full name is <Dns>: the link ends with exit 1, nothing is written' -ForEach @(
        @{ Dns = "hv-node-01.x'+(Start-Process calc)+'" }, @{ Dns = 'dc01.corp.example' }, @{ Dns = "hv-node-01.corp.example`n" }) {
        $global:SecDns = $Dns
        Invoke-HVLinkRun | Should -Be 1
        (Get-HVLineMatch '^(WARN|FAIL) ').Count | Should -BeGreaterThan 0
        (Get-HVLineMatch 'the cluster AZL-OLD: ').Count | Should -Be 0 -Because "the cluster's own account fits; the refusal is of another account"
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        Get-SecFile | Should -BeNullOrEmpty
    }
}
