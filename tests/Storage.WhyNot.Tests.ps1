# The "Not listed" lines: why a disk of 100 GB or more gives no place for the VMs, what to do, and when the lines
# are printed (the C: line only when the list is empty). Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Why-not lines: a disk that is skipped' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:D1 = $global:HVWorld.Disks[1]
    }

    It 'a skipped bus: <Bus>' -ForEach @(@{ Bus = 'USB' }, @{ Bus = 'iSCSI' }, @{ Bus = 'Fibre Channel' }) {
        $script:D1.BusType = $Bus
        @(Get-HVCands).Count | Should -Be 0
        $text = 'disk 1 DELL VD1 \(7.00 TB, .*\): USB, SD, virtual, iSCSI and Fibre Channel disks are not used for the VMs\.'
        $script:StorageWhyNot[0].Text | Should -Match $text
        $script:StorageWhyNot[0].OnlyWhenEmpty | Should -BeFalse
    }
    It 'clustered' {
        $script:D1.IsClustered = $true
        $null = Get-HVCands
        $script:StorageWhyNot[0].Text | Should -Match 'a disk of a failover cluster is not used\.$'
    }
    It 'offline, with the Set-Disk hint and the way to start again' {
        $script:D1.IsOffline = $true
        $null = Get-HVCands
        $script:StorageWhyNot[0].Text | Should -Match 'it is offline\..*Set-Disk -Number 1 -IsOffline \$false'
        $script:StorageWhyNot[0].Text | Should -Match 'then choose phase 1 again\.$'
    }
    It 'read-only' {
        $script:D1.IsReadOnly = $true
        $null = Get-HVCands
        $script:StorageWhyNot[0].Text | Should -Match 'it is read-only\..*Set-Disk -Number 1 -IsReadOnly \$false'
        $script:StorageWhyNot[0].Text | Should -Match 'then choose phase 1 again\.$'
    }
    It 'a disk under 100 GB that is skipped gives no line' {
        $script:D1.Size = [int64]50GB
        $script:D1.IsOffline = $true
        $null = Get-HVCands
        @($script:StorageWhyNot).Count | Should -Be 0
    }
}

Describe 'Why-not lines: the disk that holds C:' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Iso = New-HVIso -Dir $TestDrive
        $W = $global:HVWorld
        $W.Disks = @((New-HVDisk -Number 0 -Boot $true -System $true -Style 'GPT' -Size 447GB))
        $W.DiskParts = @{}; $W.Volumes = @{}
        Add-HVPart -W $W -Disk 0 -Num 4 -Letter 'C' -Size 445GB -Boot $true | Out-Null
    }

    It 'a big disk that holds C: and gives no row: the Shrink C: line, only when the list is empty' {
        @(Get-HVCands).Count | Should -Be 0
        $script:StorageWhyNot[0].OnlyWhenEmpty | Should -BeTrue
        Write-StorageWhyNot -Empty $false
        (Get-HVLineMatch '^INFO Not listed').Count | Should -Be 0
        Write-StorageWhyNot -Empty $true
        $text = '^INFO Not listed: disk 0 .*: it holds C: and has no free space of 100 GB or more, and C: itself is never used ' +
        'for the VMs\. Shrink C: to make room'
        (Get-HVLineMatch $text).Count | Should -Be 1
    }
    It 'a settings file run prints the lines after the STORAGE section when there is no candidate' {
        Set-HVCanAsk $false
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })) | Should -Be 1
        (Get-HVLineMatch 'Shrink C:').Count | Should -BeGreaterThan 0
    }
    It 'the wizard prints the lines before the no-place FAIL' {
        $c = New-HVQuestionsCfg
        Get-HVExit (Invoke-PhaseSetup -Cfg $c) | Should -Be 1
        (Get-HVLineMatch '^INFO Not listed: .*Shrink C:').Count | Should -Be 1
        (Get-HVLineMatch ('^FAIL ' + [regex]::Escape($script:NoPlaceText) + '$')).Count | Should -Be 1
    }
}

Describe 'Why-not lines: the wizard with candidates' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    It 'the wizard with candidates prints the always-lines (not the C: line) after the list' {
        $d1 = $global:HVWorld.Disks[1]
        $d1.PartitionStyle = 'GPT'
        $global:HVWorld.DiskParts[1] = @()
        Add-HVPart -W $global:HVWorld -Disk 1 -Num 2 -Letter 'E' -Type 'Recovery' | Out-Null
        $d1.LargestFreeExtent = [int64]3TB
        Enable-HVMarking
        $answers = New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso }
        $null = Invoke-HVQuestionsRun -Cfg (New-HVQuestionsCfg) -Answers $answers
        (Get-HVLineMatch '^INFO Not listed: disk 1 partition 2 .*hidden, recovery or backup').Count | Should -BeGreaterThan 0
        (Get-HVLineMatch 'Shrink C:').Count | Should -Be 0
    }
}
