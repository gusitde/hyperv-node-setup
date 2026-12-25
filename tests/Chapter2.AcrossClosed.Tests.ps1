# Step 16 of chapter 2 for real, part 14 (S-ACROSS-65 to S-ACROSS-70): what settles a move that was cut off, and what does
# not, from the third review of 23 December 2026. A later move to another cluster settled an open one, a cluster that was
# taken down kept its moves open for ever, and a record that could not be read was passed in silence. The stand-ins:
# Helpers/Extra.Across.ps1 and Extra.AcrossCut.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Began = 'An earlier run began to move APP-VM-01 from AZL-N1 to AZN-01 on 2026-12-20T10:00:00Z and did not end\.'
    $script:Settled = 'Is the move of APP-VM-01 that began on 2026-12-20T10:00:00Z settled as it is\?'
    function script:Invoke-AcrossRun {
        param([string[]]$Answers = @())
        $global:HVLines.Clear(); $global:HVConsole.Clear(); $global:HVAnswers.Clear(); $global:HVAcross.Asked = 0
        return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.3', '16.4' -Answers $Answers)
    }
    function script:Get-AcrossText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossAsked { return (($global:HVConsole -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { $_.Id -eq $Id })[0] }
    function script:Get-AcrossResults { return (@(Get-HVAcrossRecord | ForEach-Object { "$($_.result)" }) -join ' | ') }
    function script:Get-AcrossFirstPage { return "$(@(Get-ChapterTwoPageEntries -State @{} | Where-Object { $_.Key -eq 16 })[0].Text)" }
    function script:Reset-Across { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks }
    # An entry that a cut-off run left for a move to a cluster that this run does not read.
    function script:New-AcrossThird {
        $entry = New-HVAcrossStarted
        $entry.toCluster = 'AZL-THIRD'; $entry.toNode = 'AZT-01'
        return $entry
    }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: a move that was cut off between two other clusters' {
    BeforeEach { Reset-Across }

    # Given a run was cut off while it moved APP-VM-01 from AZL-OLD to AZL-THIRD; When the step runs for AZL-OLD and AZL-NEW;
    # Then the VM is not offered, for it may run on AZL-THIRD, no question comes, and the line names the two clusters to choose;
    # and When AZL-THIRD is named and does not answer, and a yes settles that move; Then the next run offers the VM, moves it, and
    # says that it was off before its move; So that a VM is never started here while it runs on a cluster that nobody asked;
    # As measured by the lines, the questions, the record and the changes.
    It 'S-ACROSS-65: a VM of an open move to a third cluster is kept back until that move is settled' {
        Set-HVAcrossCutOff -NoFiles
        Save-HVAcrossMoves -Moves @(New-AcrossThird)
        $null = Invoke-AcrossRun -Answers 'y', 'y'
        $text = Get-AcrossText
        $text | Should -Match ('WARN An earlier run began to move APP-VM-01 from AZL-N1 to AZT-01 on 2026-12-20T10:00:00Z and did not end\. ' +
            'Name AZL-OLD and AZL-THIRD in task 16\.2, and this step says what is left of it, also when one of them is gone\.')
        Get-AcrossAsked | Should -Not -Match 'settled as it is\?|Is it certain'
        $text | Should -Match ('INFO APP-VM-01 on AZL-N1: a run of this step began to move it on 2026-12-20T10:00:00Z and did not end: it was to go ' +
            'from AZL-OLD to AZL-THIRD, and this run does not read both\. Name these two in task 16\.2 first: it may be on either of them')
        @($global:HVAcross.Calls).Count | Should -Be 0
        Get-AcrossResults | Should -BeExactly 'started'
        $global:HVAcross.Ask = @('AZL-OLD', 'AZL-THIRD')
        $null = Invoke-AcrossRun -Answers '', '', '', 'y'
        @(Get-HVAcrossRecord)[0].result | Should -BeExactly 'cut off; settled by an answer: AZL-THIRD could not be read'
        $global:HVAcross.Ask = @('AZL-OLD', 'AZL-NEW')
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y'
        @($global:HVAcross.Calls) | Should -Contain 'start APP-VM-01'
        Get-AcrossAsked | Should -Match 'APP-VM-01 was off before its move: start it on AZN-01 of AZL-NEW now\?'
        Get-AcrossAsked | Should -Not -Match 'ran until the move of'
    }

    # Given a move of APP-VM-01 that was cut off, and a later entry of the same VM; When that entry is one of version 2.7.0
    # that found the VM off, or a move to a third cluster; Then the first page and the scan still name the first move; and
    # When it is a move between the same two clusters that left nothing open; Then neither does; So that only a run that
    # looked at both places of a move settles it; As measured by the line of the first page and the lines of the scan.
    It 'S-ACROSS-66: a later move settles an earlier one only between the same clusters, and when the VM ran after it' {
        $cases = @(@{ To = 'AZL-NEW'; State = 'Off'; Open = $true }, @{ To = 'AZL-THIRD'; State = 'Running'; Open = $true },
            @{ To = 'AZL-NEW'; State = 'Running'; Open = $false })
        foreach ($case in $cases) {
            Reset-Across
            $global:HVAcross.Mark = @()
            Set-HVAcrossCutOff -NoFiles
            $later = New-HVAcrossStarted -StartedAt '2026-12-20T12:00:00Z' -Result 'moved by copy (it was off)' -EndedAt '2026-12-20T12:20:00Z'
            $later.toCluster = $case.To; $later.state = $case.State
            Save-HVAcrossMoves -Moves @((New-HVAcrossStarted), $later)
            $because = "$($case.To) $($case.State)"
            ((Get-AcrossFirstPage) -match 'broken off: the move of APP-VM-01 did not end') | Should -Be $case.Open -Because $because
            $null = Invoke-AcrossRun -Answers '', 'y'
            ((Get-AcrossText) -match "WARN $script:Began It is on AZL-N1 now: it is off \(it ran before\)") | Should -Be $case.Open -Because $because
            ((Get-AcrossAsked) -match $script:Settled) | Should -Be $case.Open -Because $because
        }
    }

    # Given the cluster of a move that was cut off was taken down since; When the scan cannot read it, by its name or by that of
    # its node (which can be a node of either cluster: both are named then); Then the step names that move and asks whether it is certain
    # that the VM does not run there, and after that the
    # task fails with the reason of the read; a yes closes the entry, and the first page names it no more; Enter leaves it;
    # and nothing is asked for a cluster that no open move names, nor for a move that a later run settled; So that a move to a
    # cluster that is gone can be closed by a person; As measured by the question, the record, and the row.
    It 'S-ACROSS-67: a cluster that does not answer any more is no reason for a move that stays open for ever' {
        $later = New-AcrossThird
        $later.startedAt = '2026-12-20T12:00:00Z'; $later.endedAt = '2026-12-20T12:20:00Z'; $later.result = 'moved by copy (it was away for 01:35)'
        $cases = @(@{ Name = 'AZL-THIRD'; Answer = 'y'; More = @() }, @{ Name = 'AZL-THIRD'; Answer = ''; More = @() },
            @{ Name = 'azt-01.corp.example'; Answer = 'y'; More = @() }, @{ Name = 'AZL-FOURTH'; Answer = 'y'; More = @() },
            @{ Name = 'AZL-THIRD'; Answer = 'y'; More = @($later) })
        foreach ($case in $cases) {
            Reset-Across
            Save-HVAcrossMoves -Moves (@(New-AcrossThird) + $case.More)
            $global:HVAcross.Ask = @('AZL-OLD', $case.Name)
            $run = Invoke-AcrossRun -Answers '', '', '', $case.Answer
            $settled = ($case.More.Count -gt 0)
            $named = ($case.Name -ne 'AZL-FOURTH' -and -not $settled)
            $closed = ($named -and $case.Answer -eq 'y')
            $because = "$($case.Name) '$($case.Answer)' $settled"
            $of = 'AZL-THIRD'
            if ($case.Name -like 'azt-*') { $of = 'AZL-OLD or AZL-THIRD' }
            $sure = "Is it certain that APP-VM-01 does not run on $of, and is that move settled\?"
            ((Get-AcrossText) -match ('WARN An earlier run began to move APP-VM-01 from AZL-N1 to AZT-01 on 2026-12-20T10:00:00Z and did not end\. ' +
                "$of could not be read now, so this step cannot say what is left of it\.")) | Should -Be $named -Because $because
            ((Get-AcrossAsked) -match $sure) | Should -Be $named -Because $because
            $end = 'started'
            if ($closed) { $end = "cut off; settled by an answer: $of could not be read" }
            @(Get-HVAcrossRecord)[0].result | Should -BeExactly $end -Because $because
            ((Get-AcrossFirstPage) -match 'broken off') | Should -Be (-not $closed -and -not $settled) -Because $because
            (Get-AcrossRow $run '16.2').Result | Should -BeExactly 'FAIL' -Because $because
            (Get-AcrossRow $run '16.2').Detail | Should -Match 'no name was typed in a form that can be used' -Because $because
            @($global:HVAcross.Calls).Count | Should -Be 0 -Because $because
        }
    }
}

Describe 'Step 16: the end of an entry says what only the record still knows' {
    BeforeEach { Reset-Across; $global:HVAcross.Mark = @() }

    # Given APP-VM-01 is whole again on AZL-N1 after its move was cut off; When its entry is closed; Then the line and the
    # record name what its role lacks of the old one; nothing is named when it has all of that; all that the old one carried
    # is named when the role cannot be read; and for an entry that holds only the name of the role, that it does; So that
    # the settings of a role are not lost with its entry; As measured by the line and the entry.
    It 'S-ACROSS-68: what the old cluster role carried is named when the entry is closed' {
        $all = 'priority High \(3000\), preferred owners: AZL-N2, anti-affinity classes: none, failover threshold and period: '
        $cases = @(@{ Is = 'less'; Says = 'to be set again on its role by hand: priority High \(3000\), preferred owners AZL-N2' }, @{ Is = 'all'; Says = '' },
            @{ Is = 'unread'; Says = "its old cluster role carried: $all" }, @{ Is = 'name'; Says = ('only the name of its old cluster role was noted: ' +
                'look at the priority, the preferred owners, the anti-affinity and the failover settings of its role') })
        foreach ($case in $cases) {
            Reset-Across
            $global:HVAcross.Mark = @()
            $entry = New-HVAcrossStarted
            if ($case.Is -eq 'name') { $entry.Remove('group') }
            if ($case.Is -eq 'all') { $global:HVAcross.Carries["AZL-OLD $script:One"] = @{ Priority = 3000; Preferred = @('AZL-N2') } }
            $blind = { @{ State = 'unknown'; Why = 'Access is denied.' } }
            if ($case.Is -eq 'unread') { Mock Get-MoveRoleState $blind -ParameterFilter { $Cluster -eq 'AZL-OLD' } }
            Save-HVAcrossMoves -Moves @($entry)
            $null = Invoke-AcrossRun -Answers 'y'
            $end = '$'
            $line = '\. '
            if ($case.Says) { $end = "; $($case.Says)"; $line = "\. $($case.Says.Substring(0, 1).ToUpperInvariant())$($case.Says.Substring(1))" }
            Get-AcrossResults | Should -Match "^cut off; nothing of it is left: it is on AZL-N1$end" -Because $case.Is
            $text = Get-AcrossText
            $closed = "WARN $script:Began It is on AZL-N1 now, and nothing of that move is left: its entry in the record is closed"
            $text | Should -MatchExactly "$closed$line" -Because $case.Is
            if (-not $case.Says) { $text | Should -Not -Match 'by hand|carried|was noted' }
        }
    }

    # Given APP-VM-01 has reached AZN-01, and its new role lacks the owners of the old one; When its entry is closed; Then the
    # line says that these owners are nodes of the cluster that it left; So that nobody looks for them in the new cluster; As
    # measured by the line.
    It 'S-ACROSS-69: old owners are said to be nodes of the cluster that the VM left' {
        @($global:HVAcross.Rows)[0].computer = 'AZN-01'
        $global:HVAcross.Roles['AZL-NEW'][$script:One] = 'APP-VM-01'
        $global:HVAcross.Roles['AZL-OLD'] = @{}
        Save-HVAcrossMoves -Moves @(New-HVAcrossStarted)
        $null = Invoke-AcrossRun -Answers 'y'
        Get-AcrossText | Should -Match ('To be set again on its role by hand: priority High \(3000\), preferred owners AZL-N2 \(the old owners are nodes ' +
            'of AZL-OLD\)\.')
    }

    # Given the record of the step is there and cannot be read; When the step runs; Then a WARN line says that nobody knows
    # whether an earlier run left a VM half done, the row of task 16.2 reads GAPS and says so, and the page has a line for it;
    # and with a record that can be read, or none, none of that is said; So that a damaged record is seen before a VM is
    # marked; As measured by the lines, the row and the lines of the page.
    It 'S-ACROSS-70: a record that cannot be read is said before a VM is marked' {
        $file = Join-Path (Get-HVFolder) 'HyperV-Node.cluster-moves.json'
        [System.IO.File]::WriteAllText($file, 'not what this step wrote')
        $run = Invoke-AcrossRun -Answers 'y'
        Get-AcrossText | Should -Match ('WARN .*cluster-moves\.json cannot be read as the record of this step, and is not written over: look at it, and move ' +
            'it aside\. Until then no VM is moved, and nobody knows whether an earlier run left one half done\.')
        (Get-AcrossRow $run '16.2').Result | Should -BeExactly 'GAPS'
        (Get-AcrossRow $run '16.2').Detail | Should -Match '; the record of earlier moves could not be read$'
        $page = [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.cluster-move.html'))
        $page | Should -Match 'Moves that did not end'
        $page | Should -Match 'L-1.*The record of earlier moves was read.*NOT CHECKED'
        $page | Should -Match 'Look at that file and move it aside, then run the scan again: no VM is moved until then\.'
        [System.IO.File]::ReadAllText($file) | Should -BeExactly 'not what this step wrote'
        [System.IO.File]::Delete($file)
        $run = Invoke-AcrossRun -Answers 'y'
        (Get-AcrossRow $run '16.2').Result | Should -BeExactly 'OK'
        Get-AcrossText | Should -Not -Match 'cannot be read as the record'
    }
}
