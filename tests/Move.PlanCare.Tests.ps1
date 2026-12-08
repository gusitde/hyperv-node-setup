# Phase 5, the plan for a VM that still has its cluster role (Test-MovePlan -Clustered: what the path proof saw while the test VM was
# under the cluster's care is deferred) and the commands of the move as the step shows them (Get-MoveCommandText). ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Test-MovePlan for a VM that still has its cluster role (-Clustered: the answer the path proof noted for the test VM)' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:W.MoveClusteredRefusal = @(@{ Message = 'The VM is clustered and cannot be moved.'; MessageId = 24777 })
        $script:Hint = " Choose 'Prove the path' with its care steps: it shows which of Hyper-V's objections only mean 'clustered'."
    }
    It 'an id the proof saw is deferred: no refusal, checked again at step I.3, Compare-VM did run' {
        $p = New-HVEngPlan -Name 'APP-WEB01'
        Test-MovePlan -Plan $p -Clustered @{ ids = @(24777); error = '' }
        @($p.Refused).Count | Should -Be 0
        $p.Deferred | Should -Be @('Hyper-V says The VM is clustered and cannot be moved (message 24777) while the cluster cares for it, as it did ' +
            'for the test VM: checked again at step I.3 once the role is gone')
        $p.Compared | Should -BeTrue
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'with no answer in the proof the refusal stays a blocker, with the hint to prove the path with its care steps' {
        $p = New-HVEngPlan -Name 'APP-WEB01'
        Test-MovePlan -Plan $p -Clustered $null
        $p.Refused | Should -Be @("Hyper-V says: The VM is clustered and cannot be moved (message 24777).$($script:Hint)")
        @($p.Deferred).Count | Should -Be 0
    }
    It 'an answer in the proof that does not hold this id leaves the refusal a blocker, without the hint' {
        $p = New-HVEngPlan -Name 'APP-WEB01'
        Test-MovePlan -Plan $p -Clustered @{ ids = @(11111); error = '' }
        $p.Refused | Should -Be @('Hyper-V says: The VM is clustered and cannot be moved (message 24777)')
    }
    It 'without -Clustered at all (a VM that has no role) the answer is a plain refusal and carries no hint' {
        $p = New-HVEngPlan -Name 'APP-WEB01'
        Test-MovePlan -Plan $p
        $p.Refused | Should -Be @('Hyper-V says: The VM is clustered and cannot be moved (message 24777)')
    }
    It 'a Compare-VM that threw for the clustered test VM and throws now (no sign-in error) is deferred' {
        $script:W.MoveClusteredRefusal = 'The VM is a cluster role'
        $p = New-HVEngPlan -Name 'APP-WEB01'
        Test-MovePlan -Plan $p -Clustered @{ ids = @(); error = 'The VM is a cluster role' }
        @($p.Refused).Count | Should -Be 0
        $p.Deferred | Should -Be @('Compare-VM could not run for it while the cluster cares for it (The VM is a cluster role), as for the test VM: ' +
            'checked again at step I.3 once the role is gone')
        $p.Compared | Should -BeFalse
    }
    It 'a sign-in error is never deferred, even when the proof says Compare-VM threw for the test VM' {
        $script:W.MoveClusteredRefusal = 'Failed with 0x8009030E'
        $p = New-HVEngPlan -Name 'APP-WEB01'
        Test-MovePlan -Plan $p -Clustered @{ ids = @(); error = 'Failed with 0x8009030E' }
        @($p.Deferred).Count | Should -Be 0
        $p.Refused[0] | Should -BeLike '*could not run: Failed with 0x8009030E. The node could not act for your account*'
    }
    It 'a throw when the proof holds no answer is a refusal with the hint' {
        $script:W.MoveClusteredRefusal = 'The VM is a cluster role'
        $p = New-HVEngPlan -Name 'APP-WEB01'
        Test-MovePlan -Plan $p -Clustered $null
        $p.Refused | Should -Be @("Hyper-V's own check of the move (Compare-VM) could not run: The VM is a cluster role.$($script:Hint)")
    }
    It 'a throw when the proof says Compare-VM did not throw for the test VM (error is empty) is a refusal, no hint' {
        $script:W.MoveClusteredRefusal = 'Something new'
        $p = New-HVEngPlan -Name 'APP-WEB01'
        Test-MovePlan -Plan $p -Clustered @{ ids = @(24777); error = '' }
        $p.Refused | Should -Be @("Hyper-V's own check of the move (Compare-VM) could not run: Something new.")
    }
    It 'once the role is removed Hyper-V no longer says it: nothing is deferred or refused' {
        $p = New-HVEngPlan -Name 'APP-WEB01'
        Remove-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($p.Row.id)"
        Test-MovePlan -Plan $p
        @($p.Refused).Count + @($p.Deferred).Count | Should -Be 0
    }
}

Describe 'Get-MoveCommandText: the commands as the step shows them, every name a quoted literal' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:Lost = New-HVMoveCard -Switch 'ClusterOnly' -Mac '00155D112233'
        $null = Add-HVEngVm -Name 'MULTI' -Cards @($script:Lost)
    }
    It 'from a node to this server: Get-VM with the node, Compare-VM with the folder, Move-VM with the report' {
        $p = New-HVEngPlan -Name 'APP-WEB01'
        $want = "`$vm = Get-VM -Id '$($p.Row.id)' -ComputerName 'azl-n1.corp.example'; `$r = Compare-VM -VM `$vm -DestinationHost 'hv-node-01.corp.example' " +
            "-IncludeStorage -DestinationStoragePath 'V:\Hyper-V\APP-WEB01'; Move-VM -CompatibilityReport `$r"
        Get-MoveCommandText -Plan $p | Should -Be $want
    }
    It 'from this server to a node: no -ComputerName on Get-VM' {
        $p = New-HVEngPlan -Name 'VM01' -From 'host' -To 'azl-n2'
        $text = Get-MoveCommandText -Plan $p
        $text | Should -BeLike "`$vm = Get-VM -Id '$($p.Row.id)'; `$r = Compare-VM -VM `$vm -DestinationHost 'azl-n2.corp.example' -IncludeStorage *"
        $text | Should -Not -BeLike '*-ComputerName*'
    }
    It 'a card to connect: the Connect line names its place in the report, then the report is read again, then the move' {
        $p = New-HVEngPlan -Name 'MULTI' -Switches @{ ClusterOnly = 'ExtSwitch' }
        Test-MovePlan -Plan $p
        $text = Get-MoveCommandText -Plan $p
        $want = "-DestinationStoragePath 'V:\Hyper-V\MULTI'; Connect-VMNetworkAdapter -VMNetworkAdapter `$r.Incompatibilities[0].Source " +
            "-SwitchName 'ExtSwitch'; `$r = Compare-VM -CompatibilityReport `$r; Move-VM -CompatibilityReport `$r"
        $text | Should -Match ([regex]::Escape($want))
    }
    It 'a card to disconnect has its own line, after the Connect lines' {
        $p = New-HVEngPlan -Name 'MULTI'
        $p.Connect = @(@{ Index = 0; To = 'ExtSwitch' })
        $p.Disconnect = @(@{ Index = 2 })
        $text = Get-MoveCommandText -Plan $p
        $want = 'Connect-VMNetworkAdapter -VMNetworkAdapter $r.Incompatibilities[0].Source -SwitchName ''ExtSwitch''; ' +
            'Disconnect-VMNetworkAdapter -VMNetworkAdapter $r.Incompatibilities[2].Source; ' +
            '$r = Compare-VM -CompatibilityReport $r; Move-VM -CompatibilityReport $r'
        $text | Should -Match ([regex]::Escape($want))
    }
    It 'a hostile folder, node or switch name is a literal: its quote is doubled and nothing of it can be a command' {
        $p = New-HVEngPlan -Name 'APP-WEB01' -Folder "V:\Hyper-V\x'; Remove-Item C:\ -Recurse #"
        $p.Connect = @(@{ Index = 0; To = "Ext'; Stop-Computer; '" })
        $text = Get-MoveCommandText -Plan $p
        $text | Should -BeLike "*-DestinationStoragePath 'V:\Hyper-V\x''; Remove-Item C:\ -Recurse #'; *"
        $text | Should -BeLike "*-SwitchName 'Ext''; Stop-Computer; ''';*"
    }
}
