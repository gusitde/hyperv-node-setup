# Way 1, the size of the test VM: processors and memory are asked until this host can give them (three tries), a value
# given on the command line is not asked again, and the VLAN of the host's card is the default of the VM's card.
# Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Wizard: CPU, memory and the VMVlanId default' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Cfg = New-HVQuestionsCfg
        $global:HVWorld.Cpus = 8; $global:HVWorld.Ram = [int64]64GB
        Enable-HVMarking
    }

    It 'CpuCount above the logical processors and MemoryGB not below the memory are asked again (WARN), then accepted' {
        $answers = @('', '', '', '', 'ExtSw', '', '16', '4', '64', '8', '', '', '', '', $script:Iso, 'n')
        Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers $answers | Should -Be 0
        $global:HVAnswers.Count | Should -Be 0
        $script:Cfg.CpuCount | Should -Be 4; $script:Cfg.MemoryGB | Should -Be 8
        (Get-HVLineMatch '^WARN This host has 8 logical processors').Count | Should -Be 1
        (Get-HVLineMatch '^WARN This host has 64 GB of memory').Count | Should -Be 1
    }
    It 'three too-high answers in a row: exit 1, nothing changed' {
        Set-HVAnswers @('', '', '', '', 'ExtSw', '', '16', '17', '18')
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 1
        (Get-HVLineMatch '^WARN This host has 8 logical processors').Count | Should -Be 3
        (Get-HVLineMatch '^FAIL No valid answer\. Nothing was changed\.').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'CpuCount given on the command line and too high: WARN, exit 1, nothing changed, no second try' {
        $cfg = New-HVQuestionsCfg -Bound @{ CpuCount = 99 }
        Set-HVAnswers @('', '', '', '', 'ExtSw', '')
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 1
        (Get-HVLineMatch '^WARN This host has 8 logical processors').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'MemoryGB given on the command line and too high: WARN, exit 1, nothing changed, no second try' {
        $cfg = New-HVQuestionsCfg -Bound @{ MemoryGB = 64 }
        Set-HVAnswers @('', '', '', '', 'ExtSw', '', '')
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 1
        (Get-HVLineMatch '^WARN This host has 64 GB of memory').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}

Describe 'Wizard: the VMVlanId default from the host card' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Iso = New-HVIso -Dir $TestDrive
        $W = $global:HVWorld
        $W.VM = $null; $W.HostCards = @([pscustomobject]@{ Name = 'ExtSwitch' })
        $W.HostVlan = @([pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = 30 })
    }

    It 'with no driver VLAN, Hyper-V running and the switch existing, the access VLAN of the host card is the default' {
        $cfg = New-HVQuestionsCfg
        $answers = @('', '', 'ExtSwitch', '', '', '', '', '', '', '', $script:Iso, 'n')
        Invoke-HVQuestionsRun -Cfg $cfg -Answers $answers | Should -Be 0
        @($global:HVPrompts | Where-Object { $_ -eq '  > [30]' }).Count | Should -Be 1
        $cfg.VMVlanId | Should -Be 30
    }
}
