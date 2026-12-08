# The comment help of Setup-HyperVNode.ps1 as the parser reads it: the first page, the four phases, the transfer
# question of the scan, and the words the owner keeps in it (DataTarget "keep", the team SET). The synopsis and the
# parameters are also in Launcher.Module.Tests.ps1. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $path = Join-Path $global:HVRoot 'Setup-HyperVNode.ps1'
    $script:Help = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$null).GetHelpContent()
}
AfterAll { Restore-HVEnvironment }

Describe 'The help text of the launcher: what the wizard does' {
    It 'the comment help has DataTarget, the "keep" line and the team (SET) words' {
        $script:Help.Parameters.Keys | Should -Contain 'DATATARGET'
        $script:Help.Description | Should -Match 'keep'
        $script:Help.Description | Should -Match 'SET'
        $script:Help.Parameters['DATATARGET'] | Should -Match 'For a "keep D:" line, leave DataTarget empty and set DriveLetter to D'
    }
    It 'it describes the first page and its eight numbered choices' {
        $d = $script:Help.Description
        $d | Should -Match 'THE FIRST PAGE'
        foreach ($line in '1  Phase 1 - Set up this node', '2  Phase 2 - Link with the cluster', '3  Phase 3 - Scan both sides',
            '4  Phase 4 - Create the report', '5  Check the test VM', '6  Prepare the test VM for a move', '7  Settings', '8  Exit') {
            $d | Should -Match ([regex]::Escape($line))
        }
    }
    It 'it says that nothing is changed without showing it first and asking' {
        $script:Help.Description | Should -Match 'NOTHING IS CHANGED WITHOUT SHOWING YOU FIRST AND ASKING'
    }
    It 'it names the four phases with their steps' {
        $d = $script:Help.Description
        foreach ($s in 'PHASE 1 - SET UP THIS NODE', 'PHASE 2 - LINK WITH THE CLUSTER', 'PHASE 3 - SCAN BOTH SIDES', 'PHASE 4 - CREATE THE REPORT',
            '1.2 Storage', '1.6 Switch', '1.9 Verify', '2.6 Verify', '3.4 Transfer test', '3.5 Save', '4.4 Report page') {
            $d | Should -Match ([regex]::Escape($s))
        }
    }
    It 'the scan measures the transfer rate only if you say yes, with the test file named, and a failed test fails its step only' {
        $d = $script:Help.Description
        $d | Should -Match '3\.4 Transfer test, only if you say yes: a 1 GB test file\s+is written to this host''s\s+data volume'
        $d | Should -Match 'A test\s+that does not work fails this step only: the scan is saved all the same'
    }
    It 'unattended, the transfer test is left out when nobody can answer' {
        $script:Help.Description | Should -Match 'transfer test is left out when nobody can answer'
    }
    It 'a run without the first page: -Phase and -CheckReady, and the exit codes' {
        $d = $script:Help.Description
        $d | Should -Match 'A RUN WITHOUT THE FIRST PAGE'
        $d | Should -Match '-Phase 3, -Phase 4'
        $d | Should -Match 'Exit codes: 0 done, 1 cannot go on, not complete, or nobody could answer a question'
    }
}
