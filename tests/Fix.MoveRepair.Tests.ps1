# When repairing Hyper-V's report changed the running VM and putting its cards back failed, the FAIL text names each card that is
# not where it was: where it was, where it is now (read again), and the command that puts it back. Nothing was moved, but the VM
# may have lost its network: the operator must be told which card and how to mend it. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Invoke-VMMove: putting the cards of the running VM back fails' {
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
        $script:Head = "repairing Hyper-V's report changed the running VM, and putting its cards back failed (access denied). Nothing was moved."
        $script:Get = "Get-VM -Id '$($script:Vm.VMId)' -ComputerName 'azl-n1.corp.example' | Get-VMNetworkAdapter | Where-Object MacAddress -eq"
    }
    It 'the card that is on another switch now is named with where it was, where it is, and the command that puts it back' {
        Mock Connect-VMNetworkAdapter -ParameterFilter { $SwitchName -eq 'ClusterOnly' } { throw 'access denied' }
        $want = "$($script:Head) LIVE may have lost its network: card 'NIC A' (00155D000001) was on 'ClusterOnly', it is on 'ExtSwitch' now; "
        $want += "to put it back: $($script:Get) '00155D000001' | Connect-VMNetworkAdapter -SwitchName 'ClusterOnly'."
        $text = ''
        try { Invoke-VMMove -Plan $script:Plan } catch { $text = "$($_.Exception.Message)" }
        $text | Should -BeExactly $want
        $script:A.SwitchName | Should -Be 'ExtSwitch'
        Get-HVCallCount 'Move-VM' | Should -Be 0
    }
    It 'where the cards are now cannot be read: every card the repair changed is named, with the command, and the reason is said' {
        Mock Connect-VMNetworkAdapter -ParameterFilter { $SwitchName -eq 'ClusterOnly' } { throw 'access denied' }
        $script:Reads = 0
        Mock Get-MoveLiveSwitches {
            $script:Reads = $script:Reads + 1
            if ($script:Reads -ge 3) { throw 'the RPC server is unavailable' }
            if ($script:Reads -eq 1) { return @{ '00155D000001' = 'ClusterOnly'; '00155D000003' = 'ExtSwitch' } }
            return @{ '00155D000001' = 'ExtSwitch'; '00155D000003' = 'ExtSwitch' }
        }
        Mock Restore-MoveLiveSwitches { throw 'access denied' }
        $text = ''
        try { Invoke-VMMove -Plan $script:Plan } catch { $text = "$($_.Exception.Message)" }
        $text | Should -BeLike "$($script:Head) Where its cards are now could not be read (the RPC server is unavailable). LIVE may have lost its network: *"
        $text | Should -BeLike "*card 'NIC A' (00155D000001) was on 'ClusterOnly', where it is now is not known; to put it back: *"
        $text | Should -BeLike "*Where-Object MacAddress -eq '00155D000001' | Connect-VMNetworkAdapter -SwitchName 'ClusterOnly'."
        Get-HVCallCount 'Move-VM' | Should -Be 0
    }
    It 'a card that was not connected is put back with Disconnect; a card back where it was is not named' {
        $plan = @{ Row = [pscustomobject]@{ name = 'LIVE'; id = "$($script:Vm.VMId)"; cards = @(@{ Name = 'NIC B'; Mac = '00155D000002' }) }; From = '' }
        Mock Get-MoveLiveSwitches { @{ '00155D000001' = 'ClusterOnly'; '00155D000002' = 'ExtSwitch' } }
        $before = @{ '00155D000001' = 'ClusterOnly'; '00155D000002' = '' }
        $text = Get-MoveRestoreFailText -Plan $plan -Before $before -Changed @('00155D000001', '00155D000002') -Why 'x'
        $text | Should -BeLike "*card 'NIC B' (00155D000002) was not connected, it is on 'ExtSwitch' now; to put it back: Get-VM -Id '*' | *"
        $text | Should -BeLike "*Where-Object MacAddress -eq '00155D000002' | Disconnect-VMNetworkAdapter."
        $text | Should -Not -BeLike '*00155D000001*'
        $text | Should -Not -BeLike '*-ComputerName*'
    }
    It 'every card back where it was when read again: said so, no command' {
        $plan = @{ Row = [pscustomobject]@{ name = 'LIVE'; id = "$($script:Vm.VMId)"; cards = @() }; From = '' }
        Mock Get-MoveLiveSwitches { @{ '00155D000001' = 'ClusterOnly' } }
        $text = Get-MoveRestoreFailText -Plan $plan -Before @{ '00155D000001' = 'ClusterOnly' } -Changed @('00155D000001') -Why 'x'
        $text | Should -BeLike '* Read again now, every card of it is on the switch it was on.'
    }
    It 'a switch name from outside stands in the command as a quoted literal' {
        $plan = @{ Row = [pscustomobject]@{ name = 'LIVE'; id = "$($script:Vm.VMId)"; cards = @() }; From = '' }
        Get-MoveCardBackCommand -Plan $plan -Mac '00155D000001' -Switch "x'; Remove-Item C:\ -Recurse #" |
            Should -BeLike "*Connect-VMNetworkAdapter -SwitchName 'x''; Remove-Item C:\ -Recurse #'"
    }
}
