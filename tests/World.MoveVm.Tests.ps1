# The stand-in world of phase 5 (Move VMs), part 3: what the world knows about a VM: its cards (VLAN, isolation, port profile), its
# disks and their parents, what Hyper-V reports for it (status, start action), and where its files lie. The product is not called.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'the cards' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
    }
    It 'a card without settings is untagged, has no isolation and no port profile' {
        $c = New-HVMoveCard
        $c.VlanSetting.OperationMode | Should -Be 'Untagged'
        $c.VlanSetting.AccessVlanId | Should -Be 0
        $c.IsolationSetting.IsolationMode | Should -Be 'None'
        $c.IsolationSetting.DefaultIsolationID | Should -Be 0
        $c.TestProfile | Should -Be ''
        $c.MacAddress | Should -Match '^00155D[0-9A-F]{6}$'
    }
    It '-Vlan makes an access VLAN, -Mode Trunk a trunk, -Isolation the isolation VLAN of a logical network' {
        $a = New-HVMoveCard -Vlan 42
        $a.VlanSetting.OperationMode | Should -Be 'Access'
        $a.VlanSetting.AccessVlanId | Should -Be 42
        (New-HVMoveCard -Mode 'Trunk').VlanSetting.OperationMode | Should -Be 'Trunk'
        $i = New-HVMoveCard -Isolation 205
        $i.IsolationSetting.IsolationMode | Should -Be 'Vlan'
        $i.IsolationSetting.DefaultIsolationID | Should -Be 205
    }
    It '-Profile is the port profile of the network controller; zeros is the all zero GUID' {
        $guid = '3f2a1c55-0b8e-4d3a-9d6e-1a2b3c4d5e6f'
        (New-HVMoveCard -Profile $guid).TestProfile | Should -Be $guid
        (New-HVMoveCard -Profile 'zeros').TestProfile | Should -Be '00000000-0000-0000-0000-000000000000'
    }
    It 'Get-VMNetworkAdapter shows the card of a VM with its settings, and the card knows the computer that holds the VM' {
        $vm = New-HVMoveVm -Name 'VLAN01' -Vlan 30
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n2' -Vm $vm
        $card = @(Get-VMNetworkAdapter -VM $vm)[0]
        $card.VlanSetting.AccessVlanId | Should -Be 30
        $card.ComputerName | Should -Be 'azl-n2.corp.example'
        $web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
        $web.TestNics[0].ComputerName | Should -Be $script:N1
        $web.TestNics[0].VlanSetting.OperationMode | Should -Be 'Untagged'
        (Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01').TestNics[0].ComputerName | Should -Be 'HV-NODE-01'
    }
    It 'the test VM carries the VLAN of the settings on its card' {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Add-HVCluster -W $global:HVWorld
        $global:HVWorld.VMVlan = @([pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = 77 })
        Add-HVMoveWorld -W $global:HVWorld
        (Get-HVMoveVmOn -W $global:HVWorld -Where 'host' -Name 'VM01').TestNics[0].VlanSetting.AccessVlanId | Should -Be 77
    }
    It 'this server has its own VLAN (HostVlan), read with -ManagementOS' {
        (Get-VMNetworkAdapterVlan -ManagementOS).OperationMode | Should -Be 'Untagged'
        $script:W.HostVlan = @([pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = 30 })
        (Get-VMNetworkAdapterVlan -ManagementOS).AccessVlanId | Should -Be 30
    }
}

Describe 'what Hyper-V reports for a VM' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
    }
    It 'a VM is "Operating normally", its first OperationalStatus is Ok, it starts by itself' {
        $web = Get-VM -Id (Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01').VMId -ComputerName $script:N1
        $web.Status | Should -Be 'Operating normally'
        @($web.OperationalStatus)[0] | Should -Be 'Ok'
        $web.AutomaticStartAction | Should -Be 'StartIfRunning'
        $web.IsClustered | Should -BeTrue
        $web.MoveCount | Should -Be 0
    }
    It '-StartAction, -Status and -OpStatus set what the VM reports' {
        $vm = New-HVMoveVm -Name 'BUSY01' -StartAction 'Nothing' -Status 'Backing up' -OpStatus @('Backing up', 'Ok')
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n2' -Vm $vm
        $now = Get-VM -Id $vm.VMId -ComputerName 'azl-n2.corp.example'
        $now.AutomaticStartAction | Should -Be 'Nothing'
        $now.Status | Should -Be 'Backing up'
        @($now.OperationalStatus)[0] | Should -Be 'Backing up'
    }
    It 'a VM without a cluster role (-NoRole) is not clustered; a VM on this server is not either' {
        $vm = New-HVMoveVm -Name 'LONE01'
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n3' -Vm $vm -NoRole
        $vm.IsClustered | Should -BeFalse
        $script:W.ClusterRoles.ContainsKey("$($vm.VMId)".ToLower()) | Should -BeFalse
        (Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01').IsClustered | Should -BeFalse
    }
}

Describe 'disks and their parents' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Vol = 'C:\ClusterStorage\Volume2'
        $script:Chain = @("$($script:Vol)\Base\mid.avhdx", "$($script:Vol)\Base\root.vhdx")
        $script:Diff = New-HVMoveVm -Name 'DIFF01' -Dir $script:Vol -Disks @(@{ Path = "$($script:Vol)\DIFF01\a.vhdx"; Parent = $script:Chain; SizeGB = 80 })
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n2' -Vm $script:Diff
    }
    It 'Get-VHD gives the chain of parents, nearest first, and the disk of the VM is in Get-VMHardDiskDrive' {
        (Get-VHD -Path "$($script:Vol)\DIFF01\a.vhdx").ParentPath | Should -Be $script:Chain[0]
        (Get-VHD -Path $script:Chain[0]).ParentPath | Should -Be $script:Chain[1]
        (Get-VHD -Path $script:Chain[1]).ParentPath | Should -Be ''
        (Get-VHD -Path "$($script:Vol)\DIFF01\a.vhdx").Size | Should -Be ([int64](80GB))
        @(Get-VMHardDiskDrive -VM $script:Diff).Count | Should -Be 1
        (Get-VMHardDiskDrive -VM $script:Diff)[0].Path | Should -Be "$($script:Vol)\DIFF01\a.vhdx"
    }
    It 'the parent lies in a folder of its own on the node, outside the folder of the VM' {
        $base = "\\azl-n2.corp.example\C`$\ClusterStorage\Volume2"
        @(Get-ChildItem -LiteralPath "$base\Base" | ForEach-Object { $_.Name } | Sort-Object) | Should -Be @('mid.avhdx', 'root.vhdx')
        @(Get-ChildItem -LiteralPath "$base\DIFF01" | ForEach-Object { $_.Name }) | Should -Be @('a.vhdx')
    }
    It 'a move with the storage takes the disk and copies the parents; the parents stay where they were' {
        $folder = 'C:\ClusterStorage\Volume1\DIFF01'
        $r = Compare-VM -VM $script:Diff -DestinationHost $script:N1 -IncludeStorage -DestinationStoragePath $folder
        Move-VM -CompatibilityReport $r
        (Get-VHD -Path "$folder\a.vhdx").ParentPath | Should -Be "$folder\mid.avhdx"
        (Get-VHD -Path "$folder\mid.avhdx").ParentPath | Should -Be "$folder\root.vhdx"
        (Get-VHD -Path "$folder\root.vhdx").ParentPath | Should -Be ''
        $script:W.Vhds.ContainsKey("$($script:Vol)\DIFF01\a.vhdx") | Should -BeFalse
        $script:W.Vhds.ContainsKey($script:Chain[0]) | Should -BeTrue
        @(Get-ChildItem -LiteralPath "\\azl-n2.corp.example\C`$\ClusterStorage\Volume2\Base").Count | Should -Be 2
        Test-Path -LiteralPath "\\azl-n2.corp.example\C`$\ClusterStorage\Volume2\DIFF01" | Should -BeFalse
        @(Get-ChildItem -LiteralPath "\\$($script:N1)\C`$\ClusterStorage\Volume1\DIFF01").Count | Should -Be 3
    }
    It 'two disks with one file name are possible: both are listed' {
        $vm = New-HVMoveVm -Name 'SAME01' -Dir $script:Vol -Disks @("$($script:Vol)\SAME01\x\disk.vhdx", "$($script:Vol)\SAME01\y\disk.vhdx")
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n3' -Vm $vm
        @(Get-VMHardDiskDrive -VM $vm | ForEach-Object { ($_.Path -split '\\')[-1] }) | Should -Be @('disk.vhdx', 'disk.vhdx')
        (Get-VHD -Path "$($script:Vol)\SAME01\y\disk.vhdx").ParentPath | Should -Be ''
    }
    It 'a VM without -Disks keeps its one disk, and Get-VHD names no parent for it' {
        $web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
        (Get-VHD -Path $web.TestDrives[0].Path).ParentPath | Should -Be ''
    }
}

Describe 'the product reads what the world gives (Get-MoveCards, Get-MoveDiskFiles, Get-MoveRow)' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Guid = '3f2a1c55-0b8e-4d3a-9d6e-1a2b3c4d5e6f'
    }
    It 'cards: VLAN in words, the isolation VLAN first, the profile of the network controller, the switch, the MAC and the addresses' {
        $cards = @((New-HVMoveCard -Name 'A' -Vlan 30 -Ips @('10.1.1.5')), (New-HVMoveCard -Name 'B'), (New-HVMoveCard -Name 'C' -Mode 'Trunk'),
            (New-HVMoveCard -Name 'D' -Vlan 30 -Isolation 205 -Profile $script:Guid), (New-HVMoveCard -Name 'E' -Profile 'zeros' -Dynamic $true))
        $vm = New-HVMoveVm -Name 'CARDS01' -Cards $cards
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n2' -Vm $vm
        $got = @(Get-MoveCards -Vm $vm)
        @($got | ForEach-Object { $_.Vlan }) | Should -Be @('VLAN 30', 'untagged', 'trunk', 'VLAN 205', 'untagged')
        @($got | ForEach-Object { $_.Profile }) | Should -Be @('', '', '', $script:Guid, '')
        $got[0].Switch | Should -Be 'ExtSwitch'
        $got[0].Mac | Should -Be $cards[0].MacAddress
        @($got[0].Ips) | Should -Be @('10.1.1.5')
        $got[4].DynamicMac | Should -BeTrue
    }
    It 'cards: a profile that cannot be read comes back as ProfileWhy' {
        $vm = New-HVMoveVm -Name 'CARDS02' -Cards @(New-HVMoveCard -Profile $script:Guid)
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n2' -Vm $vm
        $script:W.PortFeatureFails = 'the network controller does not answer'
        @(Get-MoveCards -Vm $vm)[0].ProfileWhy | Should -Match 'does not answer'
    }
    It 'disks: every file with its parents; a disk of a VM without a chain has none' {
        $parents = @('C:\ClusterStorage\Volume2\Base\root.vhdx')
        $disk = @{ Path = 'C:\ClusterStorage\Volume2\FILES01\a.vhdx'; Parent = $parents }
        $vm = New-HVMoveVm -Name 'FILES01' -Dir 'C:\ClusterStorage\Volume2' -Disks @($disk)
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n2' -Vm $vm
        $files = @(Get-MoveDiskFiles -Vm $vm -Fqdn 'azl-n2.corp.example')
        $files.Count | Should -Be 1
        @($files[0].Parents) | Should -Be $parents
        $web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
        @(@(Get-MoveDiskFiles -Vm $web -Fqdn $script:N1)[0].Parents).Count | Should -Be 0
    }
    It 'the row of a VM carries its folder, start action, status and the facts of its cards and files' {
        $vm = New-HVMoveVm -Name 'ROW01' -StartAction 'Nothing' -Status 'Merging disks' -OpStatus @('Merging disks')
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n2' -Vm $vm
        $row = Get-MoveRow -Vm $vm -Fqdn 'azl-n2.corp.example' -Side 'cluster' -Label 'AZL-N2'
        $row.path | Should -Be 'C:\ClusterStorage\Volume1\ROW01'
        $row.startAction | Should -Be 'Nothing'
        $row.status | Should -Be 'Merging disks'
        $row.statusOk | Should -BeFalse
        @($row.cards).Count | Should -Be 1
        @($row.files).Count | Should -Be 1
        @($row.factsWhy).Count | Should -Be 0
        $web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
        (Get-MoveRow -Vm $web -Fqdn $script:N1 -Side 'cluster' -Label 'AZL-N1').statusOk | Should -BeTrue
    }
}
