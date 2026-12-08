# Settings: where a run reads its settings from (Settings/Resolve.ps1): the settings file, the saved answers of THIS
# server (used without a question), or the questions. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Settings: whose saved answers are these' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'Test-SavedAnswersMine owner <Owner> tag <Tag> -> <Want>' -ForEach @(
        @{ Owner = 'HV-NODE-01'; Tag = 'ABC1234'; Want = $true }
        @{ Owner = 'HV-NODE-01'; Tag = 'ZZ99999'; Want = $false }
        @{ Owner = 'OTHER-PC'; Tag = 'ABC1234'; Want = $true }
        @{ Owner = 'HV-NODE-01'; Tag = ''; Want = $true }
        @{ Owner = 'OTHER-PC'; Tag = ''; Want = $false }
        @{ Owner = ''; Tag = ''; Want = $true }
    ) {
        Test-SavedAnswersMine -Owner $Owner -Tag $Tag | Should -Be $Want
    }
    It 'a server whose board has a placeholder serial is told apart by its computer name' {
        $global:HVWorld.Serial = 'To be filled by O.E.M.'
        Get-ServiceTag | Should -BeExactly ''
        Test-SavedAnswersMine -Owner 'HV-NODE-01' -Tag 'ABC1234' | Should -BeTrue
        Test-SavedAnswersMine -Owner 'OTHER-PC' -Tag 'ABC1234' | Should -BeFalse
    }
    It 'Get-SavedAnswersOwner reads the computer and the tag, and gives empty texts for a file that cannot be read' {
        Write-HVAnswersFile @{ SwitchName = 'X' } -Computer 'HV-NODE-01' -Tag 'ABC1234'
        $who = Get-SavedAnswersOwner -Path $global:HVAnswersPath
        $who.Owner | Should -Be 'HV-NODE-01'
        $who.Tag | Should -Be 'ABC1234'
        Set-Content -LiteralPath $global:HVAnswersPath -Value 'not json'
        $none = Get-SavedAnswersOwner -Path $global:HVAnswersPath
        $none.Owner | Should -BeExactly ''
        $none.Tag | Should -BeExactly ''
    }
}

Describe 'Settings: Select-ConfigSource' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'no file and no saved answers: the questions' {
        $r = Select-ConfigSource -First (New-HVQuestionsCfg)
        $r.File | Should -BeExactly ''
        $r.Source | Should -Be 'questions'
    }
    It 'the saved answers of this server are used, WITHOUT a question' {
        Write-HVAnswersFile @{ SwitchName = 'Saved' } -Computer 'HV-NODE-01' -Tag 'ABC1234'
        $r = Select-ConfigSource -First (New-HVQuestionsCfg)
        $r.File | Should -Be $global:HVAnswersPath
        $r.Source | Should -Be "saved answers $global:HVAnswersPath"
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        $global:HVPrompts.Count | Should -Be 0
    }
    It 'saved answers that name no owner count as this server''s' {
        Set-Content -LiteralPath $global:HVAnswersPath -Value '{ "SwitchName": "Saved" }'
        (Select-ConfigSource -First (New-HVQuestionsCfg)).Source | Should -Be "saved answers $global:HVAnswersPath"
    }
    It 'the file of another server is not used: the questions, and an INFO line says why' {
        Write-HVAnswersFile @{ SwitchName = 'Theirs' } -Computer 'OTHER-PC' -Tag 'ZZ99999'
        $first = New-HVQuestionsCfg
        Clear-HVRun
        $r = Select-ConfigSource -First $first
        $r.File | Should -BeExactly ''
        $r.Source | Should -Be 'questions'
        (Get-HVLineMatch '^INFO Saved answers in .* belong to another server \(OTHER-PC ZZ99999\): not used\.').Count | Should -Be 1
    }
    It '-ConfigFile wins over saved answers' {
        Write-HVAnswersFile @{ SwitchName = 'Saved' } -Computer 'HV-NODE-01' -Tag 'ABC1234'
        $mine = Join-Path $TestDrive 'mine.json'
        '{ "SwitchName": "Mine" }' | Set-Content $mine
        $r = Select-ConfigSource -First (New-HVQuestionsCfg @{ ConfigFile = $mine })
        $r.File | Should -Be $mine
        $r.Source | Should -Be "file $mine"
    }
}

Describe 'Settings: Resolve-Config and the saved answers' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'saved answers of this server: the values are used, the source says so, nothing is asked' {
        Write-HVAnswersFile @{ SwitchName = 'Saved'; VMName = 'SavedVM' } -Computer 'HV-NODE-01' -Tag 'ABC1234'
        $r = Resolve-Config -Bound @{ CheckReady = [switch]$true }
        $r.Code | Should -Be 0
        $r.Cfg.SwitchName | Should -Be 'Saved'
        $r.Cfg.VMName | Should -Be 'SavedVM'
        $r.Cfg.Source | Should -Be "saved answers $global:HVAnswersPath"
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'saved answers count as given, as saved answers, and the command line wins over them' {
        Write-HVAnswersFile @{ SwitchName = 'Saved'; VMName = 'SavedVM' } -Computer 'HV-NODE-01' -Tag 'ABC1234'
        $r = Resolve-Config -Bound @{ SwitchName = 'FromCmd' }
        $r.Cfg.SwitchName | Should -Be 'FromCmd'
        $r.Cfg.Given | Should -Contain 'SwitchName'
        $r.Cfg.Given | Should -Contain 'VMName'
        $r.Cfg.FromSaved | Should -Contain 'VMName'
        $r.Cfg.FromSaved | Should -Not -Contain 'SwitchName' -Because 'the command line fixed it'
    }
    It 'saved answers are used in a session that cannot ask too' {
        Set-HVCanAsk $false
        Write-HVAnswersFile @{ SwitchName = 'Saved' } -Computer 'HV-NODE-01' -Tag 'ABC1234'
        $r = Resolve-Config -Bound @{}
        $r.Cfg.SwitchName | Should -Be 'Saved'
        $r.Cfg.Source | Should -Match '^saved answers '
    }
    It 'the answers of another server are not used: the defaults apply and the source is the questions' {
        Write-HVAnswersFile @{ SwitchName = 'Theirs' } -Computer 'OTHER-PC' -Tag 'ZZ99999'
        $r = Resolve-Config -Bound @{}
        $r.Cfg.SwitchName | Should -BeExactly ''
        $r.Cfg.Source | Should -Be 'questions'
    }
    It 'a saved answers file with a bad value stops with code 1 and names the setting' {
        Set-Content -LiteralPath $global:HVAnswersPath -Value '{ "MaxMigrations": 99 }'
        $r = Resolve-Config -Bound @{}
        $r.Code | Should -Be 1
        (Get-HVLineMatch '^FAIL .*MaxMigrations').Count | Should -Be 1
    }
    It 'the source text of a run: <Name>' -ForEach @(
        @{ Name = 'questions'; Can = $true; File = $false; Want = '^questions$' }
        @{ Name = 'no one to ask'; Can = $false; File = $false; Want = '^defaults and command line \(this session cannot ask\)$' }
        @{ Name = 'a settings file'; Can = $true; File = $true; Want = '^file .*mine\.json$' }
        @{ Name = 'a settings file, no one to ask'; Can = $false; File = $true; Want = '^file .*mine\.json$' }
    ) {
        Set-HVCanAsk $Can
        $bound = @{}
        if ($File) {
            $mine = Join-Path $TestDrive 'mine.json'
            '{ "SwitchName": "Mine" }' | Set-Content $mine
            $bound.ConfigFile = $mine
        }
        (Resolve-Config -Bound $bound).Cfg.Source | Should -Match $Want
    }
}
