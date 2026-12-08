# Way 1, the questions about the data volume: the place for the VMs is marked in a window or a console list, never typed.
# Esc, a window that is cancelled, no way to mark, no place at all, and which places ask for a label. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Wizard storage: marking the place' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Cfg = New-HVQuestionsCfg
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    It 'Esc in the STORAGE list: exit 2, Cancelled, nothing changed' {
        $global:HVCanReadKey = $true
        Set-HVKeys @('Esc')
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^INFO Cancelled\. Nothing was changed\.').Count | Should -Be 1
        (Get-HVLineMatch '^ASK Mark where the VMs go').Count | Should -Be 1
    }
    It 'the window cancelled: exit 2, nothing changed' {
        Mock Show-MarkDialog { @{ Indexes = @(); Cancelled = $true; Shown = $true } }
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'the window marks the place: the list needs no key, the place is taken into the settings' {
        Enable-HVMarking @('1', 'Enter') -NoStorage
        Mock Show-MarkDialog { @{ Indexes = @(); Cancelled = $false; Shown = $false } }
        Mock Show-MarkDialog { @{ Indexes = @(0); Cancelled = $false; Shown = $true } } -ParameterFilter { $Title -eq 'Where the VMs go' }
        $null = Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso })
        Should -Invoke Show-MarkDialog -Times 1 -Exactly -ParameterFilter { $Title -eq 'Where the VMs go' -and $Max -eq 1 }
        Get-HVCallCount 'Read-Key' | Should -Be 2 -Because 'only the ports are marked with keys'
        $script:Cfg.DriveLetter | Should -Be 'V'
        Get-HVCallCount 'Initialize-Disk' | Should -Be 1
    }
    It 'nothing to mark with: FAIL, exit 1, no typed question for the place, no change' {
        Set-HVAnswers @('')
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 1
        $text = '^FAIL The place for the VMs is marked in a window or a console list, never typed'
        (Get-HVLineMatch $text).Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^FAIL No valid answer\. Nothing was changed\.').Count | Should -Be 1
    }
    It 'no candidate at all: FAIL with the NoPlaceText (it points to the Not listed lines), exit 1' {
        $global:HVWorld.Disks = @($global:HVWorld.Disks[0])
        Set-HVAnswers @('')
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 1
        $text = '^FAIL No place for the VMs: no NTFS or ReFS volume, free space or empty disk of 100 GB or more qualifies ' +
        '\(the "Not listed" lines above say why'
        (Get-HVLineMatch $text).Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}

Describe 'Wizard storage: which places ask for a label' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Cfg = New-HVQuestionsCfg
        Enable-HVMarking
    }

    It 'the label of the data volume is asked for a <Kind> place: <Asked>' -ForEach @(
        @{ Kind = 'volume'; Asked = $false }, @{ Kind = 'free'; Asked = $true }, @{ Kind = 'disk'; Asked = $true }
    ) {
        Set-HVStorage $Kind
        $skip = @()
        if (-not $Asked) { $skip = @('VolumeLabel') }
        $answers = New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso } -Skip $skip
        Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers $answers | Should -Be 0
        $global:HVAnswers.Count | Should -Be 0
        (@(Get-HVConsoleMatch '^  Label of the data volume$').Count -gt 0) | Should -Be $Asked
        $first = @{ volume = 'Set-Partition'; free = 'New-Partition'; disk = 'Initialize-Disk' }[$Kind]
        Get-HVCallCount $first | Should -Be 1
    }
    It 'a DataTarget that was given is not asked: only the ports are marked' {
        $cfg = New-HVQuestionsCfg -Bound @{ DataTarget = 'Disk1' }
        Enable-HVMarking @('1', 'Enter') -NoStorage
        $global:HVKeys.Clear(); Set-HVKeys @('1', 'Enter')
        $answers = New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso }
        Invoke-HVQuestionsRun -Cfg $cfg -Answers $answers | Should -Be 0
        Get-HVCallCount 'Read-Key' | Should -Be 2 -Because 'only the ports are marked'
        (Get-HVLineMatch '^ASK Mark where the VMs go').Count | Should -Be 0
        Get-HVCallCount 'Initialize-Disk' | Should -Be 1
    }
}
