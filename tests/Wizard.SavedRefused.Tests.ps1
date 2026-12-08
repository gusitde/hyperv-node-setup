# Way 1: a value from the saved answers that the server refuses now (too many processors, too much memory, a version it
# cannot make, a letter in conflict, ports that are gone) is asked again; the same value from the command line is not
# asked: exit code 1. Invoke-Wizard is called directly with a settings object built as a run builds it.
# Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Wizard: a refused saved value is asked again' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        $W = $global:HVWorld
        $W.VM = $null; $W.Cpus = 8; $W.Ram = [int64]64GB
        $iso = New-HVIso -Dir $TestDrive
        $script:Base = [ordered]@{ MigrationNetwork = ''; MaxMigrations = 2; SwitchName = 'ExtSwitch'; NetAdapterName = @('Port1'); VMName = 'VM01'
            CpuCount = 4; MemoryGB = 8; DiskGB = 127; GuestOS = 'Windows'; VMVlanId = 0; TargetVersion = '10.0'; IsoPath = $iso; DriveLetter = 'V' }
        $script:MkCfg = {
            param($Over, [string[]]$Saved)
            $v = [ordered]@{}
            foreach ($k in $script:Base.Keys) { $v[$k] = $script:Base[$k] }
            foreach ($k in $Over.Keys) { $v[$k] = $Over[$k] }
            $c = New-NodeConfig -Values $v; $c.Source = 'saved answers x'
            $c | Add-Member -NotePropertyName FromSaved -NotePropertyValue @($Saved) -Force
            return $c
        }
        $script:Ask = {
            param($Cfg)
            Invoke-Wizard -Cfg $Cfg -Protected (Get-ProtectedDisks -Disks @(Get-Disk)) -Running $true -Ports @(Get-PortPlan)
        }
    }

    It 'CpuCount from the saved answers is too high: asked again (WARN), then accepted' {
        $c = & $script:MkCfg @{ CpuCount = 99 } @('CpuCount')
        Set-HVAnswers @('4')
        & $script:Ask $c | Should -Be 0
        $c.CpuCount | Should -Be 4
        (Get-HVLineMatch '^WARN This host has 8 logical processors').Count | Should -Be 1
    }
    It 'CpuCount from the command line (not saved) and too high: exit code 1, no question' {
        $c = & $script:MkCfg @{ CpuCount = 99 } @()
        & $script:Ask $c | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 0
    }
    It 'MemoryGB from the saved answers is too high: asked again' {
        $c = & $script:MkCfg @{ MemoryGB = 64 } @('MemoryGB')
        Set-HVAnswers @('8')
        & $script:Ask $c | Should -Be 0
        $c.MemoryGB | Should -Be 8
    }
    It 'TargetVersion from the saved answers is above what the host makes: asked again' {
        $c = & $script:MkCfg @{ TargetVersion = '12.0' } @('TargetVersion')
        $global:HVWorld.Versions = @('8.0', '9.0', '10.0')
        Set-HVAnswers @('10.0')
        & $script:Ask $c | Should -Be 0
        $c.TargetVersion | Should -Be '10.0'
    }
    It 'a saved value that is refused three times in a row ends with 1' {
        $c = & $script:MkCfg @{ CpuCount = 99 } @('CpuCount')
        Set-HVAnswers @('50', '60', '70')
        & $script:Ask $c | Should -Be 1
    }
    It 'a saved DriveLetter in conflict is asked again' {
        $W = $global:HVWorld
        $W.Volumes['W'] = [pscustomobject]@{ DriveType = 'CD-ROM'; Size = 0; SizeRemaining = 0; FileSystem = 'UDF'; FileSystemLabel = 'DVD' }
        $W.Volumes.Remove('V'); $W.LetterDisk.Remove('V')
        $c = & $script:MkCfg @{ DriveLetter = 'W' } @('DriveLetter')
        $c.DataTarget = ''
        Enable-HVMarking @('1', 'Enter') -NoStorage
        $global:HVKeys.Clear(); Set-HVKeys @('1', 'Enter')
        Set-HVAnswers @('V', '')
        $null = & $script:Ask $c
        $c.DriveLetter | Should -Be 'V'
        (Get-HVConsoleMatch 'CD-ROM drive').Count | Should -BeGreaterThan 0
    }
    It 'saved ports that are refused are marked again' {
        $global:HVWorld.Switches = @()
        $c = & $script:MkCfg @{ NetAdapterName = @('Port9') } @('NetAdapterName')
        Enable-HVMarking @('1', 'Enter') -NoStorage
        & $script:Ask $c | Should -Be 0
        @($c.NetAdapterName) | Should -Be @('Port1')
    }
    It 'the same ports from the command line are not asked again: exit code 1' {
        $global:HVWorld.Switches = @()
        $c = & $script:MkCfg @{ NetAdapterName = @('Port9') } @()
        & $script:Ask $c | Should -Be 1
    }
}
