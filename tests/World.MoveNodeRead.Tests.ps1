# The stand-in world of phase 5 (Move VMs), part 8: the product's own readers on the node state, the missing ids and the late role
# (Get-ClusterNodeNow, Get-MoveVM, Get-ClusterVMGroup, Get-MoveRoleState, Wait-MoveUnclustered) read what the world gives.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'the product reads the node state, the missing ids and the late role (Get-ClusterNodeNow, Get-MoveVM, Wait-MoveUnclustered)' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
        $script:Stranger = [guid]::NewGuid().ToString()
    }
    It 'a node that is Up is fit; Paused, a drain in progress and a read that fails each give their reason' {
        Get-ClusterNodeNow -Cluster 'AZL-OLD' -Name 'AZL-N1' | Should -Be ''
        $script:W.NodeNow['AZL-N2'] = @{ State = 'Paused' }
        Get-ClusterNodeNow -Cluster 'AZL-OLD' -Name 'AZL-N2' | Should -Be 'AZL-N2 is Paused now'
        $script:W.NodeNow['AZL-N3'] = @{ Drain = 'InProgress' }
        Get-ClusterNodeNow -Cluster 'AZL-OLD' -Name 'AZL-N3' | Should -Be 'AZL-N3 is being drained now'
        $script:W.NodeNowFails = 'the cluster does not answer'
        Get-ClusterNodeNow -Cluster 'AZL-OLD' -Name 'AZL-N1' | Should -Match 'could not be read now: the cluster does not answer'
    }
    It 'an id that is not there is no VM and no role, whether the command writes ObjectNotFound or answers with nothing' {
        foreach ($mode in 'error', 'empty') {
            $script:W.MoveNotFound = $mode
            Get-MoveVM -Id $script:Stranger -Fqdn $script:N1 | Should -BeNullOrEmpty
            Get-MoveVM -Id $script:Stranger -Fqdn '' | Should -BeNullOrEmpty
            Get-ClusterVMGroup -Cluster 'AZL-OLD' -Id $script:Stranger | Should -BeNullOrEmpty
            $found = Find-MoveVM -Id $script:Stranger -Nodes @([pscustomobject]@{ Name = 'AZL-N1'; Fqdn = $script:N1 })
            $found.Here | Should -BeFalse
            @($found.Nodes).Count | Should -Be 0
            @($found.Unread).Count | Should -Be 0
        }
    }
    It 'a VM without a role is read as having none, and a role that exists is read with its settings' {
        $test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        (Get-MoveRoleState -Cluster 'AZL-OLD' -Id "$($test.VMId)" -Vm $test).State | Should -Be 'none'
        Add-HVMoveRole -W $script:W -Vm $script:Web -Node $script:N1 -AntiAffinity @('WEB') -Threshold 3 -Period 12 -Failback 'Allow'
        $g = (Get-MoveRoleState -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)" -Vm $script:Web).Group
        $g.Name | Should -Be 'APP-WEB01'
        @($g.AntiAffinity) | Should -Be @('WEB')
        $g.FailoverThreshold | Should -Be '3'
        $g.FailoverPeriod | Should -Be '12'
        $g.AutoFailback | Should -Be 'Allow'
        @($g.Types) | Should -Be @('Virtual Machine', 'Virtual Machine Configuration')
    }
    It 'the product waits for IsClustered: two polls cost two sleeps of 5 seconds' {
        $script:W.UnclusterPolls = 2
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        Wait-MoveUnclustered -Id "$($script:Web.VMId)" -Fqdn $script:N1 -Name 'APP-WEB01' | Should -Be ''
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 2
    }
    It 'a role that never leaves ends the wait after 120 seconds' {
        $script:W.UnclusterPolls = 999999
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        Wait-MoveUnclustered -Id "$($script:Web.VMId)" -Fqdn $script:N1 -Name 'APP-WEB01' | Should -Match 'still shows APP-WEB01 as clustered after 120 seconds'
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 24
    }
}
