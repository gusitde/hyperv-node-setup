# How the storage step names a disk and a place: the disk text of the STORAGE list, what step 1.2 says before it
# erases or re-letters, the MBR disk that holds C:, and the text when there is no place at all. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Storage: the words about a disk and a place' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    It 'the Disk text is disk N name (size, bus[, serial X]) and ", with Windows" for the disk of C:' {
        $W = $global:HVWorld
        $W.Disks[1].SerialNumber = 'SN1'
        $W.Disks[1].PartitionStyle = 'GPT'; $W.DiskParts[1] = @()
        Add-HVPart -W $W -Disk 1 -Num 2 -Letter 'E' | Out-Null
        Add-HVPart -W $W -Disk 0 -Num 3 -Letter 'D' | Out-Null
        $rows = Get-HVCands
        (@($rows | Where-Object Key -eq 'E:')[0]).Disk | Should -Be 'disk 1 DELL VD1 (7.00 TB, RAID, serial SN1)'
        (@($rows | Where-Object Key -eq 'D:')[0]).Disk | Should -Be 'disk 0 DELL VD0 (480 GB, RAID), with Windows'
    }
    It 'step 1.2 on a RAW disk says ERASED with the disk text (serial inside) before it asks for the typed yes' {
        $global:HVWorld.Disks[1].SerialNumber = 'SN9'
        Set-HVDefaultAnswer 'yes'
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso; DataTarget = 'Disk1' }
        $null = Invoke-PhaseSetup -Cfg $cfg
        $what = 'What: the RAW disk 1 DELL VD1 \(7\.00 TB, RAID, serial SN9\) is ERASED and set up as one NTFS volume V: '
        $what += '.HyperV-Data. \(GPT, 64 KB clusters\)\.'
        (Get-HVConsoleMatch $what).Count | Should -Be 1
        (Get-HVConsoleMatch 'RAW means that Windows reads no partitions on it: make sure no other system uses it\.').Count | Should -Be 1
        (Get-HVConsoleMatch 'ERASES A DISK').Count | Should -BeGreaterThan 0
    }
    It 'the dry run of a volume that gets the letter V: starts with the key and the disk text and says nothing is erased' {
        Set-HVStorage 'volume'
        Set-HVCanAsk $false
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso; DataTarget = 'D:' }
        $null = Invoke-PhaseSetup -Cfg $cfg
        $line = '^TODO 1\.2 Storage: the volume D: \(.Data., 537 GB NTFS, 429 GB free, disk 1 DELL VD1 \(7\.00 TB, RAID\)\) '
        $line += 'gets the letter V:; nothing on it is erased'
        (Get-HVLineMatch $line).Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'the C: line on a disk that is not GPT says it is an MBR disk and asks for a second virtual disk' {
        $W = $global:HVWorld
        $W.Disks = @((New-HVDisk -Number 0 -Boot $true -System $true -Style 'MBR' -Size 447GB))
        $W.DiskParts = @{}; $W.Volumes = @{}
        Add-HVPart -W $W -Disk 0 -Num 4 -Letter 'C' -Size 445GB -Boot $true | Out-Null
        @(Get-HVCands).Count | Should -Be 0
        $script:StorageWhyNot[0].OnlyWhenEmpty | Should -BeTrue
        $text = 'it holds C:, and C: itself is never used for the VMs; it is an MBR disk, whose free space is not used\. '
        $text += 'Make a second virtual disk in the PERC \(iDRAC: Storage > Virtual Disks\), then choose phase 1 again\.$'
        $script:StorageWhyNot[0].Text | Should -Match $text
    }
    It 'the NoPlaceText is the shorter text that points to the Not listed lines' {
        $expected = 'No place for the VMs: no NTFS or ReFS volume, free space or empty disk of 100 GB or more qualifies ' +
        '(the "Not listed" lines above say why for each big disk, and what to do). Make a place (iDRAC: Storage > Virtual Disks, ' +
        'or Disk Management), then choose phase 1 again.'
        $script:NoPlaceText | Should -Be $expected
    }
}
