# The Settings entry of the first page (Start/SettingsPage.ps1): where each value comes from, which rows are left out,
# and the question "Have the questions asked again?". Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Settings page: the origin and the rows' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Cfg = New-HVQuestionsCfg
    }

    It 'Get-SettingOrigin: a saved answer, the command line or a file, or neither' {
        $script:Cfg.Given = @('SwitchName', 'VMName')
        $script:Cfg.FromSaved = @('VMName', 'DriveLetter')
        Get-SettingOrigin -Cfg $script:Cfg -Key 'SwitchName' | Should -Be 'command line or settings file'
        Get-SettingOrigin -Cfg $script:Cfg -Key 'VMName' | Should -Be 'saved answer' -Because 'the saved answer is named before the given'
        Get-SettingOrigin -Cfg $script:Cfg -Key 'DriveLetter' | Should -Be 'saved answer'
        Get-SettingOrigin -Cfg $script:Cfg -Key 'CpuCount' | Should -Be 'default, or not answered yet'
    }
    It 'Get-SettingRows leaves out the two identities and the two ways to name a place while they are empty: 16 rows' {
        $names = @(Get-SettingRows -Cfg $script:Cfg | ForEach-Object { $_.Setting })
        $names.Count | Should -Be 16
        foreach ($k in 'DiskUniqueId', 'DataTargetId', 'DiskNumber', 'DataTarget') { $names | Should -Not -Contain $k }
        foreach ($k in 'DriveLetter', 'SwitchName', 'NetAdapterName', 'ClusterName', 'IsoPath', 'RestartIfNeeded') { $names | Should -Contain $k }
    }
    It 'a DiskNumber from 0 up is shown, and so is a DataTarget that holds a place; the identities never are' {
        $script:Cfg.DiskNumber = 1
        $script:Cfg.DataTarget = 'Disk2'
        $script:Cfg.DiskUniqueId = 'UID-X'
        $script:Cfg.DataTargetId = 'ID-Y'
        $names = @(Get-SettingRows -Cfg $script:Cfg | ForEach-Object { $_.Setting })
        $names | Should -Contain 'DiskNumber'
        $names | Should -Contain 'DataTarget'
        $names | Should -Not -Contain 'DiskUniqueId'
        $names | Should -Not -Contain 'DataTargetId'
    }
    It 'DiskNumber 0 is a number, not "none": the row is shown' {
        $script:Cfg.DiskNumber = 0
        @(Get-SettingRows -Cfg $script:Cfg | ForEach-Object { $_.Setting }) | Should -Contain 'DiskNumber'
    }
    It 'a row holds the setting, its value as the questions show it, and where it comes from' {
        $script:Cfg.SwitchName = 'ExtSwitch'
        $script:Cfg.NetAdapterName = @('Port1', 'Port2')
        $script:Cfg.Given = @('SwitchName')
        $script:Cfg.FromSaved = @('NetAdapterName')
        $rows = @(Get-SettingRows -Cfg $script:Cfg)
        $switch = $rows | Where-Object { $_.Setting -eq 'SwitchName' }
        $switch.Value | Should -Be 'ExtSwitch'
        $switch.From | Should -Be 'command line or settings file'
        $ports = $rows | Where-Object { $_.Setting -eq 'NetAdapterName' }
        $ports.Value | Should -Be 'Port1, Port2'
        $ports.From | Should -Be 'saved answer'
        ($rows | Where-Object { $_.Setting -eq 'RestartIfNeeded' }).Value | Should -Be 'n'
        ($rows | Where-Object { $_.Setting -eq 'CpuCount' }).From | Should -Be 'default, or not answered yet'
    }
}

Describe 'Settings page: Show-Settings' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Write-HVAnswersFile @{ SwitchName = 'Saved'; VMName = 'SavedVM' } -Computer 'HV-NODE-01' -Tag 'ABC1234'
        $script:Cfg = (Resolve-Config -Bound @{ CpuCount = 2 }).Cfg
        Clear-HVRun
    }

    It 'shows the title, where the settings come from and the table' {
        Show-Settings -Cfg $script:Cfg | Should -Be 0
        (Get-HVConsoleMatch '^-- Settings -').Count | Should -Be 1
        (Get-HVLineMatch '^INFO From: saved answers ').Count | Should -Be 1
        (Get-HVConsoleMatch 'SwitchName +Saved +saved answer').Count | Should -Be 1
        (Get-HVConsoleMatch 'CpuCount +2 +command line or settings file').Count | Should -Be 1
    }
    It 'asks "Have the questions asked again?" with its why, and the answer y resets what the saved answers gave' {
        Set-HVAnswers @('y')
        Show-Settings -Cfg $script:Cfg | Should -Be 0
        (Get-HVConsoleMatch '^  Have the questions asked again\?$').Count | Should -Be 1
        (Get-HVConsoleMatch '^  Nothing on the server is changed by this answer\.').Count | Should -Be 1
        @($global:HVPrompts) | Should -Be @('  > [y/N]')
        $script:Cfg.FromSaved.Count | Should -Be 0
        $script:Cfg.Given | Should -Not -Contain 'SwitchName'
        $script:Cfg.Given | Should -Contain 'CpuCount' -Because 'the command line stays fixed'
        $script:Cfg.SwitchName | Should -Be 'Saved' -Because 'the values stay'
        (Get-HVLineMatch '^OK The questions are asked again the next time phase 1 or phase 2 is chosen\.').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'the answer <Answer> leaves everything as it is' -ForEach @(@{ Answer = 'n' }, @{ Answer = '' }, @{ Answer = 'no' }) {
        $given = @($script:Cfg.Given)
        Set-HVAnswers @($Answer)
        Show-Settings -Cfg $script:Cfg | Should -Be 0
        @($script:Cfg.Given) | Should -Be $given
        $script:Cfg.FromSaved | Should -Contain 'SwitchName'
        (Get-HVLineMatch '^OK The questions are asked again').Count | Should -Be 0
    }
    It 'after a reset a question is asked again, with the saved value in brackets' {
        Set-HVAnswers @('y')
        $null = Show-Settings -Cfg $script:Cfg
        Clear-HVRun
        Request-Setting $script:Cfg 'VMName' | Should -Be 'ok'
        @($global:HVPrompts) | Should -Be @('  > [SavedVM]')
    }
    It 'the wizard''s own answers (source questions) get the question too' {
        $script:Cfg.Source = 'questions'
        Show-Settings -Cfg $script:Cfg | Should -Be 0
        (Get-HVConsoleMatch '^  Have the questions asked again\?$').Count | Should -Be 1
    }
    It 'settings from <Source>: no question, and the page says to change them in the file' -ForEach @(
        @{ Source = 'file C:\x\my.json' }
        @{ Source = 'command line and defaults' }
        @{ Source = 'defaults and command line (this session cannot ask)' }
    ) {
        $script:Cfg.Source = $Source
        $given = @($script:Cfg.Given)
        Show-Settings -Cfg $script:Cfg | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVConsoleMatch 'Have the questions asked again').Count | Should -Be 0
        (Get-HVLineMatch '^INFO These settings come from a settings file: change them there\. The wizard asks none of them\.').Count | Should -Be 1
        @($script:Cfg.Given) | Should -Be $given
    }
    # S-SET-1 A long list never widens the settings page.
    #   Given   the 4 event logs of the default of EventLogsSkip and 8 ports from the settings file (any list),
    #   When    the settings page is shown,
    #   Then    each list longer than the column shows its first names (up to three, as many as fit) and "... (N in all)",
    #           the other rows stay whole, and one INFO line per cut list says where the whole list is (no detail log is
    #           open here: the settings file for the ports, the guide for the default),
    #   So that the table keeps its three columns in a window 120 wide and every row stays readable,
    #   As measured by the two cut values, the unchanged rows of SwitchName and CpuCount, no table line over 120, and the
    #           two INFO lines.
    It 'S-SET-1: a list longer than the column shows its first names and the count; the table stays 120 wide' {
        $script:Cfg.NetAdapterName = @(1..8 | ForEach-Object { 'NIC-Fab-0{0}' -f $_ })
        $script:Cfg.Given = @($script:Cfg.Given) + 'NetAdapterName'
        $script:Cfg.ConfigFile = 'C:\x\my.json'
        $rows = @(Get-SettingRows -Cfg $script:Cfg)
        ($rows | Where-Object { $_.Setting -eq 'EventLogsSkip' }).Value | Should -Be 'Security, ... (4 in all)'
        ($rows | Where-Object { $_.Setting -eq 'EventLogs' }).Value | Should -Be '*'
        ($rows | Where-Object { $_.Setting -eq 'NetAdapterName' }).Value | Should -Be 'NIC-Fab-01, NIC-Fab-02, NIC-Fab-03, ... (8 in all)'
        Show-Settings -Cfg $script:Cfg | Should -Be 0
        (Get-HVConsoleMatch 'SwitchName +Saved +saved answer').Count | Should -Be 1
        (Get-HVConsoleMatch 'CpuCount +2 +command line or settings file').Count | Should -Be 1
        $table = @(Get-HVConsoleMatch 'SwitchName +Saved')[0]
        ($table -split "`r?`n" | Measure-Object -Property Length -Maximum).Maximum | Should -BeLessOrEqual 120
        $cut = '^INFO {0}: the page shows the first names and the count\. The whole list is in {1}\.$'
        (Get-HVLineMatch ($cut -f 'NetAdapterName', 'the settings file C:\\x\\my\.json')).Count | Should -Be 1
        (Get-HVLineMatch ($cut -f 'EventLogsSkip', 'GUIDE\.html, chapter "The settings as a JSON file", which names the defaults')).Count | Should -Be 1
        (Get-HVLineMatch '^INFO \w+: the page shows').Count | Should -Be 2
    }
}
