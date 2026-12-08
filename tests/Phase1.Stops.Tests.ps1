# Phase 1: where the phase ends before or in the middle of its steps: the Hyper-V role and the
# restart, a failing step, and the settings the server cannot take. A session that can ask says yes to every question.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1: the Hyper-V role and the restart' {
    BeforeEach {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        Set-HVDefaultAnswer 'yes'
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    It 'Hyper-V role Available: Install-WindowsFeature, exit 10, no VM command at all' {
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 10
        Should -Invoke Install-WindowsFeature -Times 1 -Exactly -ParameterFilter { $Name -contains 'Hyper-V' -and $IncludeManagementTools }
        foreach ($n in 'New-VM', 'Set-VM', 'Set-VMProcessor', 'Add-VMDvdDrive', 'Set-VMDvdDrive', 'Set-VMFirmware', 'New-VMSwitch', 'Set-VMHost',
            'Enable-VMMigration', 'Copy-IsoToDataVolume', 'Restart-Computer') {
            Get-HVCallCount $n | Should -Be 0 -Because $n
        }
        $global:HVWorld.FeatureState | Should -Be 'InstallPending'
        (Get-HVConsoleMatch '1\.5 +Host settings +LEFT').Count | Should -Be 1
        (Get-HVLineMatch '^WARN Windows must restart for Hyper-V').Count | Should -Be 1
    }
    It 'the restart is not needed (RestartNeeded No): the role runs at once and phase 1 goes on with a second pass, exit 0' {
        $global:HVWorld.RestartNeeded = 'No'
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 0
        (Get-HVLineMatch '^INFO Hyper-V runs now, without a restart').Count | Should -Be 1
        Get-HVCallCount 'Restart-Computer' | Should -Be 0
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
    It 'role Available with RestartIfNeeded restarts the computer once' {
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso; RestartIfNeeded = $true }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 10
        Get-HVCallCount 'Restart-Computer' | Should -Be 1
    }
    It 'role RestartPending with nothing else to do: exit 10, nothing changed, no question' {
        Reset-HV -Kind 'ended'
        $global:HVWorld.Hypervisor = $false
        Set-HVDefaultAnswer 'yes'
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 10
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'after the restart the phase goes on at 1.5 and the role is not installed again' {
        $null = Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso }))
        Complete-HVRestart
        $global:HVCalls.Clear()
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Iso })) | Should -Be 0
        Get-HVCallCount 'Install-WindowsFeature' | Should -Be 0
        Get-HVCallCount 'Initialize-Disk' | Should -Be 0 -Because 'the data volume exists since the first run'
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
}

Describe 'Phase 1: a step that fails, and settings the server cannot take' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Set-HVDefaultAnswer 'yes'
        $script:Iso = New-HVIso -Dir $TestDrive
        $script:Cfg = { param([hashtable]$Extra = @{}) New-HVCfg -Extra (@{ IsoPath = $script:Iso } + $Extra) }
    }

    It 'a failing step ends with exit 3, names the step, and the steps after it are not run' {
        Mock New-VMSwitch { Add-HVCall 'New-VMSwitch'; throw 'switch refused' }
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg)) | Should -Be 3
        (Get-HVLineMatch '^FAIL Step 1\.6 Switch failed: the switch could not be made \(switch refused\)').Count | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 0
        (Get-HVConsoleMatch '^  1\.6 +Switch +FAIL +\d\d:\d\d').Count | Should -Be 1
        (Get-HVConsoleMatch '1\.8 +Test VM +LEFT').Count | Should -Be 1
    }
    It 'a step that ran but whose result is not there fails: the format works but the volume does not appear' {
        Mock Format-Volume { Add-HVCall 'Format-Volume' }
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg)) | Should -Be 3
        (Get-HVLineMatch '^FAIL Step 1\.2 Storage failed: the step ran, but its result is not there').Count | Should -Be 1
        Get-HVCallCount 'Set-VMHost' | Should -Be 0
    }
    It 'a format that fails three times stops the phase with exit 3 and says the partition was made' {
        $global:HVWorld.FormatFails = 3
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg)) | Should -Be 3
        (Get-HVLineMatch 'the partition on disk 1 was made, but formatting it failed three times').Count | Should -Be 1
        Get-HVCallCount 'Format-Volume' | Should -Be 3
    }
    It 'a network card that does not exist stops the run before the go question' {
        $code = Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg @{ NetAdapterName = @('NoSuchNic') }))
        $code | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'a network card already used by another switch is refused' {
        $other = [pscustomobject]@{ Name = 'Other'; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @('Intel X710 #1') }
        $global:HVWorld.Switches = @($other)
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg)) | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'a switch of this name that is not External stops the run' {
        $global:HVWorld.Switches = @([pscustomobject]@{ Name = 'ExtSwitch'; SwitchType = 'Internal'; NetAdapterInterfaceDescriptions = @() })
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg)) | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'a TargetVersion the host cannot make stops the run before any change' {
        $global:HVWorld.Versions = @('8.0', '9.0')
        Get-HVExit (Invoke-PhaseSetup -Cfg (& $script:Cfg)) | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch '^FAIL This host cannot create VMs of configuration version 10.0').Count | Should -Be 1
    }
}
