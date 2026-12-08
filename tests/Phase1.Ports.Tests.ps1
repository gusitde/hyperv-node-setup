# Phase 1, step 1.1 Ports: every physical port gets a short name (Port1 ... PortN). The step is explained and asked like
# every other step; its check reads the adapter names again. A session that can ask says yes to every question.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Phase 1, step 1.1: plan and rename' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Set-HVOldNames
    }

    It 'a dry run lists the renaming and changes nothing' {
        Invoke-HVPortsDry | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVLineMatch "^TODO 1\.1 Ports: rename 'Ethernet 1' -> Port1, 'Ethernet 2' -> Port2").Count | Should -Be 1
    }
    It 'a host whose ports are already Port1..N: OK line, no rename, the step is not needed' {
        Reset-HV -Kind 'running'
        Invoke-HVPortsDry | Should -Be 0
        (Get-HVLineMatch '^OK 1\.1 Ports: Port1, Port2').Count | Should -Be 1
        Get-HVCallCount 'Rename-NetAdapter' | Should -Be 0
    }
    It 'the step is explained and asked: its head names the renames and the command, the answer y renames' {
        Set-HVDefaultAnswer 'yes'
        $null = Invoke-HVPortsPhase @{ NetAdapterName = @('1') }
        (Get-HVConsoleMatch '^  STEP 1/\d+ +1\.1 +Ports').Count | Should -Be 1
        (Get-HVConsoleMatch "^ +'Ethernet 1' -> Port1$").Count | Should -Be 1
        (Get-HVConsoleMatch '^ +Why: +the names then have no spaces').Count | Should -Be 1
        (Get-HVConsoleMatch '^ +Command: Rename-NetAdapter, once per port').Count | Should -Be 1
        (Get-HVLineMatch '^OK 1\.1 Ports done').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: the ports are named Port1, Port2').Count | Should -Be 1
    }
    It 'the answer n to the question of step 1.1: no port is renamed, the phase ends with exit 2' {
        Set-HVAnswers @('y', 'n')
        Set-HVDefaultAnswer 'n'
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVPortsCfg @{ NetAdapterName = @('1') })) | Should -Be 2
        Get-HVCallCount 'Rename-NetAdapter' | Should -Be 0
        (Get-HVConsoleMatch '^  1\.1 +Ports +STOP').Count | Should -Be 1
    }
    It 'the renaming comes first, before the storage step, in two passes through HVTmp-N' {
        Invoke-HVPortsPhase @{ NetAdapterName = @('1') } | Should -Be 0
        $calls = @($global:HVCalls)
        [array]::IndexOf($calls, 'Rename-NetAdapter') | Should -BeLessThan ([array]::IndexOf($calls, 'Initialize-Disk'))
        @($global:HVWorld.Renames) | Should -Be @('Ethernet 1->HVTmp-1', 'Ethernet 2->HVTmp-2', 'HVTmp-1->Port1', 'HVTmp-2->Port2')
        ($global:HVWorld.Adapters | ForEach-Object Name) | Should -Be @('Port1', 'Port2')
        Should -Invoke New-VMSwitch -Times 1 -Exactly -ParameterFilter { $NetAdapterName -contains 'Port1' }
    }
    It 'the check reads the adapter names again: a rename that did not stick fails the step with exit 3' {
        Mock Rename-NetAdapter { Add-HVCall 'Rename-NetAdapter' }
        Invoke-HVPortsPhase @{ NetAdapterName = @('1') } | Should -Be 3
        (Get-HVLineMatch '^FAIL Step 1\.1 Ports failed: the step ran, but its result is not there').Count | Should -Be 1
        Get-HVCallCount 'Initialize-Disk' | Should -Be 0
    }
}

Describe 'Phase 1, step 1.1: names that are kept, refused or saved' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Set-HVOldNames
    }

    It 'ports that already carry PortN names keep them even when the PCI order differs: no Rename-NetAdapter' {
        $W = $global:HVWorld
        $W.Adapters = @((New-HVNic -Name 'Port2' -Index 5 -Desc 'Intel X710 #1' -Mac '00-11-22-33-44-01'),
            (New-HVNic -Name 'Port1' -Index 6 -Desc 'Intel X710 #2' -Mac '00-11-22-33-44-02'))
        Invoke-HVPortsPhase | Should -Be 0
        Get-HVCallCount 'Rename-NetAdapter' | Should -Be 0
        Get-HVNameOfCard 'Intel X710 #1' | Should -Be 'Port2'
    }
    It 'renaming keeps a map of old and new names (by MAC) next to the script' {
        Invoke-HVPortsPhase | Should -Be 0
        $m = Read-HVPortMap
        $m.Count | Should -Be 2
        $m[0].Old | Should -Be 'Ethernet 1'
        $m[0].New | Should -Be 'Port1'
        $m[0].Mac | Should -Be '00-11-22-33-44-01'
        $m[1].Old | Should -Be 'Ethernet 2'
        Get-HVCallCount 'Rename-NetAdapter' | Should -Be 4
    }
    It 'a port that cannot get its new name goes back to its old name with a WARN; the rest goes on' {
        $global:HVWorld.RenameFail = @('Port2')
        Invoke-HVPortsPhase | Should -Be 0
        ($global:HVWorld.Adapters | ForEach-Object Name) | Should -Be @('Port1', 'Ethernet 2')
        (Get-HVLineMatch '^WARN 1\.1 Ports: Ethernet 2 could not be named Port2').Count | Should -Be 1
        (Read-HVPortMap).Count | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
    It 'a port that cannot even get the temporary name keeps its name with a WARN' {
        $global:HVWorld.RenameFail = @('HVTmp-1')
        $null = Invoke-HVPortsPhase
        ($global:HVWorld.Adapters | ForEach-Object Name) | Should -Be @('Ethernet 1', 'Port2')
        (Get-HVLineMatch '^WARN 1\.1 Ports: Ethernet 1 keeps its name').Count | Should -Be 1
    }
    It 'an adapter that is not a port holds a port name: that port keeps its name with a WARN, nothing is blocked' {
        $held = New-HVNic -Name 'Port1' -Index 40 -Desc 'Hyper-V Virtual Ethernet Adapter' -Mac '00-15-5D-00-00-01' -Pnp 'ROOT\VMS_MP'
        $global:HVWorld.VirtAdapters = @($held)
        Invoke-HVPortsDry @{ NetAdapterName = @('2') } | Should -Be 0
        (Get-HVLineMatch "^WARN 1\.1 Ports: Ethernet 1 keeps its name: 'Port1' is held by").Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Set-HVCanAsk $true
        Invoke-HVPortsPhase @{ NetAdapterName = @('2') } | Should -Be 0
        Get-HVNameOfCard 'Intel X710 #1' | Should -Be 'Ethernet 1'
        Get-HVNameOfCard 'Intel X710 #2' | Should -Be 'Port2'
    }
}
