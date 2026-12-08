# Phase 5, the move itself (Move/Run.ps1, Invoke-VMMove): Hyper-V is asked again, the report is repaired and asked again, then
# Move-VM -CompatibilityReport. A new objection between the check and the move stops it; the running VM's own cards are read
# before and after the repair, put back, and the move is stopped when the repair changed them. Every test counts the changing
# commands and reads where the VM is on both sides afterwards. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Invoke-VMMove: a plain move' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:Vm = Add-HVEngVm -Name 'PLAIN' -NoRole
    }
    It 'Compare-VM again, then Move-VM with the report: one Move-VM, nothing connected, the VM is here and gone from the node' {
        $p = New-HVEngPlan -Name 'PLAIN'
        Test-MovePlan -Plan $p
        Clear-HVEngCalls
        $seconds = Invoke-VMMove -Plan $p
        $seconds | Should -BeOfType [int]
        Get-HVCallCount 'Compare-VM' | Should -Be 1
        Get-HVCallCount 'Move-VM' | Should -Be 1
        Test-HVCallOrder @('Compare-VM', 'Move-VM') | Should -BeTrue
        $m = @(Get-HVMoveCalls 'Move-VM')[0].Args
        $m.VM | Should -Be 'PLAIN'
        $m.DestinationHost | Should -Be 'hv-node-01.corp.example'
        $m.DestinationStoragePath | Should -Be 'V:\Hyper-V\PLAIN'
        $m.IncludeStorage | Should -BeTrue
        $m.FromReport | Should -BeTrue
        @(Get-HVChangeCalls) | Should -Be @('Move-VM')
        $where = @(Get-HVMoveWhere -Id "$($script:Vm.VMId)")
        $where.Count | Should -Be 1
        $where[0].Where | Should -Be 'host'
        (Get-MoveVM -Id "$($p.Row.id)" -Fqdn '').State | Should -Be 'Running'
        Get-MoveVM -Id "$($p.Row.id)" -Fqdn 'azl-n1.corp.example' | Should -BeNullOrEmpty
    }
    It 'tells that the move starts and what happens when the window closes; nothing is written to the record' {
        $p = New-HVEngPlan -Name 'PLAIN'
        Test-MovePlan -Plan $p
        $null = Invoke-VMMove -Plan $p
        @(Get-HVLineMatch '^INFO The move of PLAIN to this server starts now \(.+ on disk\)\. Hyper-V shows the progress').Count | Should -Be 1
        @(Get-HVLineMatch 'If this window closes during a move, Hyper-V may finish or stop it\. The next start of phase 5 shows where the VM is').Count |
            Should -Be 1
        Test-Path -LiteralPath (Get-MoveRecordPath) | Should -BeFalse
    }
    It 'the move to a node says the node by its label' {
        $p = New-HVEngPlan -Name 'VM01' -From 'host' -To 'azl-n2'
        Test-MovePlan -Plan $p
        $null = Invoke-VMMove -Plan $p
        @(Get-HVLineMatch '^INFO The move of VM01 to AZL-N2 starts now').Count | Should -Be 1
        @(Get-HVMoveWhere -Id "$($p.Row.id)")[0].Where | Should -Be 'azl-n2.corp.example'
        @(Get-HVMoveCalls 'Move-VM')[0].Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume1\VM01'
    }
    It 'a folder that cannot be named: nothing is asked, nothing is moved' {
        $p = New-HVEngPlan -Name 'PLAIN' -Folder 'V:\Hyper-V\..\Windows'
        { Invoke-VMMove -Plan $p } | Should -Throw 'no folder at the destination is named for the VM. Nothing was moved.'
        Get-HVMoveCalls 'Compare-VM' | Should -HaveCount 0
        Get-HVChangeCalls | Should -HaveCount 0
        @(Get-HVMoveWhere -Id "$($script:Vm.VMId)")[0].Where | Should -Be 'azl-n1.corp.example'
    }
    It 'a Move-VM that throws: its error goes up, the VM stays on the node, Move-VM was tried once' {
        $script:W.MoveFails = 'The migration failed: the destination is not reachable.'
        $p = New-HVEngPlan -Name 'PLAIN'
        Test-MovePlan -Plan $p
        { Invoke-VMMove -Plan $p } | Should -Throw '*the destination is not reachable*'
        Get-HVCallCount 'Move-VM' | Should -Be 1
        @(Get-HVMoveWhere -Id "$($script:Vm.VMId)")[0].Where | Should -Be 'azl-n1.corp.example'
    }
    It 'a Compare-VM that throws right before the move: nothing is moved, nothing changed' {
        $p = New-HVEngPlan -Name 'PLAIN'
        Test-MovePlan -Plan $p
        $script:W.MoveCompareFails = 'The sign-in failed.'
        { Invoke-VMMove -Plan $p } | Should -Throw '*The sign-in failed*'
        Get-HVChangeCalls | Should -HaveCount 0
    }
}

Describe 'Invoke-VMMove: the report is repaired, read again, and only then moved' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:Lost = New-HVMoveCard -Name 'NIC 1' -Switch 'ClusterOnly' -Mac '00155D112233'
        $script:Vm = Add-HVEngVm -Name 'MULTI' -Cards @($script:Lost) -NoRole
    }
    It 'a card to connect: Compare-VM, Connect on the report card with the switch, Compare-VM with the report, Move-VM, in that order' {
        $p = New-HVEngPlan -Name 'MULTI' -Switches @{ ClusterOnly = 'ExtSwitch' }
        Test-MovePlan -Plan $p
        Clear-HVEngCalls
        $null = Invoke-VMMove -Plan $p
        Test-HVCallOrder @('Compare-VM', 'Connect-VMNetworkAdapter', 'Move-VM') | Should -BeTrue
        Get-HVCallCount 'Compare-VM' | Should -Be 2
        @(Get-HVMoveCalls 'Compare-VM')[1].Args.FromReport | Should -BeTrue
        $c = @(Get-HVMoveCalls 'Connect-VMNetworkAdapter')
        $c.Count | Should -Be 1
        $c[0].Args.SwitchName | Should -Be 'ExtSwitch'
        $c[0].Args.Mac | Should -Be '00155D112233'
        $c[0].Args.Was | Should -Be 'ClusterOnly'
        @(Get-HVChangeCalls) | Should -Be @('Connect-VMNetworkAdapter', 'Move-VM')
        @(Get-HVMoveWhere -Id "$($script:Vm.VMId)")[0].Where | Should -Be 'host'
        $script:Vm.TestNics[0].SwitchName | Should -Be 'ExtSwitch'
    }
    It 'the live card of the VM is read before and after the repair, and nothing is put back when it did not change' {
        $p = New-HVEngPlan -Name 'MULTI' -Switches @{ ClusterOnly = 'ExtSwitch' }
        Test-MovePlan -Plan $p
        Clear-HVEngCalls
        $null = Invoke-VMMove -Plan $p
        Get-HVCallCount 'Get-VMNetworkAdapter' | Should -Be 2
        $p.SourceChanged | Should -BeFalse
        Get-HVCallCount 'Connect-VMNetworkAdapter' | Should -Be 1
    }
    It 'a card on a switch of Azure Local itself: Disconnect on the report card, the report asked again, Move-VM; the card ends unconnected' {
        $imds = New-HVMoveCard -Switch 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY' -Mac '00155D445566'
        $legacy = Add-HVEngVm -Name 'LEGACY' -Cards @($imds) -NoRole
        $p = New-HVEngPlan -Name 'LEGACY'
        Test-MovePlan -Plan $p
        Clear-HVEngCalls
        $null = Invoke-VMMove -Plan $p
        Test-HVCallOrder @('Compare-VM', 'Disconnect-VMNetworkAdapter', 'Move-VM') | Should -BeTrue
        $d = @(Get-HVMoveCalls 'Disconnect-VMNetworkAdapter')
        $d.Count | Should -Be 1
        $d[0].Args.Mac | Should -Be '00155D445566'
        Get-HVCallCount 'Connect-VMNetworkAdapter' | Should -Be 0
        @(Get-HVMoveWhere -Id "$($legacy.VMId)")[0].Where | Should -Be 'host'
        $legacy.TestNics[0].SwitchName | Should -Be ''
    }
    It 'a card that needed a switch, but the plan has none chosen: Hyper-V refuses now, nothing is changed' {
        $p = New-HVEngPlan -Name 'MULTI'
        Test-MovePlan -Plan $p
        Clear-HVEngCalls
        $want = "Hyper-V refuses the move now: the card 'NIC 1' needs a switch on this server and none is chosen*Nothing was moved."
        { Invoke-VMMove -Plan $p } | Should -Throw $want
        Get-HVChangeCalls | Should -HaveCount 0
        @(Get-HVMoveWhere -Id "$($script:Vm.VMId)")[0].Where | Should -Be 'azl-n1.corp.example'
    }
    It 'a new objection between the check and the move stops it before any change' {
        $p = New-HVEngPlan -Name 'MULTI' -Switches @{ ClusterOnly = 'ExtSwitch' }
        Test-MovePlan -Plan $p
        $script:W.MoveIncompat['MULTI'] = @(@{ Message = 'The processors changed.'; MessageId = 24004 })
        Clear-HVEngCalls
        $want = 'Hyper-V refuses the move now: Hyper-V says: The processors changed (message 24004). Nothing was moved.'
        { Invoke-VMMove -Plan $p } | Should -Throw $want
        Get-HVChangeCalls | Should -HaveCount 0
        @(Get-HVMoveWhere -Id "$($script:Vm.VMId)")[0].Where | Should -Be 'azl-n1.corp.example'
    }
    It 'a card that got its switch since the check (nothing to repair now, but the step showed a repair) stops it before any change' {
        $p = New-HVEngPlan -Name 'MULTI' -Switches @{ ClusterOnly = 'ExtSwitch' }
        Test-MovePlan -Plan $p
        @($p.Connect).Count | Should -Be 1
        $script:Lost.SwitchName = 'ExtSwitch'
        Clear-HVEngCalls
        $want = 'what Hyper-V says about the cards of the VM is not what this step showed. Nothing was moved: choose the move again.'
        { Invoke-VMMove -Plan $p } | Should -Throw $want
        Get-HVChangeCalls | Should -HaveCount 0
        @(Get-HVMoveWhere -Id "$($script:Vm.VMId)")[0].Where | Should -Be 'azl-n1.corp.example'
    }
    It 'a card that lost its switch since the check (the step showed none to repair) stops it before any change' {
        $script:Lost.SwitchName = 'ExtSwitch'
        $p = New-HVEngPlan -Name 'MULTI' -Switches @{ ClusterOnly = 'ExtSwitch' }
        Test-MovePlan -Plan $p
        @($p.Connect).Count | Should -Be 0
        $script:Lost.SwitchName = 'ClusterOnly'
        Clear-HVEngCalls
        $want = 'what Hyper-V says about the cards of the VM is not what this step showed. Nothing was moved: choose the move again.'
        { Invoke-VMMove -Plan $p } | Should -Throw $want
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'the repair of the report that Hyper-V still objects to: nothing is moved, the live card is as it was' {
        $p = New-HVEngPlan -Name 'MULTI' -Switches @{ ClusterOnly = 'ExtSwitch' }
        Test-MovePlan -Plan $p
        $left = [pscustomobject]@{ Incompatibilities = @(New-HVEngEntry -Id 24004 -Message 'Still wrong.') }
        Mock Compare-VM -ParameterFilter { $CompatibilityReport } { $left }
        Clear-HVEngCalls
        { Invoke-VMMove -Plan $p } | Should -Throw 'after the repair of its cards Hyper-V still says: Still wrong (message 24004). Nothing was moved.'
        Get-HVCallCount 'Move-VM' | Should -Be 0
        $script:Lost.SwitchName | Should -Be 'ClusterOnly'
        @(Get-HVMoveWhere -Id "$($script:Vm.VMId)")[0].Where | Should -Be 'azl-n1.corp.example'
    }
}
