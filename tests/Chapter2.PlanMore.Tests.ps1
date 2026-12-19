# Step 10 of chapter 2 for real, second part (S-PLN-10 to S-PLN-17): which server starts the new cluster, a node
# that is down, the placement of every VM whole (GB-4), what to do on each line that is NOT CHECKED, drives behind a
# RAID controller, and the readers themselves as they run on a server: the drives, a node with its VMs, and the
# data volume of this server. The first part is Chapter2.Plan.Tests.ps1. The stand-ins: Helpers/Extra.Plan.ps1 on
# the cluster of Helpers/Extra.Drain.ps1. No test reaches a real cluster. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVDrain, HVPlan, HVPlanCtx, HVPlnDisks, HVPlnBoot -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 10: the first server, a node that is down, every VM whole, and what to do' {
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

    # Given a freed node that carries the service tag of server 2 of the parameters, and then parameters that start
    # the new cluster with two servers; When the tasks run; Then no server is taken as the first one, gate B and the
    # drives are NOT CHECKED with the reason and what to do, and no drive is read; So that the sums are made only
    # for the server that starts the new cluster alone; As measured by the lines and the reads.
    It 'S-PLN-10: the first server is server 1 of the parameters, and a start with two servers is not summed' {
        $global:HVPlan.Tags['RUN-N1'] = 'ABC1232'
        $run = Invoke-HVPlanRun
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('GAPS', 'OK', 'GAPS', 'GAPS')
        $found = 'which server starts the new cluster is not known: RUN-N1 does not carry the service tag of server 1 of the parameters, '
        (Get-HVPlanLines)['GB-1'].Found | Should -Be ($found + 'and task 13.1 has not asked under which name AZN-01 is reached today')
        @($global:HVPlan.Reads) | Should -Be @('node RUN-N1', 'node RUN-N2')
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json'
        [System.IO.File]::WriteAllText($path, ([System.IO.File]::ReadAllText($path) -replace '"serversAtStart":\s*1', '"serversAtStart": 2'))
        Set-HVPlan
        $null = Invoke-HVPlanRun
        $lines = Get-HVPlanLines
        $many = 'which server starts the new cluster is not known: the parameters start the new cluster with 2 servers, and the sums of '
        $many += 'this version are made for a start with one'
        foreach ($id in 'GB-1', 'GB-4', 'FS-1', 'FS-2') { $lines[$id].Result | Should -Be 'NOT CHECKED'; $lines[$id].Found | Should -Be $many }
        $lines['FS-2'].Do | Should -Be 'Make these sums by hand, or let the new cluster start with one server (task 9.2); then run task 10.1 again.'
        @($global:HVPlan.Reads) | Should -Be @('node RUN-N1', 'node RUN-N2')
    }

    # Given VMs whose sums fit on this server and the first server together, one of which fits on neither alone;
    # When the tasks run; Then the sums of gate B read OK and its placement reads MISSING with the VM and what it
    # needs, and once this server has room for it, the placement reads where each VM goes; So that a VM that a move
    # cannot carry whole is known before anything is moved; As measured by the row and the lines.
    It 'S-PLN-11: a VM that fits on neither server is MISSING, also when the sums over the two fit' {
        $global:HVDrain.Vms[2].MemoryGB = 160
        $run = Invoke-HVPlanRun
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'GAPS', 'OK')
        $run.Rows[2].Detail | Should -Be '3 of 4 lines are OK; MISSING: GB-4'
        $found = 'no server has room for vm-c (161.27 GB of memory, 210 GB of disk space, 8 virtual processors) alone: '
        $found += 'LOANER (32 logical processors) and RUN-N1 (64); 2 GB of memory and 10 GB of disk space stay free on each'
        (Get-HVPlanLines)['GB-4'].Found | Should -Be $found
        (Get-HVPlanLines)['GB-4'].Do | Should -Match '^A move carries a VM whole to one server: free room on this server, '
        $global:HVPlan.Here.FreeMemoryGB = 170.0
        $null = Invoke-HVPlanRun
        $place = 'each of the 3 VM(s) fits whole: 1 on LOANER, 2 on RUN-N1; 2 GB of memory and 10 GB of disk space stay free on each'
        (Get-HVPlanLines)['GB-4'].Found | Should -Be $place
    }

    # Given a node of the old cluster that is down and that this wizard did not pause; When the tasks run; Then it
    # is not read, task 10.1 names it and reads GAPS, and every line of gate B is NOT CHECKED with the reason; So
    # that the VMs that only that node holds are never left out of a sum that reads OK; As measured by the rows,
    # the lines, the reads and the table.
    It 'S-PLN-12: a node that is down, and was not paused by this wizard, leaves the sums of gate B NOT CHECKED' {
        $global:HVDrain.Nodes['RUN-N3'] = @{ State = 'Down'; Drain = 'NotInitiated'; TotalGB = 160; FreeGB = 0.0 }
        $run = Invoke-HVPlanRun
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('GAPS', 'OK', 'GAPS', 'OK')
        $run.Rows[0].Detail | Should -Be 'read: 3 node(s), 3 VM(s) (3 running), this server with 2 VM(s); not read: RUN-N3'
        $lines = Get-HVPlanLines
        $down = 'the VMs of RUN-N3 (it is down) could not be read: the sums would not be whole'
        foreach ($id in 'GB-1', 'GB-2', 'GB-3', 'GB-4') { $lines[$id].Result | Should -Be 'NOT CHECKED'; $lines[$id].Found | Should -Be $down }
        @($global:HVPlan.Reads) | Should -Be @('node RUN-N1', 'node RUN-N2', 'drives RUN-N1')
        ($global:HVConsole -join "`n") | Should -Match '(?m)^Node RUN-N3\s+down; not read\s*$'
    }

    # Given drives of the first server that cannot be read, then none, and then a data volume of this server that
    # is not known; When the tasks run; Then each line that is NOT CHECKED gives its own reason and what to do for
    # it, and the sums that do not need the part read OK; So that the person knows what to change before reading
    # again; As measured by the lines and the table.
    It 'S-PLN-13: each line that is NOT CHECKED says what to do for its own reason' {
        $global:HVPlan.DrivesFail['RUN-N1'] = 'Access is denied.'
        $null = Invoke-HVPlanRun
        $lines = Get-HVPlanLines
        foreach ($id in 'GB-3', 'GB-4', 'FS-1') { $lines[$id].Found | Should -Be 'the drives of RUN-N1 could not be read: Access is denied.' }
        $lines['GB-4'].Do | Should -Be 'Run task 10.1 again: the drives are read on RUN-N1 itself, by an administrator of it.'
        @('GB-1', 'GB-2' | ForEach-Object { $lines[$_].Result }) | Should -Be @('OK', 'OK')
        Set-HVPlan
        $global:HVPlan.Drives['RUN-N1'] = @()
        $null = Invoke-HVPlanRun
        (Get-HVPlanLines)['GB-3'].Found | Should -Be 'RUN-N1 named no data drive'
        (Get-HVPlanLines)['FS-2'].Do | Should -Match '^Read the drives of RUN-N1 at its controller: .*\(HBA mode\), never behind RAID\.$'
        Set-HVPlan
        $why = 'no data volume of chapter 1 is known on this server, and Hyper-V keeps its virtual disks on the Windows drive'
        $global:HVPlan.Here.Volume = @{ Letter = ''; FreeGB = $null; Why = $why }
        $run = Invoke-HVPlanRun
        $run.Rows[0].Detail | Should -Match '; not read: the data volume of this server$'
        $lines = Get-HVPlanLines
        foreach ($id in 'GB-3', 'GB-4') { $lines[$id].Found | Should -Be "the data volume of LOANER is not known: $why" }
        $lines['GB-3'].Do | Should -Match '^Let step 1 of chapter 1 name and prepare the data volume of this server, which takes the VMs'
        $lines['FS-1'].Result | Should -Be 'OK'
        ($global:HVConsole -join "`n") | Should -Match '(?m)^Its data volume\s+not known: no data volume of chapter 1'
    }

    # Given a first server with a drive behind a RAID controller, and VMs whose disks need more than its known
    # drives give; When the tasks run; Then the drive rule and the disk sums are NOT CHECKED with that drive named,
    # and without it the same sums are MISSING; So that a drive that may be usable is neither counted nor taken as
    # missing; As measured by the lines.
    It 'S-PLN-14: a drive behind a RAID controller is not known: never OK, and never a MISSING that it might change' {
        $global:HVPlan.Drives['RUN-N1'] = @((New-HVPlanDrive -GB 800), (New-HVPlanDrive -GB 400), (New-HVPlanDrive -Bus 'RAID' -GB 3200))
        $global:HVPlan.Vms['vm-c'] = @{ Processors = 8; UsedGB = 1500.0 }
        $null = Invoke-HVPlanRun
        $lines = Get-HVPlanLines
        @('FS-1', 'FS-2', 'GB-3', 'GB-4' | ForEach-Object { $lines[$_].Result } | Sort-Object -Unique) | Should -Be @('NOT CHECKED')
        $lines['FS-1'].Found | Should -Be 'RUN-N1 has 1 SSD of 800 GB, 1 SSD of 400 GB, 1 RAID of 3.2 TB: 1 drive(s) sit behind a RAID controller'
        $lines['FS-2'].Found | Should -Be '1 of the 2 flash drive(s) of RUN-N1 have 500 GB or more; 1 drive(s) are not known'
        $lines['GB-3'].Found | Should -Match '; 1 drive\(s\) of RUN-N1 are not known and give no room here$'
        $lines['GB-4'].Do | Should -Match '^Read the drives of RUN-N1 at its controller'
        $global:HVPlan.Drives['RUN-N1'] = @((New-HVPlanDrive -GB 800), (New-HVPlanDrive -GB 400))
        $null = Invoke-HVPlanRun
        @('FS-2', 'GB-3', 'GB-4' | ForEach-Object { (Get-HVPlanLines)[$_].Result }) | Should -Be @('MISSING', 'MISSING', 'MISSING')
    }

    # Given a node of a cluster whose storage names its own storage node twice (two views), a node of a similar
    # name, a system disk with another number, a USB drive and a drive behind RAID; When the script that reads the
    # drives runs on it; Then only its own drives are returned, each once, without the system disk and the USB
    # drive; and with no storage node of its name, or a system disk without a mark, it throws; So that no drive of
    # another node or of the system is ever counted; As measured by what it returns.
    It 'S-PLN-15: the drives are read from the storage node of the server alone, without its system disk, each once' {
        $global:HVPlnBoot = [pscustomobject]@{ Number = 0; IsBoot = $true; IsSystem = $true; SerialNumber = ' BOOT-SN '; UniqueId = 'BOOT-UID' }
        Mock Get-Disk { $global:HVPlnBoot }
        function Get-StorageNode {
            param($ErrorAction)
            @('RUN-N1.corp.example', 'RUN-N1', 'RUN-N10.corp.example' | ForEach-Object { [pscustomobject]@{ Name = $_ } })
        }
        function Get-PhysicalDisk {
            param([Parameter(ValueFromPipeline = $true)]$StorageNode, [switch]$PhysicallyConnected)
            process {
                if ("$($StorageNode.Name)" -eq 'RUN-N1.corp.example') { return $global:HVPlnDisks['RUN-N1-cluster'] }
                @($global:HVPlnDisks["$($StorageNode.Name)".Split('.')[0]])
            }
        }
        $global:HVPlnDisks = @{ 'RUN-N10' = @(New-HVPlanPhysical '9' 'N10' 'U-N10' 'SAS' 'SSD' 1) }
        # the view of the cluster names only the drive it claims: the other view of the same node, which names more, is read
        $global:HVPlnDisks['RUN-N1-cluster'] = @(New-HVPlanPhysical '1001' 'S1' 'U-S1' 'SAS' 'SSD' 1600)
        $global:HVPlnDisks['RUN-N1'] = @((New-HVPlanPhysical '1001' 'BOOT-SN' 'X1' 'RAID' 'Unspecified' 240),
            (New-HVPlanPhysical '1' 'S1' 'U-S1' 'SAS' 'SSD' 1600), (New-HVPlanPhysical '2' 'K1' 'U-K1' 'USB' 'SSD' 64),
            (New-HVPlanPhysical '3' 'R1' 'U-R1' 'RAID' 'SSD' 3200), (New-HVPlanPhysical '4' '' '' 'SATA' 'HDD' 2400),
            (New-HVPlanPhysical '5' 'U5' 'U-U5' 'Unknown' 'SSD' 960), (New-HVPlanPhysical '6' 'V6' 'U-V6' 'File Backed Virtual' 'SSD' 50))
        $made = $env:COMPUTERNAME
        $env:COMPUTERNAME = 'RUN-N1'
        try {
            $read = @(& $script:PlanDrivesScript | ForEach-Object { "$($_.Name)|$($_.Kind)|$($_.Bus)|$($_.Bytes)" })
            $want = @('Drive 1|SSD|SAS|1600000000000', 'Drive 3|SSD|RAID|3200000000000', 'Drive 4|HDD|SATA|2400000000000', 'Drive 5|SSD|Unknown|960000000000')
            $read | Should -Be $want
            $env:COMPUTERNAME = 'RUN-N2'
            { & $script:PlanDrivesScript } | Should -Throw '*names no node called RUN-N2: its own drives cannot be told apart*'
            $env:COMPUTERNAME = 'RUN-N1'
            $global:HVPlnBoot.SerialNumber = ''; $global:HVPlnBoot.UniqueId = ''
            { & $script:PlanDrivesScript } | Should -Throw '*the disk that the system started from names no serial number and no unique id*'
        }
        finally { $env:COMPUTERNAME = $made }
    }

    # Given a node with a VM that runs on a differencing disk and a pass-through disk, and a VM whose disk cannot be
    # read; When the script that reads a node runs on it; Then it names the node, its service tag, its memory and
    # processors, and each VM with what its disks hold with every parent, the pass-through disk not counted, and no
    # size for the VM that could not be read; So that the sums start from what the node holds; As measured by what
    # it returns.
    It 'S-PLN-16: a node is read with each VM and what its disks hold, with every parent and no pass-through disk' {
        Mock Get-CimInstance {
            if ("$ClassName" -eq 'Win32_BIOS') { return [pscustomobject]@{ SerialNumber = ' ABC1231 ' } }
            if ("$ClassName" -eq 'Win32_ComputerSystem') { return [pscustomobject]@{ NumberOfLogicalProcessors = 64 } }
            return [pscustomobject]@{ TotalVisibleMemorySize = 167772160; FreePhysicalMemory = 115343360 }
        }
        Mock Get-VM { (New-HVPlanHyperVm 'vm-b' 'Off' 0 4 $false 2), (New-HVPlanHyperVm 'vm-a' 'Running' 8 8 $true 4) }
        Mock Get-VMHardDiskDrive {
            if ("$($VM.Name)" -eq 'vm-b') { return [pscustomobject]@{ Path = 'X:\vm-b\gone.vhdx'; DiskNumber = $null } }
            [pscustomobject]@{ Path = 'X:\vm-a\child.avhdx'; DiskNumber = $null }
            [pscustomobject]@{ Path = 'Disk 3 400.00 GB Bus 0 Lun 0 Target 0'; DiskNumber = 3 }
        }
        Mock Get-VHD {
            $files = @{ 'X:\vm-a\child.avhdx' = @{ FileSize = 2GB; ParentPath = 'X:\vm-a\base.vhdx' } }
            $files['X:\vm-a\base.vhdx'] = @{ FileSize = 40GB; ParentPath = '' }
            if (-not $files.ContainsKey("$Path")) { throw "The file $Path was not found." }
            return [pscustomobject]$files["$Path"]
        }
        $read = & $script:PlanNodeScript "$script:PlanDisksScript" $false
        "$($read.Tag)|$($read.TotalGB)|$($read.FreeGB)|$($read.Logical)" | Should -Be 'ABC1231|160|110|64'
        $vms = @($read.Vms | ForEach-Object { "$($_.Name)|$($_.State)|$($_.MemoryGB)|$($_.StartupGB)|$($_.Dynamic)|$($_.Processors)|$($_.UsedGB)" })
        $vms | Should -Be @('vm-a|Running|8|8|True|4|42', 'vm-b|Off|0|4|False|2|')
    }

    # Given the saved answers of chapter 1 with a data letter, then a letter that no volume has, then no answers
    # with the virtual disks of Hyper-V on the Windows drive, then on a letter that no volume has; When the data
    # volume of this server is read; Then it is the volume of chapter 1, else where Hyper-V keeps its disks, never
    # the Windows drive, and what is not known says why; So that the disk sum of this server is made on the volume
    # that chapter 1 moves VMs to; As measured by the letter, the free space and the reason.
    It 'S-PLN-17: the data volume of this server is that of chapter 1, else where Hyper-V keeps its disks, never the Windows drive' {
        Mock Find-SavedAnswersFile { 'X:\HyperV-Node.answers.json' }
        Mock Read-ConfigFile { @{ Error = ''; Values = @{ DriveLetter = 'h' } } }
        Mock Get-Volume { if ("$DriveLetter" -in 'H', 'D') { [pscustomobject]@{ SizeRemaining = 900GB } } }
        Mock Get-VMHost { [pscustomobject]@{ VirtualHardDiskPath = 'D:\Hyper-V\Virtual Hard Disks' } }
        $volume = Get-ChapterTwoPlanVolume
        "$($volume.Letter)|$($volume.FreeGB)|$($volume.Why)" | Should -Be 'H|900|'
        Mock Read-ConfigFile { @{ Error = ''; Values = @{ DriveLetter = 'V' } } }
        "$((Get-ChapterTwoPlanVolume).Letter)" | Should -Be 'D'
        Mock Find-SavedAnswersFile { '' }
        $windows = "$env:SystemDrive\ProgramData\Microsoft\Windows\Virtual Hard Disks"
        Mock Get-VMHost { [pscustomobject]@{ VirtualHardDiskPath = $windows } }
        $volume = Get-ChapterTwoPlanVolume
        "$($volume.Letter)|$($volume.FreeGB)" | Should -Be '|'
        $volume.Why | Should -Be 'no data volume of chapter 1 is known on this server, and Hyper-V keeps its virtual disks on the Windows drive'
        Mock Get-VMHost { [pscustomobject]@{ VirtualHardDiskPath = 'E:\VMs' } }
        (Get-ChapterTwoPlanVolume).Why | Should -Be 'no volume has the letter E:'
    }
}
