# A typed drive letter obeys the rules of the STORAGE list. A volume on a USB, SD, iSCSI, Fibre Channel or
# virtual disk, or on a clustered disk, is a conflict with the reason; a RAID, NVMe, SAS or Storage Spaces disk is taken. In the questions
# the letter is asked again; with a settings file phase 1 ends with exit 1 before any step. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Clear-HVExtraReview; Restore-HVEnvironment }

Describe 'Get-DataVolumeState: where the volume under the drive letter is' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $W = $global:HVWorld
        $W.Disks[1].PartitionStyle = 'GPT'
        $W.DiskParts[1] = @()
        $null = Add-HVPart -W $W -Disk 1 -Num 2 -Letter 'E' -Size 4TB -Free 1TB -Label 'Backup'
        $script:Cfg = New-HVCfg -Extra @{ DriveLetter = 'E' }
    }

    It 'the volume is on a <Bus> disk: a conflict, with the reason and the way out' -ForEach @(
        @{ Bus = 'USB' }, @{ Bus = 'SD' }, @{ Bus = 'MMC' }, @{ Bus = 'iSCSI' }, @{ Bus = 'Fibre Channel' }
        @{ Bus = 'Virtual' }, @{ Bus = 'File Backed Virtual' }
    ) {
        $global:HVWorld.Disks[1].BusType = $Bus
        $state = Get-DataVolumeState -Cfg $script:Cfg
        $state.State | Should -Be 'conflict'
        $state.Detail | Should -Be "E: is on a $Bus disk: the VMs must be on a local disk of this server. Choose another drive letter."
    }
    It 'the volume is on a clustered disk: a conflict, with the reason' {
        $global:HVWorld.Disks[1].IsClustered = $true
        $state = Get-DataVolumeState -Cfg $script:Cfg
        $state.State | Should -Be 'conflict'
        $state.Detail | Should -Be 'E: is on a disk that belongs to a cluster. Choose another drive letter.'
    }
    It 'the volume is on a <Bus> disk: it is taken' -ForEach @(
        @{ Bus = 'RAID' }, @{ Bus = 'NVMe' }, @{ Bus = 'SAS' }, @{ Bus = 'Storage Spaces' }, @{ Bus = 'SATA' }
    ) {
        $global:HVWorld.Disks[1].BusType = $Bus
        $state = Get-DataVolumeState -Cfg $script:Cfg
        $state.State | Should -Be 'ready'
        $state.Detail | Should -Match '^E: Backup, 4\.40 TB, NTFS, 1\.10 TB free$'
    }
}

Describe 'Get-DataVolumeDiskProblem' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'no partition is no problem: nothing to judge' {
        Get-DataVolumeDiskProblem -Letter 'E' -Partition $null | Should -BeExactly ''
    }
    It 'a partition of a disk that cannot be read is no problem here' {
        $part = [pscustomobject]@{ IsBoot = $false; IsSystem = $false; DiskNumber = 77 }
        Get-DataVolumeDiskProblem -Letter 'E' -Partition $part | Should -BeExactly ''
    }
}

Describe 'A typed drive letter on a disk that is not local' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $W = $global:HVWorld
        $W.Disks[1].BusType = 'USB'; $W.Disks[1].PartitionStyle = 'GPT'; $W.DiskParts[1] = @()
        $null = Add-HVPart -W $W -Disk 1 -Num 2 -Letter 'E' -Size 4TB -Free 1TB -Label 'Backup'
        $script:Iso = New-HVIso -Dir (Get-HVFolder)
    }

    It 'the STORAGE list leaves the disk out (as before), and the letter of its volume is refused all the same' {
        @(Get-HVCands).Count | Should -Be 0
        (Get-DataVolumeState -Cfg (New-HVCfg -Extra @{ DriveLetter = 'E' })).State | Should -Be 'conflict'
    }
    It 'in the questions the letter is asked again: E is refused with the reason, W is taken' {
        $cfg = New-HVQuestionsCfg
        Set-HVAnswers @('E', 'W')
        Request-WizardDriveLetter -Cfg $cfg | Should -Be 0
        $cfg.DriveLetter | Should -Be 'W'
        (Get-HVLineMatch '^WARN E: is on a USB disk: the VMs must be on a local disk of this server\.').Count | Should -Be 1
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'in the questions three refused letters in a row end the questions with 1' {
        $cfg = New-HVQuestionsCfg
        Set-HVAnswers @('E', 'E', 'E')
        Request-WizardDriveLetter -Cfg $cfg | Should -Be 1
        (Get-HVLineMatch '^WARN E: is on a USB disk').Count | Should -Be 3
    }
    It 'DriveLetter E in a settings file: phase 1 ends with exit 1 before any step, nothing is changed' {
        Set-HVDefaultAnswer 'yes'
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso; DriveLetter = 'E' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 1
        (Get-HVLineMatch 'USB disk: the VMs must be on a local disk').Count | Should -BeGreaterThan 0
        (Get-HVConsoleMatch '^  STEP ').Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^OK 1\.2 Storage').Count | Should -Be 0
    }
    It 'the same in a session that cannot ask: the dry run ends with exit 1' {
        Set-HVCanAsk $false
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso; DriveLetter = 'E'; SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1') }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 1
        (Get-HVLineMatch '^TODO 1\.8 VM').Count | Should -Be 0
    }
}
