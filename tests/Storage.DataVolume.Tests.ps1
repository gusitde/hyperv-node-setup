# Storage: the data volume V: that already exists. A volume without a usable file system, on a boot or system
# partition, on a drive of another kind, or too small is a conflict: the phase stops before any change and never formats it
# by itself. The format of a new partition is tried three times. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Data volume: a V: without a usable file system is a conflict (no automatic format)' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        $script:Cfg = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }
    }

    It 'file system "<FS>": phase 1 ends with exit 1 before any question, zero changes, the manual Format-Volume line is shown' -ForEach @(
        @{ FS = '' }, @{ FS = 'RAW' }
    ) {
        $global:HVWorld.Volumes['V'].FileSystem = $FS
        (Get-DataVolumeState -Cfg $script:Cfg).State | Should -Be 'conflict'
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVLineMatch 'Format-Volume -DriveLetter V -FileSystem NTFS').Count | Should -Be 1
        (Get-HVLineMatch '^FAIL V: has no file system the script can use').Count | Should -Be 1
    }
    It 'the same in a session that cannot ask: exit 1, zero changes' {
        $global:HVWorld.Volumes['V'].FileSystem = ''
        Set-HVCanAsk $false
        $given = @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); MigrationNetwork = '10.10.50.0/24' }
        @(Invoke-HyperVNode -Bound $given)[0] | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'the file system check comes before the size check' {
        $global:HVWorld.Volumes['V'].FileSystem = 'FAT32'; $global:HVWorld.Volumes['V'].Size = 1000000000
        (Get-DataVolumeState -Cfg $script:Cfg).Detail | Should -Match 'FAT32'
        $global:HVWorld.Volumes['V'].FileSystem = 'NTFS'
        (Get-DataVolumeState -Cfg $script:Cfg).Detail | Should -Match 'is only'
    }
    It 'a boot or system partition is a conflict; a volume on the disk of C: is ready' {
        $global:HVWorld.LetterDisk['V'] = 0
        (Get-DataVolumeState -Cfg $script:Cfg).State | Should -Be 'ready'
        $global:HVWorld.BootLetters = @('V')
        $r = Get-DataVolumeState -Cfg $script:Cfg
        $r.State | Should -Be 'conflict'
        $r.Detail | Should -Match 'Windows or system volume'
    }
}

Describe 'Data volume: the states and their sentences' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        $script:Cfg = New-HVCfg
    }

    It 'no volume and no other drive with the letter: absent, no sentence' {
        $r = Get-DataVolumeState -Cfg $script:Cfg
        $r.State | Should -Be 'absent'
        $r.Detail | Should -BeExactly ''
    }
    It 'a network or substituted drive with the letter is a conflict' {
        $global:HVWorld.PSDrives['V'] = [pscustomobject]@{ Name = 'V' }
        $r = Get-DataVolumeState -Cfg $script:Cfg
        $r.State | Should -Be 'conflict'
        $r.Detail | Should -Match '^V: is taken by a network or substituted drive'
    }
    It 'a CD-ROM with the letter is a conflict that names the drive kind' {
        $global:HVWorld.Volumes['V'] = [pscustomobject]@{ DriveType = 'CD-ROM'; Size = 0; FileSystem = 'UDF'; FileSystemLabel = 'DVD' }
        $r = Get-DataVolumeState -Cfg $script:Cfg
        $r.State | Should -Be 'conflict'
        $r.Detail | Should -Match '^V: is a CD-ROM drive\. Choose another drive letter'
    }
    It 'a volume with the file system <FS> and enough room is ready, the sentence names label, size, system and room' -ForEach @(
        @{ FS = 'NTFS' }, @{ FS = 'ReFS' }
    ) {
        Add-HVEndStorage -W $global:HVWorld
        $global:HVWorld.Volumes['V'].FileSystem = $FS
        $r = Get-DataVolumeState -Cfg $script:Cfg
        $r.State | Should -Be 'ready'
        $r.Detail | Should -Be "V: HyperV-Data, 7.00 TB, $FS, 6.99 TB free"
    }
    It 'a volume of another file system is a conflict that names it' {
        Add-HVEndStorage -W $global:HVWorld
        $global:HVWorld.Volumes['V'].FileSystem = 'exFAT'
        $r = Get-DataVolumeState -Cfg $script:Cfg
        $r.State | Should -Be 'conflict'
        $r.Detail | Should -Match "file system 'exFAT', not NTFS or ReFS"
    }
}

Describe 'Data volume: Format-Volume is tried three times' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        $script:Cfg = New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir $TestDrive) }
    }

    It 'two failures then success: 3 calls, two sleeps of 5 s, exit 0' {
        $global:HVWorld.FormatFails = 2
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 0
        Get-HVCallCount 'Format-Volume' | Should -Be 3
        Get-HVCallCount 'Start-Sleep:5' | Should -Be 2
    }
    It 'three failures: the step fails with exit 3, the firewall step is not reached' {
        $global:HVWorld.FormatFails = 5
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 3
        Get-HVCallCount 'Format-Volume' | Should -Be 3
        Get-HVCallCount 'New-NetFirewallRule' | Should -Be 0
        (Get-HVLineMatch 'formatting it failed three times').Count | Should -Be 1
        (Get-HVConsoleMatch '^  1\.3 +Firewall +LEFT').Count | Should -Be 1
    }
}
