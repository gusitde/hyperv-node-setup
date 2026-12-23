# Step 3 reads the link too, so every node is asked itself there as well. A node that the cluster shows as Up and that answers and
# does not confirm is the error of the link: step 3 does not read that cluster (task 3.2 fails, nothing of a node is scanned, nothing
# is saved). A node in another state that does so is left out of the link, and step 3 scans the others. A node that could not be
# asked changes nothing in the scan: step 3 writes nothing to Active Directory, and it scans the node as before. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Step 3: a node that answers and does not confirm' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        Set-HVAnswers @('n')
    }

    It '<Label>: the cluster is not read, task 3.2 fails with the reason, exit 3, and nothing is saved' -ForEach @(
        @{ Label = 'it names another cluster'; Says = "it is a node of the cluster 'OTHER-CL'" }
        @{ Label = 'it has no failover cluster'; Says = 'it has no failover cluster' }) {
        if ($Label -like '*another*') { Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Cluster 'OTHER-CL' }
        else { Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -NoCluster }
        Invoke-HVTestScan | Should -Be 3
        $reason = Get-NodeDenialError -Node 'AZL-N2' -Fqdn 'azl-n2.corp.example' -Cluster 'AZL-OLD' -Why $Says
        @($global:HVLines | Where-Object { $_ -ceq "FAIL The cluster: $reason" }).Count | Should -Be 1
        $step = "FAIL Task 3.2 The cluster failed: the task ran, but its result is not there: the cluster could not be read: $reason"
        @($global:HVLines | Where-Object { $_ -ceq $step }).Count | Should -Be 1
        (Get-HVConsoleMatch '^  3\.2 +The cluster +FAIL +\d\d:\d\d').Count | Should -Be 1
        (Get-HVConsoleMatch '^  3\.(3|4|5) +.* LEFT').Count | Should -Be 3
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.scan.json') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.vms.csv') | Should -BeFalse
    }
    It 'a node that the cluster shows as Down and that has no failover cluster: the others are scanned, exit 0, the scan is saved' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'DownNo'
        Invoke-HVTestScan | Should -Be 0
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 0
        (Get-HVLineMatch '^WARN AZL-N2 is Down: its VMs are not scanned\.$').Count | Should -Be 1
        (Get-HVLineMatch '^INFO AZL-N[13]: \d+ VM\(s\)$').Count | Should -Be 2
        Should -Invoke Get-VM -Times 0 -Exactly -ParameterFilter { "$ComputerName" -like 'azl-n2*' }
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.scan.json') | Should -BeTrue
        @($global:HVAdCalls).Count | Should -Be 0
    }
    It 'no VM of any node is read, also not of the nodes that confirmed before it, and nothing is changed' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -NoCluster
        Invoke-HVTestScan | Should -Be 3
        Should -Invoke Get-VM -Times 0 -Exactly -ParameterFilter { "$ComputerName" -like 'azl-n*' }
        (Get-HVLineMatch '^INFO AZL-N\d: \d+ VM\(s\)$').Count | Should -Be 0
        Should -Invoke Get-DirectoryComputer -Times 0 -Exactly -ParameterFilter { $Name -eq 'AZL-N3' }
        @(Get-HVChangeCalls).Count | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
    }
}

Describe 'Step 3: a node that could not be asked' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        Set-HVAnswers @('n')
    }

    It 'a node that refuses the question but lets its VMs be read is scanned as before: exit 0, three nodes scanned' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Refused'
        Invoke-HVTestScan | Should -Be 0
        (Get-HVLineMatch '^INFO AZL-N2: 2 VM\(s\)$').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: AZL-OLD: 3 of 3 node\(s\) scanned, 7 VM\(s\)$').Count | Should -Be 1
        @($global:HVAdCalls).Count | Should -Be 0
    }
    It 'a node that does not answer on TCP 5985: its port is tried once, by the question, and the scan says once that it could not be scanned' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Port'
        Invoke-HVTestScan | Should -Be 1
        Should -Invoke Test-TcpPort -Times 1 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n2.corp.example' -and $Port -eq 5985 }
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n2.corp.example' }
        Should -Invoke New-CimSession -Times 0 -Exactly -ParameterFilter { "$ComputerName" -eq 'azl-n2.corp.example' }
        $fail = '^FAIL AZL-N2 could not be scanned \(it does not answer on Windows Remote Management \(TCP 5985\)\): ' +
            'its VMs are missing from the scan\.$'
        (Get-HVLineMatch $fail).Count | Should -Be 1
    }
    It 'the scan file keeps what the link says of the delegation of a node that is left out: missing both ways' {
        $W = $global:HVWorld
        $W.AD['HV-NODE-01'].Targets = @($W.AD['HV-NODE-01'].Targets | Where-Object { $_ -notmatch '(?i)azl-n2' })
        $W.AD['AZL-N2'].Targets = @()
        Set-HVNodeUnasked -W $W -Node 'AZL-N2' -Kind 'Refused'
        Invoke-HVTestScan | Should -Be 0
        $n2 = @((Read-HVScanJson).nodes | Where-Object { $_.name -eq 'AZL-N2' })[0]
        $n2.delegationTo | Should -BeFalse
        $n2.delegationFrom | Should -BeFalse
        $n2.scanned | Should -BeTrue
        $n1 = @((Read-HVScanJson).nodes | Where-Object { $_.name -eq 'AZL-N1' })[0]
        $n1.delegationTo | Should -BeTrue
    }
    # S-EDIT-3 The scan says of each node whether it runs the other edition of Windows.
    # Given a cluster of Azure Local and this host with Windows Server, and then the same cluster with this host's own edition;
    # When step 3 scans; Then each node of the scan file says twoEditions true, and then false; So that the report of step 4
    # knows how a VM moves; As measured by the nodes of HyperV-Node.scan.json.
    It 'S-EDIT-3: the scan file says of each node whether it and this host are two editions of Windows' {
        Set-HVTwoEditions -W $global:HVWorld
        Invoke-HVTestScan | Should -Be 0
        @((Read-HVScanJson).nodes | Where-Object { $_.twoEditions -eq $true }).Count | Should -Be 3
        Set-HVAnswers @('n')
        Set-HVTwoEditions -W $global:HVWorld -HostSku 406
        Invoke-HVTestScan | Should -Be 0
        @((Read-HVScanJson).nodes | Where-Object { $_.twoEditions -eq $false }).Count | Should -Be 3
    }
}
