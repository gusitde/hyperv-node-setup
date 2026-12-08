# Way 1 with saved answers of an earlier run: they are used without a question when they belong to this server, and only
# what they do not hold is asked (the place for the VMs after an update of the script, a VLAN default).
# Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Wizard: saved answers and the place for the VMs' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraSettings
        $script:Iso = New-HVIso -Dir $TestDrive
        $bound = @{ IsoPath = $script:Iso; MigrationNetwork = '10.10.50.0/24'; SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1') }
        Save-Answers (New-HVQuestionsCfg -Bound $bound)
    }

    It 'a session that cannot ask uses the saved answers silently: Source says so, Read-Answer is never called, nothing changes' {
        $r = Resolve-Config -Bound @{}
        $r.Cfg.Source | Should -Match '^saved answers '
        $r.Cfg.SwitchName | Should -Be 'ExtSwitch'
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        Set-HVCanAsk $false
        @(Invoke-HyperVNode -Bound @{ Phase = 1 })[-1] | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'a session that can ask does not ask to use them either: no question about the saved answers' {
        $null = Resolve-Config -Bound @{}
        @($global:HVPrompts | Where-Object { $_ -match 'Use the answers saved' }).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'answers saved by another server are not used: the questions start from the defaults, with an INFO line' {
        Write-HVAnswersFile -Values @{ SwitchName = 'OtherSw'; DriveLetter = 'X' } -Computer 'OTHER-NODE' -Tag 'ZZZ9999'
        $r = Resolve-Config -Bound @{}
        $r.Cfg.Source | Should -Be 'questions'
        $r.Cfg.DriveLetter | Should -Be 'V'
        (Get-HVLineMatch '^INFO Saved answers in .* belong to another server \(OTHER-NODE ZZZ9999\): not used\.').Count | Should -Be 1
    }
    It 'saved answers without a place (an older file): the STORAGE list is marked, nothing else is asked, then the steps' {
        Enable-HVMarking @() -NoStorage
        $global:HVKeys.Clear(); Set-HVKeys @('1', 'Enter')
        Set-HVDefaultAnswer 'yes'
        @(Invoke-HyperVNode -Bound @{ Phase = 1 })[-1] | Should -Be 0
        Get-HVCallCount 'Read-Key' | Should -Be 2
        @($global:HVPrompts | Where-Object { $_ -eq '  > [V]' }).Count | Should -Be 0 -Because 'the letter is a saved answer'
        $global:HVPrompts[0] | Should -Be '  > [y/N]' -Because 'the go question is the first question'
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 1
        Get-HVCallCount 'Initialize-Disk' | Should -Be 1
    }
    It 'after step 1.2 the saved answers hold no place any more: the volume is found by its letter' {
        Enable-HVMarking @() -NoStorage
        $global:HVKeys.Clear(); Set-HVKeys @('1', 'Enter')
        Set-HVDefaultAnswer 'yes'
        $null = Invoke-HyperVNode -Bound @{ Phase = 1 }
        $saved = Read-HVAnswersFile
        "$($saved.DataTarget)" | Should -BeExactly ''
        "$($saved.DataTargetId)" | Should -BeExactly ''
        $saved.DriveLetter | Should -Be 'V'
    }
    It 'the VMVlanId default is taken in a saved-answers run too: a saved file without it asks with the VLAN of the ports' {
        $j = Read-HVAnswersFile
        $j.PSObject.Properties.Remove('VMVlanId')
        ($j | ConvertTo-Json -Depth 3) | Set-Content -LiteralPath $global:HVAnswersPath
        $global:HVWorld.Vlan = @{ Port1 = '20' }
        Enable-HVMarking @() -NoStorage
        $global:HVKeys.Clear(); Set-HVKeys @('1', 'Enter')
        Set-HVAnswers @('')
        Set-HVDefaultAnswer 'yes'
        @(Invoke-HyperVNode -Bound @{ Phase = 1 })[-1] | Should -Be 0
        $global:HVPrompts[0] | Should -Be '  > [20]'
        (Get-HVLineMatch '^TODO 1\.8 VM: VM01, .*, VLAN 20').Count | Should -Be 1
    }
}
