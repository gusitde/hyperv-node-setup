# Phase 5: the end table of a flow (every marked VM: result, time, where it is now) and the exit code of the flow over its VMs, for both
# flows. The rule of the design: 3 when a step failed for any VM; else 1 when a VM was not moved because something stopped it, or is left
# on a node without the cluster's care; else 2 when the operator said no to a VM; else 0. The list ends at a VM that failed or is left
# without the cluster's care; a plain no and a blocker do not end it. Every test says which changing commands ran and where the VMs are.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

# One row of the end table by VM name.
function global:Get-HVTableRow {
    param([string]$Name)
    return @(Get-HVOutEndRows | Where-Object { $_.VM -eq $Name })[0]
}

Describe 'the end table of flow O' {
    BeforeEach {
        Initialize-HVOut
        $null = Add-HVOutVm -Name 'APP-THIRD' -State 'Off'
        $script:N1 = 'azl-n1.corp.example'
    }
    It 'has a row for each marked VM in the order of the list, with VM, Result, Time and Now on; exit 0 when all moved' {
        $code = Invoke-HVOutRun -Keys @('1', '2', 'Enter') -Answers @('1', '1', 'y', 'y', 'y', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSeen '^==== THE VMS OF THIS RUN =+$' | Should -Be 1
        $rows = Get-HVOutEndRows
        @($rows | ForEach-Object { $_.VM }) | Should -Be @('APP-NEW01', 'APP-OFF01')
        @($rows[0].PSObject.Properties.Name) | Should -Be @('VM', 'Result', 'Time', 'Took', 'Now on')
        @($rows | ForEach-Object { $_.Result }) | Should -Be @('moved', 'moved')
        @($rows | ForEach-Object { $_.'Now on' }) | Should -Be @('AZL-N1', 'AZL-N1')
        $rows[0].Time | Should -Match '^\d\d:\d\d$'
        Assert-HVOutChanges @{ 'Move-VM' = 2; 'Add-ClusterVirtualMachineRole' = 2 }
        Assert-HVOutWhere @{ 'APP-NEW01' = $script:N1; 'APP-OFF01' = $script:N1; 'APP-THIRD' = 'host' }
    }
    It 'exit 2 when the operator said no to a VM: the row says stopped by you, and the list goes on with the next VM' {
        $code = Invoke-HVOutRun -Keys @('1', '2', 'Enter') -Answers @('1', '1', 'y', 'n', 'y', 'y')
        $code | Should -Be 2
        (Get-HVTableRow 'APP-NEW01').Result | Should -Be 'stopped by you'
        (Get-HVTableRow 'APP-NEW01').'Now on' | Should -Be 'this server'
        (Get-HVTableRow 'APP-OFF01').Result | Should -Be 'moved'
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host'; 'APP-OFF01' = $script:N1 }
    }
    It 'exit 1 when something stopped a VM: the row says not moved and why, and the list goes on with the next VM' {
        Set-HVMoveFolder -W $global:HVWorld -Where 'azl-n1' -Path 'C:\ClusterStorage\Volume1\APP-NEW01' -Files @('x.vhdx')
        $code = Invoke-HVOutRun -Keys @('1', '2', 'Enter') -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 1
        (Get-HVTableRow 'APP-NEW01').Result | Should -Be 'not moved: the folder for it on AZL-N1 is there already and holds files: x.vhdx'
        (Get-HVTableRow 'APP-NEW01').'Now on' | Should -Be 'this server'
        (Get-HVTableRow 'APP-OFF01').Result | Should -Be 'moved'
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host'; 'APP-OFF01' = $script:N1 }
    }
    It 'exit 1 when a VM is left on the node without the cluster''s care: the row says where, and the list ends there' {
        $code = Invoke-HVOutRun -Keys @('1', '2', 'Enter') -Answers @('1', '1', 'y', 'y', 'n')
        $code | Should -Be 1
        (Get-HVTableRow 'APP-NEW01').Result | Should -Be "moved; left on AZL-N1 without the cluster's care"
        (Get-HVTableRow 'APP-NEW01').'Now on' | Should -Be 'AZL-N1'
        (Get-HVTableRow 'APP-OFF01').Result | Should -Be "not started: APP-NEW01 was left without the cluster's care"
        Assert-HVOutChanges @{ 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = $script:N1; 'APP-OFF01' = 'host' }
        @(Get-HVOutEntries -Name 'APP-OFF01').Count | Should -Be 0
    }
    It 'exit 3 when a step failed: the row says at which step, and the VMs after it are not started' {
        $global:HVWorld.MoveFails = @{ 'APP-NEW01' = 'refused' }
        $code = Invoke-HVOutRun -Keys @('1', '2', '3', 'Enter') -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 3
        (Get-HVTableRow 'APP-NEW01').Result | Should -Be 'failed at O.2: refused'
        (Get-HVTableRow 'APP-OFF01').Result | Should -Be 'not started: APP-NEW01 failed first'
        (Get-HVTableRow 'APP-THIRD').Result | Should -Be 'not started: APP-NEW01 failed first'
        Assert-HVOutChanges @{ 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host'; 'APP-OFF01' = 'host'; 'APP-THIRD' = 'host' }
    }
    It '3 over 1: a VM that was stopped and a VM that failed after it give exit 3; the one after the failure is not started' {
        Set-HVMoveFolder -W $global:HVWorld -Where 'azl-n1' -Path 'C:\ClusterStorage\Volume1\APP-NEW01' -Files @('x.vhdx')
        $global:HVWorld.MoveFails = @{ 'APP-OFF01' = 'refused' }
        $code = Invoke-HVOutRun -Keys @('1', '2', '3', 'Enter') -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 3
        (Get-HVTableRow 'APP-NEW01').Result | Should -Match '^not moved: the folder for it on AZL-N1'
        (Get-HVTableRow 'APP-OFF01').Result | Should -Be 'failed at O.2: refused'
        (Get-HVTableRow 'APP-THIRD').Result | Should -Be 'not started: APP-OFF01 failed first'
        Assert-HVOutChanges @{ 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host'; 'APP-OFF01' = 'host'; 'APP-THIRD' = 'host' }
    }
    It '1 over 2: a no and then a VM that something stops give exit 1; the list went on after the no' {
        Set-HVMoveFolder -W $global:HVWorld -Where 'azl-n1' -Path 'C:\ClusterStorage\Volume1\APP-OFF01' -Files @('x.vhdx')
        $code = Invoke-HVOutRun -Keys @('1', '2', 'Enter') -Answers @('1', '1', 'y', 'n')
        $code | Should -Be 1
        (Get-HVTableRow 'APP-NEW01').Result | Should -Be 'stopped by you'
        (Get-HVTableRow 'APP-OFF01').Result | Should -Match '^not moved: the folder for it on AZL-N1'
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host'; 'APP-OFF01' = 'host' }
    }
    It 'a VM stopped because the node''s memory is taken by the VM before it: exit 1, and the first VM stays moved (each check reads again)' {
        $null = Add-HVOutVm -Name 'APP-RUN2' -State 'Running'
        Set-HVOutAfterMove { $global:HVWorld.Nodes['azl-n1.corp.example'].Cap.Free = 4GB }
        $code = Invoke-HVOutRun -Keys @('1', '3', 'Enter') -Answers @('1', '1', 'y', 'y', 'y', 'y', 'y')
        $code | Should -Be 1
        (Get-HVTableRow 'APP-NEW01').Result | Should -Be 'moved'
        (Get-HVTableRow 'APP-RUN2').Result | Should -Be 'not moved: too little free memory on AZL-N1 for a running VM: it needs 10.1 GB, 4.0 GB are free'
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = $script:N1; 'APP-RUN2' = 'host' }
    }
    It '2 over 0: a no for one VM and moves for the others give exit 2, and every other VM is moved' {
        $code = Invoke-HVOutRun -Keys @('1', '2', '3', 'Enter') -Answers @('1', '1', 'y', 'y', 'y', 'n', 'y', 'y')
        $code | Should -Be 2
        (Get-HVTableRow 'APP-NEW01').Result | Should -Be 'moved'
        (Get-HVTableRow 'APP-OFF01').Result | Should -Be 'stopped by you'
        (Get-HVTableRow 'APP-THIRD').Result | Should -Be 'moved'
        Assert-HVOutChanges @{ 'Move-VM' = 2; 'Add-ClusterVirtualMachineRole' = 2 }
        Assert-HVOutWhere @{ 'APP-NEW01' = $script:N1; 'APP-OFF01' = 'host'; 'APP-THIRD' = $script:N1 }
    }
}

Describe 'the end table of flow I' {
    BeforeEach {
        Initialize-HVOut
        $null = Set-HVMoveProof
        $script:N1 = 'azl-n1.corp.example'
        $script:Web = "$((Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1' -Name 'APP-WEB01').VMId)".ToLower()
    }
    It 'has a row for each marked VM; a moved VM is now on this server; exit 0' {
        $code = Invoke-HVOutRun -Pick '2' -Keys @('2', '3', 'Enter') -Answers @('y', 'y', 'y', 'y', 'y')
        $code | Should -Be 0
        $rows = Get-HVOutEndRows
        @($rows | ForEach-Object { $_.VM }) | Should -Be @('APP-WEB01', 'APP-DB02')
        @($rows[0].PSObject.Properties.Name) | Should -Be @('VM', 'Result', 'Time', 'Took', 'Now on')
        @($rows | ForEach-Object { $_.Result }) | Should -Be @('moved', 'moved')
        @($rows | ForEach-Object { $_.'Now on' }) | Should -Be @('this server', 'this server')
        Assert-HVOutChanges @{ 'Remove-ClusterGroup' = 2; 'Move-VM' = 2 }
        Assert-HVOutWhere @{ 'APP-WEB01' = 'host'; 'APP-DB02' = 'host' }
        @(Get-HVOutEntries -Name 'APP-WEB01')[-1].result | Should -Be 'moved'
    }
    It 'exit 1 when something stopped a VM: not moved with the reason, still on its node under its role; the list goes on' {
        Set-HVMoveFolder -W $global:HVWorld -Where 'host' -Path 'V:\Hyper-V\APP-WEB01' -Files @('x.vhdx')
        $code = Invoke-HVOutRun -Pick '2' -Keys @('2', '3', 'Enter') -Answers @('y', 'y', 'y', 'y', 'y')
        $code | Should -Be 1
        (Get-HVTableRow 'APP-WEB01').Result | Should -Be 'not moved: the folder for it on this server is there already and holds files: x.vhdx'
        (Get-HVTableRow 'APP-WEB01').'Now on' | Should -Be 'AZL-N1'
        (Get-HVTableRow 'APP-DB02').Result | Should -Be 'moved'
        Assert-HVOutChanges @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-WEB01' = $script:N1; 'APP-DB02' = 'host' }
        $global:HVWorld.ClusterRoles.ContainsKey($script:Web) | Should -BeTrue
    }
    It 'exit 2 when the operator said no: stopped by you, the VM keeps its role, the list goes on' {
        $code = Invoke-HVOutRun -Pick '2' -Keys @('2', '3', 'Enter') -Answers @('y', 'n', 'y', 'y')
        $code | Should -Be 2
        (Get-HVTableRow 'APP-WEB01').Result | Should -Be 'stopped by you'
        (Get-HVTableRow 'APP-DB02').Result | Should -Be 'moved'
        Assert-HVOutChanges @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-WEB01' = $script:N1; 'APP-DB02' = 'host' }
        $global:HVWorld.ClusterRoles.ContainsKey($script:Web) | Should -BeTrue
    }
    It 'a no to the live question: running VMs are not moved (exit 2), a VM that is off is moved' {
        $code = Invoke-HVOutRun -Pick '2' -Keys @('2', '3', 'Enter') -Answers @('n', 'y', 'y')
        $code | Should -Be 2
        (Get-HVTableRow 'APP-WEB01').Result | Should -Be 'not moved: live moves declined'
        (Get-HVTableRow 'APP-DB02').Result | Should -Be 'moved'
        Assert-HVOutChanges @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-WEB01' = $script:N1; 'APP-DB02' = 'host' }
    }
    It 'exit 3 when the move failed after the role was removed: its role is made again, and the VMs after it are not started' {
        $global:HVWorld.MoveFails = @{ 'APP-WEB01' = 'the move was refused' }
        $code = Invoke-HVOutRun -Pick '2' -Keys @('2', '3', 'Enter') -Answers @('y', 'y', 'y', 'y', 'y', 'y')
        $code | Should -Be 3
        (Get-HVTableRow 'APP-WEB01').Result | Should -Be 'failed at I.4: the move was refused; its role was made again'
        (Get-HVTableRow 'APP-DB02').Result | Should -Be 'not started: APP-WEB01 failed first'
        Assert-HVOutChanges @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-WEB01' = $script:N1; 'APP-DB02' = 'azl-n2.corp.example' }
        @(Get-HVOutEntries -Name 'APP-WEB01')[-1].result | Should -Be 'role made again'
    }
    It 'exit 3 and the VM left on the node without the cluster''s care when the role is not made again' {
        $global:HVWorld.MoveFails = @{ 'APP-WEB01' = 'the move was refused' }
        $code = Invoke-HVOutRun -Pick '2' -Keys @('2', 'Enter') -Answers @('y', 'y', 'y', 'n')
        $code | Should -Be 3
        (Get-HVTableRow 'APP-WEB01').Result | Should -Be 'failed at I.4: the move was refused; left on AZL-N1 without the cluster''s care'
        Assert-HVOutChanges @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-WEB01' = $script:N1 }
        $global:HVWorld.ClusterRoles.ContainsKey($script:Web) | Should -BeFalse
        @(Get-HVOutEntries -Name 'APP-WEB01')[-1].result | Should -Be 'role removed'
    }
    It 'exit 1 when a no at the move leaves the VM without the cluster''s care and its role is not made again; the list ends' {
        $code = Invoke-HVOutRun -Pick '2' -Keys @('2', '3', 'Enter') -Answers @('y', 'y', 'n', 'n')
        $code | Should -Be 1
        (Get-HVTableRow 'APP-WEB01').Result | Should -Be "stopped by you; left on AZL-N1 without the cluster's care"
        (Get-HVTableRow 'APP-DB02').Result | Should -Be "not started: APP-WEB01 was left without the cluster's care"
        Assert-HVOutChanges @{ 'Remove-ClusterGroup' = 1 }
        Assert-HVOutWhere @{ 'APP-WEB01' = $script:N1; 'APP-DB02' = 'azl-n2.corp.example' }
    }
}
