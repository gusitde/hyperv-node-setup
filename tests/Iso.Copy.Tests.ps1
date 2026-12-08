# Copy-IsoToDataVolume: the real function on real files in the temp folder of the test.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Copy-IsoToDataVolume (the real function, real files)' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        $script:Iso = New-HVIso -Dir $TestDrive
        # the script's own copy function, not the mock: reload it from the script text
        $m = [regex]::Match((Get-HVSourceText), '(?s)function Copy-IsoToDataVolume \{.*?\r?\n\}\r?\n')
        $m.Success | Should -BeTrue
        . ([scriptblock]::Create($m.Value.Replace('function Copy-IsoToDataVolume', 'function Copy-IsoReal')))
        $script:IsoDir = Join-Path $TestDrive 'iso-target'
        if (Test-Path -LiteralPath $script:IsoDir) { [System.IO.Directory]::Delete($script:IsoDir, $true) }
        $script:Cfg2 = [pscustomobject]@{ IsoDir = $script:IsoDir }
    }

    It 'copies the ISO into IsoDir, leaves no .partial file and returns the target' {
        $t = Copy-IsoReal -Cfg $script:Cfg2 -Source $script:Iso
        $t | Should -Be (Join-Path $script:IsoDir 'WS2022.iso')
        Test-Path $t | Should -BeTrue
        (Get-Item $t).Length | Should -Be (Get-Item $script:Iso).Length
        @(Get-ChildItem $script:IsoDir -Filter '*.partial').Count | Should -Be 0
    }
    It 'a second call with the same file copies nothing again' {
        $null = Copy-IsoReal -Cfg $script:Cfg2 -Source $script:Iso
        $stamp = (Get-Item (Join-Path $script:IsoDir 'WS2022.iso')).LastWriteTimeUtc
        Start-Sleep -Milliseconds 50
        $null = Copy-IsoReal -Cfg $script:Cfg2 -Source $script:Iso
        (Get-Item (Join-Path $script:IsoDir 'WS2022.iso')).LastWriteTimeUtc | Should -Be $stamp
    }
    It 'a different file of the same name in IsoDir throws' {
        $null = [System.IO.Directory]::CreateDirectory($script:IsoDir)
        [IO.File]::WriteAllBytes((Join-Path $script:IsoDir 'WS2022.iso'), (New-Object byte[] (3MB)))
        { Copy-IsoReal -Cfg $script:Cfg2 -Source $script:Iso } | Should -Throw '*already exists*'
    }
    It 'a source that is already in IsoDir is returned as it is' {
        $null = [System.IO.Directory]::CreateDirectory($script:IsoDir)
        $p = New-HVIso -Dir $script:IsoDir -Name 'in.iso'
        Copy-IsoReal -Cfg $script:Cfg2 -Source $p | Should -Be $p
    }
}
