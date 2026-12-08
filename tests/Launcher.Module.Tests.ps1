# The module and the launcher, as a user meets them: loaded in a child process (a clean session), help text, the
# parameters against the settings table, and the launcher started without its folder HyperVNode.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Pwsh = [Environment]::ProcessPath
    $script:Work = Join-Path ([System.IO.Path]::GetTempPath()) ('hvlauncher-' + [guid]::NewGuid().ToString('N'))
    $null = [System.IO.Directory]::CreateDirectory($script:Work)
    # Runs a script text in a child process; returns @{ Lines; Code }.
    function Invoke-HVChild {
        param([string]$Name, [string]$Text, [string[]]$Arguments = @())
        $file = Join-Path $script:Work "$Name.ps1"
        [System.IO.File]::WriteAllText($file, $Text)
        $env:HV_ROOT = $global:HVRoot
        $lines = @(& $script:Pwsh -NoProfile -File $file @Arguments 2>&1 | ForEach-Object { "$_" })
        return @{ Lines = $lines; Code = $LASTEXITCODE }
    }
    $script:Launcher = Get-Command -Name (Join-Path $global:HVRoot 'Setup-HyperVNode.ps1')
}
AfterAll {
    Remove-Item -LiteralPath $script:Work -Recurse -Force -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The module' {
    BeforeAll {
        $text = @'
Import-Module (Join-Path $env:HV_ROOT 'HyperVNode/HyperVNode.psd1') -Force -ErrorAction Stop
$m = Get-Module -Name HyperVNode
'EXPORTS=' + (($m.ExportedCommands.Keys | Sort-Object) -join ',')
'VARIABLES=' + @($m.ExportedVariables.Keys).Count
'VERSION=' + $m.Version
'ROOT=' + [System.IO.Path]::GetFileName($m.Path)
'@
        $script:Loaded = Invoke-HVChild -Name 'import' -Text $text
        $versionText = [System.IO.File]::ReadAllText((Join-Path $global:HVRoot 'HyperVNode/Core/Version.ps1'))
        $script:FileVersion = [regex]::Match($versionText, "ScriptVersion\s*=\s*'([^']+)'").Groups[1].Value
    }

    It 'Import-Module of the manifest works, with no error and exit code 0' {
        $script:Loaded.Code | Should -Be 0
        @($script:Loaded.Lines | Where-Object { $_ -match 'rror' }).Count | Should -Be 0
        $script:Loaded.Lines | Should -Contain 'ROOT=HyperVNode.psm1'
    }
    It 'it exports exactly Start-HyperVNode, and no variable' {
        $script:Loaded.Lines | Should -Contain 'EXPORTS=Start-HyperVNode'
        $script:Loaded.Lines | Should -Contain 'VARIABLES=0'
    }
    It 'the module version equals the version of Core/Version.ps1' {
        $script:FileVersion | Should -Match '^\d+\.\d+\.\d+$'
        $script:Loaded.Lines | Should -Contain "VERSION=$script:FileVersion"
    }
    It 'the manifest passes Test-ModuleManifest and names the launcher entry as its only function' {
        $info = Test-ModuleManifest -Path (Join-Path $global:HVRoot 'HyperVNode/HyperVNode.psd1')
        @($info.ExportedFunctions.Keys) | Should -Be @('Start-HyperVNode')
        $info.RootModule | Should -Be 'HyperVNode.psm1'
    }
}

Describe 'The help text of the launcher' {
    BeforeAll {
        $text = @'
$path = Join-Path $env:HV_ROOT 'Setup-HyperVNode.ps1'
$h = Get-Help $path -Full
'SYNOPSIS=' + ($h.Synopsis -replace '\s+', ' ').Trim()
'PARAMS=' + (($h.parameters.parameter | ForEach-Object { $_.name }) -join ',')
'UNDOCUMENTED=' + (($h.parameters.parameter | Where-Object { -not $_.description } | ForEach-Object { $_.name }) -join ',')
'EXAMPLES=' + @($h.examples.example).Count
'@
        $script:Help = Invoke-HVChild -Name 'help' -Text $text
        $script:Names = @(($script:Help.Lines | Where-Object { $_ -like 'PARAMS=*' }) -replace '^PARAMS=', '' -split ',')
    }

    It 'Get-Help shows the synopsis: a wizard that turns a Dell server into a Hyper-V node' {
        $line = @($script:Help.Lines | Where-Object { $_ -like 'SYNOPSIS=*' })[0]
        $line | Should -Match 'wizard that turns a Dell server into a Hyper-V node'
        $line | Should -Match 'Phase 5 then moves the VMs, one at a time, each only after your yes\.$'
    }
    It 'Get-Help lists the parameters Phase and CheckReady' {
        $script:Names | Should -Contain 'Phase'
        $script:Names | Should -Contain 'CheckReady'
    }
    It 'there is no parameter <Name>' -ForEach @(
        @{ Name = 'Apply' }, @{ Name = 'Report' }, @{ Name = 'SpeedTest' }, @{ Name = 'PrepareMove' }
    ) {
        $script:Names | Should -Not -Contain $Name
    }
    It 'every parameter has its description in the help, and there are examples' {
        $script:Help.Lines | Should -Contain 'UNDOCUMENTED='
        $script:Names.Count | Should -Be $script:Launcher.Parameters.Keys.Where({ $_ -notin [System.Management.Automation.PSCmdlet]::CommonParameters }).Count
        @($script:Help.Lines | Where-Object { $_ -like 'EXAMPLES=*' })[0] | Should -Not -Be 'EXAMPLES=0'
    }
}

Describe 'Every parameter of the launcher is used' {
    BeforeAll {
        $common = [System.Management.Automation.PSCmdlet]::CommonParameters
        $script:Own = @($script:Launcher.Parameters.Keys | Where-Object { $_ -notin $common } | Sort-Object)
    }
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'the parameter <_> is a key of the defaults of the run: a setting of the schema or a mode key' -ForEach @(
        'Phase', 'CheckReady', 'ConfigFile', 'DiskNumber', 'DataTarget', 'DriveLetter', 'VolumeLabel', 'MinDiskTB', 'SwitchName',
        'NetAdapterName', 'MigrationNetwork', 'MaxMigrations', 'VMName', 'CpuCount', 'MemoryGB', 'DiskGB', 'GuestOS', 'VMVlanId',
        'TargetVersion', 'IsoPath', 'RestartIfNeeded', 'ClusterName', 'DestinationHost'
    ) {
        $script:Own | Should -Contain $_
        $script:Defaults.Keys | Should -Contain $_
    }
    It 'the launcher has no parameter that is not in this list: none can be silently ignored' {
        $fromDefaults = @($script:Defaults.Keys | Where-Object { $script:Own -contains $_ })
        @($script:Own | Where-Object { $fromDefaults -notcontains $_ }).Count | Should -Be 0
    }
    It 'a value given for <Key> reaches the settings of the run' -ForEach @(
        @{ Key = 'DiskNumber'; Value = 3 }, @{ Key = 'DataTarget'; Value = 'Disk2' }, @{ Key = 'IsoPath'; Value = 'D:\ISO\a.iso' }
        @{ Key = 'DriveLetter'; Value = 'E' }, @{ Key = 'VolumeLabel'; Value = 'Lab-1' }, @{ Key = 'MinDiskTB'; Value = 7 }
        @{ Key = 'SwitchName'; Value = 'ExtSw' }, @{ Key = 'NetAdapterName'; Value = @('Port1') }
        @{ Key = 'MigrationNetwork'; Value = '10.10.50.0/24' }, @{ Key = 'MaxMigrations'; Value = 3 }, @{ Key = 'VMName'; Value = 'VMX' }
        @{ Key = 'CpuCount'; Value = 2 }, @{ Key = 'MemoryGB'; Value = 4 }, @{ Key = 'DiskGB'; Value = 50 }
        @{ Key = 'GuestOS'; Value = 'Linux' }, @{ Key = 'VMVlanId'; Value = 5 }, @{ Key = 'TargetVersion'; Value = '12.0' }
        @{ Key = 'ClusterName'; Value = 'AZL-OLD' }, @{ Key = 'DestinationHost'; Value = 'azl-n1' }, @{ Key = 'Phase'; Value = 2 }
        @{ Key = 'RestartIfNeeded'; Value = [switch]$true }, @{ Key = 'CheckReady'; Value = [switch]$true }
    ) {
        $resolved = Resolve-Config -Bound @{ $Key = $Value }
        $resolved.Code | Should -Be 0
        $got = $resolved.Cfg.$Key
        $expected = $Value
        if ($Value -is [switch]) { $expected = $Value.IsPresent }
        @($got) | Should -Be @($expected)
    }
}

Describe 'The launcher without its folder' {
    BeforeAll {
        $script:Alone = Join-Path $script:Work 'alone'
        $null = [System.IO.Directory]::CreateDirectory($script:Alone)
        Copy-Item -LiteralPath (Join-Path $global:HVRoot 'Setup-HyperVNode.ps1') -Destination $script:Alone
        $script:Run = @(& $script:Pwsh -NoProfile -File (Join-Path $script:Alone 'Setup-HyperVNode.ps1') 2>&1 | ForEach-Object { "$_" })
        $script:Code = $LASTEXITCODE
    }

    It 'ends with exit code 3' {
        $script:Code | Should -Be 3
    }
    It 'says that the folder HyperVNode is not next to the script and to copy the whole unzipped folder' {
        $text = $script:Run -join ' '
        $text | Should -Match "The folder 'HyperVNode' is not next to this script"
        $text | Should -Match 'Copy the whole unzipped folder to the server, not this file alone'
    }
    It 'a folder that is there but cannot be loaded ends with 3 and says FAILED' {
        $broken = Join-Path $script:Work 'broken'
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $broken 'HyperVNode'))
        Copy-Item -LiteralPath (Join-Path $global:HVRoot 'Setup-HyperVNode.ps1') -Destination $broken
        [System.IO.File]::WriteAllText((Join-Path $broken 'HyperVNode/HyperVNode.psd1'), '@{ RootModule = ''Missing.psm1'' }')
        $out = @(& $script:Pwsh -NoProfile -File (Join-Path $broken 'Setup-HyperVNode.ps1') 2>&1 | ForEach-Object { "$_" })
        $LASTEXITCODE | Should -Be 3
        ($out -join ' ') | Should -Match 'FAILED: the module HyperVNode could not be loaded'
    }
}
