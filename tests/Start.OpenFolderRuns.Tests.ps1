# A folder of the wizard that others than administrators can change (2.0.1 after the second review). Phase 1, phase 2 and
# "Prepare the test VM for a move" do not start from it: exit code 1, the FAIL line, no change, no question. The same runs
# without a finding go on and change the server, so the refusal is the folder's. Phase 3, phase 4 and -CheckReady go on with
# the WARN only. The findings come from the world (key OpenWriters). ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Finding = 'BUILTIN\Users may write to the folder itself'
    $script:OpenWarn = '^WARN Accounts other than the administrators group, the system and the account that runs the wizard can change '
    # The host for one run: a host where Hyper-V runs (phase 1), a finished host with a cluster (phase 2), a finished host whose
    # test VM still has its ISO (the preparation). Every question is answered yes. Returns the settings of the run.
    function script:Initialize-OpenRun {
        param([string]$Run)
        $kind = 'ended'
        if ($Run -eq 'setup') { $kind = 'running' }
        Reset-HV -Kind $kind
        Install-HVMocks
        Set-HVDefaultAnswer 'yes'
        if ($Run -eq 'link') { Add-HVCluster -W $global:HVWorld }
        $global:HVWorld.Dvds = @([pscustomobject]@{ Path = 'V:\ISO\WS2022.iso'; ControllerNumber = 0; ControllerLocation = 1 })
        $iso = New-HVIso -Dir (Get-HVFolder)
        return (New-HVCfg -Extra @{ IsoPath = $iso; ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24' })
    }
    function script:Invoke-OpenRun {
        param([string]$Run, $Cfg)
        if ($Run -eq 'setup') { return (Get-HVExit (Invoke-PhaseSetup -Cfg $Cfg)) }
        if ($Run -eq 'link') { return (Get-HVExit (Invoke-PhaseLink -Cfg $Cfg)) }
        return (Get-HVExit (Invoke-PrepareMove -Cfg $Cfg))
    }
    function script:Get-OpenFail {
        param([string]$What)
        return ('^FAIL ' + [regex]::Escape($What) + ' is not started: accounts other than the administrators group, the system and the ' +
            'account that runs the wizard can change the folder of the wizard \(' +
            [regex]::Escape((Get-ScriptFolder)) + '\), and what is saved there steers the next run\. Copy the folder from the zip again to ' +
            'C:\\Program Files\\HyperV-Node-Setup and start the wizard there; take a saved file along only after you have read it\. ' +
            'Nothing was changed\.$')
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'An open folder: what changes the server or Active Directory does not start' {
    It '<What>: exit code 1, the FAIL line, no change, no question' -ForEach @(
        @{ What = 'Phase 1'; Run = 'setup' }, @{ What = 'Phase 2'; Run = 'link' }, @{ What = 'The preparation of the test VM'; Run = 'prepare' }
    ) {
        $cfg = Initialize-OpenRun -Run $Run
        $global:HVWorld.OpenWriters = @($script:Finding)
        Invoke-OpenRun -Run $Run -Cfg $cfg | Should -Be 1
        (Get-HVLineMatch (Get-OpenFail -What $What)).Count | Should -Be 1
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It '<What> without a finding: the same run goes on and changes something (exit code <Code>)' -ForEach @(
        @{ What = 'Phase 1'; Run = 'setup'; Code = 0 }, @{ What = 'Phase 2'; Run = 'link'; Code = 0 }
        @{ What = 'The preparation of the test VM'; Run = 'prepare'; Code = 0 }
    ) {
        $cfg = Initialize-OpenRun -Run $Run
        Invoke-OpenRun -Run $Run -Cfg $cfg | Should -Be $Code
        (Get-HVLineMatch 'is not started').Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -BeGreaterThan 0
    }
    It 'through the launcher (-Phase 1): the WARN at the start, then the FAIL, exit code 1, no change' {
        $null = Initialize-OpenRun -Run 'setup'
        $global:HVWorld.OpenWriters = @($script:Finding)
        Get-HVExit (Invoke-HyperVNode -Bound @{ Phase = 1; SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1') }) | Should -Be 1
        $text = @($global:HVLines)
        $warn = [array]::FindIndex($text, [Predicate[string]] { param($l) $l -match $script:OpenWarn })
        $fail = [array]::FindIndex($text, [Predicate[string]] { param($l) $l -match '^FAIL Phase 1 is not started' })
        $warn | Should -BeGreaterOrEqual 0
        $fail | Should -BeGreaterThan $warn
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}

Describe 'An open folder: what only reads goes on with the WARN' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $global:HVWorld.OpenWriters = @($script:Finding)
        $script:Bound = @{ ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24'; DriveLetter = 'V'; SwitchName = 'ExtSwitch'
            NetAdapterName = @('Port1') }
    }

    It 'phase 3 and then phase 4: both complete, each run with the WARN and without a refusal' {
        Get-HVExit (Invoke-HyperVNode -Bound (@{ Phase = 3 } + $script:Bound)) | Should -Be 0
        (Get-HVLineMatch '^OK Phase 3 is complete').Count | Should -Be 1
        (Get-HVLineMatch $script:OpenWarn).Count | Should -Be 1
        Clear-HVRun
        Get-HVExit (Invoke-HyperVNode -Bound (@{ Phase = 4 } + $script:Bound)) | Should -Be 0
        (Get-HVLineMatch '^OK Phase 4 is complete').Count | Should -Be 1
        (Get-HVLineMatch $script:OpenWarn).Count | Should -Be 1
        (Get-HVLineMatch 'is not started').Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.report.html') | Should -BeTrue
    }
    It '-CheckReady: the readiness list, exit code 0, with the WARN and without a refusal' {
        $out = @(Invoke-HyperVNode -Bound @{ CheckReady = [switch]$true; SwitchName = 'ExtSwitch'; MigrationNetwork = '10.10.50.0/24' })
        Get-HVExit $out | Should -Be 0
        (Get-HVConsoleMatch '==== READY TO MOVE\? ').Count | Should -Be 1
        (Get-HVLineMatch $script:OpenWarn).Count | Should -Be 1
        (Get-HVLineMatch 'is not started').Count | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}
