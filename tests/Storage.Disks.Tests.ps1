# Storage: the classes of a disk (USE, CHOOSE, SKIP), the disks that are offline or read-only, and the
# UniqueId that ties DiskNumber to the disk that was chosen. Fictional names only.
# Covered elsewhere: the boot, system and C: disks and Assert-DiskStillSafe on a changed UniqueId (Storage.Protection).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Storage: the classes of a disk' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Cfg = { param([hashtable]$Extra = @{}) New-HVCfg -Extra (@{ IsoPath = $script:Iso } + $Extra) }
        $script:Row = { param($Disk) Get-DiskRow -Disk $Disk -Protected @{} -MinBytes 5000000000000 }
    }

    It 'an offline RAW 7 TB SAS disk is never picked: a dry run ends with exit 1 and zero changes' {
        $global:HVWorld.Disks = @($global:HVWorld.Disks[0], (New-HVDisk -Number 1 -Bus 'SAS'))
        $global:HVWorld.Disks[1].IsOffline = $true
        Set-HVCanAsk $false
        $given = @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = $script:Iso }
        @(Invoke-HyperVNode -Bound $given)[0] | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^FAIL No place for the VMs').Count | Should -Be 1
        (Get-HVConsoleMatch 'offline: it may belong to another host').Count | Should -BeGreaterThan 0
    }
    It 'an offline RAW RAID disk is SKIP too, also with DiskNumber: exit 1, zero changes, the reason is named' {
        $global:HVWorld.Disks[1].IsOffline = $true
        $r = & $script:Row $global:HVWorld.Disks[1]
        $r.Do | Should -Be 'SKIP'; $r.Choosable | Should -BeFalse; $r.Reason | Should -Match 'offline'
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg @{ DiskNumber = 1 })) | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^FAIL DiskNumber: disk 1 cannot be used: offline').Count | Should -Be 1
    }
    It 'a RAW SAS disk is CHOOSE: not picked by itself (Missing DataTarget, exit 1, nothing asked)' {
        $global:HVWorld.Disks = @($global:HVWorld.Disks[0], (New-HVDisk -Number 1 -Bus 'SAS'))
        $r = & $script:Row $global:HVWorld.Disks[1]
        $r.Do | Should -Be 'CHOOSE'; $r.Use | Should -BeFalse; $r.Choosable | Should -BeTrue
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg)) | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVLineMatch 'Missing setting\(s\): DataTarget').Count | Should -Be 1
    }
    It 'a RAW SAS disk is used when DiskNumber names it: exit 0, the disk is initialised' {
        $global:HVWorld.Disks = @($global:HVWorld.Disks[0], (New-HVDisk -Number 1 -Bus 'SAS'))
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg @{ DiskNumber = 1 })) | Should -Be 0
        Should -Invoke Initialize-Disk -Times 1 -Exactly -ParameterFilter { $Number -eq 1 }
    }
    It 'a RAID RAW disk is USE, and a second USE disk makes Select-DataDisk ask for DiskNumber' {
        (& $script:Row $global:HVWorld.Disks[1]).Do | Should -Be 'USE'
        $global:HVWorld.Disks = @($global:HVWorld.Disks) + (New-HVDisk -Number 2)
        $rows = @($global:HVWorld.Disks | ForEach-Object { & $script:Row $_ })
        $pick = Select-DataDisk -Cfg (New-HVCfg) -Rows $rows
        $pick.Row | Should -BeNullOrEmpty
        $pick.Reason | Should -Match '2 disks qualify \(1, 2\): choose one with DiskNumber'
    }
    It 'Assert-DiskStillSafe accepts a CHOOSE row' {
        $global:HVWorld.Disks = @($global:HVWorld.Disks[0], (New-HVDisk -Number 1 -Bus 'SAS'))
        $cfg = New-HVCfg
        $row = Get-DiskRow -Disk $global:HVWorld.Disks[1] -Protected (Get-ProtectedDisks -Disks @(Get-Disk)) -MinBytes $cfg.MinBytes
        { Assert-DiskStillSafe -Cfg $cfg -Row $row } | Should -Not -Throw
    }
    It 'Assert-DiskStillSafe throws when the disk went offline after the plan' {
        $cfg = New-HVCfg
        $row = Get-DiskRow -Disk $global:HVWorld.Disks[1] -Protected (Get-ProtectedDisks -Disks @(Get-Disk)) -MinBytes $cfg.MinBytes
        $global:HVWorld.Disks[1].IsOffline = $true
        { Assert-DiskStillSafe -Cfg $cfg -Row $row } | Should -Throw '*changed since the plan*'
    }
}

Describe 'Storage: read-only disks' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        $script:Cfg = New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir $TestDrive) }
        $global:HVWorld.Disks[1].IsReadOnly = $true
    }

    It 'a read-only RAW RAID disk is SKIP with a read-only reason' {
        $r = Get-DiskRow -Disk $global:HVWorld.Disks[1] -Protected @{} -MinBytes 5000000000000
        $r.Do | Should -Be 'SKIP'
        $r.Reason | Should -Match 'read-only'
    }
    It 'with DiskNumber it is not used either: exit 1, zero changes, the reason is named' {
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Cfg.IsoPath; DiskNumber = 1 }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^FAIL DiskNumber: disk 1 cannot be used: read-only').Count | Should -Be 1
    }
    It 'Set-Disk is never called, also for a read-only disk' {
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 1
        Get-HVCallCount 'Set-Disk' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}
