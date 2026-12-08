# The ISO on the volume that changes its drive letter: step 1.2 warns, and after the step the path of the ISO is the
# one under the new letter. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'IsoPath on the volume that changes letter' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Set-HVStorage 'volume'
        Add-HVReadyVM -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
    }

    It 'a settings file (not asked): the plan WARNs to change IsoPath; after step 1.2 the value is rewritten and an INFO says so' {
        $cfg = New-HVCfg -Extra @{ IsoPath = 'D:\ISO\WS.iso'; DataTarget = 'D:' }
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 0
        $warn = '^WARN 1\.2 Storage: the ISO on D: is then read as V:\\ISO\\WS\.iso\. Change IsoPath in the settings file'
        (Get-HVLineMatch $warn).Count | Should -Be 1
        $cfg.IsoPath | Should -Be 'V:\ISO\WS.iso'
        (Get-HVLineMatch '^INFO IsoPath is now V:\\ISO\\WS\.iso: its volume got the letter V:').Count | Should -Be 1
        $cfg.DataTarget | Should -Be 'D:' -Because 'the places are only cleared when the answers are asked'
    }
    It 'the answers are asked: the plan says INFO (the saved answers change with it); step 1.2 clears the place and saves again' {
        Mock Invoke-Wizard { 0 }
        Mock Save-Answers { $script:SavedPlace = "$($Cfg.DataTarget)|$($Cfg.DataTargetId)|$($Cfg.IsoPath)" }
        $cfg = New-HVCfg -Extra @{ IsoPath = 'D:\ISO\WS.iso'; DataTarget = 'D:' }
        $cfg.Source = 'saved answers x'
        Get-HVExit (Invoke-PhaseSetup -Cfg $cfg) | Should -Be 0
        $info = '^INFO 1\.2 Storage: the ISO on D: is then read as V:\\ISO\\WS\.iso \(the saved answers change with it\)'
        (Get-HVLineMatch $info).Count | Should -Be 1
        $cfg.DataTarget | Should -BeExactly ''
        $cfg.DataTargetId | Should -BeExactly ''
        $cfg.IsoPath | Should -Be 'V:\ISO\WS.iso'
        $script:SavedPlace | Should -Be '||V:\ISO\WS.iso'
    }
    It 'an ISO on another volume is not touched' {
        $cfg = New-HVCfg -Extra @{ IsoPath = 'E:\ISO\WS.iso'; DataTarget = 'D:' }
        $null = Invoke-PhaseSetup -Cfg $cfg
        $cfg.IsoPath | Should -Be 'E:\ISO\WS.iso'
        (Get-HVLineMatch 'the ISO on D:').Count | Should -Be 0
    }
}
