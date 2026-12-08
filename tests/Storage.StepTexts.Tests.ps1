# What step 1.2 says about the place for the VMs before it asks: what is erased, what gets the drive letter, what was
# looked for on a volume that changes its letter. These sentences are the What of the step (Get-SetupStorageNotes).
# Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Step 1.2: what it says about the place' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Notes = {
            param([string]$Key)
            $row = @(Get-HVCands | Where-Object Key -eq $Key)[0]
            Get-SetupStorageNotes -Cfg (New-HVCfg) -Pick $null -Target $row
        }
    }

    It 'free space: the new volume, its size and that the other partitions stay' {
        Set-HVStorage 'free'
        $notes = @(& $script:Notes 'Disk1Free')
        $notes[0] | Should -Match "^a new NTFS volume V: 'HyperV-Data' is made in the .* of free space on disk 1 .*\.$"
        $notes[1] | Should -Be 'The other partitions of that disk stay as they are.'
    }
    It 'volume: what was looked for on D: and that nothing is erased' {
        Set-HVStorage 'volume'
        $notes = @(& $script:Notes 'D:')
        $notes[0] | Should -Match '^the volume D: on disk 1 .* gets the drive letter V:\. Nothing on it is erased\.$'
        $notes[1] | Should -Be ('No share, service, AD DS, SYSVOL, SQL Server, DHCP, WSUS, IIS, DFS Replication, search index, ' +
            'page file, crash dump or VM')
        $notes[2] | Should -Be 'setting was found on D:. What other programs keep there is not checked: change their paths to V:.'
    }
    It 'RAW disk: ERASED, set up as one NTFS volume, and what RAW means' {
        $notes = @(& $script:Notes 'Disk1')
        $notes[0] | Should -Match "^the RAW disk 1 .* is ERASED and set up as one NTFS volume V: 'HyperV-Data' \(GPT, 64 KB clusters\)\.$"
        $notes[1] | Should -Be 'RAW means that Windows reads no partitions on it: make sure no other system uses it.'
    }
    It 'the RAW disk text names the serial when the disk has one, and not when it has none' {
        $global:HVWorld.Disks[1].SerialNumber = 'SN9'
        @(& $script:Notes 'Disk1')[0] | Should -Match '^the RAW disk 1 .*, serial SN9\) is ERASED and set up as one NTFS volume V:'
        $global:HVWorld.Disks[1].SerialNumber = ''
        $text = @(& $script:Notes 'Disk1')[0]
        $text | Should -Match '^the RAW disk 1 '
        $text | Should -Not -Match 'serial'
    }
    It 'a disk picked by itself: ERASED, and no other note' {
        $rows = @(Get-DiskRow -Disk (Get-Disk -Number 1) -Protected @{} -MinBytes 5000000000000)
        $notes = @(Get-SetupStorageNotes -Cfg (New-HVCfg) -Pick @{ Row = $rows[0] } -Target $null)
        $notes.Count | Should -Be 1
        $notes[0] | Should -Match '^disk 1 \(DELL VD1, 7.00 TB\) is ERASED and set up as one NTFS volume V:'
    }
}

Describe 'Step 1.2: the head the operator reads before the question' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Set-HVDefaultAnswer 'yes'
        $script:Run = {
            param([hashtable]$Extra)
            $cfg = New-HVCfg -Extra (@{ IsoPath = (New-HVIso -Dir $TestDrive) } + $Extra)
            Get-HVExit (Invoke-PhaseSetup -Cfg $cfg)
        }
    }

    It 'free: the head carries the new-volume sentence and no ERASES A DISK mark' {
        Set-HVStorage 'free'
        & $script:Run @{ DataTarget = 'Disk1Free' } | Should -Be 0
        (Get-HVConsoleMatch "^      What: a new NTFS volume V: 'HyperV-Data' is made in the .* of free space on disk 1 ").Count | Should -Be 1
        (Get-HVConsoleMatch '^            The other partitions of that disk stay as they are\.$').Count | Should -Be 1
        (Get-HVConsoleMatch 'ERASES A DISK').Count | Should -Be 0
    }
    It 'volume: the head lists what was looked for on D:' {
        Set-HVStorage 'volume'
        & $script:Run @{ DataTarget = 'D:' } | Should -Be 0
        (Get-HVConsoleMatch '^      What: the volume D: on disk 1 .* gets the drive letter V:\. Nothing on it is erased\.$').Count | Should -Be 1
        (Get-HVConsoleMatch '^            No share, service, AD DS, SYSVOL, SQL Server, DHCP, WSUS, IIS, DFS Replication, search index').Count | Should -Be 1
        (Get-HVConsoleMatch 'ERASES A DISK').Count | Should -Be 0
    }
    It 'RAW disk: the head names the serial, carries the ERASES A DISK mark and the command' {
        $global:HVWorld.Disks[1].SerialNumber = 'SN9'
        & $script:Run @{ DataTarget = 'Disk1' } | Should -Be 0
        (Get-HVConsoleMatch '^      What: the RAW disk 1 .*, serial SN9\) is ERASED and set up as one NTFS volume V:').Count | Should -Be 1
        (Get-HVConsoleMatch '^  STEP \d/\d  1\.2  Storage .*\[ERASES A DISK\]').Count | Should -Be 1
        (Get-HVConsoleMatch '^      Command: Initialize-Disk -Number 1 -PartitionStyle GPT; New-Partition').Count | Should -Be 1
    }
    It 'RAW disk without a serial: the sentence has no serial' {
        & $script:Run @{ DataTarget = 'Disk1' } | Should -Be 0
        (Get-HVConsoleMatch '^      What: the RAW disk 1 ').Count | Should -Be 1
        (Get-HVConsoleMatch '^      What: the RAW disk 1 .*serial').Count | Should -Be 0
    }
}
