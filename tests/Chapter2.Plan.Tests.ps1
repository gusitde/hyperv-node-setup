# Step 10 of chapter 2 for real, tasks 10.1 to 10.4: both sides are read, and the sums are made (S-PLN-1 to
# S-PLN-9; the second part is Chapter2.PlanMore.Tests.ps1). The stand-ins: Helpers/Extra.Plan.ps1 on the cluster
# of Helpers/Extra.Drain.ps1, Helpers/Extra.AddNode.ps1 for the directory, Helpers/Extra.Server.ps1 for the
# parameters file. No test reaches a real cluster. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVDrain, HVPlan, HVPlanCtx -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 10: both sides are read, and the sums say whether the plan fits' {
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

    # Given an old cluster of two nodes whose first node carries the service tag of server 1 of the parameters, and
    # whose VMs fit; When tasks 10.1 to 10.4 run and the cluster and the node are chosen; Then every sum reads OK
    # with its figures, the first server is the node that is freed first (it is not read a second time), and
    # nothing is changed; So that the plan is known to fit before a node is paused; As measured by the rows, the
    # lines with their figures, the reads and the calls.
    It 'S-PLN-1: a plan that fits: both sides are read once, and gate A, gate B and the drives read OK with their figures' {
        $run = Invoke-HVPlanRun
        $run.Exit | Should -Be 0
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'OK', 'OK')
        $run.Rows[0].Detail | Should -Be 'read: 2 node(s), 3 VM(s) (3 running), this server with 2 VM(s)'
        @($run.Rows[1..3] | ForEach-Object { $_.Detail }) | Should -Be @('1 of 1 lines are OK', '4 of 4 lines are OK', '2 of 2 lines are OK')
        $lines = Get-HVPlanLines
        $lines['GA-1'].Found | Should -Be 'the 2 running VM(s) of RUN-N1 (12 GB) fit: RUN-N2 has 80 GB free; 2 GB stay free on each node'
        $memory = 'the VMs that run need 30.3 GB; LOANER has 100 GB free and RUN-N1 gives 152 GB (its 160 GB less 8 GB for its own system): 252 GB'
        $lines['GB-1'].Found | Should -Be $memory
        $cpu = '14 virtual processors of the VMs that run and 6 that run on LOANER now, of at most 384 '
        $lines['GB-2'].Found | Should -Be ($cpu + '(4 for each of the 96 logical processors of LOANER and RUN-N1)')
        $disk = 'the disks of the VMs need 377.5 GB (what they hold plus 5 percent, plus 10 GB); LOANER has 900 GB free on D: and RUN-N1 gives '
        $disk += '2730.2 GB (its flash drives as a two-way mirror, less 250 GB for the infrastructure volume): 3630.2 GB'
        $lines['GB-3'].Found | Should -Be $disk
        $place = 'each of the 3 VM(s) fits whole: 0 on LOANER, 3 on RUN-N1; 2 GB of memory and 10 GB of disk space stay free on each'
        $lines['GB-4'].Found | Should -Be $place
        $lines['FS-1'].Found | Should -Be 'RUN-N1 has 4 SSD of 1.6 TB, and no hard disk'
        $lines['FS-2'].Found | Should -Be '4 of the 4 flash drive(s) of RUN-N1 have 500 GB or more'
        @($global:HVPlan.Reads) | Should -Be @('node RUN-N1', 'node RUN-N2', 'drives RUN-N1')
        @($global:HVDrain.Calls).Count | Should -Be 0
        $console = $global:HVConsole -join "`n"
        $console | Should -Match 'Which cluster is the old cluster, whose workloads move\?'
        $console | Should -Match 'Which node of AZL-RUN is freed first, for the new cluster\?'
        $console | Should -Match '(?m)^Node RUN-N1\s+up, freed first; 110 of 160 GB of memory free; 64 logical processors\s*$'
        $console | Should -Match '(?m)^VMs of RUN-N1\s+2, 2 of them run; their disks hold 150 GB\s*$'
        $console | Should -Match '(?m)^This server\s+LOANER: 100 GB of memory free; 32 logical processors, 6 virtual run; 2 VM\(s\)\s*$'
        $console | Should -Match '(?m)^Its data volume\s+D: with 900 GB free\s*$'
        $console | Should -Match '(?m)^First server\s+RUN-N1: 160 GB of memory; 64 logical processors\s*$'
        $console | Should -Match '(?m)^Its data drives\s+4 SSD of 1\.6 TB\s*$'
        @($global:HVLines | Where-Object { $_.Length -gt 100 }).Count | Should -Be 0
        @($console -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given a node whose VMs need more memory than the other node has free; When the tasks run; Then gate A is
    # MISSING with the figures and the VM that fits nowhere, the row of its task reads GAPS, and the tasks after it
    # still run: the step is not stopped; So that every sum is seen in one run, and step 11 judges the pause itself;
    # As measured by the rows, the exit and the line.
    It 'S-PLN-2: a node whose VMs do not fit is said with its figures, and the sums after it are still made' {
        $global:HVDrain.Nodes['RUN-N2'].FreeGB = 9.0
        $run = Invoke-HVPlanRun
        $run.Exit | Should -Be 1
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'GAPS', 'OK', 'OK')
        $run.Rows[1].Detail | Should -Be '0 of 1 lines are OK; MISSING: GA-1'
        $line = (Get-HVPlanLines)['GA-1']
        $line.Result | Should -Be 'MISSING'
        $found = '1 of 2 running VM(s) of RUN-N1 (12 GB) fit; no node has room for vm-a (8 GB): RUN-N2 has 9 GB free; '
        $line.Found | Should -Be ($found + '2 GB stay free on each node')
        $line.Do | Should -Match 'a drain moves each VM whole to one node\.'
        @($global:HVDrain.Calls).Count | Should -Be 0
    }

    # Given that no node of the old cluster carries a service tag of the parameters, and that task 13.1 keeps the
    # name OLD-N1 for server 1, a server with four SSD and three hard disks; When the tasks run; Then that server
    # is read under that name and proven by its tag, the hard disks are said as what Microsoft's checker refuses,
    # and gate B counts its flash drives only; So that a server that cannot start a cluster alone is known before
    # it is installed; As measured by the reads, the lines and the rows.
    It 'S-PLN-3: the first server is another server: it is read by its name of today, and its hard disks are said' {
        Set-HVPlanOtherServer -Drives (@(1..4 | ForEach-Object { New-HVPlanDrive }) + @(1..3 | ForEach-Object { New-HVPlanDrive -Kind 'HDD' -GB 2400 }))
        $run = Invoke-HVPlanRun
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'OK', 'GAPS')
        $run.Rows[3].Detail | Should -Be '1 of 2 lines are OK; MISSING: FS-1'
        # the server that is no node is read as one that may have no Hyper-V yet; a node of the old cluster never is
        @($global:HVPlan.Reads) | Should -Be @('node RUN-N1', 'node RUN-N2', 'node OLD-N1 bare', 'drives OLD-N1')
        $lines = Get-HVPlanLines
        $lines['FS-1'].Found | Should -Be 'OLD-N1 has 4 SSD of 1.6 TB, 3 HDD of 2.4 TB: a system of one machine takes no hard disk'
        $lines['FS-1'].Do | Should -Match 'Take the hard disks out of the server, .* task 13\.3 \("Expected all flash"\)\.'
        $lines['FS-1'].Do | Should -Match 'Or let it start with two servers \(task 9\.2\): .* both are freed before the new cluster is formed\.\z'
        $lines['FS-2'].Found | Should -Be '4 of the 4 flash drive(s) of OLD-N1 have 500 GB or more'
        $lines['GB-1'].Found | Should -Match 'OLD-N1 gives 248 GB \(its 256 GB less 8 GB for its own system\): 348 GB$'
        $lines['GB-2'].Found | Should -Match 'of at most 416 \(4 for each of the 104 logical processors of LOANER and OLD-N1\)$'
        $lines['GB-3'].Found | Should -Match 'OLD-N1 gives 2730\.2 GB \(its flash drives as a two-way mirror'
        $console = $global:HVConsole -join "`n"
        $console | Should -Match '(?m)^First server\s+OLD-N1: 256 GB of memory; 72 logical processors\s*$'
        $console | Should -Match '(?m)^Its data drives\s+4 SSD of 1\.6 TB, 3 HDD of 2\.4 TB\s*$'
    }

    # Given a node of the old cluster that cannot be read; When the tasks run; Then task 10.1 names it and reads
    # GAPS, and no sum that would miss its VMs reads OK: gate A and gate B are NOT CHECKED with the reason; So that
    # a sum that is not whole is never taken for a yes; As measured by the rows and the lines.
    It 'S-PLN-4: a node that cannot be read leaves its sums NOT CHECKED, never OK' {
        $global:HVPlan.Unread['RUN-N2'] = 'Access is denied.'
        $run = Invoke-HVPlanRun
        $run.Exit | Should -Be 1
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('GAPS', 'GAPS', 'GAPS', 'OK')
        $run.Rows[0].Detail | Should -Be 'read: 2 node(s), 2 VM(s) (2 running), this server with 2 VM(s); not read: RUN-N2'
        $lines = Get-HVPlanLines
        $lines['GA-1'].Result | Should -Be 'NOT CHECKED'
        $lines['GA-1'].Found | Should -Be 'the memory of RUN-N2 could not be read (RUN-N2: Access is denied.)'
        $lines['GA-1'].Do | Should -Match '^Run task 10\.1 again when every node of the old cluster answers'
        foreach ($id in 'GB-1', 'GB-2', 'GB-3', 'GB-4') {
            $lines[$id].Result | Should -Be 'NOT CHECKED'
            $lines[$id].Found | Should -Be 'the VMs of RUN-N2 (Access is denied.) could not be read: the sums would not be whole'
        }
        $again = 'Run task 10.1 again when every node of the old cluster answers: a sum that misses VMs is never taken for a yes.'
        $lines['GB-4'].Do | Should -Be $again
        ($global:HVConsole -join "`n") | Should -Match '(?m)^Node RUN-N2\s+up; not read\s*$'
    }

    # Given that the server that starts the new cluster is not known (no tag of the parameters is on a node, and no
    # name of today is kept), or that the session under the kept name reaches a server with another service tag;
    # When the tasks run; Then gate B and the drives are NOT CHECKED and say which of the two it is, and the drives
    # of a server that was not proven are not read; So that no sum is made on a server that was not meant; As
    # measured by the lines and the reads.
    It 'S-PLN-5: a first server that is not known, or not the one that was meant, is never judged' {
        $global:HVPlan.Tags['RUN-N1'] = 'ABC1238'
        $run = Invoke-HVPlanRun
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('GAPS', 'OK', 'GAPS', 'GAPS')
        $run.Rows[0].Detail | Should -Match '; not read: the first server$'
        ($global:HVConsole -join "`n") | Should -Match '(?m)^First server\s+not known: RUN-N1 does not carry the service tag of server 1'
        $unknown = 'which server starts the new cluster is not known: RUN-N1 does not carry the service tag of server 1 of the parameters, '
        $unknown += 'and task 13.1 has not asked under which name AZN-01 is reached today'
        $lines = Get-HVPlanLines
        foreach ($id in 'GB-1', 'GB-2', 'GB-3', 'GB-4', 'FS-1', 'FS-2') {
            $lines[$id].Result | Should -Be 'NOT CHECKED'
            $lines[$id].Found | Should -Be $unknown
        }
        $lines['FS-1'].Do | Should -Match '^Let task 13\.1 ask under which name AZN-01 is reached today, or name the server in the parameters'
        Set-HVPlan
        Set-HVPlanOtherServer -Tag 'ABC1239'
        $null = Invoke-HVPlanRun
        $other = 'OLD-N1, the server that starts the new cluster, could not be read: the session reached a server with the service tag ABC1239; '
        $other += 'the parameters name ABC1231 for AZN-01'
        $lines = Get-HVPlanLines
        foreach ($id in 'GB-1', 'GB-2', 'GB-3', 'GB-4', 'FS-1', 'FS-2') {
            $lines[$id].Result | Should -Be 'NOT CHECKED'
            $lines[$id].Found | Should -Be $other
        }
        $lines['FS-1'].Do | Should -Match '^Check that OLD-N1 is AZN-01 of the parameters and answers an administrator by that name'
        @($global:HVPlan.Reads) | Should -Not -Contain 'drives OLD-N1'
    }

    # Given VMs that need more memory, more virtual processors and more disk space than this server and the first
    # server give together; When the tasks run; Then each of the three lines of gate B is MISSING with its figures,
    # the row reads GAPS and the step goes on; So that the old cluster is not emptied onto servers that cannot hold
    # it; As measured by the row and the lines.
    It 'S-PLN-6: workloads that this server and the first server cannot hold are said, each sum with its figures' {
        $global:HVDrain.Vms[2].MemoryGB = 200
        $global:HVPlan.Here.FreeMemoryGB = 20.0
        $global:HVPlan.Vms['vm-c'] = @{ Processors = 500; UsedGB = 5000.0 }
        $run = Invoke-HVPlanRun
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'GAPS', 'OK')
        $run.Rows[2].Detail | Should -Be '0 of 4 lines are OK; MISSING: GB-1, GB-2, GB-3, GB-4'
        $lines = Get-HVPlanLines
        $lines['GB-1'].Found | Should -Match '^the VMs that run need 215\.7 GB; LOANER has 20 GB free and RUN-N1 gives 152 GB .*: 172 GB$'
        $lines['GB-2'].Found | Should -Match '^506 virtual processors of the VMs that run and 6 that run on LOANER now, of at most 384 '
        $lines['GB-3'].Found | Should -Match '^the disks of the VMs need 5417\.5 GB .*: 3630\.2 GB$'
        $lines['GB-1'].Do | Should -Match 'add a server to the new cluster first \(step 18\)'
        $place = 'no server has room for vm-c (201.59 GB of memory, 5250 GB of disk space, 500 virtual processors) alone: '
        $lines['GB-4'].Found | Should -Be ($place + 'LOANER (32 logical processors) and RUN-N1 (64); 2 GB of memory and 10 GB of disk space stay free on each')
    }

    # Given drives that do not say what they are, two drive types, drives under 500 GB, a VM whose disks cannot be
    # read, and drives that cannot be read at all; When the lines are made; Then each reads what it is: NOT CHECKED
    # for what is not known, MISSING for what breaks Microsoft's rule, and never OK; So that the rule for a system
    # of one machine is held as Microsoft writes it; As measured by the lines.
    It 'S-PLN-7: the rule for the drives: one type, two of 500 GB or more, and what is not known is NOT CHECKED' {
        $first = @{ Name = 'AZN-X'; Facts = @{ TotalGB = 64; Logical = 16 }; DrivesWhy = '' }
        $first.Drives = @((New-HVPlanDrive -Kind 'Unspecified' -Bus 'RAID'), (New-HVPlanDrive -Kind 'Unspecified' -Bus 'RAID'))
        $lines = @(Get-PlanDriveLines -Plan @{ First = $first })
        $lines[0].Result | Should -Be 'NOT CHECKED'
        $lines[0].Found | Should -Be 'AZN-X has 2 RAID of 1.6 TB: 2 drive(s) sit behind a RAID controller'
        $lines[0].Do | Should -Match '^Read the drives of AZN-X at its controller: .*\(HBA mode\), never behind RAID\.$'
        $lines[1].Result | Should -Be 'NOT CHECKED'
        $lines[1].Found | Should -Be '0 of the 0 flash drive(s) of AZN-X have 500 GB or more; 2 drive(s) are not known'
        $first.Drives = @((New-HVPlanDrive -Kind 'Unspecified'), (New-HVPlanDrive -Bus 'RAID'), (New-HVPlanDrive), (New-HVPlanDrive))
        $lines = @(Get-PlanDriveLines -Plan @{ First = $first })
        $mixed = 'AZN-X has 1 Unspecified of 1.6 TB, 1 RAID of 1.6 TB, 2 SSD of 1.6 TB: 1 drive(s) sit behind a RAID controller; '
        $lines[0].Found | Should -Be ($mixed + '1 drive(s) do not say what they are')
        $lines[1].Result | Should -Be 'OK'
        $first.Drives = @((New-HVPlanDrive -Bus 'NVMe' -GB 3200), (New-HVPlanDrive -Bus 'NVMe' -GB 3200), (New-HVPlanDrive), (New-HVPlanDrive))
        $lines = @(Get-PlanDriveLines -Plan @{ First = $first })
        $lines[0].Result | Should -Be 'MISSING'
        $lines[0].Found | Should -Be 'AZN-X has 2 NVMe of 3.2 TB, 2 SSD of 1.6 TB: 2 drive types (NVMe, SSD)'
        $lines[1].Result | Should -Be 'OK'
        $first.Drives = @((New-HVPlanDrive -GB 480), (New-HVPlanDrive -GB 480), (New-HVPlanDrive -GB 960))
        $lines = @(Get-PlanDriveLines -Plan @{ First = $first })
        $lines[0].Found | Should -Be 'AZN-X has 2 SSD of 480 GB, 1 SSD of 960 GB, and no hard disk'
        $lines[1].Result | Should -Be 'MISSING'
        $lines[1].Found | Should -Be '1 of the 3 flash drive(s) of AZN-X have 500 GB or more'
        $first.Drives = @(); $first.DrivesWhy = 'Access is denied.'
        $lines = @(Get-PlanDriveLines -Plan @{ First = $first })
        @($lines | ForEach-Object { $_.Result }) | Should -Be @('NOT CHECKED', 'NOT CHECKED')
        $lines[0].Do | Should -Be 'Run task 10.1 again: the drives are read on AZN-X itself, by an administrator of it.'
        $first.DrivesWhy = ''
        (Get-PlanDriveLines -Plan @{ First = $first })[1].Found | Should -Be 'AZN-X named no data drive'
        (Get-PlanDrivesRoom -Drives @()) | Should -BeNullOrEmpty
        # a two-way mirror needs a second drive for every byte: 800 GB and 400 GB mirror 400 GB, and one drive alone mirrors nothing
        (Get-PlanDrivesRoom -Drives @((New-HVPlanDrive -GB 800), (New-HVPlanDrive -GB 400))) | Should -Be 122.5
        (Get-PlanDrivesRoom -Drives @((New-HVPlanDrive -GB 800))) | Should -Be 0
        (Get-PlanDrivesRoom -Drives @(1..4 | ForEach-Object { New-HVPlanDrive })) | Should -Be 2730.2
        $global:HVPlan.Drives['RUN-N1'] = @((New-HVPlanDrive -GB 800), (New-HVPlanDrive -GB 400))
        $global:HVPlan.Vms['vm-b'].UsedGB = $null
        $null = Invoke-HVPlanRun
        $disk = (Get-HVPlanLines)['GB-3']
        $disk.Result | Should -Be 'NOT CHECKED'
        $disk.Found | Should -Match '; 1 VM\(s\) have disks whose size could not be read: vm-b, and are not in the sum$'
        $uneven = 'RUN-N1 gives 122\.5 GB \(its flash drives as a two-way mirror, as far as the other drives can mirror the largest, '
        $disk.Found | Should -Match ($uneven + 'less 250 GB')
    }

    # Given a node that this wizard paused in step 11; When step 10 runs afterwards; Then that node is the node that
    # is freed first without a question, and gate A reads that nothing runs on it; and when that node is down later
    # (it serves the new cluster), it is still that node, and it is not read; So that the plan follows what was
    # done, and asks nothing twice; As measured by the answers that were needed, the lines and the reads.
    It 'S-PLN-8: the node that this wizard paused is the node that is freed first, paused or down' {
        (Invoke-HVEntryRun -Key 11 -Ids @('11.1', '11.2', '11.3', '11.4', '11.5') -Answers @('2', '1', 'RUN-N1', 'y')).Exit | Should -Be 0
        $run = Invoke-HVPlanRun -Answers @('2')
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'OK', 'OK')
        @($global:HVLines | Where-Object { $_ -like 'INFO RUN-N1 is the node that is freed first: this wizard paused it on *' }).Count | Should -Be 1
        (Get-HVPlanLines)['GA-1'].Found | Should -Be 'no VM runs on RUN-N1'
        $global:HVDrain.Nodes['RUN-N1'].State = 'Down'
        $global:HVPlan.Reads.Clear()
        $run = Invoke-HVPlanRun -Answers @('2')
        $run.Rows[1].Result | Should -Be 'OK'
        (Get-HVPlanLines)['GA-1'].Found | Should -Match '^RUN-N1 is down in AZL-RUN \(this wizard paused it on .*\): no VM of the old cluster runs on it$'
        @($global:HVPlan.Reads) | Should -Be @('node RUN-N2')
        (Get-HVPlanLines)['GB-1'].Result | Should -Be 'NOT CHECKED'
        (Get-HVPlanLines)['GB-1'].Found | Should -Match 'RUN-N1 was not read, and task 13\.1 has not asked under which name AZN-01 is reached today$'
    }

    # Given a session that cannot ask; When the tasks run; Then task 10.1 is left out with its reason, and so is
    # every sum, because nothing was read in this run; So that no sum is ever made from an earlier run or from a
    # guess; As measured by the rows and the reads.
    It 'S-PLN-9: without the read of this run no sum is made' {
        Set-HVCanAsk $false
        $run = Invoke-HVPlanRun -Answers @()
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('SKIP', 'SKIP', 'SKIP', 'SKIP')
        $run.Rows[0].Detail | Should -Be 'this session cannot ask: the cluster is chosen at the console of the server'
        $run.Rows[2].Detail | Should -Be 'task 10.1 has not read both sides in this run: every sum is made from what it reads'
        @($global:HVPlan.Reads).Count | Should -Be 0
    }
}
