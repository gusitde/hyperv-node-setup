# Phase 5, the repair of Hyper-V's report and the live cards of the running VM (Move/Run.ps1: Get-MoveConnectKey, Connect-MoveCards,
# Get-MoveLiveSwitches, Restore-MoveLiveSwitches and the guard of Invoke-VMMove). Whether the Source of a 33012 entry is a card of a
# planned VM or the card of the running VM is not documented: the world key RepairTouchesSource makes it the live card. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-MoveConnectKey, Get-MoveLiveSwitches and Restore-MoveLiveSwitches' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:A = New-HVMoveCard -Name 'NIC A' -Switch 'ClusterOnly' -Mac '00155D000001'
        $script:B = New-HVMoveCard -Name 'NIC B' -Switch '' -Mac '00155D000002'
        $script:Vm = Add-HVEngVm -Name 'TWO' -Cards @($script:A, $script:B) -NoRole
    }
    It 'Get-MoveConnectKey: the cards to connect and to disconnect as one text, empty when there is nothing to repair' {
        Get-MoveConnectKey -Plan @{ Connect = @(); Disconnect = @() } | Should -Be ''
        $plan = @{ Connect = @(@{ Index = 0; Mac = '00-15-5d-00-00-01'; To = 'ExtSwitch' }); Disconnect = @(@{ Index = 2; Mac = '00155D000009' }) }
        Get-MoveConnectKey -Plan $plan | Should -Be '0|00155D000001|to|ExtSwitch;2|00155D000009|off'
    }
    It 'Get-MoveLiveSwitches: the switch of each card of the running VM by its MAC address, a card that is not connected as an empty name' {
        $now = Get-MoveLiveSwitches -Plan (New-HVEngPlan -Name 'TWO')
        $now.Count | Should -Be 2
        $now['00155D000001'] | Should -Be 'ClusterOnly'
        $now['00155D000002'] | Should -Be ''
    }
    It 'Get-MoveLiveSwitches: a VM that is not on its node any more is an error, nothing is changed' {
        $plan = New-HVEngPlan -Name 'TWO'
        $plan.Row = [pscustomobject]@{ name = 'TWO'; id = [guid]::NewGuid().ToString() }
        { Get-MoveLiveSwitches -Plan $plan } | Should -Throw 'TWO was not found on AZL-N1'
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'Restore-MoveLiveSwitches: puts back only the cards that changed, a connected one by Connect, an unconnected one by Disconnect' {
        $plan = New-HVEngPlan -Name 'TWO'
        $before = Get-MoveLiveSwitches -Plan $plan
        $script:A.SwitchName = 'Moved'
        $script:B.SwitchName = 'Moved'
        Clear-HVEngCalls
        $names = @(Restore-MoveLiveSwitches -Plan $plan -Before $before)
        $names | Should -Be @('NIC A', 'NIC B')
        $script:A.SwitchName | Should -Be 'ClusterOnly'
        $script:B.SwitchName | Should -Be ''
        @(Get-HVMoveCalls 'Connect-VMNetworkAdapter')[0].Args.SwitchName | Should -Be 'ClusterOnly'
        @(Get-HVMoveCalls 'Disconnect-VMNetworkAdapter').Count | Should -Be 1
    }
    It 'Restore-MoveLiveSwitches: cards that did not change are left alone and it names none' {
        $plan = New-HVEngPlan -Name 'TWO'
        $before = Get-MoveLiveSwitches -Plan $plan
        Clear-HVEngCalls
        @(Restore-MoveLiveSwitches -Plan $plan -Before $before) | Should -HaveCount 0
        Get-HVChangeCalls | Should -HaveCount 0
    }
}

Describe 'Connect-MoveCards: connect, disconnect, read the report again' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:A = New-HVMoveCard -Name 'NIC A' -Switch 'ClusterOnly' -Mac '00155D000001'
        $script:B = New-HVMoveCard -Name 'NIC B' -Switch 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY' -Mac '00155D000002'
        $null = Add-HVEngVm -Name 'TWO' -Cards @($script:A, $script:B) -NoRole
        $script:Plan = New-HVEngPlan -Name 'TWO' -Switches @{ ClusterOnly = 'ExtSwitch' }
        Test-MovePlan -Plan $script:Plan
        $script:Report = Compare-VM -VM $script:Plan.Vm -DestinationHost 'hv-node-01.corp.example' -IncludeStorage -DestinationStoragePath 'V:\Hyper-V\TWO'
        Set-MovePlanFindings -Plan $script:Plan -Found @($script:Report.Incompatibilities)
        Clear-HVEngCalls
    }
    It 'Connect first, then Disconnect, then the report is asked again; the report that is returned has nothing left' {
        $again = Connect-MoveCards -Plan $script:Plan -Report $script:Report
        Test-HVCallOrder @('Connect-VMNetworkAdapter', 'Disconnect-VMNetworkAdapter', 'Compare-VM') | Should -BeTrue
        @(Get-HVMoveCalls 'Connect-VMNetworkAdapter').Count | Should -Be 1
        @(Get-HVMoveCalls 'Disconnect-VMNetworkAdapter').Count | Should -Be 1
        @(Get-HVMoveCalls 'Compare-VM')[0].Args.FromReport | Should -BeTrue
        @($again.Incompatibilities).Count | Should -Be 0
        Get-HVCallCount 'Move-VM' | Should -Be 0
    }
    It 'what is left in the report stops the move with Hyper-V own words, and nothing is moved' {
        $script:W.MoveIncompat['TWO'] = @(@{ Message = 'The disk is not found.'; MessageId = 21026 })
        { Connect-MoveCards -Plan $script:Plan -Report $script:Report } |
            Should -Throw 'after the repair of its cards Hyper-V still says: The disk is not found (message 21026). Nothing was moved.'
        Get-HVCallCount 'Move-VM' | Should -Be 0
    }
}

Describe 'Invoke-VMMove: the repair changes the running VM (RepairTouchesSource)' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:A = New-HVMoveCard -Name 'NIC A' -Switch 'ClusterOnly' -Mac '00155D000001'
        $script:C = New-HVMoveCard -Name 'NIC C' -Switch 'ExtSwitch' -Mac '00155D000003'
        $script:Vm = Add-HVEngVm -Name 'LIVE' -Cards @($script:A, $script:C) -NoRole
        $script:W.RepairTouchesSource = @('LIVE')
        $script:Plan = New-HVEngPlan -Name 'LIVE' -Switches @{ ClusterOnly = 'ExtSwitch' }
        Test-MovePlan -Plan $script:Plan
        Clear-HVEngCalls
    }
    It 'the card is put back at once, the plan says the source changed, the move does not happen, the VM stays on its node' {
        $want = "repairing Hyper-V's report changed the running VM (card NIC A); it was put back at once. Nothing was moved."
        { Invoke-VMMove -Plan $script:Plan } | Should -Throw $want
        $script:Plan.SourceChanged | Should -BeTrue
        $script:A.SwitchName | Should -Be 'ClusterOnly'
        $script:C.SwitchName | Should -Be 'ExtSwitch'
        Get-HVCallCount 'Move-VM' | Should -Be 0
        $calls = @(Get-HVMoveCalls 'Connect-VMNetworkAdapter')
        $calls.Count | Should -Be 2
        $calls[0].Args.SwitchName | Should -Be 'ExtSwitch'
        $calls[1].Args.SwitchName | Should -Be 'ClusterOnly'
        @(Get-HVMoveWhere -Id "$($script:Vm.VMId)")[0].Where | Should -Be 'azl-n1.corp.example'
    }
    It 'a card on a switch of Azure Local itself that the repair disconnected on the running VM is connected again to that switch' {
        $imds = New-HVMoveCard -Name 'IMDS' -Switch 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY' -Mac '00155D000007'
        $legacy = Add-HVEngVm -Name 'LEGACY' -Cards @($imds) -NoRole
        $script:W.RepairTouchesSource = @('LEGACY')
        $p = New-HVEngPlan -Name 'LEGACY'
        Test-MovePlan -Plan $p
        Clear-HVEngCalls
        { Invoke-VMMove -Plan $p } | Should -Throw '*changed the running VM (card IMDS); it was put back at once. Nothing was moved.'
        $imds.SwitchName | Should -Be 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'
        Get-HVCallCount 'Disconnect-VMNetworkAdapter' | Should -Be 1
        @(Get-HVMoveCalls 'Connect-VMNetworkAdapter')[0].Args.SwitchName | Should -Be 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'
        Get-HVCallCount 'Move-VM' | Should -Be 0
        @(Get-HVMoveWhere -Id "$($legacy.VMId)")[0].Where | Should -Be 'azl-n1.corp.example'
    }
    It 'putting the card back fails: the sentence says both, and nothing is moved' {
        Mock Connect-VMNetworkAdapter -ParameterFilter { $SwitchName -eq 'ClusterOnly' } { throw 'access denied' }
        $get = "Get-VM -Id '$($script:Vm.VMId)' -ComputerName 'azl-n1.corp.example' | Get-VMNetworkAdapter"
        $back = "$get | Where-Object MacAddress -eq '00155D000001' | Connect-VMNetworkAdapter -SwitchName 'ClusterOnly'"
        $want = "repairing Hyper-V's report changed the running VM, and putting its cards back failed (access denied). Nothing was moved. " +
            "LIVE may have lost its network: card 'NIC A' (00155D000001) was on 'ClusterOnly', it is on 'ExtSwitch' now; " +
            "to put it back: $back."
        { Invoke-VMMove -Plan $script:Plan } | Should -Throw $want
        Get-HVCallCount 'Move-VM' | Should -Be 0
    }
    It 'the live cards cannot be read after the repair: nothing is moved, and the sentence says so' {
        $script:Reads = 0
        Mock Get-MoveLiveSwitches {
            $script:Reads = $script:Reads + 1
            if ($script:Reads -ge 2) { throw 'the RPC server is unavailable' }
            return @{ '00155D000001' = 'ClusterOnly'; '00155D000003' = 'ExtSwitch' }
        }
        # A repair that cannot be read back is taken as one that may have changed the running
        # VM; its cards are put back where they were, the card that was put back is named, and SourceChanged is set.
        $want = ("the cards of the running VM could not be read after the repair of Hyper-V's report (the RPC server is unavailable), and the " +
            'repair had changed them (card NIC A); they were put back at once. Nothing was moved.')
        { Invoke-VMMove -Plan $script:Plan } | Should -Throw $want
        $script:Plan.SourceChanged | Should -BeTrue
        Get-HVCallCount 'Move-VM' | Should -Be 0
    }
    It 'the live cards cannot be read before the repair: not one change was made' {
        Mock Get-MoveLiveSwitches { throw 'LIVE was not found on AZL-N1' }
        { Invoke-VMMove -Plan $script:Plan } | Should -Throw 'LIVE was not found on AZL-N1'
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'a repair that fails without touching the running VM: the failure goes up, no move' {
        $script:W.RepairTouchesSource = @()
        Mock Connect-VMNetworkAdapter { throw 'the switch is not there' }
        { Invoke-VMMove -Plan $script:Plan } | Should -Throw '*the switch is not there*'
        $script:Plan.SourceChanged | Should -BeFalse
        Get-HVCallCount 'Move-VM' | Should -Be 0
    }
}
