# The wizard never changes a cluster node. A node is a server whose cluster service (ClusSvc) is there and not disabled, also when
# the service is stopped. Get-LocalClusterState gives State none | node | silent | unread (with Name and Why); Test-ThisIsClusterNode
# says so with one of three FAIL lines. Phase 1 and "Prepare the test VM" stop on it with exit code 1, before anything is read
# further; phases 3 and 4 only read and are not stopped.
# The cluster service is the world key ClusterService ('' | Running | Stopped | StoppedManual | Disabled); ServicesThrow makes the
# service list unreadable. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Clear-HVExtraReview; Restore-HVEnvironment }

Describe 'Get-LocalClusterState and Test-ThisIsClusterNode' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraReview
        Add-HVCluster -W $global:HVWorld
        $script:AsksCluster = { $Namespace -eq 'root\MSCluster' }
        $script:Silent = '^FAIL This server has the cluster service of a failover cluster node, and no cluster answers on it \(the service is ' +
            'stopped, or the server left its cluster without being cleared\)\. The wizard never changes a cluster node\. If this server is in ' +
            'no cluster any more, clear its old cluster setup first \(Clear-ClusterNode -Force\), then start the wizard again\.$'
    }

    It 'no cluster service: state none, and the cluster is not asked' {
        (Get-LocalClusterState).State | Should -Be 'none'
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter $script:AsksCluster
    }
    It 'a cluster service that is disabled (the feature is there, the server is in no cluster) is no cluster node' {
        $global:HVWorld.ClusterService = 'Disabled'
        (Get-LocalClusterState).State | Should -Be 'none'
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter $script:AsksCluster
        Test-ThisIsClusterNode | Should -BeFalse
    }
    It 'the cluster service runs: state node with the name of the cluster, read from root\MSCluster of this server' {
        $global:HVWorld.ClusterService = 'Running'
        $r = Get-LocalClusterState
        $r.State | Should -Be 'node'; $r.Name | Should -BeExactly 'AZL-OLD'
        Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter { $Namespace -eq 'root\MSCluster' -and $ClassName -eq 'MSCluster_Cluster' }
    }
    It 'a stopped service (start mode <Mode>) whose cluster does not answer is silent, with no name' -ForEach @(
        @{ Mode = 'Auto'; Service = 'Stopped' }, @{ Mode = 'Manual'; Service = 'StoppedManual' }
    ) {
        $global:HVWorld.ClusterService = $Service
        $global:HVWorld.ClusterCimThrow = 'Invalid namespace'
        $r = Get-LocalClusterState
        $r.State | Should -Be 'silent'; $r.Name | Should -BeExactly ''
        Test-ThisIsClusterNode | Should -BeTrue
        (Get-HVLineMatch $script:Silent).Count | Should -Be 1
    }
    It 'the silent FAIL line names the way out: Clear-ClusterNode -Force' {
        $global:HVWorld.ClusterService = 'Stopped'
        $global:HVWorld.ClusterCimThrow = 'Invalid namespace'
        $null = Test-ThisIsClusterNode
        (Get-HVLineMatch 'Clear-ClusterNode -Force').Count | Should -Be 1
        (Get-HVLineMatch '^FAIL').Count | Should -Be 1
    }
    It 'the services cannot be read: state unread with the reason, and the third FAIL line' {
        $global:HVWorld.ServicesThrow = 'Access is denied.'
        $r = Get-LocalClusterState
        $r.State | Should -Be 'unread'; $r.Why | Should -Be 'Access is denied.'
        Test-ThisIsClusterNode | Should -BeTrue
        $want = 'FAIL It could not be read whether this server is a node of a failover cluster (Access is denied.). ' +
            'The wizard never changes a cluster node, so nothing is done here until that can be read.'
        $global:HVLines | Should -Contain $want
        (Get-HVLineMatch '^FAIL').Count | Should -Be 1
    }
    It 'the cluster service is looked up by its name among the services of this server' {
        $global:HVWorld.Services = @([pscustomobject]@{ Name = 'Spooler'; State = 'Running'; StartMode = 'Auto'; PathName = 'C:\Windows\System32\spoolsv.exe' })
        (Get-LocalClusterState).State | Should -Be 'none'
    }
    It 'Test-ThisIsClusterNode: false and silent on an ordinary server' {
        Test-ThisIsClusterNode | Should -BeFalse
        (Get-HVLineMatch '^FAIL').Count | Should -Be 0
    }
    It 'Test-ThisIsClusterNode: true, with the FAIL line that names the cluster' {
        $global:HVWorld.ClusterService = 'Running'
        Test-ThisIsClusterNode | Should -BeTrue
        $want = 'FAIL This server is a node of the failover cluster AZL-OLD. The wizard never changes a cluster node: ' +
            'start it on the server that becomes the Hyper-V node.'
        (Get-HVLineMatch '^FAIL').Count | Should -Be 1
        $global:HVLines | Should -Contain $want
    }
}

Describe 'Phase 1 and "Prepare the test VM" on a cluster node' {
    BeforeEach {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        Install-HVMocksExtraReview
        Add-HVCluster -W $global:HVWorld
        $global:HVWorld.ClusterService = 'Running'
        Set-HVDefaultAnswer 'yes'
        $script:Iso = New-HVIso -Dir (Get-HVFolder)
    }

    It 'phase 1: the FAIL line, exit 1, nothing read further, no question, no change' {
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })) | Should -Be 1
        (Get-HVLineMatch '^FAIL This server is a node of the failover cluster AZL-OLD\.').Count | Should -Be 1
        Get-HVCallCount 'Get-Disk' | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVConsoleMatch '^==== DISKS').Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'phase 1 through the launcher: exit 1, the first page notes it as not complete' {
        $bound = @{ Phase = 1; SwitchName = 'ExtSwitch'; NetAdapterName = @('1'); IsoPath = $script:Iso }
        Get-HVExit (Invoke-HyperVNode -Bound $bound) | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Read-PhaseState)['1'].code | Should -Be 1
    }
    It 'phase 1 on a node whose cluster service is stopped: the FAIL line, exit 1, no change' {
        $global:HVWorld.ClusterService = 'Stopped'
        $global:HVWorld.ClusterCimThrow = 'Invalid namespace'
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })) | Should -Be 1
        (Get-HVLineMatch '^FAIL This server has the cluster service of a failover cluster node').Count | Should -Be 1
        Get-HVCallCount 'Get-Disk' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'phase 1 where the services cannot be read: the third FAIL line, exit 1, no change' {
        $global:HVWorld.ClusterService = ''
        $global:HVWorld.ServicesThrow = 'Access is denied.'
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })) | Should -Be 1
        (Get-HVLineMatch '^FAIL It could not be read whether this server is a node').Count | Should -Be 1
        Get-HVCallCount 'Get-Disk' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'the same server without the cluster service goes on to read its disks' {
        $global:HVWorld.ClusterService = ''
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })
        Get-HVCallCount 'Get-Disk' | Should -BeGreaterThan 0
        (Get-HVLineMatch 'node of the failover cluster').Count | Should -Be 0
    }
}

Describe 'Prepare the test VM and the phases 3 and 4 on a cluster node' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraReview
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $global:HVWorld.ClusterService = 'Running'
    }

    It 'Prepare the test VM: the FAIL line, exit 1, the VM is not read and nothing is changed' {
        Get-HVExit (Invoke-PrepareMove -Cfg (New-HVCfg)) | Should -Be 1
        (Get-HVLineMatch '^FAIL This server is a node of the failover cluster AZL-OLD\.').Count | Should -Be 1
        Get-HVCallCount 'Get-VM' | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'Prepare the test VM where the services cannot be read: the third FAIL line, exit 1, nothing changed' {
        $global:HVWorld.ClusterService = ''
        $global:HVWorld.ServicesThrow = 'Access is denied.'
        Get-HVExit (Invoke-PrepareMove -Cfg (New-HVCfg)) | Should -Be 1
        (Get-HVLineMatch '^FAIL It could not be read whether this server is a node').Count | Should -Be 1
        Get-HVCallCount 'Get-VM' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'phase 3 is not stopped by it: the scan is made and saved' {
        Invoke-HVTestScan | Should -Be 0
        (Get-HVLineMatch 'node of the failover cluster').Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.scan.json') | Should -BeTrue
    }
    It 'phase 4 is not stopped by it: the report is made' {
        Invoke-HVTestScan | Should -Be 0
        Invoke-HVTestReport | Should -Be 0
        (Get-HVLineMatch 'node of the failover cluster').Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.report.html') | Should -BeTrue
    }
}
