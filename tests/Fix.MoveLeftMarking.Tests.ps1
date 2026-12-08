# Phase 5, the marking of VMs with an open entry in the record. An open entry whose VM is found nowhere or cannot be read
# does not lock the page; its WARN line says what to do, at every start. The one addition to the code: flows I and O never offer a
# VM for marking while it has such an open entry: it is listed under "cannot move as they are" with the reason. Fictional names
# only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Open = "an earlier run left it half done ('{0}'): its WARN line on the page says what to do"
}
AfterAll { Restore-HVEnvironment }

Describe 'flow I: a VM with an open entry whose place could not be read is not offered for marking' {
    BeforeAll {
        $null = Initialize-HVIn
        Clear-HVInVms
        $x = Add-HVInVm -Name 'X' -NoRole
        $null = Add-HVInVm -Name 'Z' -Node 'azl-n2'
        $null = Set-HVMoveLeft -Vm $x -Result 'role removed'
        $global:HVWorld.VmRowsFail = @('azl-n2.corp.example')
        $script:Exit = Invoke-HVIn -Answers @('y', 'y', 'y')
    }
    It 'the page says what to do and is not locked: flow I could be chosen' {
        $want = '^WARN X was left half done, and AZL-N2 could not be asked where it is now\. Choose phase 5 again once AZL-N2 can be asked\.$'
        (Get-HVLineMatch $want).Count | Should -Be 1
        (Get-HVLineMatch '^INFO The list is read now from the cluster').Count | Should -Be 1
    }
    It 'X is listed as a VM that cannot move, with the reason first; nothing is left to mark, nothing is changed' {
        $row = @(Get-HVInTable -Column 'Why' | Where-Object { $_.VM -eq 'X' })
        $row.Count | Should -Be 1
        $row[0].Why | Should -BeLike (($script:Open -f 'role removed') + '*')
        (Get-HVLineMatch '^FAIL There is no VM to mark\. Nothing was moved\.$').Count | Should -Be 1
        $script:Exit | Should -Be 1
        Assert-HVInNoChange
        (Get-HVInEntries 'X')[-1].result | Should -Be 'role removed'
    }
}

Describe 'flow O: a VM of this server with an open entry (a twin) is not offered for marking' {
    BeforeAll {
        $null = Initialize-HVIn
        $vm = New-HVMoveVm -Name 'APP-NEW01' -Dir 'V:\Hyper-V' -Extra @{ MemGB = 8; DiskGB = 100; UsedGB = 20; Clustered = $false }
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'host' -Vm $vm
        $copy = New-HVMoveVm -Name 'APP-NEW01' -Dir 'C:\ClusterStorage\Volume1'
        $copy.VMId = $vm.VMId
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'azl-n2' -Vm $copy -NoRole
        $null = Set-HVMoveLeft -Vm $vm -Way 'to the cluster' -Result 'moving'
        $script:Exit = Invoke-HVIn -Choice '3' -Marks @('Esc')
    }
    It 'the page names the twin and is not locked: flow O ran its list' {
        (Get-HVLineMatch '^WARN APP-NEW01 is registered on this server and on AZL-N2: a twin\.').Count | Should -Be 1
        (Get-HVLineMatch '^FAIL There is no VM to mark\. Nothing was moved\.$').Count | Should -Be 1
        $script:Exit | Should -Be 1
    }
    It 'APP-NEW01 is listed as a VM that cannot move, the open entry first; nothing is changed' {
        $row = @(Get-HVInTable -Column 'Why' | Where-Object { $_.VM -eq 'APP-NEW01' })
        $row.Count | Should -Be 1
        $row[0].Why | Should -BeLike (($script:Open -f 'moving') + '; *')
        Assert-HVInNoChange
    }
}

Describe 'the lists of flow I and flow O read without the page: a VM with an open entry is never offered' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
        $script:Run = New-MoveRun -Cfg $global:HVInCfg
        $null = Test-MovePhaseGates -Run $script:Run
    }
    It 'flow I: a VM on a node whose entry is still open is in the list of the VMs that cannot move, with that reason alone' {
        $x = Add-HVInVm -Name 'X' -NoRole
        $null = Add-HVInVm -Name 'Y' -NoRole
        $null = Set-HVMoveLeft -Vm $x -Result 'role removed'
        $null = Open-MoveRecord -Run $script:Run
        $list = Get-MoveInList -Run $script:Run
        @($list.Can | ForEach-Object { "$($_.name)" }) | Should -Be @('Y')
        $no = @($list.Cannot | Where-Object { "$($_.Row.name)" -eq 'X' })
        $no.Count | Should -Be 1
        @($no[0].Why) | Should -Be @($script:Open -f 'role removed')
    }
    It 'flow O: a VM of this server whose entry is still open is in the list of the VMs that cannot move, with that reason alone' {
        $vm = New-HVMoveVm -Name 'APP-NEW01' -Dir 'V:\Hyper-V' -Extra @{ MemGB = 8; DiskGB = 100; UsedGB = 20; Clustered = $false }
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'host' -Vm $vm
        $null = Set-HVMoveLeft -Vm $vm -Way 'to the cluster' -Result 'moving'
        $null = Open-MoveRecord -Run $script:Run
        $list = Get-MoveOutList -Run $script:Run
        @($list.Can | Where-Object { "$($_.name)" -eq 'APP-NEW01' }).Count | Should -Be 0
        $no = @($list.Cannot | Where-Object { "$($_.Row.name)" -eq 'APP-NEW01' })
        $no.Count | Should -Be 1
        @($no[0].Why) | Should -Be @($script:Open -f 'moving')
    }
    It 'flow O: the same VM without an open entry is offered (the entry of a move that ended is no reason)' {
        $vm = New-HVMoveVm -Name 'APP-NEW01' -Dir 'V:\Hyper-V' -Extra @{ MemGB = 8; DiskGB = 100; UsedGB = 20; Clustered = $false }
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'host' -Vm $vm
        $null = Set-HVMoveLeft -Vm $vm -Way 'to the cluster' -Result 'not moved: the run ended before the move'
        $null = Open-MoveRecord -Run $script:Run
        $list = Get-MoveOutList -Run $script:Run
        @($list.Can | Where-Object { "$($_.name)" -eq 'APP-NEW01' }).Count | Should -Be 1
    }
}

Describe 'the page: what the WARN line of an open entry that cannot be finished says to do' {
    BeforeEach { Initialize-HVP5 }
    It 'a VM found nowhere: find it, and choose phase 5 again when it is on a node of the cluster; the page is not locked' {
        $vm = New-HVMoveVm -Name 'APP-GONE01' -Dir 'V:\Hyper-V' -Extra @{ MemGB = 8; DiskGB = 100; UsedGB = 20; Clustered = $false }
        $null = Set-HVMoveLeft -Vm $vm -Result 'role removed' -Node 'azl-n1.corp.example'
        $null = Invoke-HVP5 -Answers @('4')
        $want = ('^WARN APP-GONE01 was found neither here nor on a usable node; not asked: none\. Find APP-GONE01; when it is on a node of ' +
            'AZL-OLD, choose phase 5 again\.$')
        (Get-HVLineMatch $want).Count | Should -Be 1
        (Get-HVConsoleMatch '^\s*3\) Move VMs from this server to the cluster').Count | Should -Be 1
    }
}

Describe 'Get-MoveLeftOnNode: a VM or a role that cannot be read on its node' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Run = @{ Nodes = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }); ClusterAddress = 'azl-old.corp.example'; Cluster = 'AZL-OLD' }
        $entry = @{ id = '6f1d2c3b-4a59-4e7d-8c21-0a1b2c3d4e5f'; vm = 'APP-WEB01'; way = 'to this server'; result = 'role removed'; at = '10:30' }
        $script:Row = @{ Entry = $entry; Where = ''; Why = ''; Offer = $false; Lock = $false; Level = 'WARN'; Update = '' }
    }
    It 'the VM cannot be read: the WARN line gives the first line of the error and when to choose phase 5 again; no lock' {
        Mock Get-MoveVM { throw 'Access is denied.' }
        $r = Get-MoveLeftOnNode -Run $script:Run -Row $script:Row -Node 'AZL-N1'
        $r.Why | Should -Be 'APP-WEB01 could not be read on AZL-N1: Access is denied. Choose phase 5 again once it can be read.'
        $r.Lock | Should -BeFalse
        $r.Offer | Should -BeFalse
    }
    It 'its role cannot be read: the WARN line says so and when to choose phase 5 again; no lock' {
        Mock Get-MoveVM { [pscustomobject]@{ OperationalStatus = @('Ok'); Status = 'Operating normally'; State = 'Running' } }
        Mock Get-MoveRoleState { @{ State = 'unknown'; Group = $null; Why = 'The cluster service does not answer.' } }
        $r = Get-MoveLeftOnNode -Run $script:Run -Row $script:Row -Node 'AZL-N1'
        $want = ('APP-WEB01 is on AZL-N1, and whether the cluster cares for it could not be read: The cluster service does not answer. ' +
            'Choose phase 5 again once its role can be read.')
        $r.Why | Should -Be $want
        $r.Lock | Should -BeFalse
    }
}
