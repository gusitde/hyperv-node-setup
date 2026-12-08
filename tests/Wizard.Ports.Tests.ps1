# The questions of phase 1 where the ports for the switch are marked, never typed: in a window (a desktop) or in the
# console check list. Nothing to mark with, or Esc/Cancel, ends the run before any change.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Wizard: marking the ports' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir (Get-HVFolder)
        $script:Cfg = New-HVQuestionsCfg
        $script:ToSwitch = @('', '', '', '', 'ExtSw')
    }

    It 'the wizard takes the marked ports without a typed question (13 questions, then the go question)' {
        Set-HVOneIp
        Enable-HVMarking @('1', '2', 'Enter')
        $code = Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso })
        $code | Should -Be 0
        @($script:Cfg.NetAdapterName) | Should -Be @('Port1', 'Port2')
        $global:HVPrompts[13] | Should -Be '  > [y/N]' -Because 'no question for the ports is typed: 13 questions, then the go question'
        (Get-HVConsoleMatch '^  Ports for the switch').Count | Should -Be 0
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $EnableEmbeddedTeaming -eq $true }
    }
    It 'the wizard with the window: Esc/Cancel gives exit 2 and nothing changes' {
        Mock Show-MarkDialog { @{ Indexes = @(0); Shown = $true; Cancelled = $false } } -ParameterFilter { $Title -eq 'Where the VMs go' }
        Mock Show-MarkDialog { @{ Indexes = @(); Shown = $true; Cancelled = $true } } -ParameterFilter { $Title -ne 'Where the VMs go' }
        Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers $script:ToSwitch | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^INFO Cancelled\. Nothing was changed\.').Count | Should -Be 1
    }
    It 'the wizard with the console list: Esc gives exit 2' {
        Enable-HVMarking @('Esc')
        Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers $script:ToSwitch | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'with nothing to mark with (no window, no console keys): a FAIL, exit 1, nothing changed, no typed question' {
        Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers $script:ToSwitch | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch 'FAIL The place for the VMs is marked in a window or a console list, never typed').Count | Should -Be 1
        (Get-HVLineMatch '^FAIL No valid answer\. Nothing was changed\.').Count | Should -Be 1
        (Get-HVConsoleMatch '^  Ports for the switch').Count | Should -Be 0
    }
    It 'storage can be marked but the ports cannot: a FAIL, exit 1, nothing changed' {
        Mock Show-MarkDialog { @{ Indexes = @(0); Cancelled = $false; Shown = $true } } -ParameterFilter { $Title -eq 'Where the VMs go' }
        Mock Show-MarkDialog { @{ Indexes = @(); Cancelled = $false; Shown = $false } } -ParameterFilter { $Title -ne 'Where the VMs go' }
        Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers $script:ToSwitch | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch 'FAIL The ports are marked in a window or a console check list, never typed').Count | Should -Be 1
    }
    It 'ports fixed in the settings that this host does not have: a WARN, exit 1, nothing marked, nothing changed' {
        $cfg = New-HVQuestionsCfg @{ NetAdapterName = @('Port9') }
        Enable-HVMarking
        Invoke-HVQuestionsRun -Cfg $cfg -Answers $script:ToSwitch | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch "^WARN 'Port9' is not a port of this server").Count | Should -Be 1
        Get-HVCallCount 'Read-Key' | Should -Be 2 -Because 'only the place for the VMs was marked'
    }
}
