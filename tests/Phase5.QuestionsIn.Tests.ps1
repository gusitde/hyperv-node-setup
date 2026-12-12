# Phase 5 (Move VMs), the order of the questions of flow I "from the cluster to this server" as the design fixes it: the marking, the live
# question (once, when a marked VM runs), then for each VM in the order of the list the confirmation "not made in Azure" (only with the sign
# of Azure Local's cloud layer), the questions of I.2 and I.4 and R.1 when its move did not happen after its role was removed; and what
# each no does. Every answer is scripted. Counted: Move-VM, Remove-ClusterGroup, Add-ClusterVirtualMachineRole with their values; read
# back: where each VM is on both sides, its role, the record. APP-SQL01 (running) and APP-WEB01 (running) are on AZL-N1, APP-DB02
# (off) on AZL-N2; the list is in this order. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Page = 'What would you like to do?'
    $script:Live = 'Move running VMs although Microsoft does not support it?'
    $script:OutSql = "Take APP-SQL01 out of the cluster's care?"
    $script:MoveSql = 'Move APP-SQL01 now?'
    $script:BackSql = "Put APP-SQL01 back under the cluster's care?"
    $script:OutDb = "Take APP-DB02 out of the cluster's care?"
    $script:MoveDb = 'Move APP-DB02 now?'
    $script:SqlAndDb = @('1', '3', 'Enter')
}
AfterAll { Restore-HVEnvironment }

Describe 'Flow I: the order of the questions' {
    BeforeEach { Initialize-HVP5 -Proof 'proven' }

    It 'two VMs marked, every answer yes: page, marking, live, then I.2 and I.4 of each VM in the order of the list' {
        Invoke-HVP5 -Answers @('2', 'y', 'y', 'y', 'y', 'y') -Keys $script:SqlAndDb | Should -Be 0
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:Live, $script:OutSql, $script:MoveSql, $script:OutDb, $script:MoveDb)
        $global:HVAnswers.Count | Should -Be 0
        Get-HVP5Changes | Should -Be 'Move-VM=2 Remove-ClusterGroup=2'
        $cut = @(Get-HVMoveCalls -Name 'Remove-ClusterGroup')
        $cut[0].Args.VMId | Should -Be "$((Get-HVP5Vm 'APP-SQL01').VMId)"
        $cut[0].Args.Cluster | Should -Be 'azl-old.corp.example'
        $cut[0].Args.RemoveResources | Should -BeTrue
        $cut[0].Args.Force | Should -BeTrue
        $cut[1].Args.VMId | Should -Be "$((Get-HVP5Vm 'APP-DB02').VMId)"
        $moves = @(Get-HVMoveCalls -Name 'Move-VM')
        $moves[0].Args.DestinationStoragePath | Should -Be 'V:\Hyper-V\APP-SQL01'
        $moves[1].Args.DestinationStoragePath | Should -Be 'V:\Hyper-V\APP-DB02'
        $moves[0].Args.DestinationHost | Should -Be 'hv-node-01.corp.example'
    }
    It 'afterwards the two VMs are on this server without a role, the third stays on its node under the cluster care, and the record says so' {
        $null = Invoke-HVP5 -Answers @('2', 'y', 'y', 'y', 'y', 'y') -Keys $script:SqlAndDb
        Get-HVP5Where -Name 'APP-SQL01' | Should -Be 'host'
        Get-HVP5Where -Name 'APP-DB02' | Should -Be 'host'
        Get-HVP5Where -Name 'APP-WEB01' | Should -Be 'AZL-N1'
        (Get-HVP5Vm 'APP-SQL01').State | Should -Be 'Running'
        (Get-HVP5Vm 'APP-DB02').State | Should -Be 'Off'
        Get-HVP5Role -Name 'APP-SQL01' | Should -BeNullOrEmpty
        Get-HVP5Role -Name 'APP-DB02' | Should -BeNullOrEmpty
        (Get-HVP5Role -Name 'APP-WEB01').State | Should -Be 'Online'
        @((Read-HVP5Record).moves | ForEach-Object { "$($_.vm):$($_.way):$($_.result)" }) |
            Should -Be @('APP-SQL01:to this server:moved', 'APP-DB02:to this server:moved')
        (Get-HVP5Entry 'APP-SQL01').live | Should -Not -BeNullOrEmpty
        (Get-HVP5Entry 'APP-DB02').live | Should -Be ''
        (Get-HVConsoleMatch '^  INFO  APP-SQL01 \(now on this server, moved in \d\d:\d\d\): moved$').Count | Should -Be 1
    }
    It 'two running VMs marked: the live question is asked once, with the two sentences of Microsoft and what a no does' {
        $null = Invoke-HVP5 -Answers @('2', 'y', 'y', 'y', 'y', 'y', 'y') -Keys @('1', '2', 'Enter')
        @(Get-HVP5Questions | Where-Object { $_ -eq $script:Live }).Count | Should -Be 1
        (Get-HVConsoleMatch '^\s+Microsoft does not support live migration between Windows Server and Azure Local, in either direction\.$').Count |
            Should -Be 1
        $second = '^\s+Onto Azure Local it supports the move of a VM that is shut down; away from Azure Local it names no supported way at all\.$'
        (Get-HVConsoleMatch $second).Count | Should -Be 1
        (Get-HVConsoleMatch '^\s+A no leaves every running VM of this run where it is; a VM that is off is moved as it is\.$').Count | Should -Be 1
        Get-HVP5Changes | Should -Be 'Move-VM=2 Remove-ClusterGroup=2'
        (Get-HVP5Entry 'APP-WEB01').live | Should -Be (Get-HVP5Entry 'APP-SQL01').live
    }
    It 'only a VM that is off is marked: no live question' {
        Invoke-HVP5 -Answers @('2', 'y', 'y') -Keys @('3', 'Enter') | Should -Be 0
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:OutDb, $script:MoveDb)
        Get-HVP5Changes | Should -Be 'Move-VM=1 Remove-ClusterGroup=1'
        (Get-HVP5Entry 'APP-DB02').live | Should -Be ''
    }
    It 'with the sign of the cloud layer each VM is confirmed on its own, after the live question and before its own I.2' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Wssd = $true
        Invoke-HVP5 -Answers @('2', 'y', 'yes', 'y', 'y', 'yes', 'y', 'y') -Keys $script:SqlAndDb | Should -Be 0
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:Live, 'APP-SQL01 was NOT made in Azure: move it?', $script:OutSql,
            $script:MoveSql, 'APP-DB02 was NOT made in Azure: move it?', $script:OutDb, $script:MoveDb)
        $global:HVAnswers.Count | Should -Be 0
        (Get-HVLineMatch '^INFO Each VM you mark is confirmed on its own: this server cannot see which VMs were made in Azure\.$').Count | Should -Be 1
        Get-HVP5Changes | Should -Be 'Move-VM=2 Remove-ClusterGroup=2'
    }
    It 'without the sign there is no confirmation and no INFO line about it' {
        $null = Invoke-HVP5 -Answers @('2', 'y', 'y', 'y', 'y', 'y') -Keys $script:SqlAndDb
        (Get-HVP5Questions | Where-Object { $_ -like '*NOT made in Azure*' }).Count | Should -Be 0
        (Get-HVLineMatch '^INFO Each VM you mark is confirmed').Count | Should -Be 0
    }
}

Describe 'Flow I: each no' {
    BeforeEach { Initialize-HVP5 -Proof 'proven' }

    It 'the live question: the running VM is not moved and says so, the VM that is off is moved, exit 2' {
        Invoke-HVP5 -Answers @('2', 'n', 'y', 'y') -Keys $script:SqlAndDb | Should -Be 2
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:Live, $script:OutDb, $script:MoveDb)
        Get-HVP5Changes | Should -Be 'Move-VM=1 Remove-ClusterGroup=1'
        Get-HVP5Where -Name 'APP-SQL01' | Should -Be 'AZL-N1'
        (Get-HVP5Role -Name 'APP-SQL01').State | Should -Be 'Online'
        Get-HVP5Where -Name 'APP-DB02' | Should -Be 'host'
        (Get-HVConsoleMatch '^  INFO  APP-SQL01 \(now on [^)]*\): not moved: live moves declined').Count | Should -Be 1
        @((Read-HVP5Record).moves | ForEach-Object { $_.vm }) | Should -Be @('APP-DB02')
    }
    It 'step I.2 for the first VM: it stays where it is with its role, the list goes on with the second, exit 2' {
        Invoke-HVP5 -Answers @('2', 'y', 'n', 'y', 'y') -Keys $script:SqlAndDb | Should -Be 2
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:Live, $script:OutSql, $script:OutDb, $script:MoveDb)
        Get-HVP5Changes | Should -Be 'Move-VM=1 Remove-ClusterGroup=1'
        Get-HVP5Where -Name 'APP-SQL01' | Should -Be 'AZL-N1'
        (Get-HVP5Role -Name 'APP-SQL01').State | Should -Be 'Online'
        Get-HVP5Where -Name 'APP-DB02' | Should -Be 'host'
        (Get-HVP5Entry 'APP-SQL01') | Should -BeNullOrEmpty
        (Get-HVConsoleMatch '^  INFO  APP-SQL01 \(now on [^)]*\): stopped by you').Count | Should -Be 1
    }
    It 'step I.4 after I.2, then R.1 yes: the role is made again with its name, the list goes on, exit 2' {
        Invoke-HVP5 -Answers @('2', 'y', 'y', 'n', 'y', 'y', 'y') -Keys $script:SqlAndDb | Should -Be 2
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:Live, $script:OutSql, $script:MoveSql, $script:BackSql, $script:OutDb, $script:MoveDb)
        $global:HVAnswers.Count | Should -Be 0
        Get-HVP5Changes | Should -Be 'Move-VM=1 Remove-ClusterGroup=2 Add-ClusterVirtualMachineRole=1'
        $add = (Get-HVMoveCalls -Name 'Add-ClusterVirtualMachineRole')[0].Args
        $add.VMId | Should -Be "$((Get-HVP5Vm 'APP-SQL01').VMId)"
        $add.Name | Should -Be 'APP-SQL01'
        Get-HVP5Where -Name 'APP-SQL01' | Should -Be 'AZL-N1'
        (Get-HVP5Role -Name 'APP-SQL01').State | Should -Be 'Online'
        Get-HVP5Where -Name 'APP-DB02' | Should -Be 'host'
        (Get-HVP5Entry 'APP-SQL01').result | Should -Be 'role made again'
        (Get-HVP5Entry 'APP-DB02').result | Should -Be 'moved'
    }
    It 'step I.4 after I.2, then R.1 no: the VM is left without the cluster care and said so, the list ends, exit 1' {
        Invoke-HVP5 -Answers @('2', 'y', 'y', 'n', 'n') -Keys $script:SqlAndDb | Should -Be 1
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:Live, $script:OutSql, $script:MoveSql, $script:BackSql)
        Get-HVP5Changes | Should -Be 'Remove-ClusterGroup=1'
        $warn = "^WARN APP-SQL01 is on AZL-N1 WITHOUT the cluster's care: the cluster does not restart it when its node fails, and an update run does " +
            'not take it along$'
        (Get-HVLineMatch $warn).Count | Should -Be 1
        Get-HVP5Where -Name 'APP-SQL01' | Should -Be 'AZL-N1'
        Get-HVP5Role -Name 'APP-SQL01' | Should -BeNullOrEmpty
        Get-HVP5Where -Name 'APP-DB02' | Should -Be 'AZL-N2'
        (Get-HVP5Role -Name 'APP-DB02').State | Should -Be 'Offline'
        $entry = Get-HVP5Entry 'APP-SQL01'
        $entry.result | Should -Be 'role removed'
        $entry.note | Should -Match '^R\.1 was not done: '
        (Get-HVConsoleMatch "^  INFO  APP-SQL01 \(now on [^)]*\): .*left on AZL-N1 without the cluster's care").Count | Should -Be 1
        (Get-HVConsoleMatch "^  INFO  APP-DB02 \(now on [^)]*\): not started: APP-SQL01 was left without the cluster's care").Count | Should -Be 1
        (Get-HVP5Entry 'APP-DB02') | Should -BeNullOrEmpty
    }
}

Describe 'Flow I: the confirmation of a VM that may have been made in Azure' {
    BeforeEach { Initialize-HVP5 -Proof 'proven'; $global:HVWorld.Nodes['azl-n1.corp.example'].Wssd = $true }

    It 'the answer "<Typed>" is no yes: the VM is not moved ("not confirmed"), the list goes on, exit 2' -ForEach @(
        @{ Typed = 'no' }, @{ Typed = 'y' }, @{ Typed = 'maybe' }, @{ Typed = '' }
    ) {
        Invoke-HVP5 -Answers @('2', 'y', $Typed, 'yes', 'y', 'y') -Keys $script:SqlAndDb | Should -Be 2
        Get-HVP5Questions | Should -Be @($script:Page, 'MARK', $script:Live, 'APP-SQL01 was NOT made in Azure: move it?',
            'APP-DB02 was NOT made in Azure: move it?', $script:OutDb, $script:MoveDb)
        Get-HVP5Changes | Should -Be 'Move-VM=1 Remove-ClusterGroup=1'
        Get-HVP5Where -Name 'APP-SQL01' | Should -Be 'AZL-N1'
        (Get-HVP5Role -Name 'APP-SQL01').State | Should -Be 'Online'
        Get-HVP5Where -Name 'APP-DB02' | Should -Be 'host'
        (Get-HVConsoleMatch '^  INFO  APP-SQL01 \(now on [^)]*\): not moved: not confirmed').Count | Should -Be 1
        (Get-HVP5Entry 'APP-SQL01') | Should -BeNullOrEmpty
    }
    It 'the word yes in any case is the confirmation: <Typed>' -ForEach @(@{ Typed = 'YES' }, @{ Typed = 'Yes' }) {
        Invoke-HVP5 -Answers @('2', 'y', $Typed, 'y', 'y') -Keys @('1', 'Enter') | Should -Be 0
        Get-HVP5Changes | Should -Be 'Move-VM=1 Remove-ClusterGroup=1'
        Get-HVP5Where -Name 'APP-SQL01' | Should -Be 'host'
    }
}
