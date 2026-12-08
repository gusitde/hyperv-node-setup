# Phase 1: safe to run again. On a host in the end state phase 1 reads the server, changes nothing and asks nothing.
# It prints the line "MEASURE rerun" with the count of changing calls.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $global:HVMeasure = @{ S4changes = 0 }
}
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1: safe to run again' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Set-HVDefaultAnswer 'yes'
        $script:Cfg = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }
    }
    AfterAll { [Console]::WriteLine("MEASURE rerun: changing calls on rerun = $($global:HVMeasure['S4changes']) (target 0)") }

    It 'phase 1 on a host in the end state: zero changing calls, no question, exit 0' {
        $out = @(Invoke-PhaseSetup -Cfg $script:Cfg)
        $out.Count | Should -Be 1
        $changes = @(Get-HVChangeCalls)
        $global:HVMeasure['S4changes'] += $changes.Count
        $changes.Count | Should -Be 0 -Because ($changes -join ', ')
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        $out[0] | Should -Be 0
        (Get-HVConsoleMatch '^  1\.[1-8] .* DONE ').Count | Should -Be 8 -Because 'every step but the verify was done already'
    }
    It 'a broken VM still ends phase 1 with exit 0 (the list is informational), no change, no question' {
        $global:HVWorld.VM.Version = '12.0'
        $out = @(Invoke-PhaseSetup -Cfg $script:Cfg)
        $global:HVMeasure['S4changes'] += @(Get-HVChangeCalls).Count
        $out[0] | Should -Be 0 -Because 'the readiness list is informational in phase 1'
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'through Invoke-HyperVNode -Phase 1 with a settings file: zero changing calls, no question, exit 0' {
        $json = Join-Path $TestDrive 'cfg.json'
        '{ "SwitchName": "ExtSwitch", "NetAdapterName": ["Port1"], "MigrationNetwork": "10.10.50.0/24" }' | Set-Content -LiteralPath $json
        $out = @(Invoke-HyperVNode -Bound @{ Phase = 1; ConfigFile = $json })
        $global:HVMeasure['S4changes'] += @(Get-HVChangeCalls).Count
        $out[0] | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'running twice in a row is the same: both runs change nothing' {
        $a = Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg)
        $b = Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg)
        $a | Should -Be $b
        $global:HVMeasure['S4changes'] += @(Get-HVChangeCalls).Count
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'a complete first run followed by a second run: the second run changes nothing' {
        Reset-HV -Kind 'running'
        Set-HVDefaultAnswer 'yes'
        $global:HVWorld.ReadyMode = $true
        $cfg = New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir $TestDrive); MigrationNetwork = '10.10.50.0/24' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 0
        $before = @(Get-HVChangeCalls).Count
        $before | Should -BeGreaterThan 0
        $global:HVCalls.Clear()
        $null = Invoke-PhaseSetup -Cfg $cfg
        $global:HVMeasure['S4changes'] += @(Get-HVChangeCalls).Count
        @(Get-HVChangeCalls).Count | Should -Be 0 -Because 'the server shows every step done, as the first run left it'
    }
    It 'an existing VM is kept as it is even when the ISO file is gone' {
        # was a defect (the ISO was checked although the VM exists); the script now checks it only when the VM is built
        $json = Join-Path $TestDrive 'cfg2.json'
        '{ "SwitchName": "ExtSwitch", "NetAdapterName": ["Port1"], "MigrationNetwork": "10.10.50.0/24", "IsoPath": "D:\\gone\\WS2022.iso" }' |
            Set-Content -LiteralPath $json
        $out = @(Invoke-HyperVNode -Bound @{ Phase = 1; ConfigFile = $json })
        $out[0] | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}
