# The modes of the launcher: -Phase and -CheckReady are in two parameter sets that cannot be mixed; without either the first page comes.
# The phases themselves are tested in Phases.Alone.Tests.ps1. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The launcher: one mode at a time' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Set-HVCanAsk $false
    }

    It '-Phase <Number> with -CheckReady is refused by PowerShell before anything is loaded or read' -ForEach @(@{ Number = 4 }, @{ Number = 5 }) {
        $path = Join-Path $global:HVRoot 'Setup-HyperVNode.ps1'
        { & $path -Phase $Number -CheckReady } | Should -Throw '*Parameter set cannot be resolved*'
        @(Get-HVChangeCalls).Count | Should -Be 0
        $global:HVCalls.Count | Should -Be 0
    }
    It '-Apply, -Report, -SpeedTest and -PrepareMove are not named in the launcher text or in anything the module prints' {
        $text = (Get-HVSourceText) + (Get-Content -LiteralPath (Join-Path $global:HVRoot 'Setup-HyperVNode.ps1') -Raw)
        $named = [regex]::Matches($text, '(?<![\w])-(Apply|Report|SpeedTest|PrepareMove)\b')
        @($named | ForEach-Object Value).Count | Should -Be 0 -Because 'none of these switches is named in a message or in the help'
    }
    It '-Phase 4 on a host without a saved scan: exit 1, FAIL line, nothing changed, no report' {
        @(Invoke-HyperVNode -Bound @{ Phase = 4; ClusterName = 'AZL-OLD' })[-1] | Should -Be 1
        (Get-HVLineMatch '^FAIL ').Count | Should -BeGreaterThan 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        Test-Path (Join-Path (Get-HVFolder) 'HyperV-Node.report.html') | Should -BeFalse
    }
    It 'no -Phase: the first page comes (a numbered list), and Exit ends the run with exit 0' {
        Set-HVCanAsk $true
        Set-HVAnswers @('10')
        @(Invoke-HyperVNode -Bound @{})[-1] | Should -Be 0
        (Get-HVConsoleMatch 'Exit').Count | Should -BeGreaterThan 0
        (Get-HVConsoleMatch '^     5\) Phase 5 - Move VMs +not run yet$').Count | Should -Be 1
        (Get-HVConsoleMatch '^     9\) Exit$').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}
