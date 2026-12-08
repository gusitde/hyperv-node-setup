# The PowerShell modules the run needs: a missing command ends the run before anything else (the SERVER check), and a
# missing Hyper-V command on a host with the role installed becomes step 1.4 (add the Hyper-V PowerShell module).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Preflight: the PowerShell modules' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'a missing module command: exit 1, the module named, zero changing calls, nothing asked' {
        Hide-HVCommand 'Get-NetRoute'
        Get-HVExit (Invoke-HyperVNode -Bound @{}) | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVLineMatch 'FAIL PowerShell modules missing on this computer: NetTCPIP \(Get-NetRoute\)').Count | Should -Be 1
        Get-HVCallCount 'Get-CimInstance' | Should -Be 0 -Because 'it stops before anything else'
    }
    It 'every command of both lists has a stub (so the other tests are not hit by this check)' {
        foreach ($m in $script:RequiredCommands.Keys) {
            foreach ($c in $script:RequiredCommands[$m]) { Get-Command -Name $c -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty -Because $c }
        }
        foreach ($c in $script:HyperVCommands) { Get-Command -Name $c -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty -Because $c }
    }
}

Describe 'Phase 1, step 1.4: a Hyper-V command is missing on a host with the role' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Hide-HVCommand 'Get-VMNetworkAdapterVlan'
        Install-HVMocksExtraPorts -ModuleBack
    }

    It 'the role is NoModule and the plan step 1.4 adds the module, a dry run changes nothing' {
        Get-HyperVRoleState | Should -Be 'NoModule'
        Invoke-HVPortsDry @{ MigrationNetwork = '10.10.50.0/24' } | Should -Be 0
        (Get-HVLineMatch '^TODO 1\.4 Hyper-V: add the Hyper-V PowerShell module').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'in a session that can ask and says yes, the Hyper-V-PowerShell feature is installed' {
        $null = Invoke-HVPortsPhase @{ MigrationNetwork = '10.10.50.0/24' }
        Should -Invoke Install-WindowsFeature -Times 1 -Exactly -ParameterFilter { $Name -contains 'Hyper-V-PowerShell' }
    }
}
