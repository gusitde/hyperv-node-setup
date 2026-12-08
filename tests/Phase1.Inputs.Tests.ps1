# Phase 1: what the plan checks about its inputs before any step: the ports with a driver VLAN, the switch by
# its exact name, the CPU and memory of the VM against this host, and the ISO (only when the VM is to be built).
# A session that can ask says yes to every question, a session that cannot ask shows the dry run. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1: the ports, the switch and the size of the VM' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Cfg = { param([hashtable]$Extra = @{}) New-HVCfg -Extra (@{ IsoPath = $script:Iso } + $Extra) }
    }

    It 'a port with VLAN ID 10 in its driver is accepted: the plan carries on and makes the switch' {
        $global:HVWorld.Vlan = @{ Port1 = '10' }
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg)) | Should -Be 0
        Get-HVCallCount 'New-VMSwitch' | Should -Be 1
    }
    It 'Get-SwitchState matches the name exactly, from the full list' {
        $other = [pscustomobject]@{ Name = 'ExtSwitch2'; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @() }
        $global:HVWorld.Switches = @($other)
        Get-SwitchState (New-HVCfg) | Should -Be 'absent'
        Should -Invoke Get-VMSwitch -ParameterFilter { $null -ne $Name } -Times 0
        $mine = [pscustomobject]@{ Name = 'ExtSwitch'; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @() }
        $global:HVWorld.Switches = @($mine)
        Get-SwitchState (New-HVCfg) | Should -Be 'ready'
    }
    It 'CpuCount above the logical processors: exit 1 in a dry run and with the questions, no change, nothing asked' {
        $global:HVWorld.Cpus = 8
        Set-HVCanAsk $false
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg @{ CpuCount = 16 })) | Should -Be 1
        Set-HVCanAsk $true
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg @{ CpuCount = 16 })) | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVLineMatch '^FAIL CpuCount 16 is more than the 8 logical processors').Count | Should -Be 2
    }
    It 'MemoryGB not less than the physical memory: exit 1 in both sessions' {
        $global:HVWorld.Ram = [int64]64GB
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg @{ MemoryGB = 64 })) | Should -Be 1
        Set-HVCanAsk $false
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg @{ MemoryGB = 100 })) | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^FAIL MemoryGB \d+ is not less than the 64 GB').Count | Should -Be 2
    }
    It 'CpuCount equal to the logical processors and memory below the total are fine' {
        $global:HVWorld.Cpus = 4; $global:HVWorld.Ram = [int64]16GB
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg @{ CpuCount = 4; MemoryGB = 8 })) | Should -Be 0
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
}

Describe 'Phase 1: the ISO is checked only when the VM is to be built' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
    }

    It 'a bad ISO and no VM: FAIL line, exit 1, in a dry run and with the questions, no change' {
        $bad = Join-Path $TestDrive 'nothere.iso'
        Set-HVCanAsk $false
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $bad })) | Should -Be 1
        Set-HVCanAsk $true
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $bad })) | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^FAIL 1\.7 ISO').Count | Should -Be 2
    }
    It 'a bad ISO through Invoke-HyperVNode with the VM existing: exit 0' {
        Reset-HV -Kind 'ended'
        Set-HVCanAsk $false
        $given = @{ SwitchName = 'ExtSwitch'; MigrationNetwork = '10.10.50.0/24'; IsoPath = 'D:\gone.iso' }
        @(Invoke-HyperVNode -Bound $given)[0] | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'a bad ISO through Invoke-HyperVNode and no VM: exit 1' {
        Set-HVCanAsk $false
        $given = @{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = 'D:\gone.iso' }
        @(Invoke-HyperVNode -Bound $given)[0] | Should -Be 1
    }
}
