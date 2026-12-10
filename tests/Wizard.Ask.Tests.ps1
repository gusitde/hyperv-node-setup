# Request-Setting (one question) and the settings table: the question and its why are printed, the prompt shows what
# Enter does, three tries, a given setting is not asked, and every setting that the wizard asks has a why.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The keys that the wizard files ask with Request-Setting: 'Request-Setting $Cfg 'Key'' and the lists of a foreach.
    function global:Get-HVAskedKeys {
        $keys = @()
        foreach ($f in @(& $global:RealGetChildItem -LiteralPath (Join-Path $global:HVRoot 'HyperVNode/Wizard') -Filter '*.ps1')) {
            foreach ($line in [System.IO.File]::ReadAllLines($f.FullName)) {
                if ($line -notmatch 'Request-Setting') { continue }
                $keys += @([regex]::Matches($line, "'(\w+)'") | ForEach-Object { $_.Groups[1].Value })
            }
        }
        return @($keys | Where-Object { Get-SettingSpec $_ } | Sort-Object -Unique)
    }
}
AfterAll {
    Remove-Item 'function:global:Get-HVAskedKeys' -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Wizard: Request-Setting' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Cfg = New-HVQuestionsCfg
    }

    It 'prints the question and its why, then asks with the default in brackets; Enter keeps the default' {
        Request-Setting $script:Cfg 'DriveLetter' | Should -Be 'ok'
        (Get-HVConsoleMatch '^  Drive letter of the data volume$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  The place you mark next gets this letter').Count | Should -Be 1
        @($global:HVPrompts) | Should -Be @('  > [V]')
        $script:Cfg.DriveLetter | Should -Be 'V'
    }
    It 'a required setting without a default asks with "(Enter cancels)" and Enter cancels' {
        Request-Setting $script:Cfg 'SwitchName' | Should -Be 'cancelled'
        @($global:HVPrompts) | Should -Be @('  > (Enter cancels)')
    }
    It 'a setting that is not required and has no value asks with "  >" and Enter leaves it empty' {
        Request-Setting $script:Cfg 'MigrationNetwork' | Should -Be 'ok'
        @($global:HVPrompts) | Should -Be @('  >')
        $script:Cfg.MigrationNetwork | Should -BeExactly ''
    }
    It 'a yes or no setting shows its value as y or n' {
        Request-Setting $script:Cfg 'RestartIfNeeded' | Should -Be 'ok'
        @($global:HVPrompts) | Should -Be @('  > [n]')
    }
    It 'a typed valid answer is taken, normalized, and ends the question' {
        Set-HVAnswers @('e:')
        Request-Setting $script:Cfg 'DriveLetter' | Should -Be 'ok'
        $script:Cfg.DriveLetter | Should -Be 'E'
        $global:HVPrompts.Count | Should -Be 1
    }
    It 'three invalid answers: three prompts, three WARN lines naming the setting, the result is invalid' {
        Set-HVAnswers @('1', 'C', 'AA')
        Request-Setting $script:Cfg 'DriveLetter' | Should -Be 'invalid'
        $global:HVPrompts.Count | Should -Be 3
        (Get-HVLineMatch '^WARN DriveLetter: one letter from D to Z').Count | Should -Be 3
        $script:Cfg.DriveLetter | Should -Be 'V' -Because 'a refused answer changes nothing'
    }
    It 'an invalid answer then a valid one on the second try: ok, two prompts, the question is printed once' {
        Set-HVAnswers @('C', 'W')
        Request-Setting $script:Cfg 'DriveLetter' | Should -Be 'ok'
        $global:HVPrompts.Count | Should -Be 2
        $script:Cfg.DriveLetter | Should -Be 'W'
        (Get-HVConsoleMatch '^  Drive letter of the data volume$').Count | Should -Be 1
    }
    It 'a setting that is given is not asked: ok, no prompt, no question printed' {
        $script:Cfg.Given = @('DriveLetter')
        Request-Setting $script:Cfg 'DriveLetter' | Should -Be 'ok'
        $global:HVPrompts.Count | Should -Be 0
        (Get-HVConsoleMatch 'Drive letter of the data volume').Count | Should -Be 0
    }
    It 'a given setting is asked when -Force says so' {
        $script:Cfg.Given = @('DriveLetter')
        Set-HVAnswers @('x')
        Request-Setting $script:Cfg 'DriveLetter' -Force | Should -Be 'ok'
        $script:Cfg.DriveLetter | Should -Be 'X'
    }
    It 'a setting without a why prints the question only' {
        Request-Setting $script:Cfg 'NetAdapterName' | Should -Be 'cancelled'
        @(Get-HVConsoleMatch '^  Ports for the switch').Count | Should -Be 1
        @($global:HVConsole | Where-Object { $_ -notmatch '^$|ASK' }).Count | Should -Be 1
    }
}

Describe 'Wizard: the settings table says why' {
    It 'finds the settings that the wizard files ask (20 of them)' {
        $asked = Get-HVAskedKeys
        $asked.Count | Should -Be 20
        foreach ($k in 'DriveLetter', 'VolumeLabel', 'MigrationNetwork', 'MaxMigrations', 'SwitchName', 'VMName', 'CpuCount', 'MemoryGB',
            'DiskGB', 'GuestOS', 'VMVlanId', 'TargetVersion', 'IsoPath', 'RestartIfNeeded', 'ClusterName',
            'VMInstallOS', 'VMComputerName', 'VMAddress', 'VMGateway', 'VMDns') { $asked | Should -Contain $k }
    }
    It 'every setting that the wizard asks has a why of its own' {
        foreach ($k in (Get-HVAskedKeys)) {
            $why = "$((Get-SettingSpec $k).Why)"
            $why.Trim() | Should -Not -BeNullOrEmpty -Because "$k is asked and must say why"
            $why | Should -Not -Be (Get-SettingSpec $k).Ask -Because "$k"
        }
    }
    It 'every setting has a question text' {
        foreach ($s in $script:Settings) { "$($s.Ask)".Trim() | Should -Not -BeNullOrEmpty -Because $s.Key }
    }
}
