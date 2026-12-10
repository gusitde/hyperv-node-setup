# The DISKS table of phase 1 belongs to the older way to name the place for the VMs (no DataTarget). A run with the questions marks the
# place in the STORAGE list and prints no DISKS table; a settings-file run without DataTarget prints it under STORAGE, with the INFO line
# that says what USE, CHOOSE and SKIP mean; with DataTarget the table is not printed.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The DISKS table' {
    BeforeEach {
        Reset-HV -Kind 'blank'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $global:HVTempFolder
        $script:Info = '^INFO The settings name no place \(DataTarget\): the empty disk marked USE is taken by itself\. ' +
            'CHOOSE: only when DiskNumber names it\. SKIP: never used\.$'
        $script:RunFile = {
            param($Extra)
            $values = [ordered]@{ SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); IsoPath = $script:Iso; VMInstallOS = $false } + $Extra
            $path = Join-Path (Get-HVFolder) 'disks-settings.json'
            ConvertTo-Json -InputObject $values | Set-Content -LiteralPath $path -Encoding UTF8
            Set-HVCanAsk $false
            return (Get-HVExit (Invoke-HyperVNode -Bound @{ Phase = 1; ConfigFile = $path }))
        }
    }

    It 'a run with the questions marks the place in the STORAGE list and prints no DISKS table' {
        Clear-HVRun
        Enable-HVMarking
        Set-HVAnswers @('1', '', '', '10.10.50.0/24', '', 'ExtSwitch', '', '', '', '', '', '', '', $script:Iso, 'n', 'n', 'y', 'yes', 'y', 'y')
        Get-HVExit (Invoke-HyperVNode -Bound @{}) | Should -Be 10
        (Get-HVConsoleMatch '^==== STORAGE ').Count | Should -Be 1
        (Get-HVConsoleMatch '^==== DISKS ').Count | Should -Be 0
        (Get-HVLineMatch $script:Info).Count | Should -Be 0
    }
    It 'phase 1 starts with SERVER and PORTS, not with DISKS' {
        Clear-HVRun
        Enable-HVMarking
        Set-HVAnswers @('1', '', '', '10.10.50.0/24', '', 'ExtSwitch', '', '', '', '', '', '', '', $script:Iso, 'n', 'n', 'y', 'yes', 'y', 'y')
        $null = Invoke-HyperVNode -Bound @{}
        $sections = @($global:HVConsole | Where-Object { $_ -match '^==== ' } | ForEach-Object { ($_ -replace '^==== ', '' -replace ' =+$', '') })
        $sections[0] | Should -Match '^SERVER'
        $sections[1] | Should -Match '^PORTS'
    }
    It 'a settings file without DataTarget prints DISKS after STORAGE, with the INFO line first, and the disk marked USE' {
        & $script:RunFile @{} | Should -Be 0
        (Get-HVConsoleMatch '^==== DISKS ').Count | Should -Be 1
        (Get-HVLineMatch $script:Info).Count | Should -Be 1
        $console = @($global:HVConsole)
        $storage = [array]::IndexOf($console, @($console | Where-Object { $_ -match '^==== STORAGE ' })[0])
        $disks = [array]::IndexOf($console, @($console | Where-Object { $_ -match '^==== DISKS ' })[0])
        $info = [array]::IndexOf($console, @($console | Where-Object { $_ -match $script:Info.Replace('^INFO', '^  INFO ') })[0])
        $storage | Should -BeLessThan $disks
        $info | Should -Be ($disks + 1)
        (Get-HVConsoleMatch '(?m)^\s*1 +USE ').Count | Should -Be 1
        (Get-HVConsoleMatch '(?m)^\s*0 +SKIP ').Count | Should -Be 1
    }
    It 'a settings file with DataTarget prints no DISKS table and no INFO line about it' {
        & $script:RunFile @{ DataTarget = 'Disk1' } | Should -Be 0
        (Get-HVConsoleMatch '^==== STORAGE ').Count | Should -Be 1
        (Get-HVConsoleMatch '^==== DISKS ').Count | Should -Be 0
        (Get-HVLineMatch 'The settings name no place').Count | Should -Be 0
    }
}
