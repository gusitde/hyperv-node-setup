# Phase 1 over a remote session (RDP, PowerShell remoting): a switch step that would cut the network of the session
# stops the phase before its first step with a FAIL, in a session that can ask; in a session that cannot ask (the dry
# run) it is a WARN. Ports without the host's address are fine, and so is a finish with no host card.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1: the switch step in a remote session' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $global:HVRemote = $true
    }

    It 'switch to be made on ports with the host address, over RDP: the dry run warns' {
        Invoke-HVPortsDry | Should -Be 0
        (Get-HVLineMatch "^WARN 1\.6 Switch: this server's own network").Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'the same in a session that can ask: FAIL, exit 1 before the first step, no change, no question' {
        Invoke-HVPortsPhase | Should -Be 1
        (Get-HVLineMatch "^FAIL 1\.6 Switch: this server's own network").Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'ports without a host address are fine over a remote session' {
        $global:HVWorld.IPs = @()
        Invoke-HVPortsPhase | Should -Be 0
        Get-HVCallCount 'New-VMSwitch' | Should -Be 1
    }
}

Describe 'Phase 1: a VLAN move to finish in a remote session' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Add-HVEndState -W $global:HVWorld
        Set-HVHalfDoneVlanMove
        $global:HVRemote = $true
        $script:Move = @{ MigrationNetwork = '10.10.50.0/24' }
    }

    It 'with a host card on the switch: the dry run only warns, a session that can ask is refused (exit 1, no change)' {
        Invoke-HVPortsDry $script:Move | Should -Be 0
        (Get-HVLineMatch "^WARN 1\.6 Switch: this server's own network").Count | Should -Be 1
        Set-HVCanAsk $true
        Invoke-HVPortsPhase $script:Move | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'with no host card on the switch the finish is not refused' {
        $global:HVWorld.HostCards = @()
        $global:HVWorld.VirtAdapters = @()
        Invoke-HVPortsPhase $script:Move | Should -Be 0
        Get-HVCallCount 'Set-NetAdapterAdvancedProperty' | Should -Be 1
    }
}

Describe 'Test-RemoteSession' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'is true for the RDP session name and false for the console (the real function)' {
        $text = Get-HVSourceText
        $m = [regex]::Match($text, '(?s)function Test-RemoteSession \{.*?\r?\n\}\r?\n')
        . ([scriptblock]::Create($m.Value.Replace('function Test-RemoteSession', 'function Test-RemoteSessionReal')))
        $old = $env:SESSIONNAME
        try {
            $env:SESSIONNAME = 'RDP-Tcp#3'
            Test-RemoteSessionReal | Should -BeTrue
            $env:SESSIONNAME = 'Console'
            Test-RemoteSessionReal | Should -BeFalse
        }
        finally { $env:SESSIONNAME = $old }
    }
}
