# The first-page entries "Check the test VM" and "Prepare the test VM for a move". The preparation is
# three steps, each asked: M.1 the ISO leaves the VM, M.2 the VM boots from its disk, M.3 the readiness list.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Check the test VM' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
    }

    It 'CheckReady through Invoke-HyperVNode returns 0 on a ready host and changes nothing' {
        $out = @(Invoke-HyperVNode -Bound @{ CheckReady = [switch]$true; SwitchName = 'ExtSwitch'; MigrationNetwork = '10.10.50.0/24' })
        $out[0] | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'CheckReady when Hyper-V is not running is exit 1' {
        Reset-HV -Kind 'blank'
        @(Invoke-HyperVNode -Bound @{ CheckReady = [switch]$true })[0] | Should -Be 1
        (Get-HVLineMatch '^FAIL Hyper-V is not running on this host: phase 1 first').Count | Should -Be 1
    }
    It 'the first-page entry "Check" ends with the list and goes back to the page' {
        Set-HVAnswers @('7', '', '10')
        Get-HVExit (Invoke-HyperVNode -Bound @{ MigrationNetwork = '10.10.50.0/24' }) | Should -Be 0
        (Get-HVConsoleMatch '==== READY TO MOVE\? ').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}

Describe 'Prepare the test VM for a move' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Set-HVDefaultAnswer 'yes'
        $global:HVWorld.Dvds = @([pscustomobject]@{ Path = 'V:\ISO\WS2022.iso'; ControllerNumber = 0; ControllerLocation = 1 })
        $script:Cfg = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }
    }

    It 'with a yes to each step it removes the ISO and puts the disk first when the VM is off' {
        Get-HVExit (Invoke-PrepareMove -Cfg $script:Cfg) | Should -Be 0
        Should -Invoke Set-VMDvdDrive -Times 1 -Exactly -ParameterFilter { $ControllerNumber -eq 0 -and $ControllerLocation -eq 1 -and -not $Path }
        Should -Invoke Set-VMFirmware -Times 1 -Exactly -ParameterFilter { $null -ne $FirstBootDevice }
        Get-HVCallCount 'Read-Answer' | Should -Be 2 -Because 'M.1 and M.2 are asked; M.3 only reads'
        $global:HVWorld.Dvds[0].Path | Should -BeNullOrEmpty
        $global:HVWorld.BootFirst.Path | Should -Be $global:HVWorld.HardDisks[0].Path
        (Get-VMFirmware -VMName 'VM01').BootOrder[0].Device.Path | Should -Be $global:HVWorld.HardDisks[0].Path
    }
    It 'the steps are checked by reading the VM again, and the ready list ends the preparation' {
        $null = Invoke-PrepareMove -Cfg $script:Cfg
        (Get-HVLineMatch '^OK checked: the DVD drive of VM01 is empty').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: the first boot device is the disk V:\\Hyper-V').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: 12 checks read: 12 PASS, 0 WARN, 0 FAIL').Count | Should -Be 1
    }
    It 'a no to the first step changes nothing and returns 2' {
        Set-HVDefaultAnswer 'no'
        Get-HVExit (Invoke-PrepareMove -Cfg $script:Cfg) | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVConsoleMatch '^  M\.1 +ISO out of the VM +STOP').Count | Should -Be 1
    }
    It 'a no to the boot step skips it: the ISO is out, the boot order stays, the list still runs, exit 0' {
        Set-HVAnswers @('y', 'n')
        Get-HVExit (Invoke-PrepareMove -Cfg $script:Cfg) | Should -Be 0
        Get-HVCallCount 'Set-VMDvdDrive' | Should -Be 1
        Get-HVCallCount 'Set-VMFirmware' | Should -Be 0
        (Get-HVConsoleMatch '^  M\.2 +Boot from the disk +SKIP').Count | Should -Be 1
    }
    It 'a running VM keeps its boot order' {
        $global:HVWorld.VM.State = 'Running'
        $null = Invoke-PrepareMove -Cfg $script:Cfg
        Get-HVCallCount 'Set-VMDvdDrive' | Should -Be 1
        Get-HVCallCount 'Set-VMFirmware' | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 1
        (Get-HVLineMatch '^INFO M\.2 Boot from the disk: not done, the VM is running: its boot order stays').Count | Should -Be 1
    }
    It 'a running VM with an empty DVD drive has nothing to do: exit 0, no question, no change' {
        $global:HVWorld.VM.State = 'Running'
        $global:HVWorld.Dvds = @([pscustomobject]@{ Path = $null; ControllerNumber = 0; ControllerLocation = 1 })
        Get-HVExit (Invoke-PrepareMove -Cfg $script:Cfg) | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'a boot device that the VM does not show first fails the step M.2' {
        Mock Get-VMFirmware { [pscustomobject]@{ BootOrder = @([pscustomobject]@{ Device = [pscustomobject]@{ Path = 'V:\ISO\other.iso' } }) } }
        Get-HVExit (Invoke-PrepareMove -Cfg $script:Cfg) | Should -Be 3
        (Get-HVLineMatch '^FAIL Step M\.2 Boot from the disk failed: the step ran, but its result is not there').Count | Should -Be 1
    }
    It 'no VM of that name: exit 1' {
        $global:HVWorld.VM = $null
        Get-HVExit (Invoke-PrepareMove -Cfg $script:Cfg) | Should -Be 1
        (Get-HVLineMatch '^FAIL There is no VM named VM01').Count | Should -Be 1
    }
    It 'Hyper-V not running: exit 1' {
        Reset-HV -Kind 'blank'
        Get-HVExit (Invoke-PrepareMove -Cfg $script:Cfg) | Should -Be 1
    }
    It 'the first-page entry "Prepare" runs the three steps and goes back to the page' {
        Set-HVDefaultAnswer ''
        Set-HVAnswers @('8', 'y', 'y', '', '10')
        Get-HVExit (Invoke-HyperVNode -Bound @{ MigrationNetwork = '10.10.50.0/24' }) | Should -Be 0
        @(Get-HVChangeCalls) -join ',' | Should -Be 'Set-VMDvdDrive,Set-VMFirmware'
    }
}
