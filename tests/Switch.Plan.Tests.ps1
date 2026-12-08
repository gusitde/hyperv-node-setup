# Step 1.6 in the dry run and in the head of the step: the notes on what happens to the chosen ports (the team, the
# VLAN that leaves the drivers, a second address on its own host card), the team warning, and for two ports the
# sentence that both physical switch ports must carry the same VLANs and that the gateway is tested through each.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Switch plan: the notes of the dry run' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Set-HVCanAsk $false
        $script:Dry = { param([hashtable]$Extra = @{}) $null = Get-HVExit (Invoke-PhaseSetup -Cfg (Get-HVSwitchCfg (Get-HVTeamExtra $Extra))) }
    }

    It 'one address: the TODO line carries the notes in order, no second-card note' {
        Set-HVTeamOneAddress
        & $script:Dry
        $l = @(Get-HVLineMatch '^TODO 1\.6 Switch: create')
        $l.Count | Should -Be 1
        $tail = "; the two ports make one team \(SET\): both physical switch ports must carry the same VLANs; the gateway is tested through each port" +
            "; the host's VLAN 125 moves from the driver of Port1 to its virtual card" +
            "; the driver VLAN of Port2 \(50\) goes to 0 \(the VM card carries VLAN \d+\)" +
            "; then the host's address and gateway must answer$"
        $l[0] | Should -Match $tail
        $l[0] | Should -Not -Match 'own host card'
    }
    It 'a team of two ports: the dry run says both physical switch ports must carry the same VLANs and the gateway is tested through each' {
        & $script:Dry
        (Get-HVLineMatch '^TODO 1\.6 Switch: create .*both physical switch ports must carry the same VLANs; the gateway is tested through each port').Count |
            Should -Be 1
    }
    It 'one port: that sentence is not in the dry run' {
        $null = Get-HVExit (Invoke-PhaseSetup -Cfg (Get-HVSwitchCfg @{ NetAdapterName = @('Port1') }))
        (Get-HVLineMatch '^TODO 1\.6 Switch: create').Count | Should -Be 1
        (Get-HVLineMatch 'must carry the same VLANs').Count | Should -Be 0
        (Get-HVLineMatch 'tested through each port').Count | Should -Be 0
    }
    It 'two addresses: the second address moves to its own host card with its VLAN' {
        Set-HVTeamTwoAddresses
        & $script:Dry
        $l = @(Get-HVLineMatch '^TODO 1\.6 Switch: create')
        $moves = "the address of Port2 \(192.168.1.10\) moves to its own host card 'vEthernet \(Port2\)' with VLAN 50"
        $l[0] | Should -Match "$moves; then the host's address and gateway must answer"
    }
    It 'a team of different cards: a WARN after the TODO line' {
        $W = $global:HVWorld
        $W.Adapters[1].InterfaceDescription = 'Other Vendor 25G'
        $W.HwInfo[1].InterfaceDescription = 'Other Vendor 25G'
        & $script:Dry
        $c = @($global:HVLines)
        $i = [array]::FindIndex($c, [Predicate[object]] { param($x) "$x" -match '^TODO 1\.6 Switch: create' })
        $i | Should -BeGreaterThan -1
        $c[$i + 1] | Should -Match '^WARN 1\.6 Switch: the team ports are not the same card model and speed'
    }
    It 'a dry run changes nothing' {
        & $script:Dry
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Set-VMNetworkAdapterTeamMapping' | Should -Be 0
    }
}

Describe 'Switch plan: before Hyper-V runs' {
    BeforeEach {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        Set-HVCanAsk $false
    }

    It 'the INFO line and then the WARN for a team of different cards' {
        $W = $global:HVWorld
        $W.Adapters[1].InterfaceDescription = 'Other Vendor 25G'
        $W.HwInfo[1].InterfaceDescription = 'Other Vendor 25G'
        $null = Get-HVExit (Invoke-PhaseSetup -Cfg (Get-HVSwitchCfg (Get-HVTeamExtra)))
        $c = @($global:HVLines)
        $i = [array]::FindIndex($c, [Predicate[object]] { param($x) "$x" -match "^INFO 1\.6 Switch: 'ExtSwitch' on" })
        $i | Should -BeGreaterThan -1
        $c[$i + 1] | Should -Match '^WARN 1\.6 Switch: the team ports are not the same card model'
    }
    It 'the INFO line of two ports carries the sentence on the VLANs and the gateway test' {
        $null = Get-HVExit (Invoke-PhaseSetup -Cfg (Get-HVSwitchCfg (Get-HVTeamExtra)))
        $text = 'both physical switch ports must carry the same VLANs; the gateway is tested through each port'
        (Get-HVLineMatch "^INFO 1\.6 Switch: 'ExtSwitch' on .*$text").Count | Should -Be 1
    }
}

Describe 'Switch plan: the head of the step' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSwitch
    }

    It 'two ports: the What of step 1.6 says both physical switch ports must carry the same VLANs and the gateway is tested through each' {
        Set-HVTeamOneAddress
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 0
        (Get-HVConsoleMatch 'both physical switch ports must carry the same VLANs; the gateway is tested through each port').Count |
            Should -BeGreaterThan 0
        (Get-HVConsoleMatch "makes the external virtual switch 'ExtSwitch' on Port1 \(.*\), Port2 \(").Count | Should -Be 1
    }
    It 'one port: the head has no such sentence' {
        Invoke-HVSwitchPhase @{ NetAdapterName = @('Port1') } | Should -Be 0
        (Get-HVConsoleMatch 'makes the external virtual switch').Count | Should -Be 1
        (Get-HVConsoleMatch 'must carry the same VLANs').Count | Should -Be 0
    }
    It 'the head names the command, the mark of the network drop and the undo of 120 s' {
        Invoke-HVSwitchPhase (Get-HVTeamExtra) | Should -Be 0
        (Get-HVConsoleMatch 'THE NETWORK DROPS FOR SOME SECONDS').Count | Should -Be 1
        (Get-HVConsoleMatch 'New-VMSwitch \(-EnableEmbeddedTeaming for two ports\)').Count | Should -Be 1
        (Get-HVConsoleMatch 'If the network of the host does not come back within 120 seconds, the switch is removed again').Count | Should -Be 1
    }
}
