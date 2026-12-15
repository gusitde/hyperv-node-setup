# Phase 5 (Move VMs), what an earlier run left half done, as the page shows it: each open state of the record (role being removed, role
# removed and the VM still on a node, moving, moved without a care result) leads to a WARN line and to a page that offers only "Finish
# what was left" and the way back; what is settled by itself gets an INFO line and its result in the record (in a session that can ask);
# a VM that Hyper-V is busy with, or that cannot be found, is said and never offered; a session that cannot ask writes nothing and
# ends with 1 when a WARN line was written. Step R.1 itself is in Phase5.FinishStep.Tests.ps1. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:Get-Choices { return @($global:HVConsole | ForEach-Object { if ("$_" -match '^\s+(\d)\) (.+)$') { $Matches[2] } }) }
    function script:Get-Entry { param([string]$Name) return @((Read-HVP5Record).moves | Where-Object { $_.vm -eq $Name })[-1] }
    $script:Back = 'Back to the first page'
    $script:Four = @('Prove the path: make a test VM in the cluster and move it to this server', 'Move VMs from the cluster to this server',
        'Move VMs from this server to the cluster', $script:Back)
    # A VM on this server that is moving to the cluster, put on a node without a role (as a run that ended after the move leaves it).
    function script:Add-NewVm {
        param([string]$Node = 'azl-n2.corp.example', [string]$Result = 'moving')
        $vm = New-HVMoveVm -Name 'APP-NEW01' -Dir 'V:\Hyper-V' -Extra @{ MemGB = 8; DiskGB = 100; UsedGB = 20; Clustered = $false }
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'host' -Vm $vm
        $null = Set-HVMoveLeft -Vm $vm -Way 'to the cluster' -Result $Result -Node $Node
        return $vm
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'A move left half done, the VM on a node without the cluster care: the WARN line and the page' {
    BeforeEach { Initialize-HVP5 }

    It 'an entry <Way> / <Result>: the WARN line, only "Finish what was left" and the way back, nothing is changed' -ForEach @(
        @{ Way = 'to this server'; Result = 'role removed' }, @{ Way = 'to this server'; Result = 'removing role' }
    ) {
        $null = Open-HVP5Left -Way $Way -Result $Result
        $before = Get-HVP5Snapshot
        Invoke-HVP5 -Answers @('2') | Should -Be 2
        $warn = "^WARN APP-WEB01 is on AZL-N1 WITHOUT the cluster's care since its move of 2026-12-08 10:30 \(Running\): the cluster does not restart it " +
            'when its node fails\.$'
        (Get-HVLineMatch $warn).Count | Should -Be 1
        Get-Choices | Should -Be @("Finish what was left: put APP-WEB01 back under the cluster's care", $script:Back)
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Snapshot | Should -Be $before
    }
    It 'an entry to the cluster that is <Result>, the VM on a node without a role: the WARN line and the Finish choice' -ForEach @(
        @{ Result = 'moving' }, @{ Result = 'moved' }
    ) {
        $null = Add-NewVm -Result $Result
        Move-HVP5Vm -Name 'APP-NEW01' -To 'azl-n2.corp.example'
        $null = Invoke-HVP5 -Answers @('2')
        (Get-HVLineMatch "^WARN APP-NEW01 is on AZL-N2 WITHOUT the cluster's care since its move of 2026-12-08 10:30 \(Running\): ").Count |
            Should -Be 1
        Get-Choices | Should -Be @("Finish what was left: put APP-NEW01 back under the cluster's care", $script:Back)
    }
    It 'a VM that is off is offered too, and the line says so' {
        $web = Open-HVP5Left
        $web.State = 'Off'
        $null = Invoke-HVP5 -Answers @('2')
        (Get-HVLineMatch '^WARN APP-WEB01 is on AZL-N1 WITHOUT the cluster''s care since .+ \(Off\): ').Count | Should -Be 1
        (Get-Choices).Count | Should -Be 2
    }
    It 'the other flows cannot be chosen while a VM is left without the cluster care: 3 is no choice, nothing runs' {
        $null = Open-HVP5Left
        Invoke-HVP5 -Answers @('3', '4', '9') | Should -Be 2
        (Get-HVLineMatch '^WARN Choose 1 to 2\.$').Count | Should -Be 3
        (Get-HVConsoleMatch 'Move VMs from').Count | Should -Be 0
        Get-HVP5Changes | Should -Be ''
    }
    It 'two VMs left: one Finish choice for each, in the order of the record, and the way back' {
        $sql = Open-HVP5Left -Name 'APP-SQL01'
        $web = Get-HVP5Vm -Name 'APP-WEB01'
        $null = Remove-HVMoveRole -VMId $web.VMId -Resources $true -Force $true
        $first = Get-Content -LiteralPath (Get-HVMoveRecordPath) -Raw | ConvertFrom-Json
        $second = New-HVMoveEntry -Vm $web -Way 'to this server' -Result 'role removed' -From 'AZL-N1' -To 'HV-NODE-01' -At '2026-12-08 10:45' `
            -Group (New-HVMoveGroupEntry -Name 'APP-WEB01')
        $null = Set-HVMoveProof -Care 'proven' -Moves @($first.moves[0], $second)
        $null = Invoke-HVP5 -Answers @('3')
        Get-Choices | Should -Be @("Finish what was left: put APP-SQL01 back under the cluster's care",
            "Finish what was left: put APP-WEB01 back under the cluster's care", $script:Back)
        (Get-HVLineMatch '^WARN APP-(SQL|WEB)01 is on AZL-N1 WITHOUT').Count | Should -Be 2
    }
}

Describe 'A move left half done, settled by itself' {
    BeforeEach { Initialize-HVP5 }

    It 'the role was not removed yet (removing role, the role is there): INFO line, the entry says so, the page is the usual one' {
        $null = Open-HVP5Left -Result 'removing role' -KeepRole
        Invoke-HVP5 -Answers @('4') | Should -Be 2
        (Get-HVLineMatch '^INFO APP-WEB01 still has its cluster role: the run ended before the role was removed\.$').Count | Should -Be 1
        (Get-HVLineMatch '^WARN APP-WEB01').Count | Should -Be 0
        (Get-Entry 'APP-WEB01').result | Should -Be 'not moved: the run ended before its role was removed'
        Get-Choices | Should -Be $script:Four
        Get-HVP5Changes | Should -Be ''
    }
    It 'the VM arrived here after the run ended: INFO line, the entry becomes moved and keeps the role facts for the way back' {
        $null = Open-HVP5Left
        Move-HVP5Vm -Name 'APP-WEB01' -To 'host'
        Invoke-HVP5 -Answers @('4') | Should -Be 2
        (Get-HVLineMatch '^INFO APP-WEB01 arrived on this server after the run that moved it ended\.$').Count | Should -Be 1
        $entry = Get-Entry 'APP-WEB01'
        $entry.result | Should -Be 'moved'
        $entry.group.name | Should -Be 'APP-WEB01'
        Get-Choices | Should -Be $script:Four
    }
    It 'an entry that moves to the cluster and the VM still here: INFO line, the entry says the run ended before the move' {
        $null = Add-NewVm
        Invoke-HVP5 -Answers @('4') | Should -Be 2
        (Get-HVLineMatch '^INFO APP-NEW01 is still on this server: the run that was to move it ended before the move\.$').Count | Should -Be 1
        (Get-Entry 'APP-NEW01').result | Should -Be 'not moved: the run ended before the move'
        Get-Choices | Should -Be $script:Four
    }
    It 'an entry that moves to the cluster and the VM there with a role: INFO line, the entry becomes role made' {
        $vm = Add-NewVm
        Move-HVP5Vm -Name 'APP-NEW01' -To 'azl-n2.corp.example'
        Add-HVMoveRole -W $global:HVWorld -Vm $vm -Node 'azl-n2.corp.example'
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch "^INFO APP-NEW01 is on AZL-N2 under the cluster's care\.$").Count | Should -Be 1
        (Get-Entry 'APP-NEW01').result | Should -Be 'role made'
        Get-Choices | Should -Be $script:Four
    }
    It 'an entry whose role was made by somebody since: INFO line, the entry becomes role made again, nothing to finish' {
        $null = Open-HVP5Left -KeepRole
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^INFO APP-WEB01 has its cluster role again\.$').Count | Should -Be 1
        (Get-Entry 'APP-WEB01').result | Should -Be 'role made again'
        Get-Choices | Should -Be $script:Four
    }
    It 'a session that cannot ask says the same and writes nothing: the record is as it was, exit 0 (nothing is left without care)' {
        $null = Open-HVP5Left -Result 'removing role' -KeepRole
        $before = Get-HVP5Snapshot
        Set-HVCanAsk $false
        Invoke-HVP5 | Should -Be 0
        (Get-HVLineMatch '^INFO APP-WEB01 still has its cluster role').Count | Should -Be 1
        Get-HVP5Snapshot | Should -Be $before
    }
}

Describe 'A move left half done that cannot be finished: said, never offered' {
    BeforeEach { Initialize-HVP5 }

    It 'Hyper-V reports something for the VM (it is moving): the WARN line says to wait, only the way back is offered' {
        $web = Open-HVP5Left
        $web.Status = 'Migrating'; $web.OperationalStatus = @('MigratingVirtualMachine')
        Invoke-HVP5 -Answers @('1') | Should -Be 2
        (Get-HVLineMatch "^WARN APP-WEB01 is on AZL-N1, and Hyper-V reports 'Migrating' for it: wait, then start phase 5 again\.$").Count | Should -Be 1
        Get-Choices | Should -Be @($script:Back)
        Get-HVP5Changes | Should -Be ''
    }
    It 'the VM is found neither here nor on a usable node: the WARN line, no Finish choice' {
        $vm = New-HVMoveVm -Name 'APP-GONE01' -Dir 'V:\Hyper-V' -Extra @{ MemGB = 8; DiskGB = 100; UsedGB = 20; Clustered = $false }
        $null = Set-HVMoveLeft -Vm $vm -Result 'role removed' -Node 'azl-n1.corp.example'
        $null = Invoke-HVP5 -Answers @('4')
        $want = '^WARN APP-GONE01 was found neither here nor on a usable node; not asked: none\. ' +
            'Find APP-GONE01; when it is on a node of AZL-OLD, choose phase 5 again\.$'
        (Get-HVLineMatch $want).Count | Should -Be 1
        (Get-Choices | Where-Object { $_ -like 'Finish*' }).Count | Should -Be 0
    }
    It 'the VM was on a node that phase 5 cannot use now: the WARN line names the node that was not asked and why' {
        $null = Open-HVP5Left
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N1' -Kind 'Down'
        $null = Invoke-HVP5 -Answers @('4')
        $want = '^WARN APP-WEB01 was found neither here nor on a usable node; not asked: AZL-N1 \(the cluster shows it as Down\)\. ' +
            'Find APP-WEB01; when it is on a node of AZL-OLD, choose phase 5 again\.$'
        (Get-HVLineMatch $want).Count | Should -Be 1
        (Get-Choices | Where-Object { $_ -like 'Finish*' }).Count | Should -Be 0
    }
    It 'a node that could not be asked: the WARN line names it, no Finish choice' {
        $null = Open-HVP5Left
        $global:HVWorld.VmRowsFail = @('azl-n1.corp.example')
        $null = Invoke-HVP5 -Answers @('4')
        $want = '^WARN APP-WEB01 was left half done, and AZL-N1 could not be asked where it is now\. ' +
            'Choose phase 5 again once AZL-N1 can be asked\.$'
        (Get-HVLineMatch $want).Count | Should -Be 1
        (Get-Choices | Where-Object { $_ -like 'Finish*' }).Count | Should -Be 0
    }
    # Only a VM that is found on a node without the cluster's care locks the page to "Finish what was left"
    # and the way back. An open entry whose VM is found nowhere, or cannot be read, gets its WARN line at every start and does not lock
    # the page: a lock that nothing can lift would close phase 5 for good.
    It 'a VM that is left half done and cannot be found: its WARN line is said at every start, the page is not locked' {
        $vm = New-HVMoveVm -Name 'APP-GONE01' -Dir 'V:\Hyper-V' -Extra @{ MemGB = 8; DiskGB = 100; UsedGB = 20; Clustered = $false }
        $null = Set-HVMoveLeft -Vm $vm -Result 'role removed' -Node 'azl-n1.corp.example'
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^WARN APP-GONE01 was found neither here nor on a usable node').Count | Should -Be 1
        Get-Choices | Should -Be $script:Four
        Clear-HVRun
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^WARN APP-GONE01 was found neither here nor on a usable node').Count | Should -Be 1
        Get-Choices | Should -Be $script:Four
    }
    It 'a VM that is left half done and could not be asked about: the page is not locked either' {
        $null = Open-HVP5Left
        $global:HVWorld.VmRowsFail = @('azl-n1.corp.example')
        $null = Invoke-HVP5 -Answers @('4')
        Get-Choices | Should -Be $script:Four
    }
    It 'the WARN line of a VM that is found nowhere says what to do: find it, and choose phase 5 again' {
        $vm = New-HVMoveVm -Name 'APP-GONE01' -Dir 'V:\Hyper-V' -Extra @{ MemGB = 8; DiskGB = 100; UsedGB = 20; Clustered = $false }
        $null = Set-HVMoveLeft -Vm $vm -Result 'role removed' -Node 'azl-n1.corp.example'
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^WARN APP-GONE01 .* Find APP-GONE01; when it is on a node of AZL-OLD, choose phase 5 again\.$').Count | Should -Be 1
    }
}

Describe 'What is not left half done' {
    BeforeEach { Initialize-HVP5 }

    It 'the trip of the test VM is not counted here (flow T handles it): no line, the usual page' {
        $vm = Get-HVP5Vm -Name 'VM01'
        $entry = New-HVMoveEntry -Vm $vm -Way 'test to the cluster' -Result 'moving' -From 'HV-NODE-01' -To 'AZL-N1'
        $null = Set-HVMoveProof -Care 'proven' -Moves @($entry)
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^WARN ').Count | Should -Be 1
        (Get-HVLineMatch '^(INFO|WARN) (APP-|VM01 )').Count | Should -Be 0
        Get-Choices | Should -Be $script:Four
    }
    It 'only the latest entry of a VM counts: an old open entry followed by a finished one is not left half done' {
        $web = Open-HVP5Left
        $old = (Get-Content -LiteralPath (Get-HVMoveRecordPath) -Raw | ConvertFrom-Json).moves[0]
        $new = New-HVMoveEntry -Vm $web -Way 'to this server' -Result 'role made again' -From 'AZL-N1' -To 'HV-NODE-01' -At '2026-12-08 11:00'
        $null = Set-HVMoveProof -Care 'proven' -Moves @($old, $new)
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^WARN APP-WEB01').Count | Should -Be 0
        Get-Choices | Should -Be $script:Four
    }
    It 'a finished entry (<Result>) is not left half done' -ForEach @(
        @{ Result = 'moved' }, @{ Result = 'role made' }, @{ Result = 'role made again' }, @{ Result = 'not moved: it was refused' }
    ) {
        $web = Get-HVP5Vm -Name 'APP-WEB01'
        $entry = New-HVMoveEntry -Vm $web -Way 'to this server' -Result $Result -From 'AZL-N1' -To 'HV-NODE-01'
        $null = Set-HVMoveProof -Care 'proven' -Moves @($entry)
        $null = Invoke-HVP5 -Answers @('4')
        (Get-HVLineMatch '^WARN APP-WEB01').Count | Should -Be 0
        Get-Choices | Should -Be $script:Four
    }
}

Describe 'A session that cannot ask, with something left without the cluster care' {
    BeforeEach { Initialize-HVP5; Set-HVCanAsk $false }

    It 'the WARN line, the INFO line that nothing is moved, exit 1, no question, no changing command, the record is as it was' {
        $null = Open-HVP5Left
        $before = Get-HVP5Snapshot
        Invoke-HVP5 | Should -Be 1
        (Get-HVLineMatch '^WARN APP-WEB01 is on AZL-N1 WITHOUT the cluster''s care').Count | Should -Be 1
        (Get-HVLineMatch '^INFO This session cannot ask: nothing is moved\.').Count | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Get-HVP5Changes | Should -Be ''
        Get-HVP5Snapshot | Should -Be $before
    }
    It 'a VM that arrived here (INFO only): exit 0 and the entry is not settled in the record' {
        $null = Open-HVP5Left
        Move-HVP5Vm -Name 'APP-WEB01' -To 'host'
        $before = Get-HVP5Snapshot
        Invoke-HVP5 | Should -Be 0
        (Get-HVLineMatch '^INFO APP-WEB01 arrived on this server').Count | Should -Be 1
        Get-HVP5Snapshot | Should -Be $before
    }
    It 'a VM that Hyper-V is busy with: the WARN line and exit 1' {
        $web = Open-HVP5Left
        $web.Status = 'Migrating'; $web.OperationalStatus = @('MigratingVirtualMachine')
        Invoke-HVP5 | Should -Be 1
    }
}
