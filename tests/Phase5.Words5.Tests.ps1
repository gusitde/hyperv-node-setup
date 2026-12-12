# The words of phase 5 after stage K of kit 12 (S-WORDS-5): which time the first page shows, the planned VM before the copy of a
# VM that is off, the server named before a copy, a declined step counted as stopped by an answer, the waits for an answer named,
# the time of a VM in plain words, the card that went back on its switch, R.1 named first, what a break had copied, the role that
# carries over every fact, a repair kept on the first page, the lines of a stop, and the empty folders left at the source.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = '5f4e3d2c-1b0a-4987-8c6d-5e4f3a2b1c0d'
    $script:At = '2026-12-11 09:15 UTC+01:00'
    $script:Stop = ("INFO The lines 'TerminatingError(): `"The pipeline has been stopped.`"' in the log of the console belong to this stop and " +
        'are not errors: PowerShell writes one for each command the stop runs through.')
    function script:New-Words5Plan { param([string]$State = 'Running', [string]$From = '', [string]$To = 'azl-n1.corp.example', [string]$Name = 'APP-OUT10')
        $labels = @{ '' = ''; 'azl-n1.corp.example' = 'AZL-N1' }
        $row = [pscustomobject]@{ name = $Name; id = $script:Id; cards = @() }
        $folder = 'C:\ClusterStorage\Volume1\APP-OUT10'; if (-not $To) { $folder = 'D:\Hyper-V\APP-IN10' }
        $plan = New-MovePlan -Row $row -Vm ([pscustomobject]@{ State = $State }) -From $From -FromLabel $labels[$From] -To $To -ToLabel $labels[$To] `
            -Folder $folder
        $plan.Method = 'copy'
        return $plan
    }
    function script:New-Words5Role {
        @{ Priority = 3000; Preferred = @(); AntiAffinity = @(); FailoverThreshold = '4294967295'; FailoverPeriod = '6'; AutoFailback = '0' }
    }
    # Runs a command text in a runspace of its own (no mock of the test reaches it). Returns the number of errors it wrote.
    function script:Invoke-Words5Fresh { param([string]$Text)
        $ps = [powershell]::Create()
        try { $null = $ps.AddScript($Text).Invoke(); return $ps.Streams.Error.Count } catch { return 1 + $ps.Streams.Error.Count } finally { $ps.Dispose() }
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'The words of phase 5 after stage K' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:Server = "$env:COMPUTERNAME".ToUpperInvariant()
    }

    # S-WORDS-5 Every line of phase 5 says which time, which server and which order it means, and what the person can do.
    #   Given   notes of phases with their end, a repaired copy and an open mark; a move by copy of a VM that is off, of one that
    #           runs from this server, and of one of flow I whose role I.2 removed; a declined step and a step left out; a step
    #           whose question waited; VMs moved by copy and not moved; a card that goes back on its switch; a copy broken off
    #           while it copied its files; an old role that the new one fully carries; and a folder at the source left empty,
    #   When    the first page reads the notes, the check and the line before the copy are written, the steps end, the end of the
    #           run is written, the copy breaks, R.1 has made the role, and the verify looks at the folder,
    #   Then    every phase line says "phase ended" and a broken copy "began"; a repair stays next to "done" or "stopped by you";
    #           the planned VM is read again "before the copy" of a VM that is off; the line before the copy names this server
    #           and, for flow I, R.1 first; a declined step counts as stopped by an answer; the detail log names the wait of a step
    #           and the Time line says the table leaves it out; each time has its words; the card's way back is a line; the break
    #           names what was copied whole and what was being copied, then one INFO line on the TerminatingError lines; R.1 says
    #           the new role carries every fact; the empty folders get the command that removes them one by one, run there,
    #   So that the person never has to guess which time, which server or which order a line means,
    #   As measured by the texts, the lines, the detail log, the files in the test drive and the calls.
    It 'S-WORDS-5: the lines of phase 5 name the time, the server and the order they mean' {
        # (w) and (hh) the first page: when the phase ended, when a copy began, and a repair next to the result
        Get-PhaseStateText -State @{ '1' = [pscustomobject]@{ code = 0; at = $script:At } } -Phase 1 | Should -BeExactly "done (phase ended $($script:At))"
        Get-PhaseStateText -State @{ '5' = [pscustomobject]@{ code = 0; at = $script:At; repaired = 1 } } -Phase 5 |
            Should -BeExactly "done; repaired: 1 broken copy (phase ended $($script:At))"
        Get-PhaseStateText -State @{ '5' = [pscustomobject]@{ code = 2; at = $script:At; repaired = 2 } } -Phase 5 |
            Should -BeExactly "stopped by you; repaired: 2 broken copies (phase ended $($script:At))"
        Mock Get-MoveCopyOpen { @(@{ vm = 'APP-IN09'; at = $script:At }) }
        Get-PhaseLiveMoves | Should -BeExactly "broken off: the move by copy of APP-IN09 (began $($script:At)) did not end"
        foreach ($name in 'Test-MovePhaseGates', 'Open-MoveRecord', 'Invoke-ClusterToolsFlow') { Mock $name { $null } }
        Mock Read-MoveRunFacts { }
        Mock Write-MovePhasePage { $Run.Repaired = 1 }
        Mock Select-MovePhaseFlow { @{ Flow = 'finish'; Entry = $null } }
        Mock Invoke-MovePhaseFlow { 0 }
        Mock Set-PhaseRepaired { $global:HVRepaired = $Count }
        $global:HVRepaired = 0
        Invoke-PhaseMove -Cfg (New-HVCfg) | Should -Be 0
        $global:HVRepaired | Should -Be 1 -Because 'a repair is noted also when a flow ran after it'

        # (x) the planned VM of a VM that is off is read again before the copy
        Mock Get-MovePlannedVM { [pscustomobject]@{ Name = $script:Id } }
        Clear-HVRun
        Write-MovePlannedNote -Ctx @{ Name = 'APP-OUT10'; Id = $script:Id; Plan = (New-Words5Plan -State 'Off') }
        @($global:HVLines) | Should -Be @(('INFO A planned VM of APP-OUT10 is on AZL-N1 (a copy read there before and never imported): the move ' +
                'step asks to discard it before the copy.'))

        # (y) and (dd) the line before the copy names this server, and R.1 first for a VM of flow I whose role I.2 removed
        Get-MoveCopyBreakText -Plan (New-Words5Plan) | Should -BeExactly ("If this window closes during the copy, APP-OUT10 stays on this server " +
            "($($script:Server)), whole and off. The next start of the wizard names the broken copy and offers to start APP-OUT10 again on this " +
            "server ($($script:Server)), and to remove the files copied until then, which lie in C:\ClusterStorage\Volume1\APP-OUT10 on AZL-N1.")
        $in = New-Words5Plan -From 'azl-n1.corp.example' -To '' -Name 'APP-IN10'
        $in.Record = @{ Moves = @([ordered]@{ id = $script:Id; way = 'to this server'; result = 'role removed'; group = @{ name = 'APP-IN10' } }) }
        Get-MoveCopyBreakText -Plan $in | Should -BeExactly ("If this window closes during the copy, APP-IN10 stays on AZL-N1, whole and off. " +
            'The next start of the wizard names the broken copy and offers to put its cluster role back (step R.1), then to start APP-IN10 again ' +
            "on AZL-N1, and to remove the files copied until then, which lie in D:\Hyper-V\APP-IN10 on this server ($($script:Server)); when it " +
            'cannot offer step R.1, it asks the removal of the files at once and offers the start only once the role is back.')

        # (z) a declined step counts as stopped by an answer, a step left out by its reason as left out
        $care = @{ Id = 'O.3'; Name = 'Care'; OnNo = 'skip' }
        $declined = Close-FlowStepUndone -Step $care -Row ([pscustomobject]@{ Result = 'OK'; Detail = ''; Answered = $false })
        $left = Close-FlowStepUndone -Step $care -Row ([pscustomobject]@{ Result = 'OK'; Detail = ''; Answered = $false }) -LeftOut 'the node is not Up'
        $stopped = [pscustomobject]@{ Result = 'STOP'; Detail = ''; Found = $false; Answered = $true }
        Get-FlowOpenText -Rows @($declined, $left, $stopped) | Should -BeExactly ' (2 stopped by an answer, 1 left out)'

        # (aa) the detail log names the wait of a step for its answers; none when it did not wait
        $global:HVAsked = 0.0
        Mock Get-AnswerSeconds { $global:HVAsked }
        $path = Open-HVDetailLog
        $step = New-FlowStep -Id 'O.2' -Name 'Move' -Action { }
        $row = [pscustomobject]@{ Result = 'OK'; Detail = '' }
        Write-DetailStepBegin -Step $step; $global:HVAsked = 2.5; Write-DetailStepEnd -Step $step -Row $row
        Write-DetailStepBegin -Step $step; Write-DetailStepEnd -Step $step -Row $row
        $ends = @(Get-HVDetailKind -Path $path -Kind 'STEP' | Where-Object { $_ -like 'end *' })
        $ends[0] | Should -Match '^end   O\.2 Move: OK in \d+\.\d s \(of it 2\.5 s waiting for answers\)$'
        $ends[1] | Should -Match '^end   O\.2 Move: OK in \d+\.\d s$'
        Close-DetailLog

        # (bb) and (aa) the words of the time of each VM, and the Time line in plain words
        Get-MoveTookWords -Ctx @{ Plan = @{ Method = 'copy' }; StateBefore = 'Running' } | Should -BeExactly 'off for'
        Get-MoveTookWords -Ctx @{ Plan = @{ Method = 'copy' }; StateBefore = 'Off' } | Should -BeExactly 'copied and registered in'
        Get-MoveTookWords -Ctx @{ Plan = @{ Method = 'live' }; StateBefore = 'Running' } | Should -BeExactly 'moved in'
        $run = @{ Results = @(); CardNotes = @() }
        Add-MoveResult -Run $run -Name 'APP-IN11' -Result 'moved' -On 'this server' -Seconds 6 -Kind 'moved' -Took 'copied and registered in'
        Add-MoveResult -Run $run -Name 'APP-IN12' -Result 'not moved: live moves declined' -On 'AZL-N1' -Kind 'no'
        Clear-HVRun
        Write-MoveEndTable -Run $run
        @($global:HVLines) | Should -Be @('INFO APP-IN11 (now on this server, copied and registered in 00:06): moved',
            'INFO APP-IN12 (now on AZL-N1): not moved: live moves declined',
            ('INFO Time: "copied and registered in" is how long the copy of a VM that was off took, until Hyper-V had registered it. The time of ' +
                'a step in the results table of each VM is the time the step worked: it holds the reads and checks of the step, and leaves out ' +
                'the time that its questions waited for your answer.'))
        @(Get-HVEndRows | ForEach-Object { "$($_.VM)|$($_.Took)|$($_.Time)" }) | Should -Be @('APP-IN11|copied and registered in|00:06', 'APP-IN12||-')

        # (cc) a card of flow I that went back on its switch here is named at the end, as flow O names its cards
        $card = [pscustomobject]@{ Name = 'Net2'; Mac = '00155D000102'; Switch = '' }
        $back = New-Words5Plan -From 'azl-n1.corp.example' -To '' -Name 'APP-IN13'
        $back.Row.cards = @($card)
        $back.Back = @{ (Get-MoveCopyCardKey -Name 'Net2' -Mac '00155D000102') = 'PRIV-01' }
        @(Get-MoveCardFates -Plan $back) | Should -Be @(("APP-IN13, card 'Net2': back on 'PRIV-01' on this server (it was there before it left, and " +
                'not connected on AZL-N1)'))

        # (ee) and (ii) a break during the copy: what was copied whole, what was being copied, and the line on the stop
        Mock Copy-MoveFileSettled { $File.Made = $true; if ($File.Leaf -eq 'APP-OUT10.vhdx') { throw 'cut' } }
        Mock Confirm-MoveFileCopy { 0 }
        Mock Get-MoveFileLength { 4096 }
        Mock Update-MoveConfigCopies { }
        $list = @(@{ Kind = 'configuration'; Leaf = '5F4E.vmcx'; From = 'a' }, @{ Kind = 'disk'; Leaf = 'APP-OUT10.vhdx'; From = 'b' },
            @{ Kind = 'disk'; Leaf = 'APP-OUT10-2.vhdx'; From = 'c' })
        { Copy-MoveFiles -List $list -Cfg @{} } | Should -Throw
        Clear-HVRun
        Write-MoveCopyBroken -Plan (New-Words5Plan) -Mark @{ id = $script:Id; state = 'Running' } -Stage 'copying' -List $list
        @($global:HVLines) | Should -Be @(('WARN The copy was broken off. APP-OUT10 is on this server, whole and off: it was shut down for its copy ' +
                '(it was Running before).'),
            ('WARN The files of the broken copy lie in C:\ClusterStorage\Volume1\APP-OUT10 on AZL-N1: copied whole: 5F4E.vmcx; being copied when it ' +
                'broke (not whole): APP-OUT10.vhdx. The next start of the wizard names this copy and offers to start APP-OUT10 again on this server, ' +
                'and to remove these files.'), $script:Stop)
        Clear-HVRun
        Write-MoveCopyBroken -Plan (New-Words5Plan) -Mark @{ id = $script:Id; state = 'Running' } -Stage 'importing' -List $list
        @(Get-HVLineMatch 'on AZL-N1: every file of it was copied whole\. The next start').Count | Should -Be 1

        # (gg) R.1 says that the new role carries over every fact of the old one; O.3 does not say it
        $ctx = @{ Id = $script:Id; Name = 'APP-IN14'; Group = @{ priority = '3000'; preferred = @(); antiAffinity = @(); failoverThreshold = '4294967295'
                failoverPeriod = '6'; autoFailback = '0' }; Run = @{ Record = @{} } }
        Clear-HVRun
        Write-MoveCareNotes -Ctx $ctx -Vm ([pscustomobject]@{ AutomaticStartAction = 'Nothing' }) -Group (New-Words5Role) -Id 'R.1'
        @($global:HVLines) | Should -Be @('INFO The new role carries over every fact of the old one.')

        # (jj) an empty folder at the source: the command that removes its empty folders one by one, run on the server named
        Mock Get-NodeFolderFiles { @{ State = 'empty'; Files = @() } }
        Clear-HVRun
        Write-MoveLeftFolder -Fqdn 'azl-n1.corp.example' -Path 'D:\Hyper-V\APP-IN15' -Where 'AZL-N1'
        $hand = ("its empty folders stay (the wizard does not remove them). To remove them, run on AZL-N1: Get-ChildItem -LiteralPath " +
            "'D:\Hyper-V\APP-IN15' -Recurse -Directory -Force | Sort-Object { `$_.FullName.Length } -Descending | ForEach-Object { " +
            "[IO.Directory]::Delete(`$_.FullName) }; [IO.Directory]::Delete('D:\Hyper-V\APP-IN15') (each call fails on a folder that holds anything)")
        @($global:HVLines) | Should -Be @("INFO the folder D:\Hyper-V\APP-IN15 on AZL-N1 holds no file now (the wizard deletes nothing); $hand")
        Get-MoveEmptyFolderHand -Path 'C:\VMs\APP-OUT15' -Where 'this server' | Should -Match "^its empty folders .+ run on this server \($($script:Server)\): "
        # The command removes a tree of empty folders, and fails on a folder that holds a file, which stays
        foreach ($d in 'empty\a\b', 'empty\c', 'full\a\b', 'full\c') { $null = [System.IO.Directory]::CreateDirectory((Join-Path $TestDrive $d)) }
        [System.IO.File]::WriteAllText((Join-Path $TestDrive 'full\a\b\x.txt'), 'x')
        $run = { param([string]$Dir) (Get-MoveEmptyFolderHand -Path (Join-Path $TestDrive $Dir) -Where 'X' -Fqdn 'x') -replace '^.+ run on X: ', '' -replace
            ' \(each call fails on a folder that holds anything\)$', '' }
        Invoke-Words5Fresh -Text (& $run 'empty') | Should -Be 0
        [System.IO.Directory]::Exists((Join-Path $TestDrive 'empty')) | Should -BeFalse
        Invoke-Words5Fresh -Text (& $run 'full') | Should -BeGreaterThan 0
        [System.IO.File]::Exists((Join-Path $TestDrive 'full\a\b\x.txt')) | Should -BeTrue
        [System.IO.Directory]::Exists((Join-Path $TestDrive 'full\c')) | Should -BeFalse
    }
}
