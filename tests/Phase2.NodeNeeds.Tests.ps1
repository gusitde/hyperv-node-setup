# Phase 2: the needs of a cluster node are one list, so that the dry run ("2.2 Nodes" lines), step 2.6 ("Node" lines) and the readiness
# list give a kind of need the same level. Live migration switched off is the one need that is a FAIL; every other need is a WARN.
# The closing lines of phase 2: every node ready, or the link made while a node is still not ready on its own side. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # One kind of need, made on the first node AZL-N1.
    function Set-NodeNeed {
        param([string]$Kind)
        $n1 = $global:HVWorld.Nodes['azl-n1.corp.example']
        switch ($Kind) {
            'ports' { $global:HVWorld.Ports['azl-n1.corp.example:6600'] = $false }
            'unread settings' { Mock Get-VMHost { throw 'Access is denied' } -ParameterFilter { $ComputerName -eq 'azl-n1.corp.example' } }
            'live migration off' { $n1.Host.VirtualMachineMigrationEnabled = $false }
            'another sign-in' { $n1.Host.VirtualMachineMigrationAuthenticationType = 'CredSSP' }
            'configuration version' { $n1.Versions = @('8.0', '9.0') }
            'switch' { $n1.Switches = @('Other') }
        }
    }
}
AfterAll { Remove-Item 'function:Set-NodeNeed' -ErrorAction SilentlyContinue; Restore-HVEnvironment }

Describe 'The level of a need is the same in the dry run, in step 2.6 and in the readiness list' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
    }

    It 'need: <Kind>, level <Level>' -ForEach @(
        @{ Kind = 'ports'; Level = 'WARN' }, @{ Kind = 'unread settings'; Level = 'WARN' }, @{ Kind = 'live migration off'; Level = 'FAIL' }
        @{ Kind = 'another sign-in'; Level = 'WARN' }, @{ Kind = 'configuration version'; Level = 'WARN' }, @{ Kind = 'switch'; Level = 'WARN' }
    ) {
        Set-NodeNeed -Kind $Kind
        Set-HVCanAsk $false
        Invoke-HVLinkRun | Should -Be 0
        $dry = @(Get-HVLineMatch '^(OK|WARN|FAIL) 2\.2 Nodes: ')
        $dry.Count | Should -Be 1
        $dry[0] | Should -Match "^$Level 2\.2 Nodes: "
        Set-HVCanAsk $true
        Set-HVDefaultAnswer 'yes'
        Invoke-HVLinkRun | Should -Be 0
        $proof = @(Get-HVLineMatch '^(PASS|WARN|FAIL) Node AZL-N1: ')
        $proof.Count | Should -Be 1
        $proof[0] | Should -Match "^$Level Node AZL-N1: "
        $link = Get-ClusterLink -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) -Running $true
        $node = @($link.Nodes | Where-Object { $_.Name -eq 'AZL-N1' })[0]
        (Get-ClusterNodeReadiness -Cfg (New-HVCfg) -Node $node).Result | Should -Be $Level
    }
    It 'a node with no need is PASS in 2.6 and the dry run says that every node is ready on its side' {
        Set-HVCanAsk $false
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch '^OK 2\.2 Nodes: every node is up and ready on its side$').Count | Should -Be 1
        (Get-HVLineMatch '^(WARN|FAIL) 2\.2 Nodes').Count | Should -Be 0
    }
}

Describe 'The closing lines of phase 2' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        $script:Ready = '^OK Phase 2 is complete: this host and the cluster can move VMs to each other\. No cluster node was changed\.$'
        $script:Set = '^OK Phase 2 is complete: constrained delegation is set both ways\. No cluster node was changed\.$'
    }

    It 'every node PASS: the one OK line that says VMs can move, no WARN, exit 0' {
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch $script:Ready).Count | Should -Be 1
        (Get-HVLineMatch $script:Set).Count | Should -Be 0
        (Get-HVLineMatch '^WARN Not every node is ready').Count | Should -Be 0
    }
    It 'a node with a WARN: the delegation line and the WARN that names the node, exit 0, never the "can move" line' {
        $global:HVWorld.Nodes['azl-n2.corp.example'].Host.VirtualMachineMigrationAuthenticationType = 'CredSSP'
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch $script:Set).Count | Should -Be 1
        (Get-HVLineMatch $script:Ready).Count | Should -Be 0
        $warn = '^WARN Not every node is ready on its own side: AZL-N2 \(the lines of step 2\.6 say what\)\. ' +
            "The cluster's administrator changes that; this wizard never changes a cluster node\.$"
        (Get-HVLineMatch $warn).Count | Should -Be 1
    }
    It 'a node with a FAIL and one with a WARN: both names in the order of the nodes, exit 0' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Host.VirtualMachineMigrationEnabled = $false
        $global:HVWorld.Ports['azl-n3.corp.example:445'] = $false
        Invoke-HVLinkRun | Should -Be 0
        (Get-HVLineMatch '^WARN Not every node is ready on its own side: AZL-N1, AZL-N3 \(the lines').Count | Should -Be 1
        (Get-HVLineMatch $script:Set).Count | Should -Be 1
    }
    It 'a link that is not complete yet prints neither OK line' {
        $global:HVAdIgnore = $true
        Invoke-HVLinkRun | Should -Not -Be 0
        (Get-HVLineMatch $script:Ready).Count | Should -Be 0
        (Get-HVLineMatch $script:Set).Count | Should -Be 0
    }
}
