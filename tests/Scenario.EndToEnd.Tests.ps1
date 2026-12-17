# The end-to-end run: ONE stand-in server (a blank Dell host whose two ports still carry their Windows names) is carried
# through nine runs of the wizard, every question of a task answered yes, so that every task of every step is shown, asked,
# done and checked. One task is the exception: 1.9, the operating system of the test VM. The scenario says that the operator
# installs it himself (VMInstallOS is n: the stand-in ISO holds no Windows image), so task 1.9 has nothing to do: it is never
# announced or asked, and the results table shows it as DONE. The last test counts a task as shown when a results table
# names it OK or DONE. The console text of each run (and what was typed at each question) is the product's own output; it is stored in
# source/dryrun/runs/ and DRY-RUN.html is built from it. With HV_SCENARIO_OUT set to a folder the runs are written there;
# without it the test compares what the code prints now with the stored runs. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:P1 = @('1.1', '1.2', '1.3', '1.4', '1.5', '1.6', '1.7', '1.8', '1.9', '1.10')
    $script:P2 = @('2.1', '2.2', '2.2a', '2.3', '2.4a', '2.4b', '2.4c', '2.5', '2.6')
    $script:P3 = @('3.1', '3.2', '3.3', '3.4', '3.5')
    $script:P4 = @('4.1', '4.2', '4.3', '4.4')
    $script:Shown = @{}
    $script:Changing = @{}
    Reset-HV -Kind 'blank'
    Set-HVE2EPorts
    $script:Iso = New-HVIso -Dir $global:HVTempFolder
    # One run: the answers are queued, the wizard runs, the text is kept or compared, and the facts of the run are noted.
    $script:Run = {
        param([string]$Name, [string[]]$Answers, [hashtable]$Bound = @{})
        Clear-HVRun
        Set-HVAnswers $Answers
        $script:Code = Get-HVExit (Invoke-HyperVNode -Bound $Bound)
        $script:Changing[$Name] = @(Get-HVChangeCalls).Count
        foreach ($row in @(Get-HVE2ETableRows)) {
            $id, $result = $row -split ' '
            if ($result -in 'OK', 'DONE') { $script:Shown[$id] = $result }
        }
        $stored = Save-HVE2ERun -Name "$Name.txt"
        if ($stored) { throw $stored }
        $global:HVAnswers.Count | Should -Be 0 -Because 'every scripted answer was taken by the question it was meant for'
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'End to end: one stand-in server, nine runs' {
    BeforeEach { Install-HVMocks; Install-HVE2EMocks }

    It 'run 1: the dry run of step 1 on the blank host: what is to do, nothing changed' {
        Set-HVCanAsk $false
        # The settings come from a settings file: who installs the system of the test VM can be said only there.
        $values = [ordered]@{ SwitchName = 'ExtSwitch'; NetAdapterName = @('1'); IsoPath = $script:Iso; VMInstallOS = $false }
        $json = [System.IO.Path]::Combine((Get-HVFolder), 'settings.json')
        [System.IO.File]::WriteAllText($json, (ConvertTo-Json -InputObject $values))
        & $script:Run 'run1' @() @{ ConfigFile = $json }
        [System.IO.File]::Delete($json)
        $script:Code | Should -Be 0
        $script:Changing['run1'] | Should -Be 0
        @(Get-HVE2ETableRows).Count | Should -Be 0 -Because 'a dry run has no tasks and no results table'
        (Get-HVLineMatch '^TODO 1\.1 Ports: rename').Count | Should -Be 1
        (Get-HVLineMatch '^INFO DRY RUN: nothing was changed').Count | Should -Be 1
    }

    It 'run 2: step 1 from the first page: the questions, then the tasks up to the restart' {
        Set-HVCanAsk $true
        Enable-HVMarking
        $a = @('1', '', '', '10.10.50.0/24', '', 'ExtSwitch', '', '', '', '', '', '', '', $script:Iso, 'n', 'n', 'y', 'y', 'yes', 'y', 'y')
        & $script:Run 'run2' $a
        $script:Code | Should -Be 10
        $chain = 'Rename-NetAdapter,Rename-NetAdapter,Rename-NetAdapter,Rename-NetAdapter,Initialize-Disk,New-Partition,Format-Volume'
        @(Get-HVChangeCalls) -join ',' | Should -Be ($chain + ',New-NetFirewallRule,New-NetFirewallRule,Install-WindowsFeature')
        $rows = New-HVE2EExpected $script:P1 'LEFT' @{ '1.1' = 'OK'; '1.2' = 'OK'; '1.3' = 'OK'; '1.4' = 'OK'; '1.9' = 'DONE' }
        Test-HVE2ERows $rows @('1.1', '1.2', '1.3', '1.4')
        (Get-HVConsoleMatch 'Type yes').Count | Should -Be 1 -Because 'only the erase of the disk is asked with the typed yes'
        (Get-HVLineMatch '^WARN Windows must restart for Hyper-V').Count | Should -Be 1
    }

    It 'run 3: step 1 after the restart: the remaining tasks, the results table, Step 1 is complete' {
        Complete-HVRestart
        Set-HVOneIp
        & $script:Run 'run3' @('1', 'y', 'y', 'y', 'y', 'y', '', 'X')
        $script:Code | Should -Be 0
        $rows = New-HVE2EExpected $script:P1 'OK' @{ '1.1' = 'DONE'; '1.2' = 'DONE'; '1.3' = 'DONE'; '1.4' = 'DONE'; '1.9' = 'DONE' }
        Test-HVE2ERows $rows @('1.5', '1.6', '1.7', '1.8', '1.10')
        (Get-HVLineMatch '^OK Step 1 is complete').Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: 12 checks read: 11 PASS, 0 WARN, 1 FAIL').Count | Should -Be 1 -Because 'the ISO is still in the DVD drive'
    }

    It 'run 4: check the test VM, then prepare it for a move' {
        & $script:Run 'run4' @('T', '', 'P', 'y', 'y', '', 'X')
        $script:Code | Should -Be 0
        @(Get-HVChangeCalls) -join ',' | Should -Be 'Set-VMDvdDrive,Set-VMFirmware'
        Test-HVE2ERows (New-HVE2EExpected @('M.1', 'M.2', 'M.3') 'OK') @('M.1', 'M.2', 'M.3')
        (Get-HVLineMatch '^FAIL +1 FAIL, 0 WARN').Count | Should -Be 1 -Because 'the check before the preparation finds the ISO'
        (Get-HVLineMatch '^OK checked: 12 checks read: 12 PASS, 0 WARN, 0 FAIL').Count | Should -Be 1
    }

    It 'run 5: the dry run of step 2: what it would write, nothing written' {
        Set-HVCanAsk $false
        Set-HVScanFacts $global:HVWorld
        Add-HVE2ECluster -W $global:HVWorld
        & $script:Run 'run5' @() @{ Phase = 2; ClusterName = 'AZL-OLD'; SwitchName = 'ExtSwitch' }
        $script:Code | Should -Be 0
        $script:Changing['run5'] | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        (Get-HVLineMatch '^TODO 2\.4c Account AZL-N3').Count | Should -Be 1
    }

    It 'run 6: step 2 with the three-node cluster: one computer account per task' {
        Set-HVCanAsk $true
        & $script:Run 'run6' @('2', 'AZL-OLD', 'y', 'y', 'y', 'y', 'y', 'y', '', 'X')
        $script:Code | Should -Be 0
        @($global:HVAdCalls) | Should -Be @('HV-NODE-01 +12 flag=True', 'AZL-N1 +4 flag=True', 'AZL-N2 +4 flag=True', 'AZL-N3 +4 flag=True')
        $rows = New-HVE2EExpected $script:P2 'OK' @{ '2.1' = 'DONE'; '2.2' = 'DONE' }
        Test-HVE2ERows $rows @('2.2a', '2.3', '2.4a', '2.4b', '2.4c', '2.5', '2.6')
        (Get-HVLineMatch '^OK Step 2 is complete').Count | Should -Be 1
    }

    It 'run 7: step 3 with the transfer test answered yes' {
        & $script:Run 'run7' @('3', 'y', '', 'X')
        $script:Code | Should -Be 0
        Get-HVCallCount 'Measure-TransferPath' | Should -Be 1
        Test-HVE2ERows (New-HVE2EExpected $script:P3 'OK') $script:P3
        (Get-HVLineMatch '^OK Step 3 is complete').Count | Should -Be 1
    }

    It 'run 8: step 4 writes the report page and the VM list' {
        & $script:Run 'run8' @('4', '', 'X')
        $script:Code | Should -Be 0
        Test-HVE2ERows (New-HVE2EExpected $script:P4 'OK') $script:P4
        foreach ($f in 'HyperV-Node.scan.json', 'HyperV-Node.vms.csv', 'HyperV-Node.report.html') {
            Test-Path -LiteralPath (Join-Path (Get-HVFolder) $f) | Should -BeTrue -Because $f
        }
        (Get-HVLineMatch '^OK Step 4 is complete. Nothing was moved').Count | Should -Be 1
    }

    It 'run 9: every step chosen once more: everything is found done, nothing is changed' {
        $a = @('1', '', '2', '', '3', 'n', '', '4', '', 'X')
        & $script:Run 'run9' $a
        $script:Code | Should -Be 0
        $script:Changing['run9'] | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 0
        $done = @{ '3.4' = 'SKIP' }
        $rows = (New-HVE2EExpected $script:P1 'DONE' @{ '1.10' = 'OK' }) + (New-HVE2EExpected $script:P2 'DONE' @{ '2.6' = 'OK' })
        $rows += (New-HVE2EExpected ($script:P3 + $script:P4) 'OK' $done)
        Test-HVE2ERows $rows @('1.10', '2.6', '3.1', '3.2', '3.3', '3.4', '3.5', '4.1', '4.2', '4.3', '4.4')
    }

    It 'all tasks were shown, and the dry runs and the second pass changed nothing' {
        $all = @($script:P1 + $script:P2 + $script:P3 + $script:P4 + @('M.1', 'M.2', 'M.3'))
        $seen = @($all | Where-Object { $script:Shown.ContainsKey($_) })
        $dry = [int]$script:Changing['run1'] + [int]$script:Changing['run5']
        $line = 'MEASURE end to end: tasks shown = {0} of {1} (1.1 to 4.4, M.1 to M.3); changing calls in the dry runs = {2}; ' +
            'changing calls on the second pass = {3}'
        [Console]::WriteLine(($line -f $seen.Count, $all.Count, $dry, $script:Changing['run9']))
        $seen.Count | Should -Be $all.Count
        $dry | Should -Be 0
    }
}
