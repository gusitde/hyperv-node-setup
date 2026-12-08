# Test-RemoteSession (the real function): is this a session over the network (the switch step drops the network
# for some seconds, so it must be run from the server's own screen)? Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    Import-HVRealFunction 'Test-RemoteSession'
}
AfterAll {
    Remove-Item 'function:global:Test-RemoteSessionReal' -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Test-RemoteSession: the glass session decides, SESSIONNAME only when it cannot be read' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:TsPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server'
        $script:Me = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
        $script:OldSn = $env:SESSIONNAME
    }
    AfterEach { $env:SESSIONNAME = $script:OldSn }

    It 'PSSenderInfo means remote' {
        $PSSenderInfo = 'x'
        Test-RemoteSessionReal | Should -BeTrue
    }
    It 'the glass session id equal to this process session: not remote, whatever SESSIONNAME says' {
        $global:HVWorld.Reg = @{ $script:TsPath = [pscustomobject]@{ GlassSessionId = $script:Me } }
        $env:SESSIONNAME = 'RDP-Tcp#3'
        Test-RemoteSessionReal | Should -BeFalse
    }
    It 'a glass session id that differs from this process session: remote, even if SESSIONNAME is Console' {
        $global:HVWorld.Reg = @{ $script:TsPath = [pscustomobject]@{ GlassSessionId = ($script:Me + 1) } }
        $env:SESSIONNAME = 'Console'
        Test-RemoteSessionReal | Should -BeTrue
    }
    It 'no value: SESSIONNAME decides' {
        $env:SESSIONNAME = 'RDP-Tcp#3'
        Test-RemoteSessionReal | Should -BeTrue
        $env:SESSIONNAME = 'Console'
        Test-RemoteSessionReal | Should -BeFalse
    }
    It 'a value that is not an integer: SESSIONNAME decides' {
        $global:HVWorld.Reg = @{ $script:TsPath = [pscustomobject]@{ GlassSessionId = 'abc' } }
        $env:SESSIONNAME = 'RDP-Tcp#1'
        Test-RemoteSessionReal | Should -BeTrue
        $env:SESSIONNAME = 'Console'
        Test-RemoteSessionReal | Should -BeFalse
    }
    It 'an error reading the value: SESSIONNAME decides' {
        Mock Get-ItemProperty { throw 'no such value' }
        $env:SESSIONNAME = 'Console'
        Test-RemoteSessionReal | Should -BeFalse
        $env:SESSIONNAME = 'RDP-Tcp#2'
        Test-RemoteSessionReal | Should -BeTrue
    }
}
