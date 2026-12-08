# Yes in any case: the typed word yes (YES, Yes, yes) that the erase step and the restart question need, and the
# y or n of the go question and the other steps. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Yes in any case: the word' {
    It 'Test-Yes "<A>" is <Want>' -ForEach @(
        @{ A = 'yes'; Want = $true }, @{ A = 'YES'; Want = $true }, @{ A = 'Yes'; Want = $true }, @{ A = 'yEs'; Want = $true }
        @{ A = '  yes  '; Want = $true }, @{ A = 'y'; Want = $false }, @{ A = 'Y'; Want = $false }, @{ A = 'ja'; Want = $false }
        @{ A = ''; Want = $false }, @{ A = 'yess'; Want = $false }, @{ A = 'no'; Want = $false }, @{ A = 'ye s'; Want = $false }
    ) {
        Test-Yes $A | Should -Be $Want
    }
    It 'Test-Yes of nothing is false' {
        Test-Yes $null | Should -BeFalse
    }
    It 'the help of the launcher names the typed word yes for the step that erases a disk' {
        $path = Join-Path $global:HVRoot 'Setup-HyperVNode.ps1'
        $help = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$null).GetHelpContent()
        $help.Description | Should -Match 'asks yes or no \(the typed word yes before a disk\s+is erased\)'
        $help.Description | Should -Match 'NOTHING IS CHANGED WITHOUT SHOWING YOU FIRST AND ASKING'
    }
}

Describe 'Yes in any case: the erase step of phase 1' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Cfg = New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir $TestDrive) }
    }

    It 'the prompt says: Type yes (in English; YES, Yes or yes), once, for the erase' {
        Set-HVDefaultAnswer 'yes'
        $null = Invoke-PhaseSetup -Cfg $script:Cfg
        $text = '^  Type yes \(in English; YES, Yes or yes\) to do it \(anything else: not done\)$'
        @($global:HVPrompts | Where-Object { $_ -match $text }).Count | Should -Be 1
    }
    It 'the answer <A> to every question confirms the erase and the VM is built' -ForEach @(@{ A = 'yes' }, @{ A = 'Yes' }, @{ A = 'YES' }) {
        Set-HVDefaultAnswer $A
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 0
        Get-HVCallCount 'Initialize-Disk' | Should -Be 1
        Get-HVCallCount 'New-VM' | Should -Be 1
    }
    It 'the answer y to every question does not confirm the erase: exit 2, nothing changed' {
        Set-HVDefaultAnswer 'y'
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 2
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'the answer y to every question on a finished host: no typed yes is asked, exit 0' {
        Reset-HV -Kind 'ended'
        $global:HVWorld.Dvds = @()
        Set-HVDefaultAnswer 'y'
        Get-HVExit (Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ IsoPath = (New-HVIso -Dir $TestDrive) })) | Should -Be 0
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 0
    }
}

Describe 'Yes in any case: the restart question' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        $global:HVWorld.Hypervisor = $false
    }

    It 'the restart question: <A> restarts, y does not (Hyper-V restart pending, nothing else to do)' -ForEach @(
        @{ A = 'yes'; N = 1 }, @{ A = 'Yes'; N = 1 }, @{ A = 'YES'; N = 1 }, @{ A = 'y'; N = 0 }
    ) {
        Set-HVDefaultAnswer $A
        $cfg = New-HVCfg -Extra @{ RestartIfNeeded = $true; IsoPath = (New-HVIso -Dir $TestDrive) }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 10
        Get-HVCallCount 'Restart-Computer' | Should -Be $N
        @($global:HVPrompts | Where-Object { $_ -match '^  Type yes \(in English; YES, Yes or yes\) to do it' }).Count | Should -Be 1
        (Get-HVConsoleMatch '^  Restart Windows now\?$').Count | Should -Be 1
    }
}

Describe 'Yes in any case: the steps that take y or n (Prepare the test VM for a move)' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        $global:HVWorld.Dvds = @([pscustomobject]@{ Path = 'V:\ISO\x.iso'; ControllerNumber = 0; ControllerLocation = 1 })
    }

    It 'PrepareMove: <A> confirms, n stops with exit 2 and takes nothing out' -ForEach @(
        @{ A = 'y'; Code = 0 }, @{ A = 'yes'; Code = 0 }, @{ A = 'YES'; Code = 0 }, @{ A = 'n'; Code = 2 }
    ) {
        Set-HVDefaultAnswer $A
        $cfg = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }
        Get-HVExit (Invoke-PrepareMove -Cfg $cfg) | Should -Be $Code
        Get-HVCallCount 'Set-VMDvdDrive' | Should -Be $(if ($Code -eq 0) { 1 } else { 0 })
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 0
    }
}
