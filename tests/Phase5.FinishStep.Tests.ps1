# Phase 5 (Move VMs), flow F "Finish what was left": step R.1 puts the VM of an open entry back under the cluster's care on the node
# where it is found. Yes makes the role (named as before) and the entry says role made again (way to this server) or role made (way to the
# cluster); a no, a failure, a step left out because the node is not Up, and a VM that stopped each leave the entry as it was with a note.
# Counted: Add-ClusterVirtualMachineRole and every other changing command, with the values; read back: where each VM is, its role, and the
# record file. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:Get-Entry { param([string]$Name) return @((Read-HVP5Record).moves | Where-Object { $_.vm -eq $Name })[-1] }
    $script:Ask = "Put APP-WEB01 back under the cluster's care?"
}
AfterAll { Restore-HVEnvironment }

Describe 'Step R.1 for a VM whose role was removed' {
    BeforeEach {
        Initialize-HVP5
        $script:Web = Open-HVP5Left
        $script:Id = "$($script:Web.VMId)"
        $script:Before = Get-HVP5Places
    }

    It 'yes: one Add-ClusterVirtualMachineRole with the cluster, the id and the old name; the role is Online; no VM moved; the exit is 0' {
        Invoke-HVP5 -Answers @('1', 'y') | Should -Be 0
        Get-HVP5Changes | Should -Be 'Add-ClusterVirtualMachineRole=1'
        $call = (Get-HVMoveCalls -Name 'Add-ClusterVirtualMachineRole')[0].Args
        $call.Cluster | Should -Be 'azl-old.corp.example'
        $call.VMId | Should -Be $script:Id
        $call.Name | Should -Be 'APP-WEB01'
        $role = Get-HVP5Role -Name 'APP-WEB01'
        $role.State | Should -Be 'Online'
        $role.Owner | Should -Be 'AZL-N1'
        Get-HVP5Where -Name 'APP-WEB01' | Should -Be 'AZL-N1'
        Get-HVP5Places | Should -Be $script:Before
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'yes: only the one question is asked after the choice, and the page is not asked again' {
        $null = Invoke-HVP5 -Answers @('1', 'y')
        Get-HVP5Questions | Should -Be @('What would you like to do?', $script:Ask)
        (Get-HVConsoleMatch '^-- Finish what was left: APP-WEB01|^  Finish what was left: APP-WEB01$').Count | Should -BeGreaterThan 0
        (Get-HVConsoleMatch '^\s+OK\s+checked: the cluster cares for APP-WEB01 now: its role ''APP-WEB01'' is Online, the VM is Running$').Count |
            Should -Be 1
        (Get-HVConsoleMatch '^  R\.1 +Put APP-WEB01 back under the cluster''s care +OK +\d\d:\d\d').Count | Should -Be 1
    }
    It 'yes: the entry says role made again and keeps the facts of the role; the proof and the other VMs are untouched' {
        $null = Invoke-HVP5 -Answers @('1', 'y')
        $entry = Get-Entry 'APP-WEB01'
        $entry.result | Should -Be 'role made again'
        $entry.group.name | Should -Be 'APP-WEB01'
        (Read-HVP5Record).proof.care | Should -Be 'proven'
        @((Read-HVP5Record).moves).Count | Should -Be 1
        (Get-HVP5Role -Name 'APP-SQL01').State | Should -Be 'Online'
    }
    It 'the step shows what it does, why and the exact command before it asks' {
        $null = Invoke-HVP5 -Answers @('1', 'n')
        (Get-HVConsoleMatch "^\s+STEP 1/1\s+R\.1\s+Put APP-WEB01 back under the cluster's care\s+\[CHANGES THE CLUSTER\]$").Count | Should -Be 1
        (Get-HVConsoleMatch ("What: puts APP-WEB01 under the care of the cluster AZL-OLD again: the cluster makes a role for it, named " +
            "'APP-WEB01' as before\.$")).Count | Should -Be 1
        $notSet = '^\s+The wizard does not set again: failover threshold and period 1 in 6 hours\. The cluster''s administrator sets '
        (Get-HVConsoleMatch $notSet).Count | Should -Be 1 -Because 'of three nodes a new role gets 2 in 6 hours; Medium, no owners and Prevent are not named'
        (Get-HVConsoleMatch ("Why:\s+its move did not happen, and a VM on a node that the cluster does not care for stops with its node\.$")).Count |
            Should -Be 1
        $cmd = "^\s+Command: Add-ClusterVirtualMachineRole -Cluster 'azl-old\.corp\.example' -VMId '$($script:Id)' -Name 'APP-WEB01'$"
        (Get-HVConsoleMatch $cmd).Count | Should -Be 1
    }
    It 'no: nothing is changed, exit 2, the entry stays open with a note, and the next run offers it again' {
        Invoke-HVP5 -Answers @('1', 'n') | Should -Be 2
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Role -Name 'APP-WEB01' | Should -BeNullOrEmpty
        Get-HVP5Places | Should -Be $script:Before
        $entry = Get-Entry 'APP-WEB01'
        $entry.result | Should -Be 'role removed'
        $entry.note | Should -Match '^R\.1 was not done: '
        (Get-HVConsoleMatch '^  R\.1 +.+ +STOP +').Count | Should -Be 1
        Clear-HVRun
        $null = Invoke-HVP5 -Answers @('2')
        (Get-HVLineMatch '^WARN APP-WEB01 is on AZL-N1 WITHOUT the cluster''s care').Count | Should -Be 1
    }
    It 'the cluster refuses: the FAIL line holds the error, exit 3, no role, the entry stays open with the error as its note' {
        $global:HVWorld.ClusterAddFails = 'The cluster service is not running.'
        Invoke-HVP5 -Answers @('1', 'y') | Should -Be 3
        $want = "^FAIL Step R\.1 Put APP-WEB01 back under the cluster's care failed: The cluster service is not running\.$"
        (Get-HVLineMatch $want).Count | Should -Be 1
        Get-HVP5Changes | Should -Be 'Add-ClusterVirtualMachineRole=1'
        Get-HVP5Role -Name 'APP-WEB01' | Should -BeNullOrEmpty
        $entry = Get-Entry 'APP-WEB01'
        $entry.result | Should -Be 'role removed'
        $entry.note | Should -Be 'R.1 was not done: The cluster service is not running.'
    }
    It 'the role is made and the VM is Off afterwards: the check fails with the command that starts it, exit 3; the next run settles the entry' {
        $global:HVWorld.RoleAddStops = $true
        Invoke-HVP5 -Answers @('1', 'y') | Should -Be 3
        $fail = "^FAIL Step R\.1 Put APP-WEB01 back under the cluster's care failed: the step ran, but its result is not there: APP-WEB01 is Off now: " +
            "Start-ClusterGroup -Cluster 'azl-old\.corp\.example' -Name 'APP-WEB01' starts it \(the wizard does not run it\)$"
        (Get-HVLineMatch $fail).Count | Should -Be 1
        Get-HVP5Changes | Should -Be 'Add-ClusterVirtualMachineRole=1'
        Get-HVP5Role -Name 'APP-WEB01' | Should -Not -BeNullOrEmpty
        Clear-HVRun
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^INFO APP-WEB01 has its cluster role again\.$').Count | Should -Be 1
        (Get-Entry 'APP-WEB01').result | Should -Be 'role made again'
    }
    It 'the node is <State> now: the step is left out with the reason, exit 1, nothing is counted, the entry gets a note' -ForEach @(
        @{ State = 'Paused'; Node = @{ State = 'Paused' }; Said = 'AZL-N1 is Paused now' }
        @{ State = 'draining'; Node = @{ State = 'Up'; Drain = 'InProgress' }; Said = 'AZL-N1 is being drained now' }
    ) {
        $global:HVWorld.NodeNow = @{ 'AZL-N1' = $Node }
        Invoke-HVP5 -Answers @('1') | Should -Be 1
        (Get-HVLineMatch ("^INFO R\.1 Put APP-WEB01 back under the cluster's care: not done, $Said\. Nothing was changed by this step\.$")).Count |
            Should -Be 1
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Questions | Should -Be @('What would you like to do?')
        (Get-Entry 'APP-WEB01').note | Should -Be "R.1 was not done: $Said"
        Get-HVP5Role -Name 'APP-WEB01' | Should -BeNullOrEmpty
    }
    It 'a VM that is off is put under the cluster care too: exit 0, it stays off' {
        $script:Web.State = 'Off'
        Invoke-HVP5 -Answers @('1', 'y') | Should -Be 0
        Get-HVP5Changes | Should -Be 'Add-ClusterVirtualMachineRole=1'
        Get-HVP5Role -Name 'APP-WEB01' | Should -Not -BeNullOrEmpty
        $script:Web.State | Should -Be 'Off'
        (Get-Entry 'APP-WEB01').result | Should -Be 'role made again'
    }
}

Describe 'Step R.1 with the role facts of the record' {
    BeforeEach { Initialize-HVP5 }

    It 'the facts that the wizard does not set again are named in the step, the old name goes to the command' {
        $group = New-HVMoveGroupEntry -Name 'WEB role' -Priority 3000 -Preferred @('AZL-N2') -AntiAffinity @('SQL') -Threshold '3' -Period '12' `
            -Failback 'Allow'
        $null = Open-HVP5Left -Group $group
        $null = Invoke-HVP5 -Answers @('1', 'y')
        $set = "The wizard does not set again: priority High \(3000\), preferred owners AZL-N2, anti-affinity classes SQL, failover threshold and " +
            "period 3 in 12 hours, failback Allow\. The cluster's administrator sets them in Failover Cluster Manager\.$"
        (Get-HVConsoleMatch $set).Count | Should -Be 1
        (Get-HVMoveCalls -Name 'Add-ClusterVirtualMachineRole')[0].Args.Name | Should -Be 'WEB role'
        (Get-HVConsoleMatch "-Name 'WEB role'$").Count | Should -Be 1
    }
    It 'a role name from the record is only the value of -Name: a hostile name is quoted in the shown command and arrives unchanged' {
        $hostile = "x'; Remove-Item C:\ -Recurse #"
        $null = Open-HVP5Left -Group (New-HVMoveGroupEntry -Name $hostile)
        Invoke-HVP5 -Answers @('1', 'y') | Should -Be 0
        (Get-HVMoveCalls -Name 'Add-ClusterVirtualMachineRole')[0].Args.Name | Should -Be $hostile
        Get-HVP5Changes | Should -Be 'Add-ClusterVirtualMachineRole=1'
        (Get-HVConsoleMatch "^\s+Command: Add-ClusterVirtualMachineRole .* -Name 'x''; Remove-Item C:\\ -Recurse #'$").Count | Should -Be 1
    }
    It 'a VM that went to the cluster (moved, no care result): the role is made without a name and the entry says role made' {
        $vm = New-HVMoveVm -Name 'APP-NEW01' -Dir 'V:\Hyper-V' -Extra @{ MemGB = 8; DiskGB = 100; UsedGB = 20; Clustered = $false }
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'host' -Vm $vm
        $null = Set-HVMoveLeft -Vm $vm -Way 'to the cluster' -Result 'moved' -Node 'azl-n2.corp.example'
        Move-HVP5Vm -Name 'APP-NEW01' -To 'azl-n2.corp.example'
        Invoke-HVP5 -Answers @('1', 'y') | Should -Be 0
        Get-HVP5Changes | Should -Be 'Add-ClusterVirtualMachineRole=1'
        $call = (Get-HVMoveCalls -Name 'Add-ClusterVirtualMachineRole')[0].Args
        $call.Name | Should -Be ''
        $call.VMId | Should -Be "$($vm.VMId)"
        (Get-HVConsoleMatch '^\s+Command: Add-ClusterVirtualMachineRole -Cluster ''azl-old\.corp\.example'' -VMId ''[0-9a-f-]+''$').Count | Should -Be 1
        (Read-HVP5Record).moves[0].result | Should -Be 'role made'
        Get-HVP5Where -Name 'APP-NEW01' | Should -Be 'AZL-N2'
        (Get-HVP5Role -Name 'APP-NEW01').Owner | Should -Be 'AZL-N2'
    }
    It 'two VMs are left: the second Finish choice acts on the second VM only, the first stays open' {
        $null = Open-HVP5Left -Name 'APP-SQL01'
        $web = Get-HVP5Vm -Name 'APP-WEB01'
        $null = Remove-HVMoveRole -VMId $web.VMId -Resources $true -Force $true
        $first = (Get-Content -LiteralPath (Get-HVMoveRecordPath) -Raw | ConvertFrom-Json).moves[0]
        $group = New-HVMoveGroupEntry -Name 'APP-WEB01'
        $second = New-HVMoveEntry -Vm $web -Way 'to this server' -Result 'role removed' -From 'AZL-N1' -To 'HV-NODE-01' -At '2026-12-08 10:45' -Group $group
        $null = Set-HVMoveProof -Care 'proven' -Moves @($first, $second)
        Invoke-HVP5 -Answers @('2', 'y') | Should -Be 0
        Get-HVP5Changes | Should -Be 'Add-ClusterVirtualMachineRole=1'
        (Get-HVMoveCalls -Name 'Add-ClusterVirtualMachineRole')[0].Args.VMId | Should -Be "$($web.VMId)"
        (Get-Entry 'APP-WEB01').result | Should -Be 'role made again'
        (Get-Entry 'APP-SQL01').result | Should -Be 'role removed'
        Get-HVP5Role -Name 'APP-SQL01' | Should -BeNullOrEmpty
    }
}
