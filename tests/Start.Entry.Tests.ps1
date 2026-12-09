# The entry of a run: Invoke-HyperVNode (banner, server, settings, then what the run asks for) and Start-HyperVNode (the log
# and the exit code). The phases, the readiness list and the first page's other parts are faked (Install-HVMocksExtraFlow).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll {
    $script:ScriptRoot = ''
    Remove-HVExtraFlow
    Restore-HVEnvironment
}

Describe 'Invoke-HyperVNode' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraFlowMove
    }

    It 'it starts with the banner and the SERVER section' {
        Set-HVAnswers @('10')
        $null = Invoke-HyperVNode -Bound @{}
        (Get-HVConsoleMatch 'HYPER-V NODE SETUP').Count | Should -Be 1
        (Get-HVConsoleMatch '^==== SERVER ').Count | Should -Be 1
    }
    It 'with CheckReady: only the readiness list, with its code, and no first page' {
        Set-HVFakeCode 'Invoke-CheckReady' 1
        Invoke-HyperVNode -Bound @{ CheckReady = [switch]$true } | Select-Object -Last 1 | Should -Be 1
        @(Get-HVNonServerCalls) | Should -Be @('Invoke-CheckReady')
        (Get-HVConsoleMatch '^-- First page').Count | Should -Be 0
    }
    It 'with Phase <Number>: only that phase, with its code, and no first page, no question' -ForEach @(
        @{ Number = 1; Name = 'Invoke-PhaseSetup' }, @{ Number = 2; Name = 'Invoke-PhaseLink' }
        @{ Number = 3; Name = 'Invoke-PhaseScan' }, @{ Number = 4; Name = 'Invoke-PhaseReport' }, @{ Number = 5; Name = 'Invoke-PhaseMove' }
    ) {
        Set-HVFakeCode $Name 2
        Invoke-HyperVNode -Bound @{ Phase = $Number } | Select-Object -Last 1 | Should -Be 2
        @(Get-HVNonServerCalls) | Should -Be @($Name)
        (Get-HVConsoleMatch '^-- First page').Count | Should -Be 0
    }
    It 'a session that can ask and names no phase shows the first page' {
        Set-HVAnswers @('10')
        Invoke-HyperVNode -Bound @{} | Select-Object -Last 1 | Should -Be 0
        (Get-HVConsoleMatch '^-- First page').Count | Should -Be 1
        @($global:HVPrompts).Count | Should -Be 1
    }
    It 'a session that cannot ask and names no phase runs phase 1 as a dry run, and says so' {
        Set-HVCanAsk $false
        Set-HVFakeCode 'Invoke-PhaseSetup' 1
        Invoke-HyperVNode -Bound @{} | Select-Object -Last 1 | Should -Be 1
        @(Get-HVNonServerCalls) | Should -Be @('Invoke-PhaseSetup')
        (Get-HVLineMatch '^INFO This session cannot ask: the first page is left out, and phase 1 shows its dry run').Count | Should -Be 1
        (Get-HVConsoleMatch '^-- First page').Count | Should -Be 0
    }
    It 'the line of a session that cannot ask names the phases that -Phase takes: 1 to 6' {
        Set-HVCanAsk $false
        Set-HVFakeCode 'Invoke-PhaseSetup' 1
        $null = Invoke-HyperVNode -Bound @{}
        (Get-HVLineMatch '-Phase 1 to 6 names another phase\.$').Count | Should -Be 1
        (Get-HVLineMatch '-Phase 1 to 4').Count | Should -Be 0
    }
    It 'a failed preflight ends with 1 before anything else: no settings, no phase, no first page' {
        Mock Test-IsAdmin { $false }
        Invoke-HyperVNode -Bound @{ Phase = 3 } | Select-Object -Last 1 | Should -Be 1
        (Get-HVLineMatch '^FAIL Run PowerShell as Administrator\.').Count | Should -Be 1
        @(Get-HVNonServerCalls).Count | Should -Be 0
        (Get-HVLineMatch '^INFO Settings from').Count | Should -Be 0
    }
    It 'settings that cannot be resolved end the run with their code, before any phase' {
        $missing = Join-Path (Get-HVFolder) 'no-such-file.json'
        $code = Invoke-HyperVNode -Bound @{ Phase = 3; ConfigFile = $missing } | Select-Object -Last 1
        $code | Should -Be 1
        (Get-HVLineMatch '^FAIL The settings file .* was not found').Count | Should -Be 1
        @(Get-HVNonServerCalls).Count | Should -Be 0
    }
}

Describe 'Start-HyperVNode' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Mock Start-Transcript { Add-HVCall 'Start-Transcript'; $Path }
        Mock Stop-Transcript { Add-HVCall 'Stop-Transcript' }
        $script:Folder = Get-HVFolder
    }

    It 'it returns the exit code of the run: the last value that Invoke-HyperVNode gives' {
        Mock Invoke-HyperVNode { 'noise'; 2 }
        Start-HyperVNode -Bound @{} -ScriptRoot $script:Folder | Should -Be 2
    }
    It 'a run that throws gives 3, prints FAILED with the message, and still closes the log' {
        Mock Invoke-HyperVNode { throw 'boom' }
        Start-HyperVNode -Bound @{} -ScriptRoot $script:Folder | Should -Be 3
        (Get-HVConsoleMatch '^FAILED: boom$').Count | Should -Be 1
        Get-HVCallCount 'Stop-Transcript' | Should -Be 1
    }
    It 'the log is written next to the script and its name is printed at the end' {
        Mock Invoke-HyperVNode { 0 }
        $null = Start-HyperVNode -Bound @{} -ScriptRoot $script:Folder
        Get-HVCallCount 'Start-Transcript' | Should -Be 1
        Should -Invoke Start-Transcript -Times 1 -Exactly -ParameterFilter { $Path -like "$script:Folder*HyperV-Node_*.log" }
        (Get-HVConsoleMatch '^Log: .*HyperV-Node_\d{8}-\d{6}\.log$').Count | Should -Be 1
    }
    It 'when no log can be written the run still goes on and says so; no transcript is stopped' {
        Mock Start-Transcript { throw 'read only' }
        Mock Invoke-HyperVNode { 0 }
        Start-HyperVNode -Bound @{} -ScriptRoot $script:Folder | Should -Be 0
        (Get-HVConsoleMatch '^No log file could be written\.$').Count | Should -Be 1
        Get-HVCallCount 'Stop-Transcript' | Should -Be 0
    }
    It 'the count of empty answers starts at 0 with each run' {
        Set-HVEmptyAnswers 39
        Mock Invoke-HyperVNode { 0 }
        $null = Start-HyperVNode -Bound @{} -ScriptRoot $script:Folder
        Get-HVEmptyAnswers | Should -Be 0
    }
}
