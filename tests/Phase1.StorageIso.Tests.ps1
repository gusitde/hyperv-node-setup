# A volume that gets a new letter takes its files along: an ISO on it is read under the new letter after step 1.2
# (Get-SetupIsoPath). The dry run says so, the text of step 1.7 shows the new path, and the settings change only
# after the change succeeded. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Moved = {
        Set-HVStorage 'volume'
        return @(Get-HVCands | Where-Object Key -eq 'D:')[0]
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Get-SetupIsoPath: the ISO path as it is after step 1.2' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'the ISO is on the volume that gets the letter: it is read under the new letter' {
        $t = & $script:Moved
        $cfg = New-HVCfg -Extra @{ IsoPath = 'D:\ISO\WS2022.iso' }
        Get-SetupIsoPath -Cfg $cfg -Target $t | Should -BeExactly 'V:\ISO\WS2022.iso'
        $cfg.IsoPath | Should -BeExactly 'D:\ISO\WS2022.iso' -Because 'the function only tells the path, the settings change after the change'
    }
    It 'the ISO is on another letter: the path stays' {
        $t = & $script:Moved
        Get-SetupIsoPath -Cfg (New-HVCfg -Extra @{ IsoPath = 'E:\ISO\WS2022.iso' }) -Target $t | Should -BeExactly 'E:\ISO\WS2022.iso'
    }
    It 'the volume has the letter of the settings already: the path stays' {
        $t = & $script:Moved
        $cfg = New-HVCfg -Extra @{ DriveLetter = 'D'; IsoPath = 'D:\ISO\WS2022.iso' }
        Get-SetupIsoPath -Cfg $cfg -Target $t | Should -BeExactly 'D:\ISO\WS2022.iso'
    }
    It 'free space and a RAW disk give no letter to an existing volume: the path stays' -ForEach @(
        @{ Kind = 'free'; Key = 'Disk1Free' }, @{ Kind = 'disk'; Key = 'Disk1' }
    ) {
        Set-HVStorage $Kind
        $t = @(Get-HVCands | Where-Object Key -eq $Key)[0]
        Get-SetupIsoPath -Cfg (New-HVCfg -Extra @{ IsoPath = 'D:\ISO\WS2022.iso' }) -Target $t | Should -BeExactly 'D:\ISO\WS2022.iso'
    }
    It 'no place (a disk picked by itself): the path stays' {
        Get-SetupIsoPath -Cfg (New-HVCfg -Extra @{ IsoPath = 'D:\ISO\WS2022.iso' }) -Target $null | Should -BeExactly 'D:\ISO\WS2022.iso'
    }
    It 'a volume without a letter: the path stays' {
        Add-HVPart -W $global:HVWorld -Disk 0 -Num 4 | Out-Null
        $t = @(Get-HVCands | Where-Object Key -eq 'Disk0Part4')[0]
        Get-SetupIsoPath -Cfg (New-HVCfg -Extra @{ IsoPath = 'D:\ISO\WS2022.iso' }) -Target $t | Should -BeExactly 'D:\ISO\WS2022.iso'
    }
}

Describe 'The dry run and the text of step 1.7 say where the ISO is read' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraStorage
        $script:Cfg = New-HVCfg -Extra @{ IsoPath = 'D:\ISO\WS2022.iso'; DataTarget = 'D:' }
    }

    It 'the plan of a session that cannot ask: a WARN that the ISO on D: is then read as V:, with what to change' {
        $t = & $script:Moved
        Write-SetupPlanLetter -Cfg $script:Cfg -Target $t -Asked $false
        $text = '^WARN 1\.2 Storage: the ISO on D: is then read as V:\\ISO\\WS2022\.iso\. Change IsoPath in the settings file to it for the next runs\.$'
        (Get-HVLineMatch $text).Count | Should -Be 1
    }
    It 'the plan of a session that asked: an INFO that the saved answers change with it' {
        $t = & $script:Moved
        Write-SetupPlanLetter -Cfg $script:Cfg -Target $t -Asked $true
        (Get-HVLineMatch '^INFO 1\.2 Storage: the ISO on D: is then read as V:\\ISO\\WS2022\.iso \(the saved answers change with it\)$').Count |
            Should -Be 1
        (Get-HVLineMatch '^WARN 1\.2 Storage: the ISO').Count | Should -Be 0
    }
    It 'an ISO on another letter: no word about it in the plan' {
        $t = & $script:Moved
        $cfg = New-HVCfg -Extra @{ IsoPath = 'E:\ISO\WS2022.iso'; DataTarget = 'D:' }
        Write-SetupPlanLetter -Cfg $cfg -Target $t -Asked $false
        (Get-HVLineMatch 'the ISO on').Count | Should -Be 0
    }
    It 'a settings file on the volume: the plan tells the next run to read it under the new letter' {
        $t = & $script:Moved
        $script:Cfg.ConfigFile = 'D:\cfg\node.json'
        Mock Resolve-Path { [pscustomobject]@{ ProviderPath = 'D:\cfg\node.json' } }
        Write-SetupPlanLetter -Cfg $script:Cfg -Target $t -Asked $false
        (Get-HVLineMatch '^WARN 1\.2 Storage: the settings file D:\\cfg\\node\.json is on D:, which becomes V::').Count | Should -Be 1
        (Get-HVLineMatch '-ConfigFile V:\\cfg\\node\.json').Count | Should -Be 1
    }
    It 'the dry run of a whole phase says so for the ISO on the volume, and nothing is changed' {
        $null = & $script:Moved
        Set-HVCanAsk $false
        Get-HVExit (Invoke-PhaseSetup -Cfg $script:Cfg) | Should -Be 0
        (Get-HVLineMatch '^WARN 1\.2 Storage: the ISO on D: is then read as V:\\ISO\\WS2022\.iso').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'the step 1.7 text shows the new path before step 1.2 ran, and the settings still hold the old one' {
        $state = New-SetupState
        $state.Target = & $script:Moved
        $step = New-SetupStepIso -Cfg $script:Cfg -State $state
        ($step.What -join ' ') | Should -Match 'copies the installation ISO V:\\ISO\\WS2022\.iso to '
        ($step.What -join ' ') | Should -Not -Match 'D:\\ISO'
        $script:Cfg.IsoPath | Should -BeExactly 'D:\ISO\WS2022.iso'
    }
}

Describe 'Invoke-SetupStepStorage: the settings change after the change succeeded' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraStorage
        $script:Cfg = New-HVCfg -Extra @{ IsoPath = 'D:\ISO\WS2022.iso'; DataTarget = 'D:'; DataTargetId = 'volume:UID-DATA:1048576' }
        $script:State = New-SetupState
        $script:State.Cfg = $script:Cfg
        $script:State.Target = & $script:Moved
    }

    It 'IsoPath is updated after the letter move, with an INFO line; the path of the plan was the new one' {
        Invoke-SetupStepStorage -Cfg $script:Cfg -State $script:State
        $script:Cfg.IsoPath | Should -BeExactly 'V:\ISO\WS2022.iso'
        (Get-HVLineMatch '^OK 1\.2 Storage done: V: is the place for the VMs').Count | Should -Be 1
        (Get-HVLineMatch '^INFO IsoPath is now V:\\ISO\\WS2022\.iso: its volume got the letter V:\.').Count | Should -Be 1
    }
    It 'a letter move that fails leaves IsoPath as it was and throws' {
        Mock Set-Partition { Add-HVCall 'Set-Partition'; throw 'access denied' }
        { Invoke-SetupStepStorage -Cfg $script:Cfg -State $script:State } | Should -Throw '*access denied*'
        $script:Cfg.IsoPath | Should -BeExactly 'D:\ISO\WS2022.iso'
        (Get-HVLineMatch 'IsoPath is now').Count | Should -Be 0
    }
    It 'a place that changed since the plan leaves IsoPath as it was and throws before any change' {
        Set-HVPlaceChange 'partition moved'
        { Invoke-SetupStepStorage -Cfg $script:Cfg -State $script:State } | Should -Throw '*changed since the plan*'
        $script:Cfg.IsoPath | Should -BeExactly 'D:\ISO\WS2022.iso'
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'an ISO on another volume keeps its path and gets no INFO line' {
        $script:Cfg.IsoPath = 'E:\ISO\WS2022.iso'
        Invoke-SetupStepStorage -Cfg $script:Cfg -State $script:State
        $script:Cfg.IsoPath | Should -BeExactly 'E:\ISO\WS2022.iso'
        (Get-HVLineMatch 'IsoPath is now').Count | Should -Be 0
    }
    It 'asked by the wizard: the key and the identity of the place are cleared and the answers are saved with the new path' {
        $bound = @{ IsoPath = 'D:\ISO\WS2022.iso'; DataTarget = 'D:'; SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1') }
        $cfg = (Resolve-Config -Bound $bound).Cfg
        $cfg.DataTargetId = 'volume:UID-DATA:1048576'
        $script:Cfg = $cfg; $script:State.Cfg = $cfg
        $script:State.Asked = $true
        Invoke-SetupStepStorage -Cfg $script:Cfg -State $script:State
        $script:Cfg.DataTarget | Should -BeExactly ''
        $script:Cfg.DataTargetId | Should -BeExactly ''
        $saved = Read-HVAnswersFile
        $saved.IsoPath | Should -Be 'V:\ISO\WS2022.iso'
        "$($saved.DataTarget)" | Should -BeExactly '' -Because 'the place is found by its letter now'
    }
    It 'not asked (settings from a file): the key stays in the settings and no answers file is written' {
        $script:State.Asked = $false
        Invoke-SetupStepStorage -Cfg $script:Cfg -State $script:State
        $script:Cfg.DataTarget | Should -Be 'D:'
        Test-Path -LiteralPath $global:HVAnswersPath | Should -BeFalse
    }
}

Describe 'A whole phase 1 with the ISO on the volume that gets the letter' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraStorage
        Set-HVDefaultAnswer 'yes'
    }

    It 'the ISO is copied from the new letter, the plan and the step agree, exit 0' {
        $null = & $script:Moved
        $cfg = New-HVCfg -Extra @{ IsoPath = 'D:\ISO\WS2022.iso'; DataTarget = 'D:' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 0
        Get-HVIsoSource | Should -BeExactly 'V:\ISO\WS2022.iso'
        $cfg.IsoPath | Should -BeExactly 'V:\ISO\WS2022.iso'
        (Get-HVConsoleMatch 'What: copies the installation ISO V:\\ISO\\WS2022\.iso to ').Count | Should -Be 1
        Test-HVCallOrder @('Set-Partition', 'Copy-IsoToDataVolume') | Should -BeTrue
    }
}
