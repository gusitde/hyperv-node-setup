# Phase 5, what is read about a VM (Move/Facts.ps1): the VM by its id (never by its name), the names with the fixed MAC addresses,
# the cards with their VLAN and the port profile of the network controller, and the disk files with the chain of their parents.
# All reads: no changing command ever runs. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-MoveVM: a VM by its id' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where 'azl-n1' -Name 'APP-WEB01'
    }
    It 'on a node, by id, in any letter case: the VM; on this server with an empty computer name' {
        (Get-MoveVM -Id "$($script:Web.VMId)" -Fqdn $script:N1).Name | Should -Be 'APP-WEB01'
        (Get-MoveVM -Id "$($script:Web.VMId)".ToUpper() -Fqdn $script:N1).Name | Should -Be 'APP-WEB01'
        $test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        (Get-MoveVM -Id "$($test.VMId)" -Fqdn '').Name | Should -Be 'VM01'
    }
    It 'a VM is taken by its id, never by its name: two VMs of one name are told apart' {
        $twin = Add-HVEngVm -Name 'APP-WEB01' -Where 'azl-n2'
        (Get-MoveVM -Id "$($twin.VMId)" -Fqdn 'azl-n2.corp.example').VMId | Should -Be $twin.VMId
        Get-MoveVM -Id "$($twin.VMId)" -Fqdn $script:N1 | Should -BeNullOrEmpty
        (Get-MoveVM -Id "$($script:Web.VMId)" -Fqdn $script:N1).VMId | Should -Be $script:Web.VMId
    }
    It 'an id that the computer does not hold is $null: the error of the category ObjectNotFound, and the answer of nothing' {
        $other = [guid]::NewGuid().ToString()
        Get-MoveVM -Id $other -Fqdn $script:N1 | Should -BeNullOrEmpty
        $script:W.MoveNotFound = 'empty'
        Get-MoveVM -Id $other -Fqdn $script:N1 | Should -BeNullOrEmpty
    }
    It 'an id that is no GUID throws before anything is asked' {
        { Get-MoveVM -Id 'not-a-guid' -Fqdn $script:N1 } | Should -Throw
        Get-HVCallCount 'Get-VM' | Should -Be 0
    }
    It 'another error than "not found": the list of all VMs of that computer decides, so the VM is still found' {
        Mock Get-VM -ParameterFilter { $null -ne $Id } { throw 'The RPC server is unavailable' }
        (Get-MoveVM -Id "$($script:Web.VMId)" -Fqdn $script:N1).Name | Should -Be 'APP-WEB01'
        Get-MoveVM -Id ([guid]::NewGuid().ToString()) -Fqdn $script:N1 | Should -BeNullOrEmpty
    }
    It 'a computer that cannot be asked at all is an error to the caller, never "the VM is not there"' {
        $script:W.VmRowsFail = @($script:N1)
        { Get-MoveVM -Id "$($script:Web.VMId)" -Fqdn $script:N1 } | Should -Throw '*cannot reach*'
    }
}

Describe 'Get-MoveNames: the VMs of a computer for a twin check' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'id, name, state and the fixed MAC addresses of the cards, in the one form the wizard compares' {
        $fixed = New-HVMoveCard -Mac '00-15-5d-aa-bb-01'
        $moving = New-HVMoveCard -Mac '00155DAABB02' -Dynamic $true
        $vm = Add-HVEngVm -Name 'MACS' -Cards @($fixed, $moving) -State 'Off'
        $row = @(Get-MoveNames -Fqdn 'azl-n1.corp.example') | Where-Object { $_.name -eq 'MACS' }
        $row.id | Should -Be "$($vm.VMId)"
        $row.state | Should -Be 'Off'
        $row.macs | Should -Be @('00155DAABB01')
    }
    It 'this server with an empty name; every VM is listed' {
        @(Get-MoveNames -Fqdn '').name | Should -Be @('VM01')
        @(Get-MoveNames -Fqdn 'azl-n1.corp.example').Count | Should -Be 2
    }
    It 'a computer that cannot be read: the error goes to the caller' {
        $script:W.VmRowsFail = @('azl-n2.corp.example')
        { Get-MoveNames -Fqdn 'azl-n2.corp.example' } | Should -Throw '*cannot reach*'
    }
}

Describe 'Get-MoveCardVlan and Get-MoveCardProfile' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'Get-MoveCardVlan: <Label>' -ForEach @(
        @{ Label = 'an access VLAN'; Card = { New-HVMoveCard -Vlan 120 }; Want = 'VLAN 120' }
        @{ Label = 'no VLAN'; Card = { New-HVMoveCard }; Want = 'untagged' }
        @{ Label = 'the isolation VLAN of a logical network wins over the access VLAN'; Card = { New-HVMoveCard -Vlan 120 -Isolation 77 }; Want = 'VLAN 77' }
        @{ Label = 'a trunk (its VLANs are not read)'; Card = { New-HVMoveCard -Mode 'Trunk' }; Want = 'trunk' }
        @{ Label = 'access mode with VLAN 0'; Card = { New-HVMoveCard -Mode 'Access' }; Want = 'untagged' }
    ) {
        Get-MoveCardVlan -Nic (& $Card) | Should -Be $Want
    }
    It 'Get-MoveCardVlan: a card without a VLAN setting is "not read"' {
        $card = New-HVMoveCard
        $card.VlanSetting = $null
        Get-MoveCardVlan -Nic $card | Should -Be 'not read'
    }
    It 'Get-MoveCardProfile: the ProfileId of a card that the network controller manages, asked with the feature id and no computer name' {
        $guid = '0b1c2d3e-4f50-4a6b-8c7d-9e0f1a2b3c4d'
        $card = New-HVMoveCard -Profile $guid
        $card.ComputerName = 'azl-n1.corp.example'
        Get-MoveCardProfile -Nic $card | Should -Be $guid
        $call = @(Get-HVMoveCalls 'Get-VMSwitchExtensionPortFeature')[0].Args
        $call.FeatureId | Should -Be '9940cd46-8b06-43bb-b9d5-93d50381fd56'
        $call.Host | Should -Be 'azl-n1.corp.example'
    }
    It 'Get-MoveCardProfile: no profile and an all-zero profile are "not managed", the empty text' {
        Get-MoveCardProfile -Nic (New-HVMoveCard) | Should -Be ''
        Get-MoveCardProfile -Nic (New-HVMoveCard -Profile 'zeros') | Should -Be ''
    }
    It 'Get-MoveCardProfile: the ProfileId may stand on the object itself, and a text that is no GUID is not a profile' {
        $guid = '1b1c2d3e-4f50-4a6b-8c7d-9e0f1a2b3c4d'
        Mock Get-VMSwitchExtensionPortFeature { [pscustomobject]@{ ProfileId = $guid } }
        Get-MoveCardProfile -Nic (New-HVMoveCard) | Should -Be $guid
        Mock Get-VMSwitchExtensionPortFeature { [pscustomobject]@{ SettingData = [pscustomobject]@{ ProfileId = 'garbage' } } }
        Get-MoveCardProfile -Nic (New-HVMoveCard) | Should -Be ''
    }
    It 'Get-MoveCardProfile: a read that fails goes to the caller' {
        $script:W.PortFeatureFails = 'the extension is not bound'
        { Get-MoveCardProfile -Nic (New-HVMoveCard -Profile 'zeros') } | Should -Throw '*the extension is not bound*'
    }
}

Describe 'Get-MoveCards: the cards of a VM' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'name, switch, MAC, dynamic MAC, addresses, VLAN and profile of each card; a card that is not connected has an empty switch' {
        $guid = '0b1c2d3e-4f50-4a6b-8c7d-9e0f1a2b3c4d'
        $a = New-HVMoveCard -Name 'A' -Switch 'ExtSwitch' -Mac '00-15-5d-00-00-0a' -Ips @('10.0.0.5', '10.0.0.6') -Vlan 12 -Profile $guid
        $b = New-HVMoveCard -Name 'B' -Switch '' -Mac '00155D00000B' -Dynamic $true
        $vm = Add-HVEngVm -Name 'CARDS' -Cards @($a, $b)
        $cards = @(Get-MoveCards -Vm (Get-MoveVM -Id "$($vm.VMId)" -Fqdn 'azl-n1.corp.example'))
        $cards.Count | Should -Be 2
        $cards[0].Name | Should -Be 'A'
        $cards[0].Switch | Should -Be 'ExtSwitch'
        $cards[0].Mac | Should -Be '00155D00000A'
        $cards[0].DynamicMac | Should -BeFalse
        $cards[0].Ips | Should -Be @('10.0.0.5', '10.0.0.6')
        $cards[0].Vlan | Should -Be 'VLAN 12'
        $cards[0].Profile | Should -Be $guid
        $cards[1].Switch | Should -Be ''
        $cards[1].DynamicMac | Should -BeTrue
        $cards[1].Vlan | Should -Be 'untagged'
        $cards[1].Profile | Should -Be ''
    }
    It 'a profile that could not be read does not hide the card: the first line of the error is kept in ProfileWhy' {
        $script:W.PortFeatureFails = "the feature is not bound`nsecond line"
        $vm = Add-HVEngVm -Name 'CARDS'
        $cards = @(Get-MoveCards -Vm $vm)
        $cards.Count | Should -Be 1
        $cards[0].Profile | Should -Be ''
        $cards[0].ProfileWhy | Should -Be 'the feature is not bound'
    }
    It 'a read of the cards that fails goes to the caller' {
        Mock Get-VMNetworkAdapter { throw 'the VM service does not answer' }
        { Get-MoveCards -Vm (Add-HVEngVm -Name 'CARDS') } | Should -Throw '*does not answer*'
    }
}

Describe 'Get-MoveDiskParents and Get-MoveDiskFiles: the disk files and the chain of their parents' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'every disk file with its parents, nearest first; a parent outside the VM folder is listed (it is copied and stays)' {
        $chain = @('C:\ClusterStorage\Volume1\CHAIN\base.vhdx', 'C:\ClusterStorage\Volume1\Shared\golden.vhdx')
        $disks = @(@{ Path = 'C:\ClusterStorage\Volume1\CHAIN\a.avhdx'; Parent = $chain }, @{ Path = 'C:\ClusterStorage\Volume1\CHAIN\b.vhdx' })
        $vm = Add-HVEngVm -Name 'CHAIN' -Disks $disks
        $files = @(Get-MoveDiskFiles -Vm $vm -Fqdn 'azl-n1.corp.example')
        $files.Count | Should -Be 2
        $files[0].Path | Should -Be 'C:\ClusterStorage\Volume1\CHAIN\a.avhdx'
        $files[0].Parents | Should -Be @('C:\ClusterStorage\Volume1\CHAIN\base.vhdx', 'C:\ClusterStorage\Volume1\Shared\golden.vhdx')
        @($files[1].Parents).Count | Should -Be 0
    }
    It 'a pass-through disk has no file and is not listed' {
        $vm = Add-HVEngVm -Name 'PASS'
        $vm.TestDrives = @($vm.TestDrives) + [pscustomobject]@{ Path = ''; DiskNumber = 4; SupportPersistentReservations = $false }
        @(Get-MoveDiskFiles -Vm $vm -Fqdn '').Count | Should -Be 1
    }
    It 'a disk file that cannot be read goes to the caller' {
        $vm = Add-HVEngVm -Name 'GONE'
        $script:W.Vhds.Remove("$($vm.TestDrives[0].Path)")
        { Get-MoveDiskFiles -Vm $vm -Fqdn '' } | Should -Throw '*cannot read*'
    }
    It 'a chain is followed to its end, at most 64 levels: a loop of parents does not run for ever' {
        $vm = Add-HVEngVm -Name 'LOOP' -Disks @(@{ Path = 'C:\ClusterStorage\Volume1\LOOP\a.avhdx'; Parent = 'C:\ClusterStorage\Volume1\LOOP\b.vhdx' })
        $script:W.Vhds['C:\ClusterStorage\Volume1\LOOP\b.vhdx'].ParentPath = 'C:\ClusterStorage\Volume1\LOOP\a.avhdx'
        @(Get-MoveDiskParents -Remote @{} -Path 'C:\ClusterStorage\Volume1\LOOP\a.avhdx').Count | Should -Be 64
    }
}
