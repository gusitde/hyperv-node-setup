# Port names in the settings and in the wizard: the list of ports is split on , and ;, a port is found by its old or new
# name, and a name held by another adapter is settled before the wizard marks the ports. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Port names: the settings and the port selection' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'New-NodeConfig splits NetAdapterName entries on , and ;' {
        @((New-NodeConfig -Values ([ordered]@{ NetAdapterName = '1,2' })).NetAdapterName) | Should -Be @('1', '2')
        @((New-NodeConfig -Values ([ordered]@{ NetAdapterName = @('1;2', '3') })).NetAdapterName) | Should -Be @('1', '2', '3')
        @((New-NodeConfig -Values ([ordered]@{ NetAdapterName = @('Port1') })).NetAdapterName) | Should -Be @('Port1')
    }
    It 'Resolve-PortSelection: a map entry matches on its New name too, then finds the row by MAC' {
        $plan = @(Get-PortPlan)
        $map = @([pscustomobject]@{ Old = 'LAN A'; New = 'Port7'; Mac = $plan[0].Mac })
        (Resolve-PortSelection -Tokens @('Port7') -Plan $plan -Map $map).Targets | Should -Be @($plan[0].Target)
        (Resolve-PortSelection -Tokens @('LAN A') -Plan $plan -Map $map).Targets | Should -Be @($plan[0].Target)
        (Resolve-PortSelection -Tokens @('Port7') -Plan $plan).Error | Should -Match 'not a port'
    }
}

Describe 'Port names: a held name is settled before the wizard' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    It 'the list shows the name the port keeps, with the new hint; the switch is made on that port' {
        $W = $global:HVWorld
        $W.Adapters = @((New-HVNic -Name 'Ethernet 1' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'),
            (New-HVNic -Name 'Ethernet 2' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
        $W.VirtAdapters = @((New-HVNic -Name 'Port1' -Index 40 -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-01' -Pnp 'ROOT\VMS_MP'))
        $cfg = New-HVQuestionsCfg
        Enable-HVMarking @('1', 'Enter')
        Invoke-HVQuestionsRun -Cfg $cfg -Answers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso }) | Should -Be 0
        @($cfg.NetAdapterName) | Should -Be @('Ethernet 1')
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $NetAdapterName -contains 'Ethernet 1' }
        (Get-HVLineMatch 'uninstall that greyed-out adapter').Count | Should -BeGreaterThan 0
    }
}
