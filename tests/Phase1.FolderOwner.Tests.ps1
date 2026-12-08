# Phase 1 and the folders on the data volume (2.0.1 after the second review): a folder that is there already and whose owner is
# not an administrator is not used. Step 1.5 (Hyper-V's folders), step 1.7 (V:\ISO) and step 1.8 (the folder of the test VM)
# fail before anything is put there, name the folder and its owner and say what to do. The owners come from the world (key
# Owners). Step 1.8 also looks at <Root>\<VM>\Virtual Machines, where New-VM -Path puts the configuration of the VM (after the
# third review). And the text of step 1.3: the two rules allow their ports from any address in the Domain and Private profiles.
# ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Bob = [pscustomobject]@{ Sid = 'S-1-5-21-1-2-3-1105'; Name = 'CORP\bob' }
    function script:Get-OwnerFail {
        param([string]$Step, [string]$Folder)
        return ('^FAIL Step ' + [regex]::Escape($Step) + ' failed: The folder ' + [regex]::Escape($Folder) + ' is there already and its ' +
            'owner is CORP\\bob, not the administrators group, the system or the account that runs the wizard: nothing is put into ' +
            'it\. Remove the folder, or have an administrator take it over, then choose phase 1 again\.$')
    }
}
AfterAll {
    Remove-Item 'function:global:Copy-IsoToDataVolumeReal' -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Phase 1: a folder on the data volume whose owner is not an administrator' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Set-HVDefaultAnswer 'yes'
        $global:HVWorld.Owners = @{}
        $script:Cfg = New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir (Get-HVFolder)) }
    }

    It 'step 1.5, <Folder>: the step fails with the folder and its owner, Hyper-V is not set, no folder is made, exit code 3' -ForEach @(
        @{ Folder = 'V:\Hyper-V' }, @{ Folder = 'V:\Hyper-V\Virtual Hard Disks' }
    ) {
        $global:HVWorld.Owners[$Folder] = $script:Bob
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 3
        (Get-HVLineMatch (Get-OwnerFail -Step '1.5 Host settings' -Folder $Folder)).Count | Should -Be 1
        (Get-HVLineMatch '^INFO Before this step: ').Count | Should -Be 0 -Because 'the step fails before anything'
        Get-HVCallCount 'Set-VMHost' | Should -Be 0
        Get-HVCallCount 'Enable-VMMigration' | Should -Be 0
        Should -Invoke New-Item -Times 0 -Exactly -ParameterFilter { "$Path" -match '^V:\\Hyper-V' }
        Get-HVCallCount 'New-VM' | Should -Be 0
    }
    It 'step 1.7, V:\ISO: the step fails with the folder and its owner (the real copy of the ISO), no VM is built, exit code 3' {
        Import-HVRealFunction -Name 'Copy-IsoToDataVolume'
        Mock Copy-IsoToDataVolume { Copy-IsoToDataVolumeReal -Cfg $Cfg -Source $Source }
        $global:HVWorld.Owners['V:\ISO'] = $script:Bob
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 3
        (Get-HVLineMatch (Get-OwnerFail -Step '1.7 ISO' -Folder 'V:\ISO')).Count | Should -Be 1
        (Get-HVLineMatch '^INFO Copying the ISO').Count | Should -Be 0
        Get-HVCallCount 'New-VM' | Should -Be 0
        Get-HVCallCount 'Set-VMHost' | Should -BeGreaterThan 0 -Because 'the steps before it were done'
    }
    It 'step 1.8, <Folder>: the step fails with the folder and its owner, no VM is built and nothing is undone, exit code 3' -ForEach @(
        @{ Folder = 'V:\Hyper-V\VM01' }, @{ Folder = 'V:\Hyper-V\VM01\Virtual Hard Disks' }
        @{ Folder = 'V:\Hyper-V\VM01\Virtual Machines' }
    ) {
        $global:HVWorld.Owners[$Folder] = $script:Bob
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 3
        (Get-HVLineMatch (Get-OwnerFail -Step '1.8 Test VM' -Folder $Folder)).Count | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 0
        Get-HVCallCount 'Remove-VM' | Should -Be 0
        Should -Invoke New-Item -Times 0 -Exactly -ParameterFilter { "$Path" -match '^V:\\Hyper-V\\VM01' }
        Get-HVCallCount 'Copy-IsoToDataVolume' | Should -Be 1 -Because 'step 1.7 was done'
    }
    It 'the same folders owned by the administrators or the system: the phase is complete' {
        $admins = [pscustomobject]@{ Sid = 'S-1-5-32-544'; Name = 'BUILTIN\Administrators' }
        foreach ($f in 'V:\Hyper-V', 'V:\Hyper-V\VM01', 'V:\ISO') { $global:HVWorld.Owners[$f] = $admins }
        $global:HVWorld.Owners['V:\Hyper-V\Virtual Hard Disks'] = [pscustomobject]@{ Sid = 'S-1-5-18'; Name = 'NT AUTHORITY\SYSTEM' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 0
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
}

Describe 'Phase 1: the text of step 1.3' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'says that the two rules allow their ports from any address in the Domain and Private profiles' {
        $state = New-SetupState
        $state.FwMissing = @(Get-MissingFirewallRules)
        $what = @((New-SetupStepFirewall -State $state).What)
        $what[0] | Should -BeExactly 'adds or turns on the inbound rule(s) of this wizard, for the Domain and Private profiles:'
        $what[-1] | Should -BeExactly ('The rules allow their ports from any address in the Domain and Private profiles: ' +
            'the wizard does not know your networks.')
        $what.Count | Should -Be 4 -Because 'the head line, the two rules, the line about the addresses'
    }
    It 'the step head shows that line under the two rules' {
        Set-HVDefaultAnswer 'yes'
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir (Get-HVFolder)) })
        $text = @($global:HVConsole)
        $rule = [array]::FindIndex($text, [Predicate[string]] { param($l) $l -match '^ {14}HVNode-SMB-TCP-445  \(TCP 445\)$' })
        $rule | Should -BeGreaterThan 0
        $text[$rule + 1] | Should -Match '^ {12}The rules allow their ports from any address in the Domain and Private profiles: '
    }
}
