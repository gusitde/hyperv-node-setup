# The VLAN of the test VM's network card (VMVlanId): its limits, the VM step, the plan line, the question of the wizard,
# the readiness check that reads it, and its default: the driver VLAN of the ports.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'VMVlanId: limits, the VM step and the plan' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'int 0..4094: <V> -> <Ok>' -ForEach @(
        @{ V = '0'; Ok = $true }, @{ V = '4094'; Ok = $true }, @{ V = '4095'; Ok = $false }, @{ V = '-1'; Ok = $false }, @{ V = 'x'; Ok = $false }
    ) {
        (Test-SettingValue -Spec (Get-SettingSpec 'VMVlanId') -Value $V).Ok | Should -Be $Ok
    }
    It 'a VM VLAN of 30 is set on the VM adapter in the VM step' {
        Invoke-HVPortsPhase @{ VMVlanId = 30 } | Should -Be 0
        Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -Exactly -ParameterFilter { $VMName -eq 'VM01' -and $Access -and $VlanId -eq 30 }
    }
    It 'VMVlanId 0: no VM VLAN call' {
        $null = Invoke-HVPortsPhase
        Get-HVCallCount 'Set-VMNetworkAdapterVlan' | Should -Be 0
    }
    It 'the VM line of the plan ends with <End>' -ForEach @(@{ V = 0; End = ', no VLAN' }, @{ V = 30; End = ', VLAN 30' }) {
        $null = Invoke-HVPortsDry @{ VMVlanId = $V }
        (Get-HVLineMatch ('^TODO 1\.8 VM: .*' + [regex]::Escape($End) + '$')).Count | Should -Be 1
    }
    It 'check 7 reads the VM VLAN: PASS names it, FAIL when VMVlanId differs, untagged is named' {
        Add-HVEndState -W $global:HVWorld
        $cfg = { param($v) New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24'; VMVlanId = $v } }
        $r = @(Get-ReadinessReport (& $cfg 0))
        $r.Count | Should -Be 12
        $r[6].Result | Should -Be 'PASS'
        $r[6].Detail | Should -Match 'untagged'
        $global:HVWorld.VMVlan = @([pscustomobject]@{ OperationMode = 'Access'; AccessVlanId = 30 })
        $r = @(Get-ReadinessReport (& $cfg 30))
        $r[6].Result | Should -Be 'PASS'
        $r[6].Detail | Should -Match 'VLAN 30'
        $r = @(Get-ReadinessReport (& $cfg 40))
        $r[6].Result | Should -Be 'FAIL'
        $r[6].Detail | Should -Match 'expected VLAN 40'
        $r = @(Get-ReadinessReport (& $cfg 0))
        $r[6].Result | Should -Be 'PASS'
        $r[6].Detail | Should -Match 'VLAN 30'
        $global:HVWorld.VMVlan = @([pscustomobject]@{ OperationMode = 'Untagged'; AccessVlanId = 0 })
        @(Get-ReadinessReport (& $cfg 30))[6].Result | Should -Be 'FAIL'
    }
}

Describe 'VMVlanId: asked by the wizard, and its default' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir (Get-HVFolder)
        $script:Cfg = New-HVQuestionsCfg
    }

    It 'the wizard asks it after GuestOS and before the version' {
        Enable-HVMarking
        $typed = @{ SwitchName = 'ExtSw'; GuestOS = 'Linux'; VMVlanId = '40'; IsoPath = $script:Iso }
        Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers (New-HVAnswerList $typed) | Should -Be 0
        $script:Cfg.VMVlanId | Should -Be 40
        $asked = @(Get-HVAskedKeys)
        $asked.IndexOf('GuestOS') | Should -BeGreaterThan -1
        $asked.IndexOf('VMVlanId') | Should -Be ($asked.IndexOf('GuestOS') + 1)
        $asked.IndexOf('TargetVersion') | Should -Be ($asked.IndexOf('VMVlanId') + 1)
        Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -Exactly -ParameterFilter { $VMName -eq 'VM01' -and $VlanId -eq 40 }
    }
    It 'file mode, VMVlanId not given: it is the VLAN of the ports with an INFO line, and the VM card gets it' {
        $global:HVWorld.Vlan = @{ Port1 = '20' }
        $cfg = New-HVPortsCfg
        Set-HVDefaultAnswer 'yes'
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 0
        $cfg.VMVlanId | Should -Be 20
        (Get-HVLineMatch '^INFO VMVlanId: VLAN 20 of the ports').Count | Should -Be 1
        Should -Invoke Set-VMNetworkAdapterVlan -Times 1 -Exactly -ParameterFilter { $VMName -eq 'VM01' -and $VlanId -eq 20 }
    }
    It 'file mode, VMVlanId given as 0: it stays 0, no INFO line' {
        $global:HVWorld.Vlan = @{ Port1 = '20' }
        $cfg = New-HVPortsCfg @{ VMVlanId = 0 }
        Set-HVDefaultAnswer 'yes'
        $null = Invoke-PhaseSetup -Cfg $cfg
        $cfg.VMVlanId | Should -Be 0
        (Get-HVLineMatch 'VMVlanId: VLAN').Count | Should -Be 0
        Should -Invoke Set-VMNetworkAdapterVlan -Times 0 -ParameterFilter { $VMName }
    }
    It 'wizard: the VLAN of the ports is the shown default of the question, Enter keeps it' {
        $global:HVWorld.Vlan = @{ Port1 = '20' }
        Enable-HVMarking
        Invoke-HVQuestionsRun -Cfg $script:Cfg -Answers (New-HVAnswerList @{ SwitchName = 'ExtSw'; IsoPath = $script:Iso }) | Should -Be 0
        @($global:HVPrompts | Where-Object { $_ -eq '  > [20]' }).Count | Should -Be 1
        $script:Cfg.VMVlanId | Should -Be 20
    }
    It 'no driver VLAN: the default stays 0' {
        $cfg = New-HVPortsCfg
        Set-HVDefaultAnswer 'yes'
        $null = Invoke-PhaseSetup -Cfg $cfg
        $cfg.VMVlanId | Should -Be 0
    }
}
