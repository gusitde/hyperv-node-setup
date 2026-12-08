# Phase 1 with a "keep" place: marked in the questions, named in a settings file, or saved and now in use.
# A kept volume is the data volume under its own letter: nothing on it changes. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Keep rows: the questions of phase 1' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Storage = @('Set-Partition', 'New-Partition', 'Initialize-Disk', 'Format-Volume')
        Set-HVStorage 'volume'
        $global:HVWorld.Shares = @([pscustomobject]@{ Name = 'Data'; Type = 0; Path = 'D:\\Data' })
    }

    It 'marking an asis row sets DriveLetter, asks no label, changes no storage, and says so' {
        $c = New-HVQuestionsCfg
        Enable-HVMarking
        $answers = New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso } -Skip 'VolumeLabel'
        Invoke-HVQuestionsRun -Cfg $c -Answers $answers | Should -Be 0
        $c.DriveLetter | Should -Be 'D'
        $c.Root | Should -Be 'D:\Hyper-V'
        $c.DataTarget | Should -BeExactly ''
        $c.DataTargetId | Should -BeExactly ''
        (Get-HVConsoleMatch 'Label of the data volume').Count | Should -Be 0
        (Get-HVLineMatch '^INFO The VMs go to D:\\Hyper-V on D:, which keeps its letter\.').Count | Should -Be 1
        foreach ($n in $script:Storage) { Get-HVCallCount $n | Should -Be 0 -Because $n }
    }
    It 'the question line ends with: a volume in use keeps its own letter' {
        $c = New-HVQuestionsCfg
        Enable-HVMarking
        $null = Invoke-HVQuestionsRun -Cfg $c -Answers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso } -Skip 'VolumeLabel')
        $text = "^ASK Mark where the VMs go; Hyper-V's folders go there\. A 'keep' line keeps its own drive letter; " +
        'any other place gets V:\.$'
        (Get-HVLineMatch $text).Count | Should -Be 1
    }
    It 'a saved place that is now in use (asis) is marked again with a WARN' {
        $shares = $global:HVWorld.Shares
        $global:HVWorld.Shares = @()
        $id = Get-PlaceId (@(Get-HVCands | Where-Object Key -eq 'D:')[0])
        $global:HVWorld.Shares = $shares
        $c = New-HVQuestionsCfg
        $c.DataTarget = 'D:'; $c.DataTargetId = ($id -replace '^volume', 'asis')
        $global:HVCanReadKey = $true
        Set-HVKeys @('1', 'Enter', '1', 'Enter')
        Set-HVAnswers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso } -Skip 'VolumeLabel')
        $null = Invoke-Wizard -Cfg $c -Protected (Get-ProtectedDisks -Disks @(Get-Disk)) -Running $true -Ports @(Get-PortPlan)
        (Get-HVLineMatch '^WARN keep D: is in use now \(share Data\) and cannot get a new letter\. Mark the place again\.').Count | Should -Be 1
    }
}

Describe 'Keep rows: a settings file' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Storage = @('Set-Partition', 'New-Partition', 'Initialize-Disk', 'Format-Volume')
        Set-HVStorage 'volume'
        $global:HVWorld.Shares = @([pscustomobject]@{ Name = 'Data'; Type = 0; Path = 'D:\\Data' })
    }

    It 'an asis DataTarget in a file: FAIL, exit 1, no change (dry run and go)' {
        $extra = @{ IsoPath = $script:Iso; DataTarget = 'D:' }
        Set-HVCanAsk $false
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra $extra)) | Should -Be 1
        Set-HVCanAsk $true
        Set-HVDefaultAnswer 'yes'
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra $extra)) | Should -Be 1
        $text = '^FAIL D: is in use \(share Data\) and keeps its letter\. To put the VMs on it as it is, ' +
        'set DriveLetter to D and DataTarget to empty\.'
        (Get-HVLineMatch $text).Count | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'the same volume with DriveLetter D and no DataTarget is the ready data volume' {
        Set-HVDefaultAnswer 'yes'
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso; DriveLetter = 'D' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 0
        @(Get-HVChangeCalls | Where-Object { $_ -in $script:Storage }).Count | Should -Be 0
    }
}
