# The dry run of step 1.2 warns about two things: a data volume with less room than the VM disk can grow to, and a
# settings file that is on the volume that gets another letter. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Storage: warnings of the dry run' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Set-HVCanAsk $false
        $script:Iso = New-HVIso -Dir $TestDrive
    }

    It 'a ready volume with less free space than DiskGB + 20 GB and no VM yet: WARN' {
        $W = $global:HVWorld
        Add-HVEndState -W $W
        $W.VM = $null
        $W.Volumes['V'] | Add-Member -NotePropertyName SizeRemaining -NotePropertyValue ([int64]100GB) -Force
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24'; IsoPath = $script:Iso })
        (Get-HVLineMatch '^WARN 1\.2 Storage: only .* free on V:; the VM disk can grow to 127 GB').Count | Should -Be 1
    }
    It 'a ready volume with enough free space: no warning' {
        $W = $global:HVWorld
        Add-HVEndState -W $W
        $W.VM = $null
        $W.Volumes['V'] | Add-Member -NotePropertyName SizeRemaining -NotePropertyValue ([int64]400GB) -Force
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24'; IsoPath = $script:Iso })
        (Get-HVLineMatch '^WARN 1\.2 Storage: only').Count | Should -Be 0
    }
    It 'a ready volume with little room but the VM already there: no warning' {
        $W = $global:HVWorld
        Add-HVEndState -W $W
        $W.Volumes['V'] | Add-Member -NotePropertyName SizeRemaining -NotePropertyValue ([int64]100GB) -Force
        Add-HVReadyVM -W $W
        $null = Invoke-PhaseSetup -Cfg (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' })
        (Get-HVLineMatch '^WARN 1\.2 Storage: only').Count | Should -Be 0
    }
    It 'a settings file on the volume that becomes V: gives a WARN with the new path' {
        Set-HVStorage 'volume'
        Mock Resolve-Path { [pscustomobject]@{ ProviderPath = 'D:\cfg\x.json' } }
        $cfg = New-HVCfg -Extra @{ DataTarget = 'D:'; IsoPath = $script:Iso; ConfigFile = 'D:\cfg\x.json' }
        $cfg.Source = 'file D:\cfg\x.json'
        $null = Invoke-PhaseSetup -Cfg $cfg
        $text = '^WARN 1\.2 Storage: the settings file D:\\cfg\\x\.json is on D:, which becomes V:: run the next run with -ConfigFile V:\\cfg\\x\.json$'
        (Get-HVLineMatch $text).Count | Should -Be 1
    }
    It 'a settings file on another letter: no warning about it' {
        Set-HVStorage 'volume'
        Mock Resolve-Path { [pscustomobject]@{ ProviderPath = 'E:\cfg\x.json' } }
        $cfg = New-HVCfg -Extra @{ DataTarget = 'D:'; IsoPath = $script:Iso; ConfigFile = 'E:\cfg\x.json' }
        $null = Invoke-PhaseSetup -Cfg $cfg
        (Get-HVLineMatch 'the settings file').Count | Should -Be 0
    }
}
