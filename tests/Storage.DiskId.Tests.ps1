# Storage: DiskNumber and DiskUniqueId. The number of a disk can change between runs, so the UniqueId of the
# disk that was chosen is kept with it; and the wizard clears the place from the saved answers once the volume is there.
# Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Storage: DiskNumber and the UniqueId of the disk' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        $script:Iso = New-HVIso -Dir $TestDrive
        $global:HVWorld.Disks = @($global:HVWorld.Disks[0], (New-HVDisk -Number 1), (New-HVDisk -Number 2))
        $script:Cfg = { param([hashtable]$Extra) New-HVCfg -Extra (@{ IsoPath = $script:Iso } + $Extra) }
    }

    It 'DiskUniqueId is a text setting: a short value is ok, more than 300 characters is not' {
        $spec = Get-SettingSpec 'DiskUniqueId'
        (Test-SettingValue -Spec $spec -Value 'ABC').Ok | Should -BeTrue
        (Test-SettingValue -Spec $spec -Value ('x' * 301)).Ok | Should -BeFalse
    }
    It 'a saved DiskNumber 2 with the UniqueId of another disk: exit 1, zero changes, "disk numbers changed"' {
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg @{ DiskNumber = 2; DiskUniqueId = 'UID-1' })) | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch 'disk numbers changed').Count | Should -Be 1
    }
    It 'the same with the right UniqueId goes on with disk 2' {
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg @{ DiskNumber = 2; DiskUniqueId = 'UID-2' })) | Should -Be 0
        Should -Invoke Initialize-Disk -Times 1 -Exactly -ParameterFilter { $Number -eq 2 }
    }
    It 'DiskNumber given and DiskUniqueId empty: the plan sets it from the picked row' {
        $cfg = & $script:Cfg @{ DiskNumber = 1 }
        $cfg.DiskUniqueId | Should -BeExactly ''
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 0
        $cfg.DiskUniqueId | Should -Be 'UID-1'
    }
    It 'with the questions and DiskNumber given, the UniqueId is saved again after the pick' {
        $cfg = New-HVQuestionsCfg @{ DiskNumber = 1 }
        Enable-HVMarking -NoStorage
        $answers = New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso }
        Invoke-HVQuestionsRun -Cfg $cfg -Answers $answers | Should -Be 0
        (Read-HVAnswersFile).DiskUniqueId | Should -Be 'UID-1'
    }
    It 'the wizard marks one of two empty disks in the STORAGE list: disk 2 is set up, the place is cleared from the saved answers' {
        $cfg = New-HVQuestionsCfg
        $global:HVCanReadKey = $true
        Set-HVKeys @('2', 'Enter', '1', 'Enter')
        Invoke-HVQuestionsRun -Cfg $cfg -Answers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso }) | Should -Be 0
        Should -Invoke Initialize-Disk -Times 1 -Exactly -ParameterFilter { $Number -eq 2 }
        $cfg.DataTarget | Should -BeExactly ''
        $cfg.DataTargetId | Should -BeExactly ''
        $saved = Read-HVAnswersFile
        $saved.DataTarget | Should -BeNullOrEmpty
        $saved.DataTargetId | Should -BeNullOrEmpty
    }
}

Describe 'Storage: initialising the data disk' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
    }

    It 'Format-Volume gets the partition object that New-Partition made, not the letter' {
        $cfg = New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir $TestDrive) }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 0
        Get-HVCallCount 'Format-Volume:Partition' | Should -Be 1
        Get-HVCallCount 'Format-Volume' | Should -Be 1
    }
}
