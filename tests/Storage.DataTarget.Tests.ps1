# DataTarget: the setting that names the place for the VMs. Its facts in the code, its value on the command line and in
# a JSON file, and what phase 1 does when the key is not in the STORAGE list. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:LauncherPath = Join-Path $global:HVRoot 'Setup-HyperVNode.ps1'
}
AfterAll { Restore-HVEnvironment }

Describe 'DataTarget: facts of the code' {
    It 'the version is a plain x.y.z and the minimum place is 100 GB' {
        $script:ScriptVersion | Should -Match '^\d+\.\d+\.\d+$'
        $script:MinTargetBytes | Should -Be 100GB
    }
    It 'Get-Help works: the comment help is read, DataTarget is a documented parameter' {
        $help = [System.Management.Automation.Language.Parser]::ParseFile($script:LauncherPath, [ref]$null, [ref]$null).GetHelpContent()
        $help | Should -Not -BeNullOrEmpty
        $help.Parameters.Keys | Should -Contain 'DATATARGET'
    }
    It 'the command line takes D:, d: and D (written D:), disk keys as the table writes them, and refuses C: and what is no key' {
        $line = { param($v) Read-CommandLine -Bound @{ DataTarget = $v } }
        foreach ($case in @(@('D:', 'D:'), @('d:', 'D:'), @('D', 'D:'), @('Disk1', 'Disk1'), @('disk2', 'Disk2'), @('disk1part3', 'Disk1Part3'))) {
            $r = & $line $case[0]
            $r.Error | Should -BeExactly '' -Because $case[0]
            $r.Values['DataTarget'] | Should -BeExactly $case[1]
        }
        foreach ($no in 'C:', 'Disk', 'Disk1Foo', 'E:\') {
            (& $line $no).Error | Should -Match '^The command line: DataTarget: .*STORAGE list' -Because $no
        }
    }
    It 'the Storage module list holds Set-Partition and it is a changing command' {
        $script:RequiredCommands['Storage'] | Should -Contain 'Set-Partition'
        $global:HVChangingCmdlets | Should -Contain 'Set-Partition'
    }
}

Describe 'DataTarget: the setting, JSON, command line' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
    }

    It 'Test-SettingValue target: <In> -> <Out>' -ForEach @(
        @{ In = 'd:'; Out = 'D:' }, @{ In = 'D'; Out = 'D:' }, @{ In = 'Z:'; Out = 'Z:' }
        @{ In = 'disk2'; Out = 'Disk2' }, @{ In = 'DISK02'; Out = 'Disk2' }
        @{ In = 'disk0free'; Out = 'Disk0Free' }, @{ In = 'Disk1PART3'; Out = 'Disk1Part3' }
    ) {
        $t = Test-SettingValue -Spec (Get-SettingSpec 'DataTarget') -Value $In
        $t.Ok | Should -BeTrue; $t.Value | Should -BeExactly $Out
    }
    It 'Test-SettingValue target refuses "<In>"' -ForEach @(
        @{ In = 'Disk' }, @{ In = 'Disk1Foo' }, @{ In = 'E:\' }, @{ In = '' }, @{ In = 'Disk1Free2' }
    ) {
        (Test-SettingValue -Spec (Get-SettingSpec 'DataTarget') -Value $In).Ok | Should -BeFalse
    }
    It 'A: B: C: are refused like on the command line (pattern D-Z): <In>' -ForEach @(
        @{ In = 'C:' }, @{ In = 'c:' }, @{ In = 'A:' }, @{ In = 'b' }
    ) {
        (Test-SettingValue -Spec (Get-SettingSpec 'DataTarget') -Value $In).Ok | Should -BeFalse
    }
    It 'JSON: the value is normalized, a bad one is an error naming DataTarget' {
        $p = Join-Path (Get-HVFolder) 'dt.json'; '{ "DataTarget": "d:" }' | Set-Content $p
        (Read-ConfigFile -Path $p).Values.DataTarget | Should -Be 'D:'
        '{ "DataTarget": "Disk" }' | Set-Content $p
        (Read-ConfigFile -Path $p).Error | Should -Match 'DataTarget'
    }
    It 'command line: Resolve-Config carries DataTarget over the file' {
        $p = Join-Path (Get-HVFolder) 'dt2.json'; '{ "DataTarget": "Disk1" }' | Set-Content $p
        (Resolve-Config -Bound @{ ConfigFile = $p; DataTarget = 'Disk2Free' }).Cfg.DataTarget | Should -Be 'Disk2Free'
        (Resolve-Config -Bound @{ ConfigFile = $p }).Cfg.DataTarget | Should -Be 'Disk1'
    }
}

Describe 'DataTarget: a key that phase 1 cannot use' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    It 'a key that is not in the STORAGE list: FAIL, exit 1, no change, in a session that cannot ask' {
        Set-HVCanAsk $false
        $cfg = New-HVCfg -Extra @{ DataTarget = 'Disk7' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 1
        $text = "FAIL DataTarget 'Disk7' is not in the STORAGE list\. Set DataTarget to a key of the STORAGE list above\."
        (Get-HVLineMatch $text).Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'a key that is not in the STORAGE list: FAIL, exit 1, no question, no change, in a session that can ask' {
        Set-HVDefaultAnswer 'yes'
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso; DataTarget = 'D:' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 1
        $text = "FAIL DataTarget 'D:' is not in the STORAGE list\. Set DataTarget to a key of the STORAGE list above\."
        (Get-HVLineMatch $text).Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'DataTarget C: can never be in the list (protected): exit 1, no change' {
        Set-HVDefaultAnswer 'yes'
        $cfg = New-HVCfg -Extra @{ IsoPath = $script:Iso; DataTarget = 'C:' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 1
        (Get-HVLineMatch "^FAIL DataTarget 'C:' is not in the STORAGE list").Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
}
