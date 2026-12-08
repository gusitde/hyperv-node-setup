# Phase 1, step 1.2 done (Invoke-SetupStepStorage): a volume gets its letter, free space gets a new volume, a RAW disk is
# erased. The erase needs the typed yes; y is not enough. A place that changed after the dry run stops the step.
# A session that can ask answers the questions. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1 step 1.2: done by kind of place' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraStorage
        Set-HVDefaultAnswer 'yes'
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Run = {
            param([string]$Key)
            $extra = @{ IsoPath = $script:Iso }
            if ($Key) { $extra.DataTarget = $Key }
            Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra $extra))
        }
    }

    It 'volume: Set-Partition once, exit 0, the step is asked with y/N, no typed yes, the world has V:' {
        Set-HVStorage 'volume'
        & $script:Run 'D:' | Should -Be 0
        Get-HVCallCount 'Set-Partition' | Should -Be 1
        Get-HVCallCount 'Format-Volume' | Should -Be 0
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 0
        (Get-HVLineMatch '^OK 1\.2 Storage done: V: is the place for the VMs').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: the data volume is there: V: Data, 537 GB, NTFS, 429 GB free').Count | Should -Be 1
        $global:HVWorld.Volumes.ContainsKey('D') | Should -BeFalse
    }
    It 'volume: the head says that nothing on it is erased and shows the Set-Partition command' {
        Set-HVStorage 'volume'
        $null = & $script:Run 'D:'
        (Get-HVConsoleMatch 'What: the volume D: on disk 1 .* gets the drive letter V:\. Nothing on it is erased\.').Count | Should -Be 1
        (Get-HVConsoleMatch 'Command: Set-Partition -DiskNumber 1 -PartitionNumber 2 -NewDriveLetter V').Count | Should -Be 1
        (Get-HVConsoleMatch 'STEP \d/\d +1\.2 +Storage +\[CHANGES THIS SERVER\]$').Count | Should -Be 1
    }
    It 'free: New-Partition and Format-Volume, exit 0, the other partitions are not touched, no typed yes' {
        Set-HVStorage 'free'
        & $script:Run 'Disk1Free' | Should -Be 0
        Get-HVCallCount 'New-Partition' | Should -Be 1
        Get-HVCallCount 'Format-Volume:Partition' | Should -Be 1
        Get-HVCallCount 'Initialize-Disk' | Should -Be 0
        Get-HVCallCount 'Set-Partition' | Should -Be 0
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 0
        $global:HVWorld.Volumes['V'].FileSystem | Should -Be 'NTFS'
    }
    It 'disk: the disk is set up after the typed yes, with the mark ERASES A DISK in the head' {
        & $script:Run 'Disk1' | Should -Be 0
        Get-HVCallCount 'Initialize-Disk' | Should -Be 1
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 1
        (Get-HVConsoleMatch 'STEP \d/\d +1\.2 +Storage +\[CHANGES THIS SERVER\] +\[ERASES A DISK\]').Count | Should -Be 1
        (Get-HVConsoleMatch 'Erase that disk and make it the data volume\?').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: the data volume is there: V: HyperV-Data, 7\.00 TB, NTFS').Count | Should -Be 1
    }
    It 'the disk picked by itself: erased after the typed yes, with the same mark' {
        & $script:Run '' | Should -Be 0
        Get-HVCallCount 'Initialize-Disk' | Should -Be 1
        (Get-HVConsoleMatch 'STEP \d/\d +1\.2 +Storage +\[CHANGES THIS SERVER\] +\[ERASES A DISK\]').Count | Should -Be 1
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 1
    }
}

Describe 'Phase 1 step 1.2: the typed yes' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraStorage
        Set-HVDefaultAnswer 'yes'
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Cfg = {
            param([string]$Key)
            $extra = @{ IsoPath = $script:Iso }
            if ($Key) { $extra.DataTarget = $Key }
            New-HVCfg -Extra $extra
        }
    }

    It 'an erase answered with <Answer> is NOT done (<Where>): STOP, exit 2, no changing call' -ForEach @(
        @{ Answer = 'y'; Where = 'RAW disk of the list'; Key = 'Disk1' }
        @{ Answer = 'y'; Where = 'disk picked by itself'; Key = '' }
        @{ Answer = 'ja'; Where = 'RAW disk of the list'; Key = 'Disk1' }
        @{ Answer = ''; Where = 'disk picked by itself'; Key = '' }
    ) {
        Set-HVAnswers @('y', $Answer)
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg $Key)) | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Initialize-Disk' | Should -Be 0
        $global:HVWorld.Disks[1].PartitionStyle | Should -Be 'RAW'
        (Get-HVLineMatch '^INFO 1\.2 Storage: not done, by your answer\. Nothing was changed by this step\.').Count | Should -Be 1
        (Get-HVConsoleMatch '^  1\.2 +Storage +STOP +\d\d:\d\d').Count | Should -Be 1
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 1
    }
    It 'an erase answered with <Answer> is done (<Where>)' -ForEach @(
        @{ Answer = 'yes'; Where = 'RAW disk of the list'; Key = 'Disk1' }
        @{ Answer = 'YES'; Where = 'disk picked by itself'; Key = '' }
        @{ Answer = 'Yes'; Where = 'RAW disk of the list'; Key = 'Disk1' }
    ) {
        Set-HVAnswers @('y', $Answer)
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg $Key)) | Should -Be 0
        Get-HVCallCount 'Initialize-Disk' | Should -Be 1
        $global:HVWorld.Disks[1].PartitionStyle | Should -Be 'GPT'
    }
    It 'a volume that only gets the letter is done with y: the typed word is not asked' {
        Set-HVStorage 'volume'
        Set-HVAnswers @('y', 'y')
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg 'D:')) | Should -Be 0
        Get-HVCallCount 'Set-Partition' | Should -Be 1
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 0
        $global:HVWorld.Volumes.ContainsKey('V') | Should -BeTrue
    }
    It 'a new volume in free space is done with y: the typed word is not asked' {
        Set-HVStorage 'free'
        Set-HVAnswers @('y', 'y')
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg 'Disk1Free')) | Should -Be 0
        Get-HVCallCount 'New-Partition' | Should -Be 1
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 0
    }
    It 'a no to a volume that only gets the letter: STOP, exit 2, nothing changed' {
        Set-HVStorage 'volume'
        Set-HVAnswers @('y', 'n')
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg 'D:')) | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        $global:HVWorld.Volumes.ContainsKey('D') | Should -BeTrue
    }
}

Describe 'Phase 1 step 1.2: a step whose result is not there fails' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Set-HVDefaultAnswer 'yes'
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    It 'a letter move that does not happen: the check reads the data volume again, FAIL, exit 3, later steps are LEFT' {
        Set-HVStorage 'volume'
        Mock Set-Partition { Add-HVCall 'Set-Partition' }
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso; DataTarget = 'D:' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 3
        (Get-HVLineMatch '^FAIL Step 1\.2 Storage failed: the step ran, but its result is not there: no usable volume has the letter V:').Count |
            Should -Be 1
        Get-HVCallCount 'Set-VMHost' | Should -Be 0
        (Get-HVConsoleMatch '1\.8 +Test VM +LEFT').Count | Should -Be 1
    }
}

Describe 'Phase 1 step 1.2: the place changed between the dry run and the step' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraStorage
        Set-HVDefaultAnswer 'yes'
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    It 'the <Kind> place, <Case>: the step fails with the sentence, exit 3, nothing is changed' -ForEach @(
        @{ Kind = 'volume'; Key = 'D:'; Case = 'other disk'
            Said = 'disk 1 is no longer the disk of the plan \(the disk numbers changed\)\. Nothing was changed\.' }
        @{ Kind = 'volume'; Key = 'D:'; Case = 'partition moved'
            Said = 'partition 2 of disk 1 changed since the plan\. Nothing was changed\.' }
        @{ Kind = 'free'; Key = 'Disk1Free'; Case = 'other disk'
            Said = 'disk 1 is no longer the disk of the plan \(the disk numbers changed\)\. Nothing was changed\.' }
        @{ Kind = 'free'; Key = 'Disk1Free'; Case = 'free space shrank'
            Said = 'the free space on disk 1 changed since the plan \(6\.60 TB, now .*\)\. Nothing was changed\.' }
        @{ Kind = 'free'; Key = 'Disk1Free'; Case = 'free space grew'
            Said = 'the free space on disk 1 changed since the plan \(6\.60 TB, now 7\.70 TB\)\. Nothing was changed\.' }
        @{ Kind = 'disk'; Key = 'Disk1'; Case = 'other disk'
            Said = 'disk 1 is no longer the disk of the plan \(the disk numbers changed\)\. Nothing was changed\.' }
        @{ Kind = 'disk'; Key = 'Disk1'; Case = 'disk got a partition'; Said = 'disk 1 is no longer empty\. Nothing was changed\.' }
    ) {
        Set-HVStorage $Kind
        Set-HVAfterPlan $Case
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso; DataTarget = $Key }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 3
        (Get-HVLineMatch ('^FAIL Step 1\.2 Storage failed: ' + $Said)).Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVConsoleMatch '^  1\.2 +Storage +FAIL +\d\d:\d\d').Count | Should -Be 1
    }
    It 'the disk picked by itself, another disk under its number: FAIL Disk 1 changed since the plan, exit 3, nothing erased' {
        Set-HVAfterPlan 'other disk'
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })) | Should -Be 3
        (Get-HVLineMatch '^FAIL Step 1\.2 Storage failed: Disk 1 changed since the plan \(.*\)\. Nothing was erased\.').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'the typed yes is asked before the check: an erase of a changed place is asked, then refused' {
        Set-HVAfterPlan 'other disk'
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso; DataTarget = 'Disk1' })
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 1
        $global:HVWorld.Disks[1].PartitionStyle | Should -Be 'RAW'
    }
}
