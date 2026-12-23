# Step 5, flow O: the place of the VMs on the cluster. The node (only one that can take a VM from here), the volume (Azure Local's own
# volume is listed and never offered; one that is not online is not offered), a switch for each card whose switch the node lacks, and the
# folder: the one the VM came from when it can be used, else a folder under the chosen volume, with every check made against the volume
# of the folder that is really used. Every test says what was asked, which changing commands ran, where the VMs are, and the record.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'flow O: the node' {
    BeforeEach { Initialize-HVOut }
    It 'a node that does not answer on TCP 6600 or 445 from here is not offered; the only node left is taken without a question' {
        $global:HVWorld.Ports['azl-n2.corp.example:6600'] = $false
        $global:HVWorld.Ports['azl-n3.corp.example:445'] = $false
        $code = Invoke-HVOutRun -Answers @('1', 'y', 'y', 'y')
        $code | Should -Be 0
        $why = 'it does not answer on TCP {0} from this server: it cannot take a VM from here\.$'
        Get-HVOutSaid ('^INFO AZL-N2 is not offered as the destination: ' + ($why -f '6600')) | Should -Be 1
        Get-HVOutSaid ('^INFO AZL-N3 is not offered as the destination: ' + ($why -f '445')) | Should -Be 1
        Get-HVOutSaid '^INFO The node: AZL-N1 \(azl-n1\.corp\.example\) \(the only one, so it is taken without a question\)$' | Should -Be 1
        Get-HVOutSeen 'Which node of the cluster' | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 5
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        (Get-HVMoveCalls -Name 'Move-VM')[0].Args.DestinationHost | Should -Be 'azl-n1.corp.example'
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example'; 'APP-OFF01' = 'host' }
    }
    It 'no node can take a VM from here: FAIL after the marking, exit 1, nothing asked, nothing changed, the record as it was' {
        foreach ($n in 'azl-n1', 'azl-n2', 'azl-n3') { $global:HVWorld.Ports["$n.corp.example:445"] = $false }
        $before = Get-HVOutRecordText
        $code = Invoke-HVOutRun
        $code | Should -Be 1
        Get-HVOutSaid '^FAIL No node of the cluster can take a VM from here\. Nothing was moved\.$' | Should -Be 1
        Get-HVOutSaid 'is not offered as the destination' | Should -Be 3
        Get-HVCallCount 'Read-Answer' | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        Get-HVOutRecordText | Should -Be $before
    }
    It 'the node is chosen by number: the VM goes to it, the cluster commands name the cluster, and the entry names the node' {
        $code = Invoke-HVOutRun -Answers @('2', '1', 'y', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSeen '^     2\) AZL-N2 \(azl-n2\.corp\.example\)$' | Should -Be 1
        Get-HVOutSaid '^WARN No test VM was moved between AZL-N2 and this server yet: the path with it is not proven$' | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        (Get-HVMoveCalls -Name 'Move-VM')[0].Args.DestinationHost | Should -Be 'azl-n2.corp.example'
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n2.corp.example'; 'APP-OFF01' = 'host' }
        $e = @(Get-HVOutEntries -Name 'APP-NEW01')[-1]
        $e.to | Should -Be 'AZL-N2'
        $e.result | Should -Be 'role made'
    }
    It 'the node of the proof has carried the test VM: no WARN about it' {
        $null = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        Get-HVOutSaid 'No test VM was moved between' | Should -Be 0
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
}

Describe 'flow O: the volume' {
    BeforeEach { Initialize-HVOut }
    It 'only the volume of Azure Local itself: it is listed in an INFO line, never offered, FAIL and exit 1, nothing changed' {
        Clear-HVMoveVolumes -W $global:HVWorld
        Add-HVMoveInfraVolume -W $global:HVWorld
        $code = Invoke-HVOutRun -Answers @('1')
        $code | Should -Be 1
        $own = 'is not offered: it is Azure Local''s own volume \(it keeps Infrastructure_1 for itself\)\.$'
        Get-HVOutSaid ('^INFO The volume Cluster Virtual Disk \(Infrastructure_1\) ' + $own) | Should -Be 1
        $none = '^FAIL The cluster has no workload volume: create one first \(Azure Local keeps Infrastructure_1 for itself\)\. '
        Get-HVOutSaid ($none + 'Nothing was moved\.$') | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        @(Get-HVOutEntries -Name 'APP-NEW01').Count | Should -Be 0
    }
    It 'the volume of Azure Local next to one workload volume: the workload volume is taken without a question, the other is named' {
        $W = $global:HVWorld
        Add-HVMoveInfraVolume -W $W
        $W.ClusterVolumes = @($W.ClusterVolumes | Where-Object { $_.Name -notmatch 'Vol2' })
        $code = Invoke-HVOutRun -Answers @('1', 'y', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSaid 'Infrastructure_1\) is not offered: it is Azure Local''s own volume' | Should -Be 1
        Get-HVOutSaid '^INFO The volume: C:\\ClusterStorage\\Volume1 .*\(the only one, so it is taken without a question\)$' | Should -Be 1
        Get-HVOutSeen 'Which volume of the cluster' | Should -Be 0
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        (Get-HVMoveCalls -Name 'Move-VM')[0].Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume1\APP-NEW01'
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
    It 'a volume that is not online is not offered, with its reason; the choice is between the others' {
        Add-HVMoveVolume -W $global:HVWorld -Name 'Cluster Virtual Disk (Vol3)' -Path 'C:\ClusterStorage\Volume3' -State 'Offline'
        $code = Invoke-HVOutRun -Answers @('1', '2', 'y', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSaid '^INFO The volume Cluster Virtual Disk \(Vol3\) is not offered: it is Offline, not Online\.$' | Should -Be 1
        Get-HVOutSeen '^     3\) C:\\' | Should -Be 0 -Because 'only the two online volumes are numbered'
        (Get-HVMoveCalls -Name 'Move-VM')[0].Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume2\APP-NEW01'
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
    It 'shows each volume with its free space and, for a thin one, the room of its pool; the chosen one is where the folder goes' {
        $W = $global:HVWorld
        Clear-HVMoveVolumes -W $W
        Add-HVMovePool -W $W -SizeGB 60000 -AllocatedGB 6000
        Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (Fix1)' -Path 'C:\ClusterStorage\Volume1' -FreeGB 2000 -SizeGB 4000
        Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (Thin1)' -Path 'C:\ClusterStorage\Volume2' -FreeGB 2000 -SizeGB 4000 -Thin
        $code = Invoke-HVOutRun -Answers @('1', '2', 'y', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSeen '^     1\) C:\\ClusterStorage\\Volume1   1\.95 TB free of 3\.91 TB$' | Should -Be 1
        Get-HVOutSeen '^     2\) C:\\ClusterStorage\\Volume2   1\.95 TB free of 3\.91 TB; thin: the storage pool has room for .* of it$' | Should -Be 1
        Get-HVOutSaid 'into the folder C:\\ClusterStorage\\Volume2\\APP-NEW01$' | Should -Be 1
        $room = '^INFO room on C:\\ClusterStorage\\Volume2: 1\.95 TB free on the volume, '
        Get-HVOutSaid ($room + '.* of room in the storage pool that all volumes share') | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
        @(Get-HVOutEntries -Name 'APP-NEW01')[-1].folder | Should -Be 'C:\ClusterStorage\Volume2\APP-NEW01'
    }
}

Describe 'flow O: a switch for each card' {
    BeforeEach { Initialize-HVOut }
    It 'two cards on two switches that the node lacks: one question for each, each card gets its own switch, nothing else is connected' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Switches = @('S1', 'S2')
        (Get-HVOutVm -Name 'APP-NEW01').TestNics = @((New-HVMoveCard -Name 'NicA' -Switch 'SwA' -Ips @('10.20.30.50')),
            (New-HVMoveCard -Name 'NicB' -Switch 'SwB' -Ips @('10.20.30.51')))
        $code = Invoke-HVOutRun -Answers @('1', '1', '2', '1', 'y', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSaid "^INFO AZL-N1 has no switch named 'SwA': a card on it needs another switch there\.$" | Should -Be 1
        Get-HVOutSaid "^INFO AZL-N1 has no switch named 'SwB': a card on it needs another switch there\.$" | Should -Be 1
        Test-HVOutOrder @("Which switch of AZL-N1 for the cards on 'SwA'\?", "Which switch of AZL-N1 for the cards on 'SwB'\?",
            'Move running VMs although') | Should -BeTrue
        Assert-HVOutChanges @{ 'Connect-VMNetworkAdapter' = 2; 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        $connect = @(Get-HVMoveCalls -Name 'Connect-VMNetworkAdapter')
        ($connect | Where-Object { $_.Args.Adapter -eq 'NicA' }).Args.SwitchName | Should -Be 'S2'
        ($connect | Where-Object { $_.Args.Adapter -eq 'NicB' }).Args.SwitchName | Should -Be 'S1'
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
        $cards = @((Get-HVOutEntries -Name 'APP-NEW01')[-1].cards)
        ($cards | Where-Object { $_.name -eq 'NicA' }).now | Should -Be 'S2'
        ($cards | Where-Object { $_.name -eq 'NicB' }).now | Should -Be 'S1'
    }
    It 'a switch that the node has is not asked for: only the missing one is' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Switches = @('ExtSwitch', 'S2')
        (Get-HVOutVm -Name 'APP-NEW01').TestNics = @((New-HVMoveCard -Name 'NicA' -Switch 'ExtSwitch' -Ips @('10.20.30.50')),
            (New-HVMoveCard -Name 'NicB' -Switch 'SwB' -Ips @('10.20.30.51')))
        $code = Invoke-HVOutRun -Answers @('1', '1', '1', 'y', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSeen 'Which switch of AZL-N1 for the cards on' | Should -Be 1
        Assert-HVOutChanges @{ 'Connect-VMNetworkAdapter' = 1; 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        $connect = (Get-HVMoveCalls -Name 'Connect-VMNetworkAdapter')[0].Args
        $connect.Adapter | Should -Be 'NicB'
        $connect.SwitchName | Should -Be 'ExtSwitch'
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
    It 'a card goes on the switch the record says it had on the cluster, when the node has it and not the switch of the card now' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Switches = @('ClusterSw', 'Other')
        (Get-HVOutVm -Name 'APP-NEW01').TestNics = @((New-HVMoveCard -Name 'NicA' -Switch 'HostSw' -Ips @('10.20.30.50')))
        $null = Set-HVOutOrigins -Entries @((New-HVOutOrigin -Name 'APP-NEW01' -WasSwitch 'ClusterSw'))
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSeen 'Which switch of AZL-N1' | Should -Be 0
        Get-HVOutSaid 'has no switch named' | Should -Be 0
        Assert-HVOutChanges @{ 'Connect-VMNetworkAdapter' = 1; 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        (Get-HVMoveCalls -Name 'Connect-VMNetworkAdapter')[0].Args.SwitchName | Should -Be 'ClusterSw'
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
    It 'a node that shows no virtual switch cannot take a card that needs one: FAIL, exit 1, nothing changed' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Switches = @()
        $code = Invoke-HVOutRun -Answers @('1', '1')
        $code | Should -Be 1
        Get-HVOutSaid '^FAIL AZL-N1 shows no virtual switch: a card that needs one cannot be connected there\. Nothing was moved\.$' | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
    }
    It 'a card that was on a switch of Azure Local itself and is not connected: WARN with the card, the switch and the command, never run' {
        $vm = Get-HVOutVm -Name 'APP-NEW01'
        $vm.TestNics = @((New-HVMoveCard -Name 'Main' -Switch 'ExtSwitch' -Ips @('10.20.30.77')), (New-HVMoveCard -Name 'Imds' -Switch '' -Ips @()))
        $entry = New-HVOutOrigin -Name 'APP-NEW01'
        $entry.cards[1].was = 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'
        $null = Set-HVOutOrigins -Entries @($entry)
        $mac = "$(($vm.TestNics)[1].MacAddress)"
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 0
        $imds = "^WARN card 'Imds' is not connected: Azure verification for VMs needs it on the switch 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY' of AZL-N1\."
        $warn = @(Get-HVLineMatch $imds)
        $warn.Count | Should -Be 1
        $get = "Get-VM -Id '$($vm.VMId)' -ComputerName 'azl-n1\.corp\.example' \| Get-VMNetworkAdapter \| Where-Object \{ \`$_\.Id -eq 'Microsoft:CARD-$mac' \}"
        $warn[0] | Should -Match ($get + " \| Connect-VMNetworkAdapter -SwitchName 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'")
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
    It 'a card on a switch of Azure Local itself now: never asked for, stays unconnected, one Disconnect on the report, a WARN' {
        (Get-HVOutVm -Name 'APP-NEW01').TestNics = @((New-HVMoveCard -Name 'Main' -Switch 'ExtSwitch' -Ips @('10.20.30.77')),
            (New-HVMoveCard -Name 'Imds' -Switch 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY' -Ips @()))
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSeen 'Which switch of AZL-N1' | Should -Be 0
        Get-HVOutSaid '^WARN APP-NEW01 loses Azure verification for VMs on AZL-N1$' | Should -Be 1
        Get-HVOutSeen "card 'Imds': stays unconnected: Azure verification for VMs works only on Azure Local" | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Disconnect-VMNetworkAdapter' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        (Get-HVMoveCalls -Name 'Disconnect-VMNetworkAdapter')[0].Args.Adapter | Should -Be 'Imds'
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
}

Describe 'flow O: the folder' {
    BeforeEach {
        Initialize-HVOut
        $script:Vm2 = 'C:\ClusterStorage\Volume2\APP-NEW01'
    }
    It 'the folder it came from on another workload volume is used, and the checks read that volume, not the chosen one' {
        $null = Set-HVOutOrigins -Entries @((New-HVOutOrigin -Name 'APP-NEW01' -From 'AZL-N2' -FromFolder $script:Vm2))
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 0
        $came = 'into the folder C:\\ClusterStorage\\Volume2\\APP-NEW01 on C:\\ClusterStorage\\Volume2, where it came from, '
        Get-HVOutSaid ($came + 'not to C:\\ClusterStorage\\Volume1$') | Should -Be 1
        Get-HVOutSaid '^INFO room on C:\\ClusterStorage\\Volume2: 2\.93 TB free on the volume$' | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        (Get-HVMoveCalls -Name 'Move-VM')[0].Args.DestinationStoragePath | Should -Be $script:Vm2
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
        @(Get-HVOutEntries -Name 'APP-NEW01')[-1].folder | Should -Be $script:Vm2
    }
    # Given a VM on this server that came from a node of another cluster, out of a folder whose path reads like a
    # volume of this cluster; When it is moved to this cluster and another volume is chosen; Then it goes into its
    # folder on the chosen volume, and no line says that it came from there; So that the answer of the person holds
    # (the volumes of every Azure Local have the same names); As measured by the lines, the call of the move and the entry.
    It 'S-CAME-1: a VM that came from another cluster goes to the chosen volume, though its old path reads like one of this cluster' {
        $null = Set-HVOutOrigins -Entries @((New-HVOutOrigin -Name 'APP-NEW01' -From 'OLD-N1' -FromFolder $script:Vm2))
        Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y') | Should -Be 0
        Get-HVOutSaid 'where it came from' | Should -Be 0
        (Get-HVMoveCalls -Name 'Move-VM')[0].Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume1\APP-NEW01'
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
        @(Get-HVOutEntries -Name 'APP-NEW01')[-1].folder | Should -Be 'C:\ClusterStorage\Volume1\APP-NEW01'
    }
    It 'the space is checked on the volume of the folder used: 20 GB free there stops the move though the chosen volume has room' {
        $v2 = @($global:HVWorld.ClusterVolumes | Where-Object { $_.Name -match 'Vol2' })[0]
        $v2.FreeGB = 20
        $null = Set-HVOutOrigins -Entries @((New-HVOutOrigin -Name 'APP-NEW01' -FromFolder $script:Vm2))
        $before = Get-HVOutRecordText
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        $code | Should -Be 1
        Get-HVOutSaid '^FAIL too little free space on AZL-N1: its disks need 31\.0 GB; 20\.0 GB are free on the volume$' | Should -Be 1
        Get-HVOutSaid '^INFO room on C:\\ClusterStorage\\Volume2: 20 GB free on the volume$' | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        Get-HVOutRecordText | Should -Be $before
    }
    It 'the pool is checked under the volume of the folder used: a thin volume of a poor pool stops the move' {
        $W = $global:HVWorld
        Clear-HVMoveVolumes -W $W
        Add-HVMovePool -W $W -SizeGB 60000 -AllocatedGB 48390
        Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (Fix1)' -Path 'C:\ClusterStorage\Volume1' -FreeGB 2000 -SizeGB 4000
        Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (Thin2)' -Path 'C:\ClusterStorage\Volume2' -FreeGB 2000 -SizeGB 4000 -Thin
        $null = Set-HVOutOrigins -Entries @((New-HVOutOrigin -Name 'APP-NEW01' -FromFolder $script:Vm2))
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        $code | Should -Be 1
        $pool = 'the storage pool that all volumes of the cluster share has room for 30\.0 GB'
        Get-HVOutSaid ('^FAIL too little free space on AZL-N1: its disks need 31\.0 GB; ' + $pool + '$') | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
    }
    It 'a folder it came from that is there and empty on the node is used' {
        Set-HVMoveFolder -W $global:HVWorld -Where 'azl-n1' -Path $script:Vm2 -Files @()
        Set-HVFixOwner -Path '\\azl-n1.corp.example\C$\ClusterStorage\Volume2\APP-NEW01' -Owner (New-HVFixOwner)
        $null = Set-HVOutOrigins -Entries @((New-HVOutOrigin -Name 'APP-NEW01' -FromFolder $script:Vm2))
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 0
        (Get-HVMoveCalls -Name 'Move-VM')[0].Args.DestinationStoragePath | Should -Be $script:Vm2
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
    It 'a folder it came from that holds files is a blocker: it does not fall back to a folder on the chosen volume' {
        Set-HVMoveFolder -W $global:HVWorld -Where 'azl-n1' -Path $script:Vm2 -Files @('a.vhdx', 'b.avhdx')
        $null = Set-HVOutOrigins -Entries @((New-HVOutOrigin -Name 'APP-NEW01' -FromFolder $script:Vm2))
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        $code | Should -Be 1
        Get-HVOutSaid '^INFO APP-NEW01 moves from this server to AZL-N1, into the folder C:\\ClusterStorage\\Volume2\\APP-NEW01 on ' | Should -Be 1
        Get-HVOutSaid '^FAIL the folder for it on AZL-N1 is there already and holds files: a\.vhdx, b\.avhdx$' | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
    }
    It 'a folder of the record that cannot be used is left aside, and the VM goes to a folder named after it on the chosen volume' {
        $cases = @('C:\ClusterStorage\Infrastructure_1\APP-NEW01', 'C:\ClusterStorage\Volume7\APP-NEW01', 'C:\Windows\System32\APP-NEW01')
        Add-HVMoveInfraVolume -W $global:HVWorld
        foreach ($folder in $cases) {
            Initialize-HVOut
            Add-HVMoveInfraVolume -W $global:HVWorld
            $null = Set-HVOutOrigins -Entries @((New-HVOutOrigin -Name 'APP-NEW01' -FromFolder $folder))
            $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
            $code | Should -Be 0 -Because $folder
            (Get-HVMoveCalls -Name 'Move-VM')[0].Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume1\APP-NEW01' -Because $folder
            Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
            Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
        }
    }
}
