# The words of phase 5 after stage J of kit 12 (S-WORDS-4): the command the wizard runs to discard a planned VM and the start
# again after a discard by hand, the start of a VM that was off, a planned VM named at the check, the time of a step without the
# waits for an answer, the VMs of a run as lines, the time of a VM without the cluster's care, the line before the events are
# read, and the role facts the new role does not carry over, read back. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # Taken before any mock, as Console.Asking.Tests.ps1 does it.
    $script:RealReadAnswer = (Get-Command -Name Read-Answer -CommandType Function).ScriptBlock
    $script:Id = 'f6a7b8c9-d0e1-4f2a-8b3c-5d6e7f809102'
    $script:After = 'After a discard by hand, start the wizard again: the Hyper-V module of a wizard that runs does not see a discard made in another window.'
    function script:New-Words4Plan {
        $row = [pscustomobject]@{ name = 'APP-OUT06'; id = $script:Id; cards = @() }
        $plan = New-MovePlan -Row $row -Vm ([pscustomobject]@{ State = 'Running' }) -From '' -FromLabel '' -To 'azl-n1.corp.example' -ToLabel 'AZL-N1' `
            -Folder 'C:\ClusterStorage\Volume1\APP-OUT06'
        $plan.Method = 'copy'
        return $plan
    }
    function script:New-Words4Role { param([int]$Priority = 2000)
        @{ Priority = $Priority; Preferred = @(); AntiAffinity = @(); FailoverThreshold = '4294967295'; FailoverPeriod = '6'; AutoFailback = '0' } }
}
AfterAll { Restore-HVEnvironment }

Describe 'The words of phase 5 after stage J' {
    BeforeEach { Initialize-HVMoveTest }

    # S-WORDS-4 Every line of phase 5 says what the wizard does and what was read, in the form the person can use.
    #   Given   a move by copy of APP-OUT06 to AZL-N1 with a planned VM of its id there, one whose planned VM cannot be read, and one
    #           by Hyper-V's live move; a VM of flow I that is off and one that runs; a step whose action waits for an answer; the
    #           results of a run with short texts; a VM left without the cluster's care; an open detail log at the end of a run;
    #           and an old role whose priority the new role, read back after R.1, does not carry,
    #   When    the check writes its lines, the move asks to discard the planned VM and the person answers n, the step runs, the
    #           end of the run is written, the page says where the VM is, the run closes, and R.1 has made the new role,
    #   Then    the question shows Remove-VM on the object of Get-VM -Id, with DestroySystem only as the fallback, and the hand
    #           text says to start the wizard again after a discard by hand; the VM that was off is "started on this server";
    #           the check names the planned VM and the question to come, or that it could not be read now, and nothing for a
    #           live move; the step time leaves out the wait for the answer, and Read-Answer adds its wait; the VMs of the run
    #           are INFO lines and no table; the time of the VM is "since its move of"; an INFO line comes before the events
    #           are read, and none without a log; R.1 names the priority the new role does not carry, and no start action,
    #   So that the person reads what the wizard runs, when it waits, and what the cluster holds, and never a fact of Windows
    #           written into the code,
    #   As measured by the question, the error, the lines, the console, the row of the step and the calls.
    It 'S-WORDS-4: the lines of phase 5 say what the wizard runs and reads' {
        # (m) the command that the wizard runs, and the start again after a discard by hand
        $plan = New-Words4Plan
        $run = ("Remove-VM -VM (Get-VM -ComputerName 'azl-n1.corp.example' -Id '$($script:Id)') -Force (when Hyper-V's module cannot " +
            "discard it: DestroySystem of Hyper-V's WMI service)")
        Get-MovePlannedRunText -Id $script:Id -Fqdn 'azl-n1.corp.example' | Should -BeExactly $run
        Get-MovePlannedRunText -Id $script:Id -Fqdn '' | Should -Match "^Remove-VM -VM \(Get-VM -Id '$($script:Id)'\) -Force "
        Mock Get-MovePlannedVM { [pscustomobject]@{ Name = $script:Id } }
        Mock Remove-MovePlannedVM { '' }
        Set-HVAnswers @('n')
        $err = ''
        try { Confirm-MoveCopyPlanned -Plan $plan -Cfg @{} } catch { $err = $_.Exception.Message }
        $hand = Get-MovePlannedHandText -Id $script:Id -Fqdn 'azl-n1.corp.example'
        $err | Should -BeExactly ("APP-OUT06 is not moved: the planned VM of its id on AZL-N1 stays. Nothing was moved. Discard it there by hand: " +
            "$hand. $($script:After)")
        @($global:HVConsole | Where-Object { $_ -eq "  Command: $run" }).Count | Should -Be 1
        @(Get-HVConsoleMatch 'Command: \$s = Get-CimInstance').Count | Should -Be 0 -Because 'the question shows what the wizard runs'
        Should -Invoke Remove-MovePlannedVM -Times 0 -Exactly

        # (o) the planned VM is named at the check, or that it could not be read now; nothing for a live move
        Clear-HVRun
        Write-MovePlannedNote -Ctx @{ Name = 'APP-OUT06'; Id = $script:Id; Plan = $plan }
        @($global:HVLines) | Should -Be @(('INFO A planned VM of APP-OUT06 is on AZL-N1 (a copy read there before and never imported): the move ' +
                'step asks to discard it before the shut-down.'))
        Should -Invoke Get-MovePlannedVM -Times 2 -Exactly -ParameterFilter { $Id -eq $script:Id -and $Fqdn -eq 'azl-n1.corp.example' } `
            -Because 'the question read it there, and the check reads it there'
        $live = New-Words4Plan
        $live.Method = 'live'
        Clear-HVRun
        Write-MovePlannedNote -Ctx @{ Name = 'APP-OUT06'; Id = $script:Id; Plan = $live }
        $global:HVLines.Count | Should -Be 0
        Mock Get-MovePlannedVM { throw 'The RPC server is unavailable.' }
        Write-MovePlannedNote -Ctx @{ Name = 'APP-OUT06'; Id = $script:Id; Plan = $plan }
        @($global:HVLines) | Should -Be @(('INFO Whether Hyper-V holds a planned VM of APP-OUT06 on AZL-N1 could not be read now (The RPC server is ' +
                'unavailable): the move step reads it again before the shut-down.'))

        # (n) a VM of flow I that is off is started here; one that runs is shut down and started again
        Mock Get-MoveCarriedVlans { @() }
        Mock Get-MoveHostVlans { @() }
        Clear-HVRun
        $tail = "it may take processor features the cluster's nodes lack. A move back while it runs is then refused, and it can go back only shut down."
        Write-MoveInNotes -Ctx @{ Name = 'APP-IN06'; Run = @{ Record = @{} }; Row = @{ state = 'Off'; cards = @(); compat = $false } }
        @($global:HVLines) | Should -Be @("INFO Once APP-IN06 is started on this server, $tail")
        Clear-HVRun
        Write-MoveInNotes -Ctx @{ Name = 'APP-IN06'; Run = @{ Record = @{} }; Row = @{ state = 'Running'; cards = @(); compat = $false } }
        @($global:HVLines) | Should -Be @("INFO Once APP-IN06 is shut down and started again on this server, $tail")

        # (p) the time of a step leaves out the wait for an answer; Read-Answer adds its wait
        Mock Read-Host { [System.Threading.Thread]::Sleep(300); 'y' }
        $before = Get-AnswerSeconds
        (& $script:RealReadAnswer '  > [y/N]') | Should -BeExactly 'y'
        ((Get-AnswerSeconds) - $before) | Should -BeGreaterOrEqual 0.25
        $global:HVAsked = 0.0
        Mock Get-AnswerSeconds { $global:HVAsked }
        $wait = New-FlowStep -Id 'O.2' -Name 'Move' -Action { [System.Threading.Thread]::Sleep(1100); $global:HVAsked += 1.0 }
        (Invoke-FlowStepRun -Step $wait -Number 1 -Total 1 -Ctx @{ Exit = $null }).Seconds | Should -Be 0
        $work = New-FlowStep -Id 'O.2' -Name 'Move' -Action { [System.Threading.Thread]::Sleep(1100) }
        (Invoke-FlowStepRun -Step $work -Number 1 -Total 1 -Ctx @{ Exit = $null }).Seconds | Should -Be 1

        # (q) the VMs of a run are INFO lines in every flow, also when each result is short
        Clear-HVRun
        $rows = @([pscustomobject]@{ VM = 'APP-IN06'; Result = 'moved'; Time = '0:42'; 'Now on' = 'this server'; Took = 'off for' })
        Write-MoveEndTable -Run @{ Results = $rows; Method = 'copy'; CardNotes = @() }
        @(Get-HVLineMatch '^INFO APP-IN06 \(now on this server, off for 0:42\): moved$').Count | Should -Be 1
        Should -Invoke Write-Table -Times 0 -Exactly
        @(Get-HVEndRows | ForEach-Object { $_.VM }) | Should -Be @('APP-IN06')

        # (r) the time of a VM without the cluster's care is the time of its move
        $entry = [ordered]@{ at = '2026-12-10 08:39 UTC+00:00'; vm = 'APP-OUT06'; id = $script:Id; way = 'to the cluster'; result = 'moving' }
        $row = @{ Entry = $entry; Why = ''; Offer = $false; Lock = $false }
        $r = Set-MoveLeftNoCare -Run @{ Gap = $null; Record = @{} } -Row $row -Node 'AZL-N1' -Vm ([pscustomobject]@{ State = 'Running' })
        $r.Why | Should -BeExactly ("APP-OUT06 is on AZL-N1 WITHOUT the cluster's care since its move of 2026-12-10 08:39 UTC+00:00 (Running): the " +
            'cluster does not restart it when its node fails.')

        # (s) one INFO line before the Windows events of the run are read, and none without a detail log
        $global:HVLinesAtClose = -1
        Mock Write-DetailEnd { }
        Mock Close-DetailLog { $global:HVLinesAtClose = $global:HVLines.Count }
        Mock Test-DetailLogOpen { $true }
        Clear-HVRun
        Close-Run -ExitCode 0 -Ended $false -Logging $false
        @($global:HVLines) | Should -Be @('INFO Reading the Windows events of the run for the log: this can take a minute.')
        $global:HVLinesAtClose | Should -Be 1 -Because 'the line is written before the read'
        Mock Test-DetailLogOpen { $false }
        Clear-HVRun
        Close-Run -ExitCode 0 -Ended $false -Logging $false
        $global:HVLines.Count | Should -Be 0

        # (u) after R.1: the facts of the old role that the new role, read back, does not carry over; no start action
        $ctx = @{ Id = $script:Id; Name = 'APP-IN06'; Group = @{ priority = '3000'; preferred = @(); antiAffinity = @(); failoverThreshold = '4294967295'
                failoverPeriod = '6'; autoFailback = '0' }; Run = @{ Record = @{} } }
        Clear-HVRun
        Write-MoveCareNotes -Ctx $ctx -Vm ([pscustomobject]@{ AutomaticStartAction = 'Nothing' }) -Group (New-Words4Role) -Id 'R.1'
        @($global:HVLines) | Should -Be @(("INFO The wizard does not set again: priority High (3000). The cluster's administrator sets them in " +
                'Failover Cluster Manager.'))
        Clear-HVRun
        Write-MoveCareNotes -Ctx $ctx -Vm ([pscustomobject]@{ AutomaticStartAction = 'Nothing' }) -Group (New-Words4Role -Priority 3000) -Id 'R.1'
        @($global:HVLines) | Should -Be @('INFO The new role carries over every fact of the old one.') -Because 'the new role read back carries the priority'
        $old = $ctx.Group + @{}
        $old.preferred = @('AZL-N2'); $old.failoverThreshold = '2'
        Get-MoveNotSetLine -Old $old -New (New-Words4Role -Priority 3000) | Should -BeExactly ("The wizard does not set again: preferred owners AZL-N2, " +
            "failover threshold and period 2 in 6 hours. The cluster's administrator sets them in Failover Cluster Manager.")
    }
}
