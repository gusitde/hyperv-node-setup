BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

# Phase 5, flow I: what stops a move, the VM itself, its processors, its cluster role, the cluster's care and Hyper-V's own check.
# Every test is one blocker with its sentence and no change: none of Move-VM, Connect, Disconnect, Remove-ClusterGroup,
# Add-ClusterVirtualMachineRole, Install-WindowsFeature ran, the VM is where it was with its role, and the record holds no entry for it.
# A blocker that the facts of the list already show puts the VM into the list of the VMs that cannot move (nothing is left to mark);
# one that is found at the check of the marked VM (I.1) is a FAIL line and a row of the end table "not moved: <sentence>".

BeforeDiscovery {
    $oldVersion = 'a VM cannot be taken to an older configuration version, not even shut down'
    $version = "its configuration version 13.0 does not run on this server (which runs 8.0, 9.0, 10.0, 11.0, 12.0): $oldVersion"
    $sdn = "its card 'Network Adapter' is managed by the cluster's network controller (SDN): "
    $sdn += 'its network rules are kept by the network controller and do not travel'
    $maker = 'AZL-N1 and this server have processors of different makers (AuthenticAMD, GenuineIntel): '
    $maker += 'a running VM cannot move between them; shut it down to move it'
    $compat = 'its processor compatibility is off, and the processors of AZL-N1 and this server differ '
    $compat += '(Intel64 Family 6 Model 85 Stepping 7; Intel64 Family 6 Model 143 Stepping 8): Hyper-V refuses the live move. '
    $compat += 'Shut it down, turn on processor compatibility (Set-VMProcessor -CompatibilityForMigrationEnabled $true), '
    $compat += 'and start it again; or move it while it is off'
    $status = "Hyper-V reports 'Merging disks' for it, not 'Operating normally': a backup, a merge or a move may be running"
    $vmRows = @(
        @{ n = 'a state other than Running or Off'; vm = { @{ State = 'Paused' } }; w = {}
            text = 'its state is Paused: only a VM that is running or off is moved' }
        @{ n = 'Hyper-V reports something other than Operating normally'; w = {}; text = $status
            vm = { @{ Status = 'Merging disks'; OpStatus = @('Merging disks') } } }
        @{ n = 'files on the volume of Azure Local itself'; vm = { @{ Dir = 'C:\ClusterStorage\Infrastructure_1' } }; w = {}
            text = "its files lie on C:\ClusterStorage\Infrastructure_1\X, Azure Local's own volume" }
        @{ n = 'a configuration version that this server does not run'; vm = { @{ Extra = @{ Version = '13.0' } } }; w = {}; text = $version }
        @{ n = 'a pass-through disk'; vm = { @{ Extra = @{ Pass = 1 } } }; w = {}
            text = 'it has a pass-through disk: a physical disk does not travel with a VM' }
        @{ n = 'an assigned device'; vm = { @{ Extra = @{ Devices = 1 } } }; w = {}
            text = 'it has an assigned device or a GPU partition: hardware of its server does not travel with a VM' }
        @{ n = 'a shared virtual disk'; vm = { @{ Extra = @{ Shared = $true } } }; w = {}
            text = 'it has a shared virtual disk (a guest cluster): such a disk does not travel with one VM' }
        @{ n = 'a virtual TPM'; vm = { @{ Extra = @{ Tpm = $true } } }; w = {}
            text = 'it has a virtual TPM: its key protector must be at the destination first, and this wizard does not carry it' }
        @{ n = 'an attached ISO'; vm = { @{ Iso = 'C:\iso\a.iso' } }; w = {}
            text = 'an ISO is attached: Hyper-V stops the move with error 0xC03A0014: eject it first' }
        @{ n = 'Hyper-V Replica'; vm = { @{ Extra = @{ Replica = 'Replicating' } } }; w = {}
            text = 'Hyper-V Replica is set up for it (Replicating): the replication does not follow a move made here' }
        @{ n = 'the size of its disks that could not be read'; vm = { @{ Extra = @{ DiskGB = $null } } }; w = {}
            text = 'the size of its disks could not be read' }
        @{ n = 'two disks of one file name'; w = {}
            vm = { @{ Disks = @(@{ Path = 'C:\ClusterStorage\Volume1\X\a\d.vhdx' }, @{ Path = 'C:\ClusterStorage\Volume1\X\b\d.vhdx' }) } }
            text = 'two of its disks have the same file name (d.vhdx): one folder cannot hold both' }
        @{ n = 'a card under the network controller'; vm = { @{ Cards = @(New-HVMoveCard -Profile '11111111-2222-3333-4444-555555555555') } }
            w = {}; text = $sdn }
        @{ n = 'the network controller settings of a card that could not be read'; vm = { @{} }
            w = { $global:HVWorld.PortFeatureFails = 'access is denied' }
            text = 'the network controller settings of its cards could not be read on AZL-N1: access is denied' }
        @{ n = 'the cards of the VM that could not be read'; vm = { @{} }
            w = { Mock Get-VMNetworkAdapter { Write-Error 'WMI failure on cards' } -ParameterFilter { "$($VM.Name)" -eq 'X' } }
            text = 'the cards of it could not be read on AZL-N1: WMI failure on cards' }
        @{ n = 'the disk files of the VM that could not be read'; vm = { @{} }
            w = { Mock Get-VHD { throw 'disk gone' } -ParameterFilter { "$Path" -like '*\X\*' } }
            text = 'the files of its disks could not be read on AZL-N1: disk gone' }
        @{ n = 'a processor of another maker for a running VM'; vm = { @{} }; text = $maker
            w = { $n = $global:HVWorld.Nodes['azl-n1.corp.example'].Cap; $n.Vendor = 'AuthenticAMD'; $n.Cpu = 'AMD EPYC 9654' } }
        @{ n = 'processor compatibility off with different processors'; vm = { @{ Extra = @{ Compat = $false } } }; w = {}; text = $compat }
        @{ n = 'processors of the node that could not be read'; vm = { @{} }
            w = { $global:HVWorld.Nodes['azl-n1.corp.example'].CimFails = @{ Win32_Processor = 'RPC server unavailable' } }
            text = 'the processors could not be read on AZL-N1: RPC server unavailable' }
        @{ n = 'processors of this server that could not be read'; vm = { @{} }; w = { $global:HVWorld.HostCimFails = @{ Win32_Processor = 'WMI is broken' } }
            text = 'the processors could not be read on this server: WMI is broken' }
    )
    $platform = @('b67d7e3c201037ef0b2112df0457905679bd893c97e6e-control-plancmxhm-66d496b5', 'c8bf39ad-67bd-4a7d-ac77-638be6eecf46-control-plane-0-d38498de',
        'my-cluster-control-plane-q9mbp-ae97a3e5', 'gpunodepool-md-58d9b96dd9-vsdbl', '7aa9df718d1c5b5354c576d7238450ff1d8671d9bc296-control-plane-0-44134e1a')
    $fit = ", which does not fit a VM that is Running (Online for a running VM, Offline for one that is off): the cluster may be moving or starting it"
    $care = "the cluster's care failed in the path proof (it stopped): a VM whose role is removed might stop, or could not be given its role back from here"
    $hint = " Choose 'Prove the path' with its care steps: it shows which of Hyper-V's objections only mean 'clustered'."
    $signIn = "The node could not act for your account: an account in Protected Users or marked 'sensitive and cannot be delegated' is never delegated, "
    $signIn += 'and the delegation of phase 2 needs some minutes to reach every domain controller.'
    $roleRows = @(
        @{ n = 'a role that is Offline for a running VM'; role = { @{ State = 'Offline' } }; vm = { @{} }; w = {}
            text = "its cluster role 'X' is Offline$fit" }
        @{ n = 'a role that is Online for a VM that is off'; role = { @{ State = 'Online' } }; vm = { @{ State = 'Off' } }; w = {}
            text = "its cluster role 'X' is Online, which does not fit a VM that is Off" }
        @{ n = 'a role that holds more than the VM'; role = { @{ ExtraTypes = @('Physical Disk') } }; vm = { @{} }; w = {}
            text = "its cluster role 'X' holds more than the VM itself (Physical Disk): removing the role would remove that too" }
        @{ n = 'a role whose resources could not be told'; role = { @{} }; vm = { @{} }
            w = { $global:HVWorld.ClusterRoles.Values | ForEach-Object { $_.Types = @() } }
            text = "the resources of its cluster role 'X' could not be told: it is not known what removing the role would remove" }
        @{ n = 'a role that could not be read'; role = { @{} }; vm = { @{} }; w = { $global:HVWorld.ClusterReadFails = 'RPC server unavailable' }
            text = 'whether the cluster cares for it could not be read: RPC server unavailable' }
        @{ n = 'an answer of Hyper-V that the proof did not see'; role = { @{} }; vm = { @{} }
            w = { $global:HVWorld.MoveClusteredRefusal = @(@{ Message = 'The VM is clustered.'; MessageId = 21026 }) }
            text = 'Hyper-V says: The VM is clustered (message 21026)' }
        @{ n = 'an answer of Hyper-V for a proof that holds no answer, with the hint'; role = { @{} }; vm = { @{} }
            w = { $null = Set-HVMoveProof -Care 'proven'; $global:HVWorld.MoveClusteredRefusal = @(@{ Message = 'The VM is clustered.'; MessageId = 21026 }) }
            text = "Hyper-V says: The VM is clustered (message 21026).$hint" }
        @{ n = 'a Compare-VM that cannot act for the account'; role = { @{} }; vm = { @{} }
            w = { $global:HVWorld.MoveCompareFails = 'The operation failed 0x8009030E' }
            text = "Hyper-V's own check of the move (Compare-VM) could not run: The operation failed 0x8009030E. $signIn" }
        @{ n = 'a Compare-VM that fails to sign in'; role = { @{} }; vm = { @{} }; w = { $global:HVWorld.MoveCompareFails = 'logon failure 0x80090322' }
            text = 'sign-in between the two servers failed: phase 2 sets it, and a change in Active Directory needs some minutes' }
        @{ n = 'a message of Hyper-V other than a switch'; role = { @{} }; vm = { @{} }
            w = { $global:HVWorld.MoveIncompat = @{ X = @(@{ Message = 'Cannot do it.'; MessageId = 24004 }) } }
            text = 'Hyper-V says: Cannot do it (message 24004)' }
    )
}

Describe 'Phase 5 flow I: what in the VM and its processors stops the move' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
    }

    It 'stops a VM with <n>' -ForEach $vmRows {
        $null = Add-HVInVm -Name 'X' -Vm (& $vm)
        & $w
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text $text
        Get-HVInAt 'There is no VM to mark. Nothing was moved.' | Should -BeGreaterThan 0
    }

    It 'treats <_> as a VM of Azure Local itself: it is shown, never marked' -ForEach $platform {
        $null = Add-HVInVm -Name $_
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text 'it is treated as a VM of Azure Local itself (by its name)' -Name $_
    }

    It 'does not treat a customer VM named srv-md-01 as one of the platform: it is in the list of the VMs that can move' {
        $null = Add-HVInVm -Name 'srv-md-01'
        Invoke-HVIn -Marks @('Esc') -Answers @('y') | Should -Be 2
        @(Get-HVInTable -Column 'Cluster role' | Where-Object { $_.VM -eq 'srv-md-01' }).Count | Should -Be 1
        @(Get-HVInTable -Column 'Why' | Where-Object { $_.VM -eq 'srv-md-01' }).Count | Should -Be 0
        Assert-HVInNoChange
    }

    It 'a running VM of another maker is stopped, a VM that is off is moved: the processors are looked at for a running VM only' {
        $n = $global:HVWorld.Nodes['azl-n1.corp.example'].Cap
        $n.Vendor = 'AuthenticAMD'; $n.Cpu = 'AMD EPYC 9654'
        $null = Add-HVInVm -Name 'D' -Vm @{ State = 'Off' }
        $null = Add-HVInVm -Name 'X'
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'D' -State 'Off'
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        @(Get-HVInTable -Column 'Why' | Where-Object { $_.VM -eq 'X' }).Count | Should -Be 1
        Assert-HVInStays -Name 'X'
    }

    It 'processor compatibility on lets a running VM move between processors that differ' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Extra = @{ Compat = $true }; Ip = '10.20.30.91' }
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'X'
    }
}

Describe 'Phase 5 flow I: the cluster role, the care and Hyper-V''s own check' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
    }

    It 'stops a VM with <n>, at its check' -ForEach $roleRows {
        $null = Add-HVInVm -Name 'X' -Vm (& $vm) -Role (& $role)
        & $w
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text $text -Check
    }

    It 'stops a VM without a role for a message of Hyper-V, and no role is touched' {
        $null = Add-HVInVm -Name 'X' -NoRole
        $global:HVWorld.MoveIncompat = @{ X = @(@{ Message = 'Cannot do it.'; MessageId = 24004 }) }
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text 'Hyper-V says: Cannot do it (message 24004)' -Check -NoRole
    }

    It 'adds no hint of the care steps to a refusal when the proof holds an answer of Hyper-V' {
        $null = Add-HVInVm -Name 'X'
        $global:HVWorld.MoveClusteredRefusal = @(@{ Message = 'The VM is clustered.'; MessageId = 21026 })
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 1
        (Get-HVInLines 'FAIL' 'Prove the path').Count | Should -Be 0
    }

    It 'goes on with an answer that the proof saw while the cluster cares for the VM: a plan line, and I.3 checks it again' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.92' }
        $null = Set-HVMoveProof -Care 'proven' -Clustered @{ ids = @(21026); error = '' }
        $global:HVWorld.MoveClusteredRefusal = @(@{ Message = 'The VM is clustered.'; MessageId = 21026 })
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 0
        $line = 'Hyper-V says The VM is clustered (message 21026) while the cluster cares for it, as it did for the test VM: checked again at step I.3'
        (Get-HVInLines 'INFO' $line).Count | Should -Be 1
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Get-HVInCallAt 'Compare-VM' | Should -HaveCount 3
        Assert-HVInArrived -Name 'X'
    }

    It 'goes on with a Compare-VM that threw for the clustered test VM too: a plan line, and I.3 asks again once the role is gone' {
        $null = Set-HVMoveProof -Care 'proven' -Clustered @{ ids = @(); error = 'The virtual machine is clustered' }
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.96' }
        $global:HVWorld.MoveClusteredRefusal = 'The virtual machine is clustered and cannot be moved'
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 0
        $line = 'Compare-VM could not run for it while the cluster cares for it (The virtual machine is clustered and cannot be moved), as for the test VM'
        (Get-HVInLines 'INFO' $line).Count | Should -Be 1
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Assert-HVInArrived -Name 'X'
    }

    It 'never lets a sign-in error pass as the answer of the proof: a Compare-VM that cannot act for the account stops the VM' {
        $null = Set-HVMoveProof -Care 'proven' -Clustered @{ ids = @(); error = 'The virtual machine is clustered' }
        $null = Add-HVInVm -Name 'X'
        $global:HVWorld.MoveCompareFails = 'The operation failed 0x8009030E'
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text "Hyper-V's own check of the move (Compare-VM) could not run: The operation failed 0x8009030E." -Check
    }

    It 'stops a VM with a role when the care failed in the proof, and a VM without a role still moves' {
        $null = Set-HVMoveProof -Care 'failed' -CareWhy 'it stopped' -Clustered @{ ids = @(); error = '' }
        $null = Add-HVInVm -Name 'X'
        $null = Add-HVInVm -Name 'Y' -NoRole -Vm @{ Ip = '10.20.30.93' }
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'Y'
        Assert-HVInCalls @{ 'Move-VM' = 1 }
        $why = @(Get-HVInTable -Column 'Why' | Where-Object { $_.VM -eq 'X' })
        $why[0].Why | Should -BeLike "the cluster's care failed in the path proof (it stopped): a VM whose role is removed might stop*"
        Assert-HVInStays -Name 'X'
    }

    It 'with the care skipped, the VM moves and I.2 says that it was not tried whether the cluster lets a VM go without stopping it' {
        $null = Set-HVMoveProof -Care 'skipped'
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.94' }
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 0
        $tried = 'It was not tried with the test VM whether this cluster lets a VM go without stopping it, '
        Get-HVInAt ($tried + 'nor whether this server can give a VM its role back:') | Should -BeGreaterThan 0
        Get-HVInAt 'The VM itself is not changed.' | Should -BeGreaterThan 0
        Get-HVInAt 'keeps running on AZL-N1' | Should -Be -1
        Assert-HVInArrived -Name 'X'
    }
}

Describe 'Phase 5 flow I: this server runs an older Windows than the cluster' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
        $global:HVWorld.HostBuild = '20348'
    }

    It 'says it on the page, and stops a VM with a role while the care was not proven from here, with the command for a node' {
        $null = Set-HVMoveProof -Care 'skipped'
        $x = Add-HVInVm -Name 'X'
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 1
        $line = 'This server runs Windows build 20348, older than AZL-N1 (build 25398). '
        $line += 'Microsoft warns that older cluster commands may not manage a newer cluster.'
        (Get-HVInLines 'WARN' $line).Count | Should -Be 1
        $text = "this server's Windows (build 20348) is older than AZL-N1's (build 25398), and the cluster's care was not proven from here with the test VM. "
        $anyway = "To move it anyway: on a node, run Remove-ClusterGroup -VMId '$($x.VMId)' -RemoveResources -Force, then choose it again"
        Assert-HVInRefused -Text ($text + $anyway)
    }

    It 'moves it when the care was proven from here: the older Windows is only a WARN line' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.95' }
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 0
        (Get-HVInLines 'WARN' 'This server runs Windows build 20348, older than AZL-N1').Count | Should -Be 1
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Assert-HVInArrived -Name 'X'
    }
}
