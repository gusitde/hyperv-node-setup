# The end-to-end run of step 5 (Move VMs): the stand-in server of Scenario.EndToEnd.Tests.ps1 goes on with four more runs, every
# question answered yes (the typed word yes where the wizard wants it). The server is first brought to the state after the nine
# runs (Initialize-HVE2EEarlier: nothing is stored from that part), then the move world is put on it: the cluster AZL-OLD has the
# cloud layer of Azure Local, and the cluster commands are not on this server yet. The path is proven as the wizard does it today:
# it makes a test VM in the cluster and moves it to this server. The console text of each run is
# stored in source/dryrun/runs/ (run10.txt to run13.txt) and compared on later runs, like the nine of the other file.
# With HV_SCENARIO_OUT set to a folder the runs are written there.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Shown = @{}
    $script:Changing = @{}
    Reset-HV -Kind 'blank'
    Set-HVE2EPorts
    $script:Iso = New-HVIso -Dir $global:HVTempFolder
    Initialize-HVE2EEarlier -Iso $script:Iso
    $global:HVMoveMacCounter = 0
    Add-HVE2EMoveWorld -W $global:HVWorld
    # One run: the facts of the run are noted and what is stored is compared.
    $script:Go = {
        param([string]$Name, [string[]]$Answers, [string[]]$Keys = @())
        $r = Invoke-HVE2EMoveRun -Name $Name -Answers $Answers -Keys $Keys
        $script:Changing[$Name] = @($r.Calls)
        foreach ($row in @(Get-HVE2ETableRows)) {
            $id, $result = $row -split ' '
            if ($result -in 'OK', 'DONE') { $script:Shown[$id] = $result }
        }
        if ($r.Stored) { throw $r.Stored }
        $global:HVAnswers.Count | Should -Be 0 -Because 'every scripted answer was taken by the question it was meant for'
        $global:HVKeys.Count | Should -Be 0 -Because 'every scripted key was taken by the list it was meant for'
        $script:Code = $r.Code
    }
    $script:Moves = Join-Path (Get-HVFolder) 'HyperV-Node.moves.json'
}
AfterAll { Restore-HVEnvironment }

Describe 'End to end: step 5, four more runs on the same stand-in server' {
    BeforeEach { Install-HVMocks; Install-HVMocksMove; Install-HVE2EMocks; Install-HVE2EProveMocks }

    It 'run 10: the cluster commands are installed, then the path is proven with a test VM made in the cluster' {
        $a = @('5', 'y', '1', '1', '1', 'y', 'y', 'y', '', 'X')
        & $script:Go 'run10' $a
        $script:Code | Should -Be 0
        $chain = 'Install-WindowsFeature,New-VM,Add-ClusterVirtualMachineRole,Remove-ClusterGroup,Move-VM'
        @($script:Changing['run10']) -join ',' | Should -Be $chain
        $rows = @('C.1 OK', 'T.1 OK', 'I.1 OK', 'I.2 OK', 'I.3 OK', 'I.4 OK', 'I.5 OK')
        Test-HVE2EMoveRows $rows @('C.1', 'T.1', 'I.1', 'I.2', 'I.3', 'I.4', 'I.5')
        (Get-HVLineMatch '^WARN Microsoft does not support live migration').Count | Should -Be 1 -Because 'the sentence is shown at every start'
        $proven = '^OK The path is proven for AZL-OLD: the test VM VM01-path was made on AZL-N1 and moved to this server, directly\.'
        (Get-HVLineMatch $proven).Count | Should -Be 1
        Test-Path -LiteralPath $script:Moves | Should -BeTrue -Because 'the record of the moves is made with the first move'
        (Get-Content -LiteralPath $script:Moves -Raw) | Should -Match '"care": "proven"'
    }

    It 'run 11: two VMs of the cluster come to this server: one running with its role, one off without a role' {
        $a = @('5', '2', 'y', 'yes', 'y', 'y', 'yes', 'y', '', 'X')
        & $script:Go 'run11' $a @('2', '3', 'Enter')
        $script:Code | Should -Be 0
        @($script:Changing['run11']) -join ',' | Should -Be 'Remove-ClusterGroup,Move-VM,Move-VM'
        $rows = @('I.1 OK', 'I.2 OK', 'I.3 OK', 'I.4 OK', 'I.5 OK', 'I.1 OK', 'I.4 OK', 'I.5 OK')
        Test-HVE2EMoveRows $rows @('I.1', 'I.2', 'I.3', 'I.4', 'I.5', 'I.1', 'I.4', 'I.5')
        (Get-HVLineMatch '^WARN Azure Local''s cloud layer').Count | Should -Be 1
        (Get-HVConsoleMatch 'Type yes \(in English').Count | Should -Be 2 -Because 'each VM is confirmed on its own: not made in Azure'
        (Get-HVConsoleMatch 'Move running VMs although').Count | Should -Be 1 -Because 'the sentence is asked once for the run'
        (Get-HVLineMatch '^INFO +it is off, and it is moved as it is').Count | Should -Be 1
    }

    It 'run 12: one of them goes back to the cluster and is put under its care' {
        & $script:Go 'run12' @('5', '3', '1', '1', 'y', 'y', 'y', '', 'X') @('2', 'Enter')
        $script:Code | Should -Be 0
        @($script:Changing['run12']) -join ',' | Should -Be 'Move-VM,Add-ClusterVirtualMachineRole'
        Test-HVE2EMoveRows @('O.1 OK', 'O.2 OK', 'O.3 OK', 'O.4 OK') @('O.1', 'O.2', 'O.3', 'O.4')
        (Get-HVConsoleMatch 'Type yes \(in English').Count | Should -Be 0 -Because 'only a move to this server needs the word'
    }

    It 'run 13: a move fails after the VM left the care of the cluster: the offer to put it back, and the next start' {
        $global:HVWorld.MoveFails = @{ 'APP-SQL01' = 'the network between the two sides dropped' }
        & $script:Go 'run13' @('5', '2', 'y', 'yes', 'y', 'y', 'y', '', '5', '4', '', 'X') @('1', 'Enter')
        $script:Code | Should -Be 2
        @($script:Changing['run13']) -join ',' | Should -Be 'Remove-ClusterGroup,Move-VM,Add-ClusterVirtualMachineRole'
        Test-HVE2EMoveRows @('I.1 OK', 'I.2 OK', 'I.3 OK', 'I.4 FAIL', 'I.5 LEFT', 'R.1 OK') @('I.1', 'I.2', 'I.3', 'I.4', 'R.1')
        (Get-HVLineMatch '^FAIL Task I\.4 Move failed: the network between the two sides dropped').Count | Should -Be 1
        Get-HVMoveRole -Id "$(Get-HVE2EVmId 'APP-SQL01')" | Should -Not -BeNullOrEmpty -Because 'the cluster cares for the VM again'
        $text = Get-HVE2EText
        $next = $text.Substring($text.LastIndexOf('-- Step 5 - Move VMs'))
        $next | Should -Not -Match 'WITHOUT the cluster' -Because 'at the next start nothing is left half done'
        $next | Should -Not -Match 'Finish what was left' -Because 'the page offers no repair then'
        $next | Should -Match 'Prove the path: make a test VM in the cluster and move it to this server'
    }

    It 'every start of step 5 says what Microsoft supports in each direction (the WARN line of the page)' {
        $text = 'Onto Azure Local it supports the move of a VM that is shut down; away from Azure Local it names no supported way at all.'
        @(Get-HVLineMatch ([regex]::Escape($text))).Count | Should -BeGreaterThan 0 -Because 'the last run printed the page of step 5 twice'
    }

    It 'all tasks of step 5 were shown, and the changing commands are those of the moves' {
        $all = @('C.1', 'T.1') + @(1..5 | ForEach-Object { "I.$_" }) + @(1..4 | ForEach-Object { "O.$_" }) + @('R.1')
        $seen = @($all | Where-Object { $script:Shown.ContainsKey($_) })
        $calls = @($script:Changing.Values | ForEach-Object { @($_).Count } | Measure-Object -Sum).Sum
        $line = 'MEASURE end to end moves: tasks shown = {0} of {1} (C.1, T.1, I.1 to I.5, O.1 to O.4, R.1); changing commands in the four runs = {2}'
        [Console]::WriteLine(($line -f $seen.Count, $all.Count, $calls))
        $seen.Count | Should -Be $all.Count
    }
}
