# Step 5, a move by copy that keeps the old disk files at the source: the six scenarios the owner approved (S-KEEP-01 to S-KEEP-06;
# S-KEEP-01 as the owner changed it on 21 December 2026: nothing is deleted without the typed word yes), one case each, named after
# its id. Given is the set-up, When the action, Then and As measured by the assertions. The files are real files in the temp folder of
# the test (Helpers/Extra.MoveKeep.ps1). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Ask = 'Delete the old disk files at the source after each move\?'
    $script:Choice = 'Remove the old files that earlier moves kept'
    $script:Stamp = '\A\d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d\z'
}
AfterAll { Restore-HVEnvironment }

Describe 'Keep the old disk files at the source' {
    BeforeEach { Initialize-HVKeep }

    # Given a run that moves by copy; When the question about the old disk files is answered with Enter, with y, or with the typed word
    # yes; Then it is asked once, after the shut-down question, and only the typed word yes deletes them: Enter and y keep them; it is
    # never asked for a live pair, a run whose method is not known yet, or the test VM, and a run that is not asked keeps them, but for
    # the trip of the test VM, the wizard's own; So that no old disk file is deleted without a yes for it; As measured by the
    # questions asked, their order, the words under the question, and what the run keeps.
    It 'S-KEEP-01: a run that moves by copy asks once, after the shut-down question; only the typed word yes deletes; never for a live pair or the test VM' {
        $rows = @([pscustomobject]@{ name = 'APP-VM-01'; state = 'Running' }, [pscustomobject]@{ name = 'APP-VM-02'; state = 'Off' })
        $run = New-MoveRun -Cfg $null
        $run.Cluster = 'CLU-01'
        $run.Record = @{ Proof = @{ cluster = 'CLU-01'; method = 'copy' }; Moves = @() }
        Set-HVAnswers @('y', '')
        Set-MoveRunLive -Run $run -Rows $rows
        $text = @($global:HVConsole | ForEach-Object { "$_" })
        $shut = @(0..($text.Count - 1) | Where-Object { $text[$_] -match 'Shut running VMs down for their move\?' })
        $keep = @(0..($text.Count - 1) | Where-Object { $text[$_] -match $script:Ask })
        $shut.Count | Should -Be 1
        $keep.Count | Should -Be 1
        $keep[0] | Should -BeGreaterThan $shut[0]
        @(Get-HVConsoleMatch 'Any other answer \(Enter too\) leaves the old disk files of every VM of this run where they are').Count | Should -Be 1
        $run.Keep | Should -BeTrue
        Clear-HVRun
        Set-HVAnswers @('y', 'y')
        Set-MoveRunLive -Run $run -Rows $rows
        @(Get-HVConsoleMatch $script:Ask).Count | Should -Be 1
        $run.Keep | Should -BeTrue
        Clear-HVRun
        Set-HVAnswers @('y', 'yes')
        Set-MoveRunLive -Run $run -Rows $rows
        @(Get-HVConsoleMatch $script:Ask).Count | Should -Be 1
        $run.Keep | Should -BeFalse
        Clear-HVRun
        Set-HVAnswers @('y')
        $live = New-MoveRun -Cfg $null
        $live.Cluster = 'CLU-01'
        $live.Record = @{ Proof = @{ cluster = 'CLU-01'; method = 'live' }; Moves = @() }
        Set-MoveRunLive -Run $live -Rows $rows
        @(Get-HVConsoleMatch $script:Ask).Count | Should -Be 0
        $live.Keep | Should -BeTrue
        Clear-HVRun
        # no proof yet: the method is not known when the questions are asked, and a VM may still move by copy later
        Mock Test-MoveRunCopy { $false }
        Set-HVAnswers @('y')
        $unknown = New-MoveRun -Cfg $null
        $unknown.Cluster = 'CLU-01'
        $unknown.Record = @{ Proof = $null; Moves = @() }
        Set-MoveRunLive -Run $unknown -Rows $rows
        @(Get-HVConsoleMatch $script:Ask).Count | Should -Be 0
        $unknown.Keep | Should -BeTrue
        (New-MovePlan -Row $null -Vm $null -From 'a' -FromLabel 'A' -To 'b' -ToLabel 'B' -Folder 'C:\VMs').Keep | Should -BeTrue
        Clear-HVRun
        Set-HVAnswers @('y')
        Mock Test-MovePairCopy { $true }
        $trip = New-MoveRun -Cfg $null
        $null = Confirm-MoveTestLive -Run $trip -Vm ([pscustomobject]@{ State = 'Running' }) -To $global:HVKeepNode -Folder 'C:\ClusterStorage\Volume1\T\VM01'
        $trip.Method | Should -Be 'copy'
        @(Get-HVConsoleMatch $script:Ask).Count | Should -Be 0
        $trip.Keep | Should -BeFalse
    }

    It 'S-KEEP-02: after a yes the old disk files stay as they were, each named in a WARN line; the SHA-256 compare ran, CopyVerify is unchanged' {
        $plan = New-HVKeepPlan -Keep $true
        $list = @(New-HVKeepList -Plan $plan)
        $before = @(Get-HVKeepState)
        $cfg = @{ CopyVerify = 'hash'; PollSeconds = 1; GuestStopMinutes = 1 }
        Mock Get-MoveCopyVM { if ($Side -eq 'from') { [pscustomobject]@{ Name = 'APP-VM-01'; State = 'Off' } } }
        Mock Get-MoveDiskFiles { @($global:HVKeepDisks | ForEach-Object { @{ Path = $_; Parents = @() } }) }
        Mock Remove-VM { $global:HVKeepSteps += 'off the source' }
        Mock Start-MoveCopyVM { $global:HVKeepSteps += 'started at the other side' }
        Copy-MoveFiles -List $list -Cfg $cfg
        Complete-MoveCopy -Plan $plan -Cfg $cfg -Stop @{ Vm = [pscustomobject]@{ Name = 'APP-VM-01' }; Ran = $true; Beat = 'OkApplicationsHealthy' } -List $list
        @(Get-HVLineMatch '^OK .*: the copy is the same as the file \(SHA-256 ').Count | Should -Be 2
        $global:HVKeepSteps | Should -Be @('off the source', 'started at the other side')
        @(Get-HVKeepState) | Should -Be $before
        @($before | Where-Object { $_ -eq 'gone' }).Count | Should -Be 0
        $cfg.CopyVerify | Should -Be 'hash'
        foreach ($path in $global:HVKeepDisks) { @(Get-HVLineMatch ('^WARN Kept on AZL-N1: ' + [regex]::Escape($path))).Count | Should -Be 1 }
        @($plan.Kept) | Should -Be $global:HVKeepDisks
    }

    It 'S-KEEP-03: the entry of the move names each kept file with its full path, the record keeps the list, and the migration report shows it' {
        $plan = New-HVKeepPlan -Keep $true
        $list = @(New-HVKeepList -Plan $plan)
        Mock Remove-VM { }
        Mock Start-MoveCopyVM { }
        $early = New-MoveEntry -Plan $plan -Way 'to this server' -Group $null
        @($early.kept).Count | Should -Be 0
        Complete-MoveCopy -Plan $plan -Cfg @{ CopyVerify = 'hash' } -Stop @{ Vm = $null; Ran = $true; Beat = '' } -List $list
        Set-MoveEntryKept -Ctx @{ Plan = $plan; Entry = $early }
        $late = New-MoveEntry -Plan $plan -Way 'to this server' -Group $null
        foreach ($entry in @($early, $late)) { @($entry.kept) | Should -Be $global:HVKeepDisks }
        $late.result = 'moved'
        $back = ConvertTo-MoveEntry -Entry ((ConvertTo-Json -InputObject $late -Depth 6) | ConvertFrom-Json)
        @($back.kept) | Should -Be $global:HVKeepDisks
        $back.keptGone | Should -Be ''
        @($back.kept | Where-Object { (Get-MoveKeptFile -Fqdn $global:HVKeepNode -Path $_).State -eq 'there' }).Count | Should -Be 2
        $notes = @(Get-MigrationNotes -Row @{ Entry = $back; Now = $null; Last = $false; Moved = $true })
        @($notes | Where-Object { $_ -like "old files kept at the source (AZL-N1): $($global:HVKeepDisks -join '; ')*" }).Count | Should -Be 1
    }

    It 'S-KEEP-04: a move back into the folder that holds the kept files is refused at the check: the sentence names the move and the clean-up' {
        $before = @(Add-HVKeepDisks)
        $run = New-HVKeepRun -Entries @(New-HVKeepEntry) -Where @{ Here = $true; Nodes = @(); Unread = @() }
        Mock Get-NodeFolderFiles { @{ State = 'files'; Files = @('APP-VM-01.vhdx') } }
        Mock Get-MoveCheckTrust { @() }
        Mock Get-MoveRunCpu { $null }
        Mock Get-ClusterNodeNow { '' }
        Mock Get-MoveBlockers { @('the folder for it on AZL-N1 is there already and holds files: APP-VM-01.vhdx') }
        Mock Invoke-VMMove { $global:HVKeepSteps += 'moved' }
        $ctx = @{ Run = $run; Id = $global:HVKeepId; Name = 'APP-VM-01'; Node = $run.Nodes[0]; Halt = ''; Blocked = @()
            Plan = @{ Folder = 'C:\ClusterStorage\Volume1\APP-VM-01' } }
        $ctx.Blocked = @(Get-MoveCheckReasons -Ctx $ctx -FromNode $null -ToNode $run.Nodes[0] -FolderFqdn $global:HVKeepNode)
        $names = '\(APP-VM-01\.vhdx, APP-VM-01-data\.vhdx\)'
        $ctx.Blocked[0] | Should -Match "holds the old disk files that the move of APP-VM-01 on 2026-12-09 14:02 kept there $names"
        $ctx.Blocked[0] | Should -Match ([regex]::Escape("Remove them first with '$script:Choice' on the page of step 5"))
        $flow = Invoke-FlowSteps -Title 'Move APP-VM-01 to the cluster' -Steps @(New-MoveGoStep -Id 'O.2' -Ctx $ctx) -Ctx $ctx
        @($flow.Rows)[0].Result | Should -Be 'SKIP'
        $global:HVKeepSteps.Count | Should -Be 0
        $global:HVPrompts.Count | Should -Be 0
        @(Get-HVKeepState) | Should -Be $before
    }

    It 'S-KEEP-05: the clean-up lists each move with its files and their size, asks the typed yes per VM, and removes only the named files' {
        $null = Add-HVKeepDisks
        $other = 'C:\ClusterStorage\Volume1\APP-VM-01\Virtual Hard Disks\not-named.vhdx'
        $null = Add-HVKeepFile -Path $other -Fqdn $global:HVKeepNode
        $entry = New-HVKeepEntry
        $run = New-HVKeepRun -Entries @($entry)
        Set-HVAnswers @('y')
        Invoke-MoveKept -Run $run | Should -Be 2
        @(Get-HVKeepState | Where-Object { $_ -eq 'gone' }).Count | Should -Be 0
        $entry.keptGone | Should -Be ''
        Clear-HVRun
        Set-HVAnswers @('yes')
        Invoke-MoveKept -Run $run | Should -Be 0
        $head = '^INFO APP-VM-01, moved on 2026-12-09 14:02 from AZL-N1 to HV-NODE-01: 2 old file\(s\) kept on AZL-N1, 4 KB there now'
        @(Get-HVLineMatch $head).Count | Should -Be 1
        foreach ($path in $global:HVKeepDisks) { @(Get-HVLineMatch ('^INFO   ' + [regex]::Escape($path) + ' \(2 KB\)')).Count | Should -Be 1 }
        @($global:HVPrompts | Where-Object { $_ -match 'Type yes' }).Count | Should -Be 1
        @(Get-HVKeepState) | Should -Be @('gone', 'gone')
        Test-HVKeepFile -Path $other -Fqdn $global:HVKeepNode | Should -BeTrue
        $entry.keptGone | Should -Match $script:Stamp
        $global:HVKeepSaved | Should -Be 1
        @(Get-MoveKeptEntries -Record $run.Record).Count | Should -Be 0
    }

    It 'S-KEEP-06: the files of a VM that is not at the other side any more, or cannot be read, are not offered, and the line says why' {
        $before = @(Add-HVKeepDisks)
        $run = New-HVKeepRun -Entries @(New-HVKeepEntry) -Where @{ Here = $false; Nodes = @('AZL-N2'); Unread = @() }
        Set-HVDefaultAnswer 'yes'
        Invoke-MoveKept -Run $run | Should -Be 1
        $why = 'APP-VM-01 is not at the other side alone now \(it is on AZL-N2\): these files may be its only other copy'
        @(Get-HVLineMatch "^WARN The old files of APP-VM-01 are not offered: $why").Count | Should -Be 1
        $global:HVKeepWhere = @{ Here = $false; Nodes = @(); Unread = @('AZL-N2') }
        Invoke-MoveKept -Run $run | Should -Be 1
        @(Get-HVLineMatch '^WARN The old files of APP-VM-01 are not offered: where APP-VM-01 is now could not be read \(AZL-N2 could not be asked\)').Count |
            Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
        @(Get-HVKeepState) | Should -Be $before
        $run.Record.Moves[0].keptGone | Should -Be ''
    }
}
