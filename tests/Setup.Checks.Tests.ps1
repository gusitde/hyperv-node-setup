# Phase 1, the checks (Setup/Checks.ps1): after a step the server is read again, and each check answers Ok or not Ok with one
# sentence. The switch check is tested with the switch step (Switch.Check). Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1 checks on the server as it is' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraDisks
        $script:State = New-SetupState
        $script:State.Cfg = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }
    }

    It 'Test-SetupPorts is Ok when every planned name is on a port, and says which' {
        $script:State.Ports = @([pscustomobject]@{ Target = 'Port1' }, [pscustomobject]@{ Target = 'Port2' })
        $r = Test-SetupPorts -State $script:State
        $r.Ok | Should -BeTrue
        $r.Text | Should -Be 'the ports are named Port1, Port2'
    }
    It 'Test-SetupPorts is not Ok when a planned name is on no port, and names it' {
        $script:State.Ports = @([pscustomobject]@{ Target = 'Port1' }, [pscustomobject]@{ Target = 'Port9' })
        $r = Test-SetupPorts -State $script:State
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'no port is named Port9'
    }
    It 'Test-SetupStorage is Ok with a data volume and gives its facts' {
        $r = Test-SetupStorage -State $script:State
        $r.Ok | Should -BeTrue
        $r.Text | Should -Be 'the data volume is there: V: HyperV-Data, 7.00 TB, NTFS, 6.99 TB free'
    }
    It 'Test-SetupStorage is not Ok without the volume, and names the letter' {
        $null = $global:HVWorld.Volumes.Remove('V')
        $r = Test-SetupStorage -State $script:State
        $r.Ok | Should -BeFalse
        $r.Text | Should -Match '^no usable volume has the letter V:'
    }
    It 'Test-SetupStorage is not Ok for a volume that is not usable, and gives the reason' {
        $global:HVWorld.Volumes['V'].FileSystem = 'RAW'
        $r = Test-SetupStorage -State $script:State
        $r.Ok | Should -BeFalse
        $r.Text | Should -Match '^no usable volume has the letter V: V: has no file system the script can use'
    }
    It 'Test-SetupFirewall is Ok when both rules are there and on' {
        $r = Test-SetupFirewall
        $r.Ok | Should -BeTrue
        $r.Text | Should -Be 'both inbound rules are there and on (TCP 6600 and TCP 445)'
    }
    It 'Test-SetupFirewall is not Ok when a rule is missing or off, and names it' {
        $global:HVWorld.FwRules['HVNode-SMB-TCP-445'] = [pscustomobject]@{ Enabled = 'False' }
        $r = Test-SetupFirewall
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'not there or off: HVNode-SMB-TCP-445'
        $null = $global:HVWorld.FwRules.Remove('HVNode-LiveMigration-TCP-6600')
        (Test-SetupFirewall).Text | Should -Be 'not there or off: HVNode-LiveMigration-TCP-6600, HVNode-SMB-TCP-445'
    }
    It 'Test-SetupHost is Ok when the host is set, with the folder in the sentence' {
        $r = Test-SetupHost -State $script:State
        $r.Ok | Should -BeTrue
        $r.Text | Should -Be "Hyper-V's folders are in V:\Hyper-V; live migration is on, with Kerberos sign-in over SMB"
    }
    It 'Test-SetupHost is not Ok when settings are still to make, and lists them' {
        $global:HVWorld.VMHost.VirtualMachineMigrationAuthenticationType = 'CredSSP'
        $r = Test-SetupHost -State $script:State
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'still to set: sign-in for live migration: Kerberos'
    }
}

Describe 'Phase 1 checks on the role, the ISO, the VM and the list' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraDisks
        $script:State = New-SetupState
        $script:State.Cfg = New-HVCfg
    }

    It 'Test-SetupRole is Ok when the role runs' {
        $r = Test-SetupRole
        $r.Ok | Should -BeTrue
        $r.Text | Should -Be 'the Hyper-V role is installed and running, and its commands load in this PowerShell window'
    }
    It 'Test-SetupRole is Ok when the role waits for the restart, and says so' {
        $global:HVWorld.Hypervisor = $false
        $r = Test-SetupRole
        $r.Ok | Should -BeTrue
        $r.Text | Should -Be 'the Hyper-V role is installed; it runs after Windows has restarted'
    }
    It 'Test-SetupRole is not Ok when the role is not installed, and names the state' {
        $global:HVWorld.FeatureState = 'Available'
        $r = Test-SetupRole
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'the state of the Hyper-V role is Available'
    }
    It 'Test-SetupRole is not Ok when only its commands are missing' {
        Set-HVNoModule
        $r = Test-SetupRole
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'the state of the Hyper-V role is NoModule'
    }
    It 'Test-SetupIso is Ok when the copy is there, with its size' {
        $global:HVWorld.IsoCopied = $true
        $script:State.Iso = 'V:\ISO\WS2022.iso'
        $r = Test-SetupIso -State $script:State
        $r.Ok | Should -BeTrue
        $r.Text | Should -Be 'the ISO is on the data volume: V:\ISO\WS2022.iso (5.0 GB)'
    }
    It 'Test-SetupIso is not Ok when the copy is not there, and names the folder' {
        $script:State.Iso = 'V:\ISO\WS2022.iso'
        $r = Test-SetupIso -State $script:State
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'the ISO is not in V:\ISO'
    }
    It 'Test-SetupVM is Ok for a Generation 2 VM of the wanted version, with its facts' {
        $r = Test-SetupVM -State $script:State
        $r.Ok | Should -BeTrue
        $r.Text | Should -Be 'VM01 is there: Generation 2, configuration version 10.0, state Off'
    }
    It 'Test-SetupVM is not Ok when there is no VM of that name' {
        $global:HVWorld.VM = $null
        $r = Test-SetupVM -State $script:State
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'there is no VM named VM01'
    }
    It 'Test-SetupVM is not Ok for a VM of another version, and gives what it is' {
        $global:HVWorld.VM.Version = '12.0'
        $r = Test-SetupVM -State $script:State
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'VM01 is there, but not as planned: Generation 2, configuration version 12.0, state Off'
    }
    It 'Test-SetupReady is Ok with the list read, and counts PASS, WARN and FAIL (a FAIL does not fail the step)' {
        $rows = @('PASS', 'PASS', 'PASS', 'WARN', 'FAIL', 'FAIL') | ForEach-Object { [pscustomobject]@{ Result = $_ } }
        $script:State.Ready = $rows
        $r = Test-SetupReady -State $script:State
        $r.Ok | Should -BeTrue
        $r.Text | Should -Be '6 checks read: 3 PASS, 1 WARN, 2 FAIL'
    }
    It 'Test-SetupReady is not Ok when no check could be read' {
        $script:State.Ready = @()
        $r = Test-SetupReady -State $script:State
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'the readiness checks could not be read'
    }
}

Describe 'Phase 1: a step whose change did not happen fails its step' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        $script:Cfg = New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir $TestDrive) }
        $script:Fail = '^FAIL Step {0} failed: the step ran, but its result is not there: {1}'
    }

    It 'the firewall: a rule command that does nothing fails step 1.3, names the rules, and 1.5 is not run' {
        Mock New-NetFirewallRule { Add-HVCall 'New-NetFirewallRule' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 3
        $text = $script:Fail -f '1\.3 Firewall', 'not there or off: HVNode-LiveMigration-TCP-6600, HVNode-SMB-TCP-445'
        (Get-HVLineMatch $text).Count | Should -Be 1
        (Get-HVConsoleMatch '^  1\.3 +Firewall +FAIL +\d\d:\d\d').Count | Should -Be 1
        Get-HVCallCount 'Set-VMHost' | Should -Be 0
    }
    It 'the role: an install that changes nothing fails step 1.4 with the state of the role, and Windows does not restart' {
        Reset-HV -Kind 'blank'
        Set-HVDefaultAnswer 'yes'
        Mock Install-WindowsFeature { Add-HVCall 'Install-WindowsFeature'; [pscustomobject]@{ Success = $true; RestartNeeded = 'No' } }
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = $script:Cfg.IsoPath; RestartIfNeeded = $true })
        (Get-HVLineMatch ($script:Fail -f '1\.4 Hyper-V role', 'the state of the Hyper-V role is Available')).Count | Should -BeGreaterThan 0
        (Get-HVConsoleMatch '^  1\.4 +Hyper-V role +FAIL +\d\d:\d\d').Count | Should -BeGreaterThan 0
        (Get-HVConsoleMatch '^  1\.5 +Host settings +LEFT').Count | Should -BeGreaterThan 0
        Get-HVCallCount 'Restart-Computer' | Should -Be 0
        Get-HVCallCount 'Set-VMHost' | Should -Be 0
    }
    # A step 1.4 whose check fails ends the phase with exit 3 after the one install: no second pass starts that asks and installs again.
    It 'the role: a failed step 1.4 ends the phase with exit 3 after one install, with no second pass' {
        Reset-HV -Kind 'blank'
        Set-HVDefaultAnswer 'yes'
        Mock Install-WindowsFeature { Add-HVCall 'Install-WindowsFeature'; [pscustomobject]@{ Success = $true; RestartNeeded = 'No' } }
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Cfg.IsoPath }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 3
        Get-HVCallCount 'Install-WindowsFeature' | Should -Be 1
        (Get-HVLineMatch '^INFO Hyper-V runs now, without a restart').Count | Should -Be 0
    }
    It 'the VM: a New-VM that makes no VM fails step 1.8 and says there is none' {
        Mock New-VM { Add-HVCall 'New-VM' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 3
        (Get-HVLineMatch ($script:Fail -f '1\.8 Test VM', 'there is no VM named VM01')).Count | Should -Be 1
        (Get-HVConsoleMatch '^  1\.8 +Test VM +FAIL +\d\d:\d\d').Count | Should -Be 1
        (Get-HVConsoleMatch '^  1\.10 +Verify +LEFT').Count | Should -Be 1
    }
}
