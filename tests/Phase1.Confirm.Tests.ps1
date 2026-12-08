# Phase 1: the questions before a change: the go question ("Go through the steps now?"), one question for each step, and the typed
# yes for the step that erases a disk.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1: cancel at a question' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Cfg = New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir $TestDrive) }
    }

    It 'the answer "<Answer>" to the go question: exit 2, nothing changed, nothing more asked' -ForEach @(
        @{ Answer = 'NO' }, @{ Answer = 'n' }, @{ Answer = '' }, @{ Answer = ' ' }
    ) {
        Set-HVDefaultAnswer $Answer
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 1
        (Get-HVLineMatch '^INFO Nothing was changed\.').Count | Should -Be 1
    }
    It 'a go answer that is neither y nor n is asked again and then counts as no: exit 2, nothing changed' {
        Set-HVDefaultAnswer 'maybe'
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 3
        (Get-HVLineMatch '^WARN Answer y or n\.').Count | Should -Be 3
    }
    It 'the typed yes of the erase: "<Answer>" is not accepted: the step stops with exit 2 and the disk is not touched' -ForEach @(
        @{ Answer = 'NO' }, @{ Answer = '' }, @{ Answer = 'y' }, @{ Answer = ' ' }, @{ Answer = 'yess' }
    ) {
        Set-HVAnswers @('y', $Answer)
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 2
        (Get-HVConsoleMatch '^  1\.2 +Storage +STOP').Count | Should -Be 1
    }
    It 'the answer "<Answer>" to every question confirms (any case, spaces trimmed): the VM is built' -ForEach @(
        @{ Answer = 'yes' }, @{ Answer = 'Yes' }, @{ Answer = 'YES' }, @{ Answer = 'yEs' }, @{ Answer = ' yes ' }, @{ Answer = '  YES  ' }
    ) {
        Set-HVDefaultAnswer $Answer
        $null = Invoke-PhaseSetup -Cfg $script:Cfg
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
}
