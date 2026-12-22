# The comment help of Setup-HyperVNode.ps1 as the parser reads it: the first page, the five steps, the transfer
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
    It 'it describes the first page: the helpers under their letters, the steps under their numbers, and the names' {
        $d = $script:Help.Description
        $d | Should -Match 'THE FIRST PAGE'
        foreach ($line in '1  Step 1 - Set up this node', '2  Step 2 - Link with the cluster', '3  Step 3 - Scan both sides',
            '4  Step 4 - Create the report', '5  Step 5 - Move VMs', '6  Step 6 - Migration report', 'T  Check the test VM',
            'P  Prepare the test VM for a move', 'S  Settings', 'X  Exit', 'D  Storage: make a RAID drive for the VMs', 'R  Day 0: validate',
            'F  Fix issues', 'L  Logs', 'U  Update', 'I  Import', 'the steps 7 to 18', 'A chapter has steps, and a step has tasks') {
            $d | Should -Match ([regex]::Escape($line))
        }
        $d | Should -Not -Match '(?i)\bphase [0-9]|\bentry\b'
    }
    It 'it says that Enter never offers step 5: its number is typed' {
        $script:Help.Description | Should -Match 'Enter\s+never offers step 5: you type its number'
    }
    It 'it says that nothing is changed without showing it first and asking' {
        $script:Help.Description | Should -Match 'NOTHING IS CHANGED WITHOUT SHOWING YOU FIRST AND ASKING'
    }
    It 'it names the steps 1 to 4 with their tasks' {
        $d = $script:Help.Description
        foreach ($s in 'STEP 1 - SET UP THIS NODE', 'STEP 2 - LINK WITH THE CLUSTER', 'STEP 3 - SCAN BOTH SIDES', 'STEP 4 - CREATE THE REPORT',
            '1.2 Storage', '1.6 Switch', '1.9 System', '1.10 Verify', '2.6 Verify', '3.4 Transfer test', '3.5 Save', '4.4 Report page') {
            $d | Should -Match ([regex]::Escape($s))
        }
    }
    It 'it names step 5 with its three ways, the cluster commands, the record, and the sentence on live moves' {
        $d = $script:Help.Description
        foreach ($s in 'STEP 5 - MOVE VMS', 'Prove the path', 'Move VMs ', 'Finish what was left', 'Remove-ClusterGroup', 'Add-ClusterVirtualMachineRole',
            'RSAT-Clustering-PowerShell', 'HyperV-Node.moves.json') {
            $d | Should -Match ([regex]::Escape($s))
        }
        $d | Should -Match 'Microsoft does not support live migration between Windows Server and Azure Local, in either\s+direction'
        $d | Should -Match 'only after your yes to that, asked once in each run'
        $d | Should -Match 'never moved; where Azure Local''s cloud layer runs, each VM is confirmed as not made in Azure'
    }
    It 'the scan measures the transfer rate only if you say yes, with the test file named, and a failed test fails its task only' {
        $d = $script:Help.Description
        $d | Should -Match '3\.4 Transfer test, only if you say yes: a 1 GB test file\s+is written to this host''s\s+data volume'
        $d | Should -Match 'A test\s+that does not work fails this task only: the scan is saved all the same'
    }
    It 'unattended, the transfer test is left out when nobody can answer' {
        $script:Help.Description | Should -Match 'transfer test is left out when nobody can answer'
    }
    It 'a run without the first page: -Step and -CheckReady, and the exit codes' {
        $d = $script:Help.Description
        $d | Should -Match 'A RUN WITHOUT THE FIRST PAGE'
        $d | Should -Match '-Step 3, -Step 4'
        $d | Should -Match '-Phase is the older name of -Step'
        $d | Should -Match '-Step 5\s+in a session that cannot ask it reads and reports and moves nothing:'
        $d | Should -Match '-Step 6\s+writes the migration report of what step 5 moved\. It only reads\.'
        $d | Should -Match 'exit code 0, or 1 when something was left half done'
        $d | Should -Match 'Exit codes: 0 done, 1 cannot go on, not complete, or nobody could answer a question'
    }
}
