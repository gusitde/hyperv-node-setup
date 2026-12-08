# Settings: the answers of the wizard and how they are kept (Settings/Config.ps1): which settings count as answered,
# what counts as given, what is saved, and one answer saved alone. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Settings: what counts as answered and as given' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Cfg = New-HVQuestionsCfg
    }

    It 'Test-AnswersRun is true for the wizard''s own answers only: source <Source> -> <Want>' -ForEach @(
        @{ Source = 'questions'; Want = $true }
        @{ Source = 'saved answers C:\x\HyperV-Node.answers.json'; Want = $true }
        @{ Source = 'file C:\x\my.json'; Want = $false }
        @{ Source = 'command line and defaults'; Want = $false }
        @{ Source = 'defaults and command line (this session cannot ask)'; Want = $false }
    ) {
        $script:Cfg.Source = $Source
        Test-AnswersRun $script:Cfg | Should -Be $Want
    }
    It 'Get-AnswerKeys: every setting that holds a value, and the migration network also when it is empty' {
        $keys = @(Get-AnswerKeys -Cfg $script:Cfg)
        $keys | Should -Contain 'DriveLetter'
        $keys | Should -Contain 'MigrationNetwork'
        $keys | Should -Contain 'RestartIfNeeded' -Because 'false is an answer'
        $keys | Should -Not -Contain 'SwitchName'
        $keys | Should -Not -Contain 'NetAdapterName'
        $keys | Should -Not -Contain 'ClusterName' -Because 'the cluster counts once phase 2 has found it'
        $keys | Should -Not -Contain 'IsoPath'
    }
    It 'Get-AnswerKeys counts the switch, the ports and the cluster once they hold a value' {
        $script:Cfg.SwitchName = 'ExtSwitch'
        $script:Cfg.NetAdapterName = @('Port1', 'Port2')
        $script:Cfg.ClusterName = 'AZL-OLD'
        $keys = @(Get-AnswerKeys -Cfg $script:Cfg)
        foreach ($k in 'SwitchName', 'NetAdapterName', 'ClusterName') { $keys | Should -Contain $k }
    }
    It 'Set-AnswersGiven: what was answered is given from now on, what the command line fixed stays fixed' {
        $script:Cfg.SwitchName = 'ExtSwitch'
        $script:Cfg.Given = @('SwitchName')
        Set-AnswersGiven -Cfg $script:Cfg
        $script:Cfg.Given | Should -Contain 'SwitchName'
        $script:Cfg.Given | Should -Contain 'DriveLetter'
        $script:Cfg.FromSaved | Should -Contain 'DriveLetter'
        $script:Cfg.FromSaved | Should -Not -Contain 'SwitchName' -Because 'a setting fixed on the command line is not a saved answer'
        @($script:Cfg.Given | Where-Object { $_ -eq 'SwitchName' }).Count | Should -Be 1
    }
    It 'Set-AnswersGiven twice gives the same lists' {
        Set-AnswersGiven -Cfg $script:Cfg
        $given = @($script:Cfg.Given | Sort-Object)
        Set-AnswersGiven -Cfg $script:Cfg
        @($script:Cfg.Given | Sort-Object) | Should -Be $given
    }
    It 'Set-AnswersGiven: a saved answer that is empty now is not given any more' {
        $script:Cfg.FromSaved = @('SwitchName')
        $script:Cfg.Given = @('SwitchName')
        Set-AnswersGiven -Cfg $script:Cfg
        $script:Cfg.Given | Should -Not -Contain 'SwitchName'
    }
    It 'Reset-AnswersGiven: the saved answers are not given any more, their values stay, the command line stays' {
        $script:Cfg.SwitchName = 'ExtSwitch'
        $script:Cfg.Given = @('SwitchName')
        Set-AnswersGiven -Cfg $script:Cfg
        Reset-AnswersGiven -Cfg $script:Cfg
        @($script:Cfg.Given) | Should -Be @('SwitchName')
        @($script:Cfg.FromSaved).Count | Should -Be 0
        $script:Cfg.DriveLetter | Should -Be 'V'
        Request-Setting $script:Cfg 'DriveLetter' | Should -Be 'ok'
        @($global:HVPrompts) | Should -Be @('  > [V]') -Because 'a reset setting is asked again with its value in brackets'
    }
}

Describe 'Settings: Save-Answers' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Cfg = New-HVQuestionsCfg
        $script:Cfg.SwitchName = 'ExtSwitch'
        $script:Cfg.NetAdapterName = @('Port1')
    }

    It 'writes every answered setting and the head: when, the note, this computer and its Service Tag' {
        Save-Answers $script:Cfg
        $saved = Read-HVAnswersFile
        $saved.SwitchName | Should -Be 'ExtSwitch'
        @($saved.NetAdapterName) | Should -Be @('Port1')
        $saved.DriveLetter | Should -Be 'V'
        $saved._computer | Should -Be 'HV-NODE-01'
        $saved._serviceTag | Should -Be 'ABC1234'
        $saved._saved | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d$'
        $saved._note | Should -Match 'Setup-HyperVNode'
        (Get-HVLineMatch '^INFO Answers saved in ').Count | Should -Be 1
    }
    It 'an empty ClusterName is not written, a ClusterName that holds a name is' {
        Save-Answers $script:Cfg
        (Read-HVAnswersFile).PSObject.Properties.Name | Should -Not -Contain 'ClusterName'
        $script:Cfg.ClusterName = 'AZL-OLD'
        Save-Answers $script:Cfg
        (Read-HVAnswersFile).ClusterName | Should -Be 'AZL-OLD'
    }
    It 'what was answered counts as given afterwards: it is not asked again' {
        Save-Answers $script:Cfg
        $script:Cfg.Given | Should -Contain 'SwitchName'
        $script:Cfg.FromSaved | Should -Contain 'SwitchName'
        Request-Setting $script:Cfg 'SwitchName' | Should -Be 'ok'
        $global:HVPrompts.Count | Should -Be 0
    }
    It 'the file can be read back as a settings file with the same values' {
        Save-Answers $script:Cfg
        $r = Read-ConfigFile -Path $global:HVAnswersPath
        $r.Error | Should -BeExactly ''
        $r.Values.SwitchName | Should -Be 'ExtSwitch'
        $r.Values.MaxMigrations | Should -Be 2
    }
    It 'a file that cannot be written is a WARN, not a stop' {
        Mock Set-Content { throw 'disk full' }
        { Save-Answers $script:Cfg } | Should -Not -Throw
        (Get-HVLineMatch '^WARN The answers could not be saved in .*disk full').Count | Should -Be 1
    }
}

Describe 'Settings: Save-Answer, one answer alone' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Cfg = New-HVQuestionsCfg
        $script:Cfg.ClusterName = 'AZL-OLD'
    }

    It 'merges the key into the file and leaves the other answers as they are' {
        Write-HVAnswersFile @{ SwitchName = 'Old'; VMName = 'OldVM' } -Computer 'HV-NODE-01' -Tag 'ABC1234'
        Save-Answer -Cfg $script:Cfg -Key 'ClusterName'
        $saved = Read-HVAnswersFile
        $saved.ClusterName | Should -Be 'AZL-OLD'
        $saved.SwitchName | Should -Be 'Old'
        $saved.VMName | Should -Be 'OldVM'
    }
    It 'also works when there is no file yet: the file holds the head and the one key' {
        Test-Path -LiteralPath $global:HVAnswersPath | Should -BeFalse
        Save-Answer -Cfg $script:Cfg -Key 'ClusterName'
        $saved = Read-HVAnswersFile
        $saved.ClusterName | Should -Be 'AZL-OLD'
        $saved._computer | Should -Be 'HV-NODE-01'
        @($saved.PSObject.Properties.Name | Where-Object { -not $_.StartsWith('_') }) | Should -Be @('ClusterName')
    }
    It 'a file of another server is not carried over: only the head of this server and the key are written' {
        Write-HVAnswersFile @{ SwitchName = 'Theirs'; VMName = 'TheirVM' } -Computer 'OTHER-PC' -Tag 'ZZ99999'
        Save-Answer -Cfg $script:Cfg -Key 'ClusterName'
        $saved = Read-HVAnswersFile
        $saved._computer | Should -Be 'HV-NODE-01'
        $saved._serviceTag | Should -Be 'ABC1234'
        @($saved.PSObject.Properties.Name | Where-Object { -not $_.StartsWith('_') }) | Should -Be @('ClusterName')
        (Get-HVLineMatch '^INFO Saved answers in .* belong to another server').Count | Should -Be 1
    }
    It 'a file that is not valid JSON is not carried over either' {
        Set-Content -LiteralPath $global:HVAnswersPath -Value '{ "SwitchName": '
        Save-Answer -Cfg $script:Cfg -Key 'ClusterName'
        $saved = Read-HVAnswersFile
        @($saved.PSObject.Properties.Name | Where-Object { -not $_.StartsWith('_') }) | Should -Be @('ClusterName')
    }
    It 'a new value of the same key replaces the old one' {
        Save-Answer -Cfg $script:Cfg -Key 'ClusterName'
        $script:Cfg.ClusterName = 'AZL-NEW'
        Save-Answer -Cfg $script:Cfg -Key 'ClusterName'
        (Read-HVAnswersFile).ClusterName | Should -Be 'AZL-NEW'
    }
    It 'the key counts as given afterwards, once, and as a saved answer' {
        Save-Answer -Cfg $script:Cfg -Key 'ClusterName'
        Save-Answer -Cfg $script:Cfg -Key 'ClusterName'
        @($script:Cfg.Given | Where-Object { $_ -eq 'ClusterName' }).Count | Should -Be 1
        @($script:Cfg.FromSaved | Where-Object { $_ -eq 'ClusterName' }).Count | Should -Be 1
    }
    It 'a key that the command line gave stays fixed: it is not turned into a saved answer' {
        $script:Cfg.Given = @('ClusterName')
        Save-Answer -Cfg $script:Cfg -Key 'ClusterName'
        $script:Cfg.FromSaved | Should -Not -Contain 'ClusterName'
    }
}
