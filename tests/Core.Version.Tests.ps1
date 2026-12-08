# The version of the script: 2.1.1, the same in the code, the manifest and the banner.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The version is 2.1.1' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'the code says 2.1.1' {
        $script:ScriptVersion | Should -Be '2.1.1'
    }
    It 'the manifest says the same, and its version is what Import-Module reports' {
        $manifest = Import-PowerShellDataFile -LiteralPath (Join-Path $global:HVRoot 'HyperVNode/HyperVNode.psd1')
        $manifest.ModuleVersion | Should -Be '2.1.1'
        $manifest.ModuleVersion | Should -Be $script:ScriptVersion
    }
    It 'the banner shows it: V 2.1.1' {
        Write-Banner
        ($global:HVConsole -join "`n") | Should -Match 'V 2\.1\.1'
    }
    It 'a new scan names this version in its meta' {
        $hostSide = [pscustomobject]@{ Name = 'H'; Versions = @(); Switches = @(); Rows = @() }
        $found = [pscustomobject]@{ Cluster = $null; Nodes = @(); Volumes = @(); Rows = @() }
        (New-ScanRecord -HostSide $hostSide -Scan $found -Path $null).meta.script | Should -Be '2.1.1'
    }
}
