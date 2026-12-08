# Step 1.6: the check after the step (Test-SetupSwitch) reads the server again: the switch is there as External,
# a port of this server is bound to it, and no driver of those ports still tags a VLAN.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Switch: the check after the step' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        $script:State = [pscustomobject]@{ Cfg = (New-HVCfg) }
    }

    It 'a new switch on Port1 with no driver VLAN is Ok and the text names the port' {
        $r = Test-SetupSwitch -State $script:State
        $r.Ok | Should -BeTrue
        $r.Text | Should -Be "'ExtSwitch' is an External switch on Port1; no driver VLAN is left on its port(s)"
    }
    It 'a team: both ports are named' {
        $global:HVWorld.Switches[0].NetAdapterInterfaceDescriptions = @('Intel X710 #1', 'Intel X710 #2')
        $r = Test-SetupSwitch -State $script:State
        $r.Ok | Should -BeTrue
        $r.Text | Should -Match 'on Port1 and Port2;'
    }
    It 'a driver VLAN still set on a bound port is not Ok and names the port' {
        $global:HVWorld.Vlan = @{ Port1 = '20' }
        $r = Test-SetupSwitch -State $script:State
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'a VLAN is still set in the driver of Port1'
    }
    It 'a VLAN on a port that is not bound to the switch does not count' {
        $global:HVWorld.Vlan = @{ Port2 = '50' }
        (Test-SetupSwitch -State $script:State).Ok | Should -BeTrue
    }
    It 'no port bound to the switch is not Ok' {
        $global:HVWorld.Switches[0].NetAdapterInterfaceDescriptions = @()
        $r = Test-SetupSwitch -State $script:State
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be "no port of this server is bound to the switch 'ExtSwitch'"
    }
    It 'a switch that is not there is not Ok' {
        $global:HVWorld.Switches = @()
        $r = Test-SetupSwitch -State $script:State
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be "the switch 'ExtSwitch' is absent"
    }
    It 'a switch that is not External is not Ok' {
        $global:HVWorld.Switches[0].SwitchType = 'Internal'
        (Test-SetupSwitch -State $script:State).Text | Should -Be "the switch 'ExtSwitch' is wrongtype"
    }
}

Describe 'Switch: a driver VLAN that cannot be cleared fails the step by its check' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $global:HVWorld.Vlan = @{ Port1 = '20' }
        Mock Set-NetAdapterAdvancedProperty { Add-HVCall 'Set-NetAdapterAdvancedProperty' }
    }

    It 'the write of 0 does nothing: the step ran, the check says the VLAN is still set, exit 3' {
        Invoke-HVSwitchPhase | Should -Be 3
        (Get-HVLineMatch '^FAIL Step 1\.6 Switch failed: .*a VLAN is still set in the driver of Port1').Count | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 0
    }
}
