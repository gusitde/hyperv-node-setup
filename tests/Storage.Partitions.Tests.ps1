# Partitions that are never a place for the VMs: hidden, shadow copy, recovery, backup, or without a usable file
# system. A partition of 100 GB or more that is left out says why (the "Not listed" line). Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Partitions: what is not listed' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:D1 = $global:HVWorld.Disks[1]
        $script:D1.PartitionStyle = 'GPT'
        $global:HVWorld.DiskParts[1] = @()
    }

    It 'a partition that is <Flag> is not listed, and listed again when the flag is off' -ForEach @(
        @{ Flag = 'IsHidden' }, @{ Flag = 'IsShadowCopy' }, @{ Flag = 'NoDefaultDriveLetter' }
    ) {
        $p = Add-HVPart -W $global:HVWorld -Disk 0 -Num 3 -Letter 'E'
        $p | Add-Member -NotePropertyName $Flag -NotePropertyValue $true -Force
        @(Get-HVCands | ForEach-Object Key) | Should -Not -Contain 'E:'
        $p.$Flag = $false
        @(Get-HVCands | ForEach-Object Key) | Should -Contain 'E:'
    }
    It 'a big partition that is <Flag>: a hidden, recovery or backup partition, with its line' -ForEach @(
        @{ Flag = 'IsHidden' }, @{ Flag = 'IsShadowCopy' }, @{ Flag = 'NoDefaultDriveLetter' }, @{ Flag = 'Type:Recovery' }, @{ Flag = 'Type:Unknown' }
    ) {
        if ($Flag -like 'Type:*') { $p = Add-HVPart -W $global:HVWorld -Disk 1 -Num 2 -Letter 'E' -Type $Flag.Substring(5) }
        else {
            $p = Add-HVPart -W $global:HVWorld -Disk 1 -Num 2 -Letter 'E'
            $p | Add-Member -NotePropertyName $Flag -NotePropertyValue $true -Force
        }
        @(Get-HVCands | Where-Object Kind -ne 'disk').Count | Should -Be 0
        $script:StorageWhyNot[0].Text | Should -Match '^disk 1 partition 2 \(E:, .*\): a hidden, recovery or backup partition is not used\.$'
    }
    It 'a big partition with another file system, or none: not NTFS or ReFS' {
        Add-HVPart -W $global:HVWorld -Disk 1 -Num 2 -Letter 'E' -FS 'FAT32' | Out-Null
        Add-HVPart -W $global:HVWorld -Disk 1 -Num 3 -Letter 'F' -FS '' | Out-Null
        $null = Get-HVCands
        $fat = 'partition 2 .*: it has the file system FAT32, not NTFS or ReFS\. If it holds nothing you need, format it NTFS'
        $script:StorageWhyNot[0].Text | Should -Match $fat
        $script:StorageWhyNot[0].Text | Should -Match 'then choose phase 1 again\.$'
        $script:StorageWhyNot[1].Text | Should -Match 'partition 3 .*: it has no file system, not NTFS or ReFS'
    }
    It 'a partition under 100 GB that cannot be used gives no line' {
        Add-HVPart -W $global:HVWorld -Disk 1 -Num 2 -Letter 'E' -Size 50GB -FS 'FAT32' | Out-Null
        $null = Get-HVCands
        @($script:StorageWhyNot).Count | Should -Be 0
    }
    It 'an MBR disk with 100 GB or more of free space: convert it to GPT' {
        $script:D1.PartitionStyle = 'MBR'
        $script:D1.LargestFreeExtent = [int64]6TB
        @(Get-HVCands).Count | Should -Be 0
        $script:StorageWhyNot[0].Text | Should -Match 'MBR disk .*convert it to GPT'
        $script:StorageWhyNot[0].Text | Should -Match 'choose phase 1 again\.$'
    }
}
