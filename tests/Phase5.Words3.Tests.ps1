# The words of phase 5 after the console report of stage I2 (S-WORDS-3): the lines of a move by copy that may be broken off, what
# the record shows of a VM still at its source, the start action of a VM that was off, the role facts not set again, the totals
# and the head of a step left out, the zone of a time, the discard through WMI in a repair, and the END entry of a run stopped
# from outside. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = 'e5f6a7b8-c9d0-4e1f-8a2b-4c5d6e7f8091'
    function script:New-Words3Plan {
        param([string]$State, [string]$From = '', [string]$To = 'azl-n1.corp.example')
        $row = [pscustomobject]@{ name = 'APP-OUT05'; id = $script:Id; cards = @() }
        $label = @{ From = ''; To = 'AZL-N1' }
        if ($From) { $label = @{ From = 'AZL-N1'; To = 'HV-NODE-01' } }
        New-MovePlan -Row $row -Vm ([pscustomobject]@{ State = $State }) -From $From -FromLabel $label.From -To $To -ToLabel $label.To `
            -Folder 'C:\ClusterStorage\Volume1\APP-OUT05'
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'The words of phase 5 after stage I2' {
    BeforeEach { Initialize-HVMoveTest }

    # S-WORDS-3 Every line of phase 5 says what was read, in words that hold for the case at hand.
    #   Given   a move by copy of APP-OUT05 from this server to AZL-N1, off and running; a copy of it from AZL-N1 broken off while it
    #           was turned off, after step I.2 removed its role 'APP-OUT05' (the record says so); open entries whose copy mark is
    #           open, or repaired; a VM of flow I with a role that was off before its move; an old role whose facts are those of a
    #           new role but for its priority; a flow whose check found what stops the work, with a step left out after it; the
    #           time now; a planned VM that only WMI discarded in a repair; and a run stopped from outside,
    #   When    phase 5 writes its lines, its texts and its results table, the record takes a time, and the detail log ends,
    #   Then    the break line names the computer and offers no start for a VM that is off; the broken copy says "turned off",
    #           that nothing was copied, that the role was removed at I.2, and offers R.1 before the start; a VM still here is
    #           said with its copy broken off, or repaired; the VM that was off gets an INFO line and is asked; only the priority
    #           is named as not set again; the totals say what "not done" holds, and the step left out shows no What after
    #           the check (it does, on its own); a time carries its zone and is taken by the record and the age of a scan; the
    #           repair's OK line says to start the wizard again on a delete; the END entry says that the "pipeline has been
    #           stopped" lines belong to the stop,
    #   So that the person is never told more, or other, than the wizard read,
    #   As measured by the texts, the lines, the console and the detail log.
    It 'S-WORDS-3: the lines of phase 5 hold for the case at hand' {
        # (a) the line before a move by copy (since S-WORDS-5 (y): this server is named)
        $server = "$env:COMPUTERNAME".ToUpperInvariant()
        Get-MoveCopyBreakText -Plan (New-Words3Plan -State 'Off') | Should -BeExactly ("If this window closes during the copy, APP-OUT05 stays on " +
            "this server ($server), whole and off, as it is now. The next start of the wizard names the broken copy and offers to remove the files " +
            'copied until then, which lie in C:\ClusterStorage\Volume1\APP-OUT05 on AZL-N1.')
        Get-MoveCopyBreakText -Plan (New-Words3Plan -State 'Running') | Should -Match 'offers to start APP-OUT05 again on this server \(.+\), and to remove'

        # (b) a copy of flow I broken off while the VM was turned off, after I.2 removed its role
        $plan = New-Words3Plan -State 'Running' -From 'azl-n1.corp.example' -To ''
        $plan.Record = @{ Moves = @([ordered]@{ id = $script:Id; way = 'to this server'; result = 'role removed'; group = @{ name = 'APP-OUT05' } }) }
        Clear-HVRun
        Write-MoveCopyBroken -Plan $plan -Mark @{ id = $script:Id; state = 'Running' } -Stage 'stopping' -Off 'turned off'
        @($global:HVLines) | Should -Be @(
            ('WARN The copy was broken off. APP-OUT05 is on AZL-N1, whole: it was being turned off for its copy (it was Running before), and ' +
                'nothing was copied yet.'),
            ("WARN Nothing was copied to this server yet. Its cluster role 'APP-OUT05' was removed at step I.2 (the record says so). The next " +
                'start of the wizard names this copy and offers to put its cluster role back (step R.1), and then to start APP-OUT05 again on ' +
                'AZL-N1; when it cannot offer step R.1, it offers the start only once the role is back.'),
            ("INFO The lines 'TerminatingError(): `"The pipeline has been stopped.`"' in the log of the console belong to this stop and are not " +
                'errors: PowerShell writes one for each command the stop runs through.'))

        # (d) a VM still on this server whose copy was broken off, or repaired
        $entry = [ordered]@{ at = '2026-12-10 11:50'; vm = 'APP-OUT05'; id = $script:Id; way = 'to the cluster'; result = 'moving' }
        $open = [ordered]@{ at = '2026-12-10 11:51'; id = $script:Id; way = 'to the cluster'; nodeLabel = 'AZL-N1'; ended = ''; result = '' }
        $row = @{ Entry = $entry; Why = ''; Update = '' }
        Set-MoveLeftHere -Run @{ Record = @{ Copies = @($open) } } -Row $row
        $row.Why | Should -BeExactly ('APP-OUT05 is still on this server. The record shows its copy to AZL-N1 of 2026-12-10 11:51, which was broken ' +
            'off before it ended (the window closed, or Ctrl+C); what is left of it is named on its own line.')
        $row.Update | Should -Be 'not moved: its copy was broken off'
        $fixed = [ordered]@{ at = '2026-12-10 11:51'; id = $script:Id; way = 'to the cluster'; nodeLabel = 'AZL-N1'; ended = '2026-12-10 12:30'
            result = 'repaired after it was broken off' }
        (Get-MoveCopyHereWords -Record @{ Copies = @($fixed) } -Id $script:Id -Way 'to the cluster' -At $entry.at).Why |
            Should -BeExactly 'was broken off before it ended, and repaired at 2026-12-10 12:30.'
        (Get-MoveCopyHereWords -Record @{ Copies = @() } -Id $script:Id -Way 'to the cluster' -At $entry.at).Update |
            Should -Be 'not moved: the run ended before the move'

        # (f) a VM of flow I with a role, off before its move
        $off = @{ Id = $script:Id; Name = 'APP-OFF05'; Group = @{ Name = 'APP-OFF05' }; Row = @{ startAction = 'Nothing' }; StateBefore = 'Off' }
        Clear-HVRun
        Write-MoveStartLine -Ctx $off
        @($global:HVLines) | Should -Be @(('INFO APP-OFF05 is off, and has the start action Nothing: once you start it, it does not start by itself ' +
                'when this server restarts. You are asked after this step.'))
        $off.StartAsk | Should -BeTrue

        # (g) the facts of an old role that the new role does not carry over (since S-WORDS-4 (u): compared with the new role read back)
        $usual = @{ priority = 2000; preferred = @(); antiAffinity = @(); failoverThreshold = '4294967295'; failoverPeriod = '6'; autoFailback = '0' }
        $new = @{ Priority = 2000; Preferred = @(); AntiAffinity = @(); FailoverThreshold = '4294967295'; FailoverPeriod = '6'; AutoFailback = '0' }
        Get-MoveNotSetLine -Old $usual -New $new | Should -BeExactly ''
        $high = $usual + @{}; $high.priority = 3000
        Get-MoveNotSetLine -Old $high -New $new |
            Should -BeExactly "The wizard does not set again: priority High (3000). The cluster's administrator sets them in Failover Cluster Manager."

        # (h) the What of T.7 tells the same story as its line
        (New-MoveTestVerifyStep -Ctx @{}).What[0] | Should -Match 'when they differ now \(the cluster role of step T\.3 sets the start action to Nothing'

        # (i) the totals, and the head of a step that is left out
        $rows = @([pscustomobject]@{ Id = 'O.1'; Name = 'Check'; Result = 'STOP'; Seconds = 3; Detail = ''; Found = $true },
            [pscustomobject]@{ Id = 'O.2'; Name = 'Move'; Result = 'SKIP'; Seconds = 0; Detail = 'the check found what stops the move' })
        Write-FlowSummary -Title 'T' -Rows $rows
        @(Get-HVConsoleMatch '^  totals: 0 done, 0 failed, 2 not done \(1 stopped by its check, 1 left out\)$').Count | Should -Be 1
        $out = New-FlowStep -Id 'O.4' -Name 'Verify' -What @('reads where the VM is') -Ready { 'the move did not happen' }
        $check = New-FlowStep -Id 'O.1' -Name 'Check' -What @('reads the VM') -Action { } -Check { New-StepCheck -Ok $true -Good 'it stops' -Stops }
        Clear-HVRun
        $null = Invoke-FlowSteps -Title 'T' -Steps @($out) -Ctx @{ Exit = $null }
        @(Get-HVConsoleMatch 'What: reads where the VM is').Count | Should -Be 1 -Because 'a step left out on its own says what it would do'
        Clear-HVRun
        $null = Invoke-FlowSteps -Title 'T' -Steps @($check, $out) -Ctx @{ Exit = $null }
        @(Get-HVConsoleMatch 'What: reads where the VM is').Count | Should -Be 0 -Because 'after a check that found what stops the work it does not run'
        @(Get-HVConsoleMatch 'What: reads the VM').Count | Should -Be 1
        @(Get-HVLineMatch '^INFO O\.4 Verify: not done, the move did not happen\.').Count | Should -Be 1

        # (j) a time carries its zone, and the record and the age of a scan take it
        $now = Get-TimeStamp
        $now | Should -Match '\A\d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d\z'
        Get-RecordStamp $now | Should -BeExactly $now
        Get-ScanAgeDays -ScannedAt $now | Should -Be 0

        # (k) a planned VM that only WMI discarded, in the repair of a broken copy
        Mock Get-MovePlannedVM { [pscustomobject]@{ Name = $script:Id } }
        Mock Remove-MovePlannedVM { $Way.Wmi = $true; '' }
        $now = @{ Mark = @{ vm = 'APP-OUT05'; id = $script:Id }; Sides = @{ To = 'azl-n1.corp.example'; ToText = 'AZL-N1' } }
        Clear-HVRun
        Clear-MoveBrokenPlanned -Run @{ Cfg = @{} } -Now $now | Should -BeTrue
        @($global:HVLines) | Should -Be @(('OK checked: no planned VM of APP-OUT05 is left on AZL-N1. If the move then fails with a delete, start the ' +
                'wizard again.'))

        # (l) the END entry of a run stopped from outside
        Mock Get-WinEvent { }
        $path = Open-HVDetailLog
        Close-DetailLog -ExitCode 0 -Ended $false
        @(Get-HVDetailKind -Path $path -Kind 'END')[0] | Should -Match ("the lines 'TerminatingError\(\): `"The pipeline has been stopped\.`"' in the log " +
            'of the console belong to this stop and are not errors')
    }
}
