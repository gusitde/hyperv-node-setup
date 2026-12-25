# The scan (step 3), part 2: the rows of the VMs of one computer: Get-VMRows, the disks with their parents, the facts of one VM:
# a checkpoint's parents count (Get-VhdChainSize), the compatibility mode of a VM (compatMode), a platform name found by one word
# of it (Test-PlatformVMName).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Scan: the rows of the VMs of one computer' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $script:Row = { param($Vm) $global:HVWorld.HostVMs = @($Vm); return @(Get-VMRows -Side 'host' -Label 'H')[0] }
    }

    Context 'Get-VMRows' {
        It 'one row per VM, sorted by name, with the side and the computer label; reads Get-VMNetworkAdapter -VM' {
            $rows = @(Get-VMRows -Side 'host' -Label 'HV-NODE-01')
            $rows.Count | Should -Be 1
            $r = $rows[0]
            $r.side | Should -Be 'host'; $r.computer | Should -Be 'HV-NODE-01'; $r.name | Should -Be 'VM01'; $r.state | Should -Be 'Off'
            $r.running | Should -BeFalse; $r.version | Should -Be '10.0'; $r.generation | Should -Be 2; $r.cpu | Should -Be 2
            $r.memoryGB | Should -Be 8; $r.memAssignedGB | Should -Be 0; $r.diskGB | Should -Be 127; $r.usedGB | Should -Be 11
            $r.disks | Should -Be 1; $r.passThrough | Should -Be 0; $r.clustered | Should -BeFalse; $r.memNeedGB | Should -Be 8.09
            $r.flags | Should -BeExactly ''; $r.movable | Should -BeTrue; $r.counted | Should -BeTrue; $r.otherSide | Should -BeExactly ''
            Should -Invoke Get-VMNetworkAdapter -ParameterFilter { $null -ne $VM }
            Should -Invoke Get-VMHardDiskDrive -ParameterFilter { $null -ne $VM }
            Should -Invoke Get-VMProcessor -ParameterFilter { $null -ne $VM }
        }
        It 'the properties of a row keep their order (the page and the VM list for Excel show them so)' {
            $names = (& $script:Row (New-HVClusterVm -Name 'O' -Dir 'V:\x')).PSObject.Properties.Name
            $names -join ',' | Should -Be ('side,computer,name,id,state,running,version,generation,cpu,cpuUsage,memoryGB,memAssignedGB,memDemandGB,' +
                'dynamic,memMinGB,memMaxGB,memNeedGB,disks,diskGB,usedGB,passThrough,sharedDisk,switches,vlans,checkpoints,clustered,' +
                'compat,compatMode,tpm,devices,iso,replication,platform,flags,blockers,movable,counted,otherSide,tpmWhy') -Because 'the column order'
        }
        It 'a node: Get-VM and Get-VHD are asked with its name; the rows come in name order' {
            $rows = @(Get-VMRows -ComputerName 'azl-n1.corp.example' -Side 'cluster' -Label 'AZL-N1')
            @($rows | ForEach-Object name) | Should -Be @('APP-SQL01', 'APP-WEB01', 'azl-old-arcbridge-control-plane-0-7f3c')
            Should -Invoke Get-VM -ParameterFilter { $ComputerName -eq 'azl-n1.corp.example' }
            Should -Invoke Get-VHD -ParameterFilter { $ComputerName -eq 'azl-n1.corp.example' -and $Path -like '*APP-SQL01*' }
            $rows[0].side | Should -Be 'cluster'; $rows[0].computer | Should -Be 'AZL-N1'; $rows[0].vlans | Should -Be '210'; $rows[0].cpu | Should -Be 16
        }
        It 'a node that cannot be reached: Get-VMRows throws' {
            $global:HVWorld.VmRowsFail = @('azl-n2.corp.example')
            { Get-VMRows -ComputerName 'azl-n2.corp.example' -Side 'cluster' -Label 'AZL-N2' } | Should -Throw '*WinRM*'
        }
        It 'dynamic memory: the need uses the assigned memory when larger; the maximum and minimum are kept' {
            $r = & $script:Row (New-HVClusterVm -Name 'Dyn' -MemGB 32 -Dynamic $true -MaxGB 64 -AssignedGB 38 -Dir 'V:\x')
            $r.dynamic | Should -BeTrue; $r.memMaxGB | Should -Be 64; $r.memMinGB | Should -Be 16; $r.memAssignedGB | Should -Be 38
            $r.memNeedGB | Should -Be (Get-VMMemoryNeedGB $r)
            $r.memNeedGB | Should -Be 38.32
        }
    }

    Context 'the platform name' {
        It 'the platform name regex: <Name> is <Want>' -ForEach @(
            @{ Name = 'azl-old-arcbridge-control-plane-0-7f3c'; Want = $true }, @{ Name = 'x-resource-bridge-1'; Want = $true }
            @{ Name = 'AKS-nodepool1-1'; Want = $true }, @{ Name = 'my-control-plane-2'; Want = $true }
            @{ Name = 'ARCBRIDGE-X'; Want = $true }, @{ Name = 'APP-SQL01'; Want = $false }
            @{ Name = 'control-plane'; Want = $true }, @{ Name = 'worker-aks-pool2-0'; Want = $false }
        ) {
            Test-PlatformVMName -Name $Name | Should -Be $Want
            (& $script:Row (New-HVClusterVm -Name $Name -Dir 'V:\x')).platform | Should -Be $Want
        }
    }

    Context 'the platform names that step 5 knows (2.1.0): the names AKS and the Arc resource bridge give their VMs' {
        It 'the name <Name> is a VM of Azure Local itself, in the function and in its row' -ForEach @(
            @{ Name = 'b67d7e3c201037ef0b2112df0457905679bd893c97e6e-control-plancmxhm-66d496b5' }
            @{ Name = 'c8bf39ad-67bd-4a7d-ac77-638be6eecf46-control-plane-0-d38498de' }
            @{ Name = 'my-cluster-control-plane-q9mbp-ae97a3e5' }, @{ Name = 'gpunodepool-md-58d9b96dd9-vsdbl' }
            @{ Name = '7aa9df718d1c5b5354c576d7238450ff1d8671d9bc296-control-plane-0-44134e1a' }
            @{ Name = 'GPUNODEPOOL-MD-58D9B96DD9-VSDBL' }, @{ Name = 'B67D7E3C201037EF0B21-x' }, @{ Name = 'b67d7e3c201037ef0b21-' }
            @{ Name = 'aks-load-balancer-1' }, @{ Name = 'AKSHCI-host' }, @{ Name = 'linuxnodepool-md-1a2b-3c4d' }
        ) {
            Test-PlatformVMName -Name $Name | Should -BeTrue
            (& $script:Row (New-HVClusterVm -Name $Name -Dir 'V:\x')).platform | Should -BeTrue
        }
        It 'a customer VM errs on the safe side: <Name> is treated as one of Azure Local itself too' -ForEach @(
            @{ Name = 'srv-md-01-x' }, @{ Name = 'web-md-a-b' }
        ) {
            Test-PlatformVMName -Name $Name | Should -BeTrue
        }
        It 'the name <Name> of an ordinary VM is not one of Azure Local itself' -ForEach @(
            @{ Name = 'srv-md-01' }, @{ Name = 'APP-WEB01' }, @{ Name = 'APP-SQL01' }, @{ Name = 'abc123-web' }, @{ Name = 'deadbeef-vm' }
            @{ Name = 'b67d7e3c201037ef0b2-x' }, @{ Name = 'b67d7e3c201037ef0b2112df' }, @{ Name = 'x-b67d7e3c201037ef0b2112df-vm' }
            @{ Name = 'DC01' }, @{ Name = 'md-58d9b96dd9-vsdbl' }, @{ Name = 'node-pool-1' }, @{ Name = 'vm-md' }, @{ Name = 'MD-1' }
            @{ Name = 'WEB-01-DB' }, @{ Name = 'controlplane1' }, @{ Name = 'balancer-1' }, @{ Name = '' }
        ) {
            Test-PlatformVMName -Name $Name | Should -BeFalse
        }
        It 'a name that carries a line break or a quote is judged on its text, and never throws' {
            { Test-PlatformVMName -Name "x'; Remove-Item C:\ -Recurse #" } | Should -Not -Throw
            Test-PlatformVMName -Name "x'; Remove-Item C:\ -Recurse #" | Should -BeFalse
            Test-PlatformVMName -Name "APP`nnodepool" | Should -BeTrue -Because 'the pattern is not anchored at the line'
        }
    }

    Context 'the disks of a VM' {
        It 'a pass-through disk (DiskNumber set) counts as pass-through, not as a file; the disk size is that of the files' {
            $r = & $script:Row (New-HVClusterVm -Name 'PT' -Pass 2 -DiskGB 100 -UsedGB 10 -Dir 'V:\x')
            $r.passThrough | Should -Be 2; $r.disks | Should -Be 3; $r.diskGB | Should -Be 100; $r.usedGB | Should -Be 10
        }
        It 'a VM with pass-through disks only has 0 and 0, as one without disk files' {
            $vm = New-HVClusterVm -Name 'PTONLY' -Pass 1 -Dir 'V:\x'
            $vm.TestDrives = @($vm.TestDrives | Where-Object { $null -ne $_.DiskNumber })
            $r = & $script:Row $vm
            $r.passThrough | Should -Be 1; $r.diskGB | Should -Be 0; $r.usedGB | Should -Be 0
        }
        It 'a shared virtual disk (.vhds, or persistent reservations) is marked' {
            (& $script:Row (New-HVClusterVm -Name 'SH' -Shared $true -Dir 'V:\x')).sharedDisk | Should -BeTrue
            (& $script:Row (New-HVClusterVm -Name 'N' -Dir 'V:\x')).sharedDisk | Should -BeFalse
            $vm = New-HVClusterVm -Name 'PR' -Dir 'V:\x'
            $vm.TestDrives[0].SupportPersistentReservations = $true
            (& $script:Row $vm).sharedDisk | Should -BeTrue -Because 'a persistent reservation on a .vhdx makes it shared too'
        }
        It 'a Get-VHD that fails: diskGB and usedGB are null (nosize)' {
            $r = & $script:Row (New-HVClusterVm -Name 'NS' -DiskGB $null -Dir 'V:\x')
            $r.diskGB | Should -BeNullOrEmpty; $r.usedGB | Should -BeNullOrEmpty
        }
        It 'a VM without disk files has 0 and 0' {
            $vm = New-HVClusterVm -Name 'NODISK' -Dir 'V:\x'
            $vm.TestDrives = @()
            $r = & $script:Row $vm
            $r.diskGB | Should -Be 0; $r.usedGB | Should -Be 0; $r.disks | Should -Be 0
        }
    }

    Context 'the size of a disk with its parents (Get-VhdChainSize)' {
        BeforeEach {
            $script:Vhds = $global:HVWorld.Vhds
            $script:Vhds['V:\x\child.avhdx'] = [pscustomobject]@{ Size = [int64]100GB; FileSize = [int64]5GB; ParentPath = 'V:\x\mid.avhdx' }
            $script:Vhds['V:\x\mid.avhdx'] = [pscustomobject]@{ Size = [int64]100GB; FileSize = [int64]7GB; ParentPath = 'V:\x\base.vhdx' }
            $script:Vhds['V:\x\base.vhdx'] = [pscustomobject]@{ Size = [int64]100GB; FileSize = [int64]40GB; ParentPath = '' }
        }
        It 'a disk without a parent: its own file' {
            $s = Get-VhdChainSize -Remote @{} -Path 'V:\x\base.vhdx'
            $s.Known | Should -BeTrue; $s.Max | Should -Be 100GB; $s.Used | Should -Be 40GB
        }
        It 'a difference disk: the size of the disk, the file sizes of every parent added' {
            $s = Get-VhdChainSize -Remote @{} -Path 'V:\x\child.avhdx'
            $s.Known | Should -BeTrue; $s.Max | Should -Be 100GB; $s.Used | Should -Be 52GB -Because '5 + 7 + 40 GB'
        }
        It 'a parent that cannot be read: not known' {
            $script:Vhds.Remove('V:\x\base.vhdx')
            (Get-VhdChainSize -Remote @{} -Path 'V:\x\child.avhdx').Known | Should -BeFalse
        }
        It 'a chain that loops stops after 64 levels' {
            $script:Vhds['V:\x\loop.avhdx'] = [pscustomobject]@{ Size = [int64]1GB; FileSize = [int64]1GB; ParentPath = 'V:\x\loop.avhdx' }
            $s = Get-VhdChainSize -Remote @{} -Path 'V:\x\loop.avhdx'
            $s.Known | Should -BeTrue; $s.Used | Should -Be 65GB
        }
        It 'a VM on a checkpoint: its row holds the data of the parents, and the size of the disk only once' {
            $vm = New-HVClusterVm -Name 'CP' -Snaps 2 -Dir 'V:\x'
            $vm.TestDrives = @([pscustomobject]@{ Path = 'V:\x\child.avhdx'; DiskNumber = $null; SupportPersistentReservations = $false })
            $r = & $script:Row $vm
            $r.usedGB | Should -Be 52; $r.diskGB | Should -Be 100; $r.checkpoints | Should -Be 2
        }
        It 'the Get-VHD calls ask for the child and then for each parent, with the node name on a node' {
            $null = Get-VhdChainSize -Remote @{ ComputerName = 'azl-n1.corp.example' } -Path 'V:\x\child.avhdx'
            Should -Invoke Get-VHD -Times 3 -Exactly -ParameterFilter { $ComputerName -eq 'azl-n1.corp.example' }
            Should -Invoke Get-VHD -Times 1 -Exactly -ParameterFilter { $Path -eq 'V:\x\base.vhdx' }
        }
    }
}
