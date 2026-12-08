# Step 1.2 is explained before it is asked: What (Get-SetupStorageNotes: what is erased, what gets the letter, what stays),
# Why, Command (Get-SetupStorageCommand), and the mark ERASES A DISK with the typed yes for a step that erases.
# Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Place = {
        param([string]$Kind, [string]$Key)
        Set-HVStorage $Kind
        return @(Get-HVCands | Where-Object Key -eq $Key)[0]
    }
    $script:PickedDisk = {
        param($Cfg)
        $disks = @(Get-Disk)
        $prot = Get-ProtectedDisks -Disks $disks
        $rows = @($disks | ForEach-Object { Get-DiskRow -Disk $_ -Protected $prot -MinBytes $Cfg.MinBytes })
        return (Select-DataDisk -Cfg $Cfg -Rows $rows)
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Step 1.2 text: what the step does, for each kind of place' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Cfg = New-HVCfg -Extra @{ VolumeLabel = 'Lab-Data' }
    }

    It 'a volume that gets the letter: nothing is erased, what other programs keep there is not checked' {
        $t = & $script:Place 'volume' 'D:'
        $notes = @(Get-SetupStorageNotes -Cfg $script:Cfg -Pick $null -Target $t)
        $notes.Count | Should -Be 3
        $notes[0] | Should -Match '^the volume D: on disk 1 .* gets the drive letter V:\. Nothing on it is erased\.$'
        $notes[2] | Should -Match 'What other programs keep there is not checked: change their paths to V:\.$'
        ($notes -join ' ') | Should -Not -MatchExactly 'ERASED'
    }
    It 'free space: a new volume in the free space, the other partitions stay' {
        $t = & $script:Place 'free' 'Disk1Free'
        $notes = @(Get-SetupStorageNotes -Cfg $script:Cfg -Pick $null -Target $t)
        $notes.Count | Should -Be 2
        $notes[0] | Should -Match "^a new NTFS volume V: 'Lab-Data' is made in the 6\.60 TB of free space on disk 1 "
        $notes[1] | Should -Be 'The other partitions of that disk stay as they are.'
        ($notes -join ' ') | Should -Not -MatchExactly 'ERASED'
    }
    It 'a RAW disk of the list: it is ERASED and set up whole, with the RAW warning' {
        $t = & $script:Place 'disk' 'Disk1'
        $notes = @(Get-SetupStorageNotes -Cfg $script:Cfg -Pick $null -Target $t)
        $notes.Count | Should -Be 2
        $notes[0] | Should -Match "^the RAW disk 1 .* is ERASED and set up as one NTFS volume V: 'Lab-Data' \(GPT, 64 KB clusters\)\.$"
        $notes[1] | Should -Match '^RAW means that Windows reads no partitions on it: make sure no other system uses it\.$'
    }
    It 'the disk picked by itself: ERASED, with its number, name and size' {
        $pick = (& $script:PickedDisk $script:Cfg)
        $notes = @(Get-SetupStorageNotes -Cfg $script:Cfg -Pick $pick -Target $null)
        $notes.Count | Should -Be 1
        $notes[0] | Should -Be "disk 1 (DELL VD1, 7.00 TB) is ERASED and set up as one NTFS volume V: 'Lab-Data' (GPT, 64 KB clusters)."
    }
    It 'no place: no note' {
        @(Get-SetupStorageNotes -Cfg $script:Cfg -Pick $null -Target $null).Count | Should -Be 0
    }
}

Describe 'Step 1.2 text: the command behind the step' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Cfg = New-HVCfg -Extra @{ DriveLetter = 'W' }
        $script:New = 'New-Partition -UseMaximumSize -DriveLetter W; Format-Volume -FileSystem NTFS -AllocationUnitSize 65536'
    }

    It 'a volume that gets the letter: only Set-Partition, with its disk and partition number' {
        $t = & $script:Place 'volume' 'D:'
        Get-SetupStorageCommand -Cfg $script:Cfg -Pick $null -Target $t |
            Should -Be 'Set-Partition -DiskNumber 1 -PartitionNumber 2 -NewDriveLetter W'
    }
    It 'free space: a new partition and its format, on that disk, and no Initialize-Disk' {
        $t = & $script:Place 'free' 'Disk1Free'
        $c = Get-SetupStorageCommand -Cfg $script:Cfg -Pick $null -Target $t
        $c | Should -Be "on disk 1: $script:New"
        $c | Should -Not -Match 'Initialize-Disk'
    }
    It 'a RAW disk of the list: Initialize-Disk GPT first' {
        $t = & $script:Place 'disk' 'Disk1'
        Get-SetupStorageCommand -Cfg $script:Cfg -Pick $null -Target $t | Should -Be "Initialize-Disk -Number 1 -PartitionStyle GPT; $script:New"
    }
    It 'the disk picked by itself: Initialize-Disk GPT first' {
        $pick = (& $script:PickedDisk $script:Cfg)
        Get-SetupStorageCommand -Cfg $script:Cfg -Pick $pick -Target $null | Should -Be "Initialize-Disk -Number 1 -PartitionStyle GPT; $script:New"
    }
    It 'no place: no command' {
        Get-SetupStorageCommand -Cfg $script:Cfg -Pick $null -Target $null | Should -BeExactly ''
    }
}

Describe 'Step 1.2 text: the step head, the mark and the typed yes' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Cfg = New-HVCfg
        $script:State = New-SetupState
    }

    It 'a RAW disk of the list: the mark ERASES A DISK, the typed yes, the question names the erase' {
        $script:State.Target = & $script:Place 'disk' 'Disk1'
        $step = New-SetupStepStorage -Cfg $script:Cfg -State $script:State
        $step.Id | Should -Be '1.2'; $step.Needed | Should -BeTrue; $step.Typed | Should -BeTrue
        $step.Marks | Should -Contain 'ERASES A DISK'
        $step.Ask | Should -Be 'Erase that disk and make it the data volume?'
        $step.Changes | Should -Be 'server'
    }
    It 'the disk picked by itself: the mark ERASES A DISK and the typed yes' {
        $script:State.Pick = (& $script:PickedDisk $script:Cfg)
        $step = New-SetupStepStorage -Cfg $script:Cfg -State $script:State
        $step.Typed | Should -BeTrue
        $step.Marks | Should -Contain 'ERASES A DISK'
    }
    It 'a volume that gets the letter, and a new volume in free space: no mark, no typed yes, the plain question' -ForEach @(
        @{ Kind = 'volume'; Key = 'D:' }, @{ Kind = 'free'; Key = 'Disk1Free' }
    ) {
        $script:State.Target = & $script:Place $Kind $Key
        $step = New-SetupStepStorage -Cfg $script:Cfg -State $script:State
        $step.Needed | Should -BeTrue; $step.Typed | Should -BeFalse
        @($step.Marks).Count | Should -Be 0
        $step.Ask | Should -Be 'Run this step?'
    }
    It 'no place: the step is not needed' {
        $step = New-SetupStepStorage -Cfg $script:Cfg -State $script:State
        $step.Needed | Should -BeFalse
        $step.Command | Should -BeExactly ''
    }
    It 'the head carries What, Why and Command before the question, with the mark' {
        $script:State.Target = & $script:Place 'disk' 'Disk1'
        $step = New-SetupStepStorage -Cfg $script:Cfg -State $script:State
        Write-StepHead -Step $step -Number 2 -Total 7
        (Get-HVConsoleMatch 'STEP 2/7  1\.2  Storage  \[CHANGES THIS SERVER\]  \[ERASES A DISK\]').Count | Should -Be 1
        (Get-HVConsoleMatch 'What: the RAW disk 1 .* is ERASED').Count | Should -Be 1
        (Get-HVConsoleMatch 'Why:  the VMs get a volume of their own, never C:').Count | Should -Be 1
        (Get-HVConsoleMatch 'Command: Initialize-Disk -Number 1 -PartitionStyle GPT; New-Partition').Count | Should -Be 1
    }
}
