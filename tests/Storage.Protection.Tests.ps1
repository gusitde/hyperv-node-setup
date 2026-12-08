# Storage protection: which disks the plan may use, and the check right before an erase.
# Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Storage protection: the disks the plan may use' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Given = @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = (New-HVIso -Dir $TestDrive) }
    }

    It 'the DISKS plan marks the boot disk SKIP and the big RAW disk USE' {
        $disks = @(Get-Disk)
        $prot = Get-ProtectedDisks -Disks $disks
        $rows = @($disks | ForEach-Object { Get-DiskRow -Disk $_ -Protected $prot -MinBytes 5000000000000 })
        ($rows | Where-Object Number -eq 0).Use | Should -BeFalse
        ($rows | Where-Object Number -eq 0).Reason | Should -Match 'boot disk'
        ($rows | Where-Object Number -eq 1).Use | Should -BeTrue
    }
    It 'a disk that holds C: is protected even when it is not flagged boot or system' {
        $global:HVWorld.Disks = @((New-HVDisk -Number 0 -Style 'GPT'), (New-HVDisk -Number 1))
        $prot = Get-ProtectedDisks -Disks @(Get-Disk)
        $prot.ContainsKey(0) | Should -BeTrue
        $prot[0] | Should -Match 'holds C:'
    }
    It 'a disk with partitions and no volume of 100 GB is no place: exit 1, no change, never erased' {
        Set-HVCanAsk $false
        $global:HVWorld.Disks[1].PartitionStyle = 'GPT'
        $global:HVWorld.DiskParts[1] = @([pscustomobject]@{ Type = 'Basic'; PartitionNumber = 1 })
        $out = @(Invoke-HyperVNode -Bound $script:Given)
        $out[0] | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch 'No place for the VMs').Count | Should -Be 1
    }
    It 'an empty GPT disk (only a Reserved partition) is USE, an MBR disk is SKIP' {
        $d = New-HVDisk -Number 3 -Style 'GPT'
        $global:HVWorld.DiskParts[3] = @([pscustomobject]@{ Type = 'Reserved' })
        (Get-DiskRow -Disk $d -Protected @{} -MinBytes 5000000000000).Use | Should -BeTrue
        $m = New-HVDisk -Number 4 -Style 'MBR'
        (Get-DiskRow -Disk $m -Protected @{} -MinBytes 5000000000000).Use | Should -BeFalse
    }
    It 'bus type <Bus> is never used' -ForEach @(
        @{ Bus = 'USB' }, @{ Bus = 'SD' }, @{ Bus = 'iSCSI' }, @{ Bus = 'Fibre Channel' }, @{ Bus = 'Spaces' }, @{ Bus = 'Virtual' }
    ) {
        $d = New-HVDisk -Number 3 -Bus $Bus
        $r = Get-DiskRow -Disk $d -Protected @{} -MinBytes 5000000000000
        $r.Use | Should -BeFalse
        $r.Reason | Should -Match 'bus type'
    }
    It 'a clustered disk and a disk smaller than MinDiskTB are SKIP' {
        $c = New-HVDisk -Number 3; $c.IsClustered = $true
        (Get-DiskRow -Disk $c -Protected @{} -MinBytes 5000000000000).Reason | Should -Match 'cluster'
        $s = New-HVDisk -Number 4 -Size 2000000000000
        (Get-DiskRow -Disk $s -Protected @{} -MinBytes 5000000000000).Reason | Should -Match 'smaller than'
    }
    It 'two empty disks and no DataTarget: a dry run lists the place as missing (exit 1), phase 1 with settings stops with Missing DataTarget (exit 1)' {
        $global:HVWorld.Disks = @($global:HVWorld.Disks) + (New-HVDisk -Number 2)
        Set-HVCanAsk $false
        @(Invoke-HyperVNode -Bound $script:Given)[0] | Should -Be 1 -Because 'the place for the VMs is missing'
        (Get-HVLineMatch '^ASK 1\.2 Storage: the place for the VMs').Count | Should -Be 1
        Set-HVCanAsk $true
        Set-HVDefaultAnswer 'yes'
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Given.IsoPath })) | Should -Be 1
        (Get-HVLineMatch 'Missing setting\(s\): DataTarget').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
}

Describe 'Storage protection: Assert-DiskStillSafe, the check right before an erase' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Cfg = New-HVCfg
        $prot = Get-ProtectedDisks -Disks @(Get-Disk)
        $script:Row = Get-DiskRow -Disk (Get-Disk -Number 1) -Protected $prot -MinBytes $script:Cfg.MinBytes
    }

    It 'passes when the disk is unchanged' {
        { Assert-DiskStillSafe -Cfg $script:Cfg -Row $script:Row } | Should -Not -Throw
    }
    It 'throws when the UniqueId changed' {
        $global:HVWorld.Disks[1].UniqueId = 'SOMETHING-ELSE'
        { Assert-DiskStillSafe -Cfg $script:Cfg -Row $script:Row } | Should -Throw '*changed since the plan*'
    }
    It 'throws when the disk got partitions after the plan' {
        $global:HVWorld.Disks[1].PartitionStyle = 'GPT'
        $global:HVWorld.DiskParts[1] = @([pscustomobject]@{ Type = 'Basic' })
        { Assert-DiskStillSafe -Cfg $script:Cfg -Row $script:Row } | Should -Throw '*Nothing was erased*'
    }
    It 'throws when the row was built for the boot disk' {
        $row = [pscustomobject]@{ Number = 0; UniqueId = 'UID-BOOT' }
        { Assert-DiskStillSafe -Cfg $script:Cfg -Row $row } | Should -Throw '*changed since the plan*'
    }
    It 'Initialize-DataDisk stops before any change when the check fails' {
        $global:HVWorld.Disks[1].UniqueId = 'SWAPPED'
        { Initialize-DataDisk -Cfg $script:Cfg -Row $script:Row } | Should -Throw
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'a phase 1 that meets a swapped disk after the typed yes ends with exit 3 and erased nothing' {
        Set-HVDefaultAnswer 'yes'
        $script:Swap = $false
        # the disk answers with another UniqueId once the erase was confirmed (the plan read UID-DATA)
        Mock Read-TypedYes { $script:Swap = $true; $true }
        Mock Get-Disk {
            Add-HVCall 'Get-Disk'
            foreach ($d in @($global:HVWorld.Disks)) {
                $c = $d.PSObject.Copy()
                if ($script:Swap -and $c.Number -eq 1) { $c.UniqueId = 'SWAPPED' }
                if ($null -eq $Number -or $c.Number -eq $Number) { $c }
            }
        }
        $cfg = New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir $TestDrive) }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 3
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^FAIL Step 1\.2 Storage failed: Disk 1 changed since the plan').Count | Should -Be 1
    }
}
