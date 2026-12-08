# The stand-in world of phase 5 (Move VMs), part 5: the repair of Hyper-V's report (Connect and Disconnect on a card, the live card as
# the Source), what Hyper-V says for a VM under the cluster's care, what a move leaves behind, and the ping of a VM.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Disconnect-VMNetworkAdapter and the live card' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Imds = 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'
        $script:Vm = New-HVMoveVm -Name 'LEGACY01' -Cards @((New-HVMoveCard -Name 'Main' -Switch 'ExtSwitch'),
            (New-HVMoveCard -Name 'Guest' -Switch 'AZSHCI_GUEST-IMDS_DO_NOT_MODIFY'))
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n2' -Vm $script:Vm
        $script:W.Switches = @([pscustomobject]@{ Name = 'ExtSwitch' })
    }
    It 'the card of the report is set to no switch; the report is clean afterwards; the VM and its live card are not changed' {
        $r = Compare-VM -VM $script:Vm -DestinationHost 'HV-NODE-01' -IncludeStorage -DestinationStoragePath 'V:\Hyper-V\LEGACY01'
        $r.Incompatibilities.Count | Should -Be 1
        $card = $r.Incompatibilities[0].Source
        $card.Name | Should -Be 'Guest'
        Disconnect-VMNetworkAdapter -VMNetworkAdapter $card
        $card.SwitchName | Should -Be ''
        $script:Vm.TestNics[1].SwitchName | Should -Be 'AZSHCI_GUEST-IMDS_DO_NOT_MODIFY'
        @((Compare-VM -CompatibilityReport $r).Incompatibilities).Count | Should -Be 0
        $call = (Get-HVMoveCalls 'Disconnect-VMNetworkAdapter')[0].Args
        $call.Adapter | Should -Be 'Guest'
        $call.Mac | Should -Be $script:Vm.TestNics[1].MacAddress
        $call.Was | Should -Be 'AZSHCI_GUEST-IMDS_DO_NOT_MODIFY'
        Get-HVChangeCalls | Should -Contain 'Disconnect-VMNetworkAdapter'
    }
    It 'after Move-VM the card is not connected at the destination, the other card is on its switch, the MAC addresses stay' {
        $macs = @($script:Vm.TestNics | ForEach-Object { $_.MacAddress })
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Vm.VMId -RemoveResources -Force
        $r = Compare-VM -VM $script:Vm -DestinationHost 'HV-NODE-01' -IncludeStorage -DestinationStoragePath 'V:\Hyper-V\LEGACY01'
        Disconnect-VMNetworkAdapter -VMNetworkAdapter $r.Incompatibilities[0].Source
        Move-VM -CompatibilityReport (Compare-VM -CompatibilityReport $r)
        $now = Get-VM -Id $script:Vm.VMId
        @($now.TestNics | ForEach-Object { $_.SwitchName }) | Should -Be @('ExtSwitch', '')
        @($now.TestNics | ForEach-Object { $_.MacAddress }) | Should -Be $macs
        $now.TestNics[1].ComputerName | Should -Be 'HV-NODE-01'
        $now.MoveCount | Should -Be 1
    }
    It 'Connect-VMNetworkAdapter now records the switch the card was on' {
        $c = New-HVMoveCard -Switch 'Old'
        Connect-VMNetworkAdapter -VMNetworkAdapter $c -SwitchName 'New'
        (Get-HVMoveCalls 'Connect-VMNetworkAdapter')[0].Args.Was | Should -Be 'Old'
        $c.SwitchName | Should -Be 'New'
    }
    It 'RepairTouchesSource: the Source of the entry is the live card, so Disconnect and Connect change the running VM' {
        $script:W.RepairTouchesSource = $true
        $r = Compare-VM -VM $script:Vm -DestinationHost 'HV-NODE-01' -IncludeStorage -DestinationStoragePath 'V:\Hyper-V\LEGACY01'
        $card = $r.Incompatibilities[0].Source
        [object]::ReferenceEquals($card, $script:Vm.TestNics[1]) | Should -BeTrue
        Disconnect-VMNetworkAdapter -VMNetworkAdapter $card
        (Get-VMNetworkAdapter -VM (Get-VM -Id $script:Vm.VMId -ComputerName 'azl-n2.corp.example'))[1].SwitchName | Should -Be ''
        Connect-VMNetworkAdapter -VMNetworkAdapter (Get-VMNetworkAdapter -VM $script:Vm)[1] -SwitchName 'AZSHCI_GUEST-IMDS_DO_NOT_MODIFY'
        $script:Vm.TestNics[1].SwitchName | Should -Be 'AZSHCI_GUEST-IMDS_DO_NOT_MODIFY'
    }
    It 'RepairTouchesSource can name VMs: another VM still gets copies' {
        $script:W.RepairTouchesSource = @('SOMEONE-ELSE')
        $r = Compare-VM -VM $script:Vm -DestinationHost 'HV-NODE-01'
        [object]::ReferenceEquals($r.Incompatibilities[0].Source, $script:Vm.TestNics[1]) | Should -BeFalse
        $script:W.RepairTouchesSource = @('LEGACY01')
        $r = Compare-VM -VM $script:Vm -DestinationHost 'HV-NODE-01'
        [object]::ReferenceEquals($r.Incompatibilities[0].Source, $script:Vm.TestNics[1]) | Should -BeTrue
    }
}

Describe 'what Hyper-V says for a VM under the cluster care (MoveClusteredRefusal)' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
        $script:W.Switches = @([pscustomobject]@{ Name = 'ExtSwitch' })
        $script:Ask = { Compare-VM -VM $script:Web -DestinationHost 'HV-NODE-01' -IncludeStorage -DestinationStoragePath 'V:\Hyper-V\APP-WEB01' }
    }
    It 'by default Compare-VM says nothing for a VM that has its role' {
        @((& $script:Ask).Incompatibilities).Count | Should -Be 0
    }
    It 'a list of answers: they are in the report while the role is there and gone once it is removed' {
        $script:W.MoveClusteredRefusal = @(@{ Message = 'The virtual machine is clustered.'; MessageId = 25005 })
        $r = & $script:Ask
        @($r.Incompatibilities).Count | Should -Be 1
        $r.Incompatibilities[0].MessageId | Should -Be 25005
        $r.Incompatibilities[0].Message | Should -Be 'The virtual machine is clustered.'
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        @((Compare-VM -CompatibilityReport $r).Incompatibilities).Count | Should -Be 0
        @((& $script:Ask).Incompatibilities).Count | Should -Be 0
    }
    It 'a text: Compare-VM throws it for a VM with a role, not for one without' {
        $script:W.MoveClusteredRefusal = 'The VM is a cluster resource.'
        { & $script:Ask } | Should -Throw '*cluster resource*'
        $test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        { Compare-VM -VM $test -DestinationHost $script:N1 } | Should -Not -Throw
    }
    It 'the answer is for a destination outside the cluster only: another node gets none' {
        $script:W.MoveClusteredRefusal = @(@{ Message = 'clustered'; MessageId = 25005 })
        @((Compare-VM -VM $script:Web -DestinationHost 'azl-n2.corp.example').Incompatibilities).Count | Should -Be 0
    }
    It 'it can sit next to a 33012 entry and next to MoveIncompat' {
        $script:W.MoveClusteredRefusal = @(@{ Message = 'clustered'; MessageId = 25005 })
        $script:W.Switches = @([pscustomobject]@{ Name = 'Other' })
        $script:W.MoveIncompat['APP-WEB01'] = @(@{ Message = 'processor'; MessageId = 14420 })
        @((& $script:Ask).Incompatibilities | ForEach-Object { $_.MessageId } | Sort-Object) | Should -Be @(14420, 25005, 33012)
    }
}

Describe 'what a move leaves behind' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        $script:Folder = 'C:\ClusterStorage\Volume1\HVNode-PathTest\VM01'
        $script:Share = "\\$($script:N1)\C`$\ClusterStorage\Volume1\HVNode-PathTest\VM01"
    }
    It 'MoveLeavesFiles: a move that throws leaves those files in the destination folder, and the VM stays' {
        $script:W.MoveFails = @{ VM01 = 'The migration failed: 0x8007274D' }
        $script:W.MoveLeavesFiles = @{ VM01 = @('disk0.vhdx', 'half.avhdx') }
        $r = Compare-VM -VM $script:Test -DestinationHost $script:N1 -IncludeStorage -DestinationStoragePath $script:Folder
        { Move-VM -CompatibilityReport $r } | Should -Throw '*0x8007274D*'
        @(Get-ChildItem -LiteralPath $script:Share | ForEach-Object { $_.Name }) | Should -Be @('disk0.vhdx', 'half.avhdx')
        (Get-VM -Id $script:Test.VMId).Name | Should -Be 'VM01'
        $script:Test.MoveCount | Should -Be 0
    }
    It 'without the key a failed move leaves no folder at the destination' {
        $script:W.MoveFails = 'refused'
        $r = Compare-VM -VM $script:Test -DestinationHost $script:N1 -IncludeStorage -DestinationStoragePath $script:Folder
        { Move-VM -CompatibilityReport $r } | Should -Throw
        Test-Path -LiteralPath $script:Share | Should -BeFalse
    }
    It 'MoveLeftBehind: after a move that worked the source folder stays with those files' {
        $script:W.MoveLeftBehind = @{ VM01 = @('notes.txt') }
        $r = Compare-VM -VM $script:Test -DestinationHost $script:N1 -IncludeStorage -DestinationStoragePath $script:Folder
        Move-VM -CompatibilityReport $r
        @(Get-ChildItem -LiteralPath 'V:\Hyper-V\VM01' | ForEach-Object { $_.Name }) | Should -Be @('notes.txt')
        Test-Path -LiteralPath $script:Share | Should -BeTrue
    }
    It 'MoveLeftBehind with an empty list: an empty folder stays' {
        $script:W.MoveLeftBehind = @{ VM01 = @() }
        $r = Compare-VM -VM $script:Test -DestinationHost $script:N1 -IncludeStorage -DestinationStoragePath $script:Folder
        Move-VM -CompatibilityReport $r
        Test-Path -LiteralPath 'V:\Hyper-V\VM01' | Should -BeTrue
        @(Get-ChildItem -LiteralPath 'V:\Hyper-V\VM01').Count | Should -Be 0
    }
    It 'every move counts: MoveCount and the computer of the cards follow the VM there and back' {
        $r = Compare-VM -VM $script:Test -DestinationHost $script:N1 -IncludeStorage -DestinationStoragePath $script:Folder
        Move-VM -CompatibilityReport $r
        $script:Test.MoveCount | Should -Be 1
        $script:Test.TestNics[0].ComputerName | Should -Be $script:N1
        $back = Compare-VM -VM $script:Test -DestinationHost 'HV-NODE-01' -IncludeStorage -DestinationStoragePath 'V:\Hyper-V\VM01'
        Move-VM -CompatibilityReport $back
        $script:Test.MoveCount | Should -Be 2
        $script:Test.TestNics[0].ComputerName | Should -Be 'HV-NODE-01'
    }
}

Describe 'the ping of a VM (Get-PathLatency)' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
        $script:Ip = "$($script:Web.TestNics[0].IPAddresses[0])"
    }
    It 'a running VM answers, an address of no VM answers as before, every ping is counted' {
        Get-PathLatency -ComputerName $script:Ip | Should -Be 0.8
        Get-PathLatency -ComputerName '192.0.2.77' | Should -Be 0.8
        Get-HVCallCount 'Get-PathLatency' | Should -Be 2
    }
    It 'a VM that is off does not answer' {
        $db = Get-HVMoveVmOn -W $script:W -Where 'azl-n2' -Name 'APP-DB02'
        Get-PathLatency -ComputerName "$($db.TestNics[0].IPAddresses[0])" | Should -BeNullOrEmpty
    }
    It 'GuestPing decides for the address it names, true or false' {
        $script:W.GuestPing[$script:Ip] = $false
        Get-PathLatency -ComputerName $script:Ip | Should -BeNullOrEmpty
        $script:W.GuestPing[$script:Ip] = $true
        Get-PathLatency -ComputerName $script:Ip | Should -Be 0.8
        $script:W.GuestPing['192.0.2.77'] = $false
        Get-PathLatency -ComputerName '192.0.2.77' | Should -BeNullOrEmpty
    }
    It 'GuestLostAfterMove: the VM answers until Move-VM moved it, then its addresses are silent' {
        $script:W.GuestLostAfterMove = @('APP-WEB01')
        $script:W.Switches = @([pscustomobject]@{ Name = 'ExtSwitch' })
        Get-PathLatency -ComputerName $script:Ip | Should -Be 0.8
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        $r = Compare-VM -VM $script:Web -DestinationHost 'HV-NODE-01' -IncludeStorage -DestinationStoragePath 'V:\Hyper-V\APP-WEB01'
        Move-VM -CompatibilityReport $r
        Get-PathLatency -ComputerName $script:Ip | Should -BeNullOrEmpty
        $sql = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-SQL01'
        Get-PathLatency -ComputerName "$($sql.TestNics[0].IPAddresses[0])" | Should -Be 0.8
    }
}
