# Step 10 of chapter 2 for real, third part (S-PLN-18 to S-PLN-25): gate B places every VM whole. The VMs of the
# first server itself, the VMs of Azure Local itself, a VM larger than a server, the two orders of the placement and
# what nothing proves, drives that are not known, and two readers as they run on a server (a server without
# Hyper-V, a disk that a guest cluster shares, this server itself). The first parts are Chapter2.Plan.Tests.ps1 and
# Chapter2.PlanMore.Tests.ps1; the stand-ins are those of Helpers/Extra.Plan.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Kept = '2 GB of memory and 10 GB of disk space stay free on each'
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVDrain, HVPlan, HVPlanCtx -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 10: gate B places every VM whole, and says MISSING only where no placement can exist' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVJoin
        Install-HVJoinMocks
        Set-HVDrain
        Install-HVDrainMocks
        Set-HVPlanFile -Servers 2
        Set-HVPlan
        Install-HVPlanMocks
        $script:DrainStorageTries = 3
    }

    # Given a first server that is no node of the old cluster and runs two VMs of its own; When the tasks run; Then
    # its VMs are counted with those of the old cluster, the table says so, and the memory that only they make short
    # reads MISSING; So that a server is never counted as empty while VMs still run on it; As measured by the row,
    # the table and the lines.
    It 'S-PLN-18: the VMs of a first server that is no node of the old cluster are counted, once' {
        Set-HVPlanOtherServer
        $own = @(@{ Name = 'own-1'; State = 'Running'; MemoryGB = 240.0; StartupGB = 240.0; Dynamic = $false; Processors = 8; UsedGB = 500.0 },
            @{ Name = 'own-2'; State = 'Off'; MemoryGB = 0.0; StartupGB = 18.0; Dynamic = $false; Processors = 4; UsedGB = 200.0 })
        $global:HVPlan.Servers['OLD-N1'].Vms = $own
        $global:HVPlan.Here.FreeMemoryGB = 20.0
        $run = Invoke-HVPlanRun
        $run.Rows[0].Detail | Should -Be 'read: 2 node(s), 5 VM(s) (4 running), this server with 2 VM(s)'
        ($global:HVConsole -join "`n") | Should -Match '(?m)^First server\s+OLD-N1: 256 GB of memory; 72 logical processors; 2 VM\(s\) of its own, in the sums'
        $lines = Get-HVPlanLines
        $memory = 'the VMs that run need 272.2 GB; LOANER has 20 GB free and OLD-N1 gives 248 GB (its 256 GB less 8 GB for its own system): 268 GB'
        $lines['GB-1'].Found | Should -Be $memory
        $lines['GB-1'].Result | Should -Be 'MISSING'
        $lines['GB-4'].Found | Should -Be "the VMs need more memory than LOANER and OLD-N1 hold together; $script:Kept"
    }

    # Given an old cluster that runs a VM of Azure Local itself (its Arc resource bridge, by its name); When the
    # tasks run; Then that VM is in no sum and the row says how many were left out; So that the sums hold only what
    # a move carries, as in chapter 1; As measured by the row and the lines.
    It 'S-PLN-19: a VM of Azure Local itself is left out of every sum, and the row says so' {
        $global:HVDrain.Vms += New-HVDrainVm -Name 'azl-arcbridge-01' -On 'RUN-N2' -MemoryGB 64
        $global:HVPlan.Vms['azl-arcbridge-01'] = @{ Processors = 8; UsedGB = 500.0 }
        $run = Invoke-HVPlanRun
        $left = 'left out as VMs of Azure Local itself: azl-arcbridge-01'
        $run.Rows[0].Detail | Should -Be "read: 2 node(s), 3 VM(s) (3 running), this server with 2 VM(s); $left"
        ($global:HVConsole -join "`n") | Should -Match '(?m)^VMs of RUN-N2\s+2, 2 of them run; their disks hold 700 GB; 1 of Azure Local itself, left out\s*$'
        $lines = Get-HVPlanLines
        $lines['GB-1'].Found | Should -Match '^the VMs that run need 30\.3 GB; '
        $lines['GB-4'].Found | Should -Be "each of the 3 VM(s) fits whole: 0 on LOANER, 3 on RUN-N1; $script:Kept"
    }

    # Given a VM with more virtual processors than either server has logical processors, running and then off, and
    # then VMs that are all off on a loaner without memory to spare; When the tasks run; Then the large VM fits
    # nowhere, also when it is off, while the processors of gate B read OK when no VM that runs adds any, and the
    # VMs that are off still find a place on the loaner; So that a VM that cannot start is never placed, and a
    # VM that needs no memory is not refused for memory; As measured by the lines.
    It 'S-PLN-20: a VM larger than both servers fits nowhere, running or off; a VM that is off needs no memory or processors' {
        $global:HVPlan.Vms['vm-c'].Processors = 96
        $null = Invoke-HVPlanRun
        $large = 'no server has room for vm-c (16.15 GB of memory, 210 GB of disk space, 96 virtual processors) alone: '
        (Get-HVPlanLines)['GB-4'].Found | Should -Be ($large + "LOANER (32 logical processors) and RUN-N1 (64); $script:Kept")
        (Get-HVPlanLines)['GB-4'].Do | Should -Match '^A VM with more virtual processors than a server has logical processors does not start there'
        $global:HVDrain.Vms[2].State = 'Off'
        $null = Invoke-HVPlanRun
        (Get-HVPlanLines)['GB-4'].Found | Should -Match '^no server has room for vm-c \(off; 210 GB of disk space; 96 virtual processors\) alone: '
        Set-HVPlan
        foreach ($vm in $global:HVDrain.Vms) { $vm.State = 'Off' }
        $global:HVPlan.Here.FreeMemoryGB = 1.0
        $global:HVPlan.Here.CpuNow = 500
        $global:HVPlan.Drives['RUN-N1'] = @((New-HVPlanDrive -GB 500), (New-HVPlanDrive -GB 500))
        $null = Invoke-HVPlanRun
        $lines = Get-HVPlanLines
        $lines['GB-2'].Found | Should -Be 'no VM that runs adds virtual processors'
        $lines['GB-4'].Found | Should -Be "each of the 3 VM(s) fits whole: 1 on LOANER, 2 on RUN-N1; $script:Kept"
    }

    # Given VMs that only the order by disk space places, then three VMs of which no two fit on one server although
    # each fits alone and the sums fit, then a VM that is off and larger than both; When the tasks run; Then the
    # first reads OK with where the VMs go, the second NOT CHECKED (nothing proves that no placement exists), and the
    # third MISSING with the VM named as off; So that MISSING is said only where no placement can exist; As measured
    # by the lines.
    It 'S-PLN-21: the placement tries two orders, and says MISSING only where no placement can exist' {
        $global:HVDrain.Vms = @((New-HVDrainVm -Name 'vm-a' -On 'RUN-N2' -MemoryGB 44), (New-HVDrainVm -Name 'vm-b' -On 'RUN-N2' -MemoryGB 8 -State 'Off'))
        $global:HVPlan.Vms = @{ 'vm-a' = @{ Processors = 4; UsedGB = 400.0 }; 'vm-b' = @{ Processors = 2; UsedGB = 900.0 } }
        $global:HVPlan.Here.FreeMemoryGB = 60.0; $global:HVPlan.Here.CpuNow = 0; $global:HVPlan.Here.Volume.FreeGB = 1010.0
        $global:HVDrain.Nodes['RUN-N1'].TotalGB = 58
        $global:HVPlan.Drives['RUN-N1'] = @((New-HVPlanDrive -GB 820), (New-HVPlanDrive -GB 820))
        $null = Invoke-HVPlanRun
        (Get-HVPlanLines)['GB-4'].Found | Should -Be "each of the 2 VM(s) fits whole: 1 on LOANER, 1 on RUN-N1; $script:Kept"
        Set-HVDrain; Set-HVPlan
        $global:HVDrain.Vms = @('vm-a', 'vm-b', 'vm-c' | ForEach-Object { New-HVDrainVm -Name $_ -On 'RUN-N2' -MemoryGB 6 })
        $global:HVPlan.Here.FreeMemoryGB = 12.2
        $global:HVDrain.Nodes['RUN-N1'].TotalGB = 20.2
        $null = Invoke-HVPlanRun
        $line = (Get-HVPlanLines)['GB-4']
        $line.Result | Should -Be 'NOT CHECKED'
        $line.Found | Should -Match '^no way to place each of the 3 VM\(s\) whole was found, .* one may still exist: each fits alone, and the sums fit; '
        $line.Do | Should -Be 'Decide by hand which server takes which VM, or free room on this server; then run task 10.1 again.'
        $global:HVPlan.Drives['RUN-N1'] = @(@(1..4 | ForEach-Object { New-HVPlanDrive }) + @(New-HVPlanDrive -Bus 'RAID'))
        $null = Invoke-HVPlanRun
        (Get-HVPlanLines)['GB-4'].Do | Should -Match 'read the drives of RUN-N1 at its controller \(some are not known\)'
        Set-HVDrain; Set-HVPlan
        $global:HVDrain.Vms[1].State = 'Off'
        $global:HVPlan.Vms['vm-b'].UsedGB = 3000.0
        $null = Invoke-HVPlanRun
        (Get-HVPlanLines)['GB-4'].Found | Should -Match '^no server has room for vm-b \(off; 3150 GB of disk space; 2 virtual processors\) alone: '
        (Get-HVPlanLines)['GB-4'].Result | Should -Be 'MISSING'
    }

    # Given a first server with a drive that is not known and a VM too large in memory for either server, then drives
    # of two known types with one that is not known, storage-class memory only, and drives on another bus; When
    # the lines are made; Then the memory stays MISSING, two known types are MISSING, storage-class memory is
    # MISSING, and a drive on another bus is not known unless it says it is a hard disk; So that a drive that is not
    # known only casts doubt on what it could change; As measured by the lines.
    It 'S-PLN-22: a drive that is not known casts doubt on disk space only, and two known types are MISSING with it' {
        $global:HVDrain.Vms[2].MemoryGB = 160
        $global:HVPlan.Drives['RUN-N1'] = @(@(1..4 | ForEach-Object { New-HVPlanDrive }) + @(New-HVPlanDrive -Bus 'RAID'))
        $null = Invoke-HVPlanRun
        (Get-HVPlanLines)['GB-4'].Result | Should -Be 'MISSING'
        $global:HVPlan.DrivesFail['RUN-N1'] = 'Access is denied.'
        $null = Invoke-HVPlanRun
        "$((Get-HVPlanLines)['GB-3'].Result)|$((Get-HVPlanLines)['GB-4'].Result)" | Should -Be 'NOT CHECKED|MISSING'
        $first = @{ Name = 'AZN-X'; Facts = @{ TotalGB = 64; Logical = 16 }; DrivesWhy = '' }
        $first.Drives = @((New-HVPlanDrive -Bus 'NVMe'), (New-HVPlanDrive -Bus 'NVMe'), (New-HVPlanDrive), (New-HVPlanDrive), (New-HVPlanDrive -Bus 'RAID'))
        (Get-PlanDriveLines -Plan @{ First = $first })[0].Found | Should -Match ': 2 drive types \(NVMe, SSD\)$'
        $first.Drives = @((New-HVPlanDrive -Kind 'SCM' -Bus 'SCM'), (New-HVPlanDrive -Kind 'SCM' -Bus 'SCM'))
        $lines = @(Get-PlanDriveLines -Plan @{ First = $first })
        "$($lines[0].Result)|$($lines[0].Found)" | Should -Be 'MISSING|AZN-X has 2 SCM of 1.6 TB: storage-class memory is neither NVMe nor SSD'
        $first.Drives = @((New-HVPlanDrive), (New-HVPlanDrive), (New-HVPlanDrive -Bus 'SCSI'))
        (Get-PlanDriveLines -Plan @{ First = $first })[0].Found | Should -Be 'AZN-X has 2 SSD of 1.6 TB, 1 SCSI of 1.6 TB: 1 drive(s) sit on another bus (SCSI)'
        $first.Drives = @((New-HVPlanDrive), (New-HVPlanDrive), (New-HVPlanDrive -Kind 'HDD' -Bus 'SCSI'))
        (Get-PlanDriveLines -Plan @{ First = $first })[0].Result | Should -Be 'MISSING'
    }

    # Given a server without the role Hyper-V that is read as a bare server, and a node whose VM has a disk that a
    # guest cluster shares; When the script that reads a server runs on it; Then the bare server has no VM and its
    # list of VMs is not asked, and the VM with the shared disk has no size, with the reason; So that a server that
    # is no host yet is still read, and a shared disk is never counted as a disk of one VM; As measured by what it
    # returns.
    It 'S-PLN-23: a server without Hyper-V has no VM, and a VM with a disk that a guest cluster shares has no size' {
        Mock Get-CimInstance {
            if ("$ClassName" -eq 'Win32_BIOS') { return [pscustomobject]@{ SerialNumber = 'ABC1231' } }
            if ("$ClassName" -eq 'Win32_ComputerSystem') { return [pscustomobject]@{ NumberOfLogicalProcessors = 72 } }
            return [pscustomobject]@{ TotalVisibleMemorySize = 268435456; FreePhysicalMemory = 262144000 }
        }
        Mock Get-CimInstance -ParameterFilter { "$Namespace" -eq 'root\virtualization\v2' } {
            $e = [System.Exception]::new('Invalid namespace')
            $e | Add-Member -NotePropertyName NativeErrorCode -NotePropertyValue 'InvalidNamespace'
            throw $e
        }
        Mock Get-VM { throw 'the list of VMs is not asked on a server without Hyper-V' }
        $read = & $script:PlanNodeScript "$script:PlanDisksScript" $true
        "$($read.Tag)|$($read.TotalGB)|$($read.Logical)|$(@($read.Vms).Count)" | Should -Be 'ABC1231|256|72|0'
        Mock Get-VM { New-HVPlanHyperVm 'gc-1' 'Running' 8 8 $false 4 }
        Mock Get-VMHardDiskDrive { [pscustomobject]@{ Path = 'X:\gc\shared.vhdx'; DiskNumber = $null; SupportPersistentReservations = $true } }
        $read = & $script:PlanNodeScript "$script:PlanDisksScript" $false
        $null -eq $read.Vms[0].UsedGB | Should -BeTrue
        $read.Vms[0].DiskWhy | Should -Be 'a disk that a guest cluster shares (X:\gc\shared.vhdx): it moves with its cluster, not with this VM alone'
    }

    # Given a VM whose disk a guest cluster shares; When the tasks run; Then the disk lines are NOT CHECKED, name the
    # VM with the reason, and say that a guest cluster moves as a whole and is decided by hand; So that the person is
    # not sent to read again what no read can change; As measured by the lines.
    It 'S-PLN-25: a VM whose disk a guest cluster shares is named, and the lines say that a guest cluster is decided by hand' {
        $shared = 'a disk that a guest cluster shares (X:\gc\s.vhdx): it moves with its cluster, not with this VM alone'
        $global:HVPlan.Vms['vm-b'] = @{ Processors = 2; UsedGB = $null; DiskWhy = $shared }
        $null = Invoke-HVPlanRun
        $lines = Get-HVPlanLines
        "$($lines['GB-3'].Result)|$($lines['GB-4'].Result)" | Should -Be 'NOT CHECKED|NOT CHECKED'
        $lines['GB-3'].Found | Should -Match ([regex]::Escape("1 VM(s) have disks whose size could not be read: vm-b ($shared), and are not in the sum"))
        foreach ($id in 'GB-3', 'GB-4') { $lines[$id].Do | Should -Match '^A guest cluster moves as a whole, not as one VM: decide by hand where it goes' }
    }
}

Describe 'Step 10: what this server and the parameters say' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    # Given this server with three VMs, two of which run, and parameters that name no server; When this server is
    # read and the first server is chosen; Then the virtual processors that run here are those of the VMs that
    # run, every VM is counted, and no first server is chosen, with the reason and what to do; So that the sums of
    # this server start from what runs on it now; As measured by what the reads return.
    It 'S-PLN-24: this server is read with what runs on it, and parameters without servers name no first server' {
        Mock Get-CimInstance {
            if ("$ClassName" -eq 'Win32_ComputerSystem') { return [pscustomobject]@{ NumberOfLogicalProcessors = 56 } }
            return [pscustomobject]@{ FreePhysicalMemory = 128974848 }
        }
        Mock Get-VM {
            (New-HVPlanHyperVm 'here-1' 'Running' 8 8 $false 4), (New-HVPlanHyperVm 'here-2' 'Off' 0 4 $false 16)
            New-HVPlanHyperVm 'here-3' 'Running' 16 16 $false 8
        }
        Mock Get-ChapterTwoPlanVolume { @{ Letter = 'H'; FreeGB = 4000.0; Why = '' } }
        $here = Get-ChapterTwoPlanHere
        "$($here.FreeMemoryGB)|$($here.Logical)|$($here.CpuNow)|$($here.Vms)|$($here.Volume.Letter)" | Should -Be '123|56|12|3|H'
        $file = [pscustomobject]@{ servers = @(); cluster = [pscustomobject]@{ serversAtStart = 1 } }
        $first = Get-PlanFirstChoice -Plan @{ Nodes = @{}; Node = 'RUN-N1' } -File $file
        "$($first.Name)|$($first.Why)" | Should -Be '|the parameters name no server yet'
        $first.Do | Should -Be 'Name the servers in the parameters (task 9.2); then run task 10.1 again.'
    }
}
