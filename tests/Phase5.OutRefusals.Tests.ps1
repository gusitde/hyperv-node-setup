# Phase 5, flow O: what stops a VM on its way onto the cluster. Every reason is one FAIL line at the check (O.1); the move, the care and
# the verify are then left out, no changing command runs at all, the VM stays on this server and the record file is not touched. The
# sentences are the wizard's own; the facts (what is free, what is healthy, which files lie in the folder) are set in the stand-in world.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'flow O: the node has too little' {
    BeforeEach { Initialize-HVOut; $script:Before = Get-HVOutRecordText }
    It 'free memory for a running VM: it needs the memory it is given and 2 GB, and says what is free' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Cap.Free = 4GB
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        Assert-HVOutRefusal -Code $code -Before $script:Before -Reason 'too little free memory on AZL-N1 for a running VM: it needs 10.1 GB, 4.0 GB are free'
    }
    It 'free memory does not stop a VM that is off: it moves as it is' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Cap.Free = 1GB
        $code = Invoke-HVOutRun -Keys @('2', 'Enter') -Answers @('1', '1', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSaid 'too little free memory' | Should -Be 0
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-OFF01' = 'azl-n1.corp.example'; 'APP-NEW01' = 'host' }
    }
    It 'free space on the volume: its disks need what they hold plus 5 percent plus 10 GB' {
        $v1 = @($global:HVWorld.ClusterVolumes | Where-Object { $_.Name -match 'Vol1' })[0]
        $v1.FreeGB = 20
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        Assert-HVOutRefusal -Code $code -Before $script:Before -Reason 'too little free space on AZL-N1: its disks need 31.0 GB; 20.0 GB are free on the volume'
    }
    It 'free space when the pool is counted: a thin volume that shows 2 TB over a pool with room for 30 GB' {
        $W = $global:HVWorld
        Clear-HVMoveVolumes -W $W
        Add-HVMovePool -W $W -SizeGB 60000 -AllocatedGB 48390
        Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (Thin1)' -Path 'C:\ClusterStorage\Volume9' -FreeGB 2000 -SizeGB 4000 -Thin
        $script:Before = Get-HVOutRecordText
        $code = Invoke-HVOutRun -Answers @('1', 'y')
        $pool = 'the storage pool that all volumes of the cluster share has room for 30.0 GB'
        Assert-HVOutRefusal -Code $code -Before $script:Before -Reason "too little free space on AZL-N1: its disks need 31.0 GB; $pool"
        Get-HVOutSaid '^WARN the storage pool passes its alert line .+\. The move itself has no room: 30\.0 GB are free for it\.$' | Should -Be 1
    }
    It 'a pool that is full on a fixed volume does not stop the move: a fixed volume has its space' {
        $W = $global:HVWorld
        Clear-HVMoveVolumes -W $W
        Add-HVMovePool -W $W -SizeGB 60000 -AllocatedGB 56400
        Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (Fix1)' -Path 'C:\ClusterStorage\Volume9' -FreeGB 2000 -SizeGB 4000
        $code = Invoke-HVOutRun -Answers @('1', 'y', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSaid '^FAIL' | Should -Be 0
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
    # S-POOL-1 The WARN of a move past the pool's alert line says it in plain words.
    #   Given   a thin volume of 2 TB free over a pool of 60000 GB with 41990 GB used (in a second case 45000 GB used: past the line
    #           already), and a VM whose disks need 31 GB,
    #   When    the move to the cluster is checked,
    #   Then    one WARN names the pool's size, what is used now, the alert line, what the move adds, and that the move has room; a pool
    #           past the line already is said so, with what is used, the line and what the move adds,
    #   So that the person reads at once that the pool, not the move, is the concern; As measured by the WARN, exit 0, no FAIL.
    It 'S-POOL-1: a move that takes the pool past its alert line is a WARN in plain words, not a refusal' {
        $W = $global:HVWorld
        Clear-HVMoveVolumes -W $W
        Add-HVMovePool -W $W -SizeGB 60000 -AllocatedGB 41990
        Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (Thin1)' -Path 'C:\ClusterStorage\Volume9' -FreeGB 2000 -SizeGB 4000 -Thin
        $code = Invoke-HVOutRun -Answers @('1', 'y', 'y', 'y')
        $code | Should -Be 0
        $warn = '^WARN the storage pool passes its alert line with this move: the pool holds 60,?000\.0 GB, 41,?990\.0 GB of it are used ' +
            'now \(70\.0%\), the alert line is at 70% \(42,?000\.0 GB\); the move adds 31\.0 GB of disks, and the pool keeps (one copy|\d+ copies) ' +
            'of each\. The move itself has room: [\d,.]+ GB are free for it\.$'
        Get-HVOutSaid $warn | Should -Be 1
        Get-HVOutSaid '^FAIL' | Should -Be 0
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
    It 'S-POOL-1, second case: a pool that is past its alert line before the move is said to be past it already' {
        $W = $global:HVWorld
        Clear-HVMoveVolumes -W $W
        Add-HVMovePool -W $W -SizeGB 60000 -AllocatedGB 45000
        Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (Thin1)' -Path 'C:\ClusterStorage\Volume9' -FreeGB 2000 -SizeGB 4000 -Thin
        $code = Invoke-HVOutRun -Answers @('1', 'y', 'y', 'y')
        $code | Should -Be 0
        $warn = '^WARN the storage pool is past its alert line already \(75\.0% used, the line is at 70%\); this move adds 31\.0 GB\. ' +
            'The move itself has room: [\d,.]+ GB are free for it\.$'
        Get-HVOutSaid $warn | Should -Be 1
        Get-HVOutSaid 'passes its alert line with this move' | Should -Be 0
        Get-HVOutSaid '^FAIL' | Should -Be 0
    }
    It 'the second VM sees what the first took: each check reads the volume again' {
        $global:HVWorld.ClusterVolumes = @($global:HVWorld.ClusterVolumes | Where-Object { $_.Name -match 'Vol1' })
        ($global:HVWorld.ClusterVolumes)[0].FreeGB = 120
        Set-HVOutVolumeUse -Use @{ 'APP-NEW01' = 100; 'APP-OFF01' = 10 }
        $code = Invoke-HVOutRun -Keys @('1', '2', 'Enter') -Answers @('1', 'y', 'y', 'y')
        $code | Should -Be 1
        Get-HVOutSaid '^FAIL too little free space on AZL-N1: its disks need 20\.5 GB; 20\.0 GB are free on the volume$' | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example'; 'APP-OFF01' = 'host' }
        $rows = Get-HVOutEndRows
        ($rows | Where-Object { $_.VM -eq 'APP-NEW01' }).Result | Should -Be 'moved'
        ($rows | Where-Object { $_.VM -eq 'APP-OFF01' }).Result | Should -Match '^not moved: too little free space on AZL-N1'
        @(Get-HVOutEntries -Name 'APP-OFF01').Count | Should -Be 0
    }
}

Describe 'flow O: the storage of the cluster cannot be trusted' {
    BeforeEach { Initialize-HVOut; $script:Before = Get-HVOutRecordText }
    It 'a pool that cannot be read: the move is not made as if it had room' {
        $W = $global:HVWorld
        Clear-HVMoveVolumes -W $W
        Add-HVMovePool -W $W
        Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (Thin1)' -Path 'C:\ClusterStorage\Volume9' -FreeGB 2000 -SizeGB 4000 -Thin
        $W.Nodes['azl-n1.corp.example'].PoolCimThrow = 'pool not readable'
        $script:Before = Get-HVOutRecordText
        $code = Invoke-HVOutRun -Answers @('1', 'y')
        $why = 'the storage pool of C:\ClusterStorage\Volume9 could not be read on AZL-N1: pool not readable'
        Assert-HVOutRefusal -Code $code -Before $script:Before -Reason $why
    }
    It 'a thin volume that lies in no pool is a pool that cannot be read' {
        $W = $global:HVWorld
        Clear-HVMoveVolumes -W $W
        Add-HVMoveVolume -W $W -Name 'Cluster Virtual Disk (Thin1)' -Path 'C:\ClusterStorage\Volume9' -FreeGB 2000 -SizeGB 4000 -Thin
        foreach ($n in @($W.Nodes.Keys)) { $W.Nodes[$n].Pools = @() }
        $script:Before = Get-HVOutRecordText
        $code = Invoke-HVOutRun -Answers @('1', 'y')
        $code | Should -Be 1
        Get-HVOutSaid '^FAIL the storage pool of C:\\ClusterStorage\\Volume9 could not be read on AZL-N1: ' | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        Get-HVOutRecordText | Should -Be $script:Before
    }
    It 'a virtual disk of the cluster that is not healthy: no VM is put on the cluster' {
        $global:HVWorld.VDisks = @([pscustomobject]@{ FriendlyName = 'Vol1'; HealthStatus = 1 })
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        $why = 'a virtual disk of the cluster is not healthy (Vol1): no VM is put on the cluster until its storage is healthy'
        Assert-HVOutRefusal -Code $code -Before $script:Before -Reason $why
    }
    It 'the cluster storage health cannot be read: the VM is not put on it' {
        foreach ($n in @($global:HVWorld.Nodes.Keys)) { $global:HVWorld.Nodes[$n].VDiskCimThrow = 'no storage answer' }
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        $code | Should -Be 1
        Get-HVOutSaid "^FAIL the health of the cluster's storage could not be read on AZL-N1: no storage answer$" | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        Get-HVOutRecordText | Should -Be $script:Before
    }
}

Describe 'flow O: the folder, the version and Hyper-V''s own check' {
    BeforeEach { Initialize-HVOut; $script:Before = Get-HVOutRecordText }
    It 'a folder that holds files is never written into: up to five of its files are named' {
        $files = @('a.vhdx', 'b.vhdx', 'c.avhdx', 'd.xml', 'e.bin', 'f.bin', 'g.bin')
        Set-HVMoveFolder -W $global:HVWorld -Where 'azl-n1' -Path 'C:\ClusterStorage\Volume1\APP-NEW01' -Files $files
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        $why = 'the folder for it on AZL-N1 is there already and holds files: a.vhdx, b.vhdx, c.avhdx, d.xml, e.bin'
        Assert-HVOutRefusal -Code $code -Before $script:Before -Reason $why
    }
    It 'a folder that cannot be looked at is not taken for an empty one' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].ShareFails = 'access denied to the share'
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        $why = 'the folder for it on AZL-N1 could not be looked at: it is not known whether it holds files'
        Assert-HVOutRefusal -Code $code -Before $script:Before -Reason $why
    }
    It 'a configuration version that the node does not run: a VM cannot be taken to an older one, not even shut down' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Versions = @('8.0', '9.0')
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        $why = 'its configuration version 10.0 does not run on AZL-N1 (which runs 8.0, 9.0): '
        $why += 'a VM cannot be taken to an older configuration version, not even shut down'
        Assert-HVOutRefusal -Code $code -Before $script:Before -Reason $why
    }
    It 'what Hyper-V says other than a missing switch stops the move, in Hyper-V''s words with its id' {
        $global:HVWorld.MoveIncompat = @{ 'APP-NEW01' = @(@{ Message = 'The VM uses a thing'; MessageId = 12345 }) }
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        Assert-HVOutRefusal -Code $code -Before $script:Before -Reason 'Hyper-V says: The VM uses a thing (message 12345)'
    }
    It 'a check of Hyper-V that cannot run stops the move with the first line of the error' {
        $global:HVWorld.MoveCompareFails = 'Compare broke'
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        Assert-HVOutRefusal -Code $code -Before $script:Before -Reason 'Hyper-V''s own check of the move (Compare-VM) could not run: Compare broke.'
    }
    It 'a check that fails with 0x8009030E says the node could not act for the account' {
        $global:HVWorld.MoveCompareFails = 'The Kerberos delegation failed (0x8009030E)'
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        $code | Should -Be 1
        Get-HVOutSaid '^FAIL Hyper-V''s own check of the move \(Compare-VM\) could not run: .*0x8009030E\)\. The node could not act for your account: ' |
            Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        Get-HVOutRecordText | Should -Be $script:Before
    }
}

Describe 'flow O: the processors of a running VM' {
    BeforeEach { Initialize-HVOut; $script:Before = Get-HVOutRecordText }
    It 'processors of different makers: a running VM cannot move between them' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Cap.Vendor = 'AuthenticAMD'
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        $why = 'this server and AZL-N1 have processors of different makers (GenuineIntel, AuthenticAMD): '
        $why += 'a running VM cannot move between them; shut it down to move it'
        Assert-HVOutRefusal -Code $code -Before $script:Before -Reason $why
    }
    It 'a VM that is off moves between processors of different makers' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Cap.Vendor = 'AuthenticAMD'
        $code = Invoke-HVOutRun -Keys @('2', 'Enter') -Answers @('1', '1', 'y', 'y')
        $code | Should -Be 0
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-OFF01' = 'azl-n1.corp.example'; 'APP-NEW01' = 'host' }
    }
    It 'processor compatibility off and processors that differ: Hyper-V would refuse the live move, so it is not tried' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Cap.CpuId = 'Intel64 Family 6 Model 85 Stepping 9'
        (Get-HVOutVm -Name 'APP-NEW01').TestCompat = $false
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        $code | Should -Be 1
        Get-HVOutSaid '^FAIL its processor compatibility is off, and the processors of this server and AZL-N1 differ \(.*\): Hyper-V refuses the live move\. ' |
            Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        Get-HVOutRecordText | Should -Be $script:Before
    }
}

Describe 'flow O: the node is read again before each step that changes something' {
    BeforeEach { Initialize-HVOut; $script:Before = Get-HVOutRecordText }
    It 'a node that is <State> at the check stops the move there: its state is the reason' -ForEach @(
        @{ State = 'Down'; Drain = ''; Reason = 'AZL-N1 is Down now' }
        @{ State = 'Paused'; Drain = ''; Reason = 'AZL-N1 is Paused now' }
        @{ State = 'Up'; Drain = 'InProgress'; Reason = 'AZL-N1 is being drained now' }
    ) {
        $global:HVWorld.NodeNow['AZL-N1'] = @{ State = $State; Drain = $Drain }
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y')
        Assert-HVOutRefusal -Code $code -Before $script:Before -Reason $Reason
    }
    It 'a node that is <State> between the check and the move leaves the move out: nothing changed, the table says why' -ForEach @(
        @{ State = 'Down'; Drain = ''; Reason = 'AZL-N1 is Down now' }
        @{ State = 'Paused'; Drain = ''; Reason = 'AZL-N1 is Paused now' }
        @{ State = 'Up'; Drain = 'InProgress'; Reason = 'AZL-N1 is being drained now' }
    ) {
        Set-HVOutNodeFlip -After 1 -Node 'AZL-N1' -State $State -Drain $Drain
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 1
        Get-HVOutSaid '^OK +checked: nothing stops the move$' | Should -Be 1
        Get-HVOutSaid ('^INFO O\.2 Move: not done, ' + $Reason + '\. Nothing was changed by this step\.$') | Should -Be 1
        Get-HVOutSeen 'Move APP-NEW01 to AZL-N1 now\?' | Should -Be 0 -Because 'a step that is left out is not asked'
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        Get-HVOutRecordText | Should -Be $script:Before
        $row = @(Get-HVOutEndRows)[0]
        $row.Result | Should -Be "not moved: $Reason"
        $row.'Now on' | Should -Be 'this server'
    }
}

Describe 'flow O: what the list already shows' {
    BeforeEach { Initialize-HVOut }
    It 'a VM of the same name on the cluster, the same fixed MAC address and the same id are listed as VMs that cannot move, each with its reason' {
        $W = $global:HVWorld
        $mac = (Get-HVOutVm -Name 'APP-NEW01').TestNics[0].MacAddress
        $null = Add-HVMoveVm -W $W -Where 'azl-n2' -Vm (New-HVMoveVm -Name 'APP-OFF01')
        $null = Add-HVMoveVm -W $W -Where 'azl-n2' -Vm (New-HVMoveVm -Name 'OTHER01' -Cards @((New-HVMoveCard -Mac $mac -Switch 'ExtSwitch')))
        $null = Add-HVOutVm -Name 'APP-TWIN01' -State 'Off'
        $twin = New-HVMoveVm -Name 'TWIN-ELSEWHERE'
        $twin.VMId = (Get-HVOutVm -Name 'APP-TWIN01').VMId
        $twin.Id = $twin.VMId
        $null = Add-HVMoveVm -W $W -Where 'azl-n3' -Vm $twin
        $code = Invoke-HVOutRun -Keys @('Esc')
        $code | Should -Be 1 -Because 'there is nothing left to mark'
        Get-HVOutSaid '^FAIL There is no VM to mark\. Nothing was moved\.$' | Should -Be 1
        $why = @{}
        foreach ($row in @($global:HVOutTables[0])) { $why[$row.VM] = $row.Why }
        $why['APP-OFF01'] | Should -Be 'a VM of the same name (APP-OFF01) is on AZL-OLD already'
        $why['APP-NEW01'] | Should -Be "its card 'Network Adapter' has the fixed MAC address $mac, and OTHER01 on AZL-OLD has it too"
        $why['APP-TWIN01'] | Should -Be 'a VM with the same id is on AZL-OLD already (a twin: two copies of one VM must never run)'
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host'; 'APP-OFF01' = 'host+azl-n2.corp.example'; 'APP-TWIN01' = 'host' }
    }

    It 'a node whose VMs cannot be read: no twin can be ruled out, so no VM can be marked' {
        $global:HVWorld.VmRowsFail = @('azl-n3.corp.example')
        $code = Invoke-HVOutRun
        $code | Should -Be 1
        $why = 'the list of the VMs of AZL-N3 could not be read on AZL-OLD: cannot reach azl-n3.corp.example (WinRM)'
        @($global:HVOutTables[0] | ForEach-Object { $_.Why }) | Should -Be @($why, $why)
        Get-HVOutSaid '^FAIL There is no VM to mark\. Nothing was moved\.$' | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host'; 'APP-OFF01' = 'host' }
    }
    It 'a VM that is saved or that Hyper-V reports something for is listed as one that cannot move' {
        $null = Add-HVOutVm -Name 'APP-SAVED' -State 'Saved'
        $null = Add-HVOutVm -Name 'APP-BUSY' -State 'Off' -More @{ Status = 'Backing up'; OpStatus = @('Backing up') }
        $null = Invoke-HVOutRun -Keys @('Esc')
        $why = @{}
        foreach ($row in @($global:HVOutTables[1])) { $why[$row.VM] = $row.Why }
        $why['APP-SAVED'] | Should -Be 'its state is Saved: only a VM that is running or off is moved'
        $why['APP-BUSY'] | Should -Be 'Hyper-V reports ''Backing up'' for it, not ''Operating normally'': a backup, a merge or a move may be running'
        Assert-HVOutChanges @{}
    }
}

Describe 'flow O: what changes between the marking and the check' {
    BeforeEach { Initialize-HVOut; $script:Before = Get-HVOutRecordText }
    It 'a VM that was off when it was marked and runs at the check: this run has no yes to move running VMs' {
        Set-HVOutAfterMarking { (Get-HVOutVm -Name 'APP-OFF01').State = 'Running' }
        $code = Invoke-HVOutRun -Keys @('2', 'Enter') -Answers @('1', '1', 'y', 'y')
        $why = 'it was off when you marked it and runs now: this run has no yes to move running VMs'
        Assert-HVOutRefusal -Code $code -Name 'APP-OFF01' -Before $script:Before -Reason $why
        Get-HVOutSeen 'Move running VMs although' | Should -Be 0
    }
    It 'a VM that is gone from this server by then: it is not moved, nothing is changed, the table says so' {
        Set-HVOutAfterMarking { Set-HVMoveList -Where 'host' -List @(Get-HVMoveList -Where 'host' | Where-Object { $_.Name -ne 'APP-OFF01' }) }
        $code = Invoke-HVOutRun -Keys @('2', 'Enter') -Answers @('1', '1', 'y', 'y')
        $code | Should -Be 1
        Get-HVOutSaid '^FAIL it is not on this server any more$' | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-OFF01' = 'nowhere'; 'APP-NEW01' = 'host' }
        Get-HVOutRecordText | Should -Be $script:Before
        (Get-HVOutEndRows)[0].Result | Should -Match '^not moved: it is not on this server any more'
    }
}
