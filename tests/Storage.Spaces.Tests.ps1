# Storage Spaces virtual disks are places for the VMs, and a server from the field (a BOSS boot disk and a
# Storage Spaces disk with E:) shows what the list and phase 1 do with them. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Storage Spaces disks' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'a Spaces RAW disk is listed as Disk<N>' {
        $global:HVWorld.Disks[1].BusType = 'Spaces'
        $r = @(Get-HVCands)
        $r.Count | Should -Be 1
        $r[0].Key | Should -Be 'Disk1'
        $r[0].Kind | Should -Be 'disk'
    }
    It 'a Spaces disk is still SKIP in the DISKS table and never picked by itself' {
        $d = $global:HVWorld.Disks[1]
        $d.BusType = 'Spaces'
        (Get-DiskRow -Disk $d -Protected @{} -MinBytes 5000000000000).Do | Should -Be 'SKIP'
        (Get-DiskRow -Disk $d -Protected @{} -MinBytes 5000000000000).Reason | Should -Match 'bus type Spaces'
    }
    It 'USB, SD, MMC, Virtual, File Backed Virtual, iSCSI and Fibre Channel are the skipped place buses (no Spaces)' {
        @($script:SkipPlaceBusTypes) | Should -Be @('USB', 'SD', 'MMC', 'Virtual', 'File Backed Virtual', 'iSCSI', 'Fibre Channel')
        $script:SkipBusTypes | Should -Contain 'Spaces'
    }
}

Describe 'Storage Spaces: a field server, BOSS boot disk and a ParityDisk with E:' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Storage = @('Set-Partition', 'New-Partition', 'Initialize-Disk', 'Format-Volume')
        $W = $global:HVWorld
        $boss = New-HVDisk -Number 0 -Boot $true -System $true -Bus 'NVMe' -Style 'GPT' -Size 447GB -UniqueId 'UID-BOSS'
        $boss.FriendlyName = 'BOSS NVMe'
        $r5 = New-HVDisk -Number 5 -Bus 'Spaces' -Style 'GPT' -Size 7932GB -UniqueId 'UID-R5'
        $r5.FriendlyName = 'ParityDisk'
        $W.Disks = @($boss, $r5)
        $W.DiskParts = @{}; $W.Volumes = @{}; $W.LetterDisk = @{}; $W.PartVols = @{}
        Add-HVPart -W $W -Disk 0 -Num 1 -Type 'System' -Size 100MB -FS 'FAT32' | Out-Null
        Add-HVPart -W $W -Disk 0 -Num 2 -Letter 'D' -Size 2GB -FS 'FAT32' -Free 1GB -Label 'ESP2' | Out-Null
        Add-HVPart -W $W -Disk 0 -Num 3 -Type 'Reserved' -Size 16MB | Out-Null
        Add-HVPart -W $W -Disk 0 -Num 4 -Letter 'C' -Size 445GB -Boot $true | Out-Null
        Add-HVPart -W $W -Disk 5 -Num 1 -Type 'Reserved' -Size 16MB | Out-Null
        Add-HVPart -W $W -Disk 5 -Num 2 -Letter 'E' -Size 7900GB -Free 5000GB -Label 'VMs' | Out-Null
    }

    It 'the list is exactly E: and keep E: (Spaces is allowed, C: and the 2 GB D: are not rows)' {
        $rows = @(Get-HVCands)
        ($rows | ForEach-Object Key) | Should -Be @('E:', 'keep E:')
        $rows[0].Kind | Should -Be 'volume'
        $rows[0].What | Should -Be 'existing volume: gets the new letter, nothing is erased'
        $rows[1].Kind | Should -Be 'asis'
        $rows[1].What | Should -Be 'keeps E:, the VMs go to E:\Hyper-V; nothing changes'
        $rows[1].Users | Should -BeExactly ''
        $rows[1].Letter | Should -Be 'E'
        $rows[0].Disk | Should -Match 'ParityDisk \(.*Spaces\)'
    }
    It 'no Not listed line: the C: line shows only when the list is empty' {
        $null = Get-HVCands
        @($script:StorageWhyNot).Count | Should -Be 1
        $script:StorageWhyNot[0].OnlyWhenEmpty | Should -BeTrue
        $script:StorageWhyNot[0].Text | Should -Match 'disk 0 BOSS NVMe .*it holds C: .*Shrink C:'
        Write-StorageWhyNot -Empty $false
        (Get-HVLineMatch 'Not listed').Count | Should -Be 0
        Set-HVCanAsk $false
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg)
        (Get-HVLineMatch 'Not listed').Count | Should -Be 0
    }
    It 'DriveLetter E with no DataTarget is the ready data volume: nothing changes, exit 0' {
        Set-HVDefaultAnswer 'yes'
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso; DriveLetter = 'E' })) | Should -Be 0
        @(Get-HVChangeCalls | Where-Object { $_ -in $script:Storage }).Count | Should -Be 0
    }
    It 'DataTarget E: gives the volume row: Set-Partition gives it the letter V' {
        Set-HVDefaultAnswer 'yes'
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso; DataTarget = 'E:' })) | Should -Be 0
        Should -Invoke Set-Partition -Times 1 -Exactly -ParameterFilter {
            $NewDriveLetter -eq 'V' -and $DiskNumber -eq 5 -and $PartitionNumber -eq 2
        }
    }
    It 'the wizard: marking keep E: sets DriveLetter E, asks no label, changes no storage' {
        $c = New-HVQuestionsCfg
        $global:HVCanReadKey = $true
        Set-HVKeys @('2', 'Enter', '1', 'Enter')
        $answers = New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso } -Skip 'VolumeLabel'
        Invoke-HVQuestionsRun -Cfg $c -Answers $answers | Should -Be 0
        $c.DriveLetter | Should -Be 'E'
        $c.Root | Should -Be 'E:\Hyper-V'
        (Get-HVConsoleMatch 'Label of the data volume').Count | Should -Be 0
        foreach ($n in $script:Storage) { Get-HVCallCount $n | Should -Be 0 -Because $n }
    }
}
