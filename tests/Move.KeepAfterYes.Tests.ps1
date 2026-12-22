# Step 5, a move by copy and the old disk files at the source, continued (S-KEEP-07 to S-KEEP-11): the proof of the path never asks
# about them, and a file that is still at the source after the typed yes is named, in the record and in the migration report. One case
# each, named after its id. Given is the set-up, When the action, Then and As measured by the assertions. S-KEEP-07 runs in the
# stand-in world of the moves (the move by copy itself is a stand-in there), the others with real files in the temp folder of the test
# (Helpers/Extra.MoveKeep.ps1). S-COPYUNDO-5 to S-COPYUNDO-7 are here for the same real files: the copies of a move that failed, at a
# destination that does not answer, beside a file of somebody else, and where the look after the removal fails. Fictional names only.
# ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Ask = 'Delete the old disk files at the source after each move\?'
    $script:Later = "The record of the moves names them: 'Remove the old files that earlier moves kept' on the page of step 5 removes them"
    $script:Folder = 'C:\ClusterStorage\Volume1\APP-VM-01'

    # The world of flow I between two editions of Windows, without a proof; the move by copy notes the plan it gets and moves the VM.
    function script:Initialize-TwoEditions {
        $null = Initialize-HVIn -NoProof
        Install-HVProveWorld
        Set-HVTwoEditions -W $global:HVWorld
        $global:HVKeepPlans = New-Object System.Collections.ArrayList
        Mock Invoke-VMCopyMove {
            [void]$global:HVKeepPlans.Add(@{ Name = "$($Plan.Row.name)"; Keep = [bool]$Plan.Keep; Words = "$(@(Get-MoveCopyWords -Plan $Plan)[-1])" })
            Invoke-HVMoveExecute -Report (New-HVMoveReport -Vm $Plan.Vm -DestinationHost "$($Plan.To)" -Storage $true -Folder "$($Plan.Folder)")
            return 5
        }
    }

    # The end of a move by copy of APP-VM-01 after the typed yes: its two disks on the node, the VM taken off it. -Cfg and -Start say
    # how the copies were compared and what the start at this server does; -NodeLost: the node stops answering while the VM starts, with
    # its files on it. Returns the plan.
    function script:Complete-AfterYes {
        param([hashtable]$Cfg = @{ CopyVerify = 'hash' }, [switch]$StartFails, [switch]$NodeLost)
        $plan = New-HVKeepPlan -Keep $false
        $list = @(New-HVKeepList -Plan $plan)
        Mock Remove-VM { }
        Mock Start-MoveCopyVM { }
        if ($StartFails) { Mock Start-MoveCopyVM { throw 'not enough memory' } }
        if ($NodeLost) {
            Mock Start-MoveCopyVM {
                [System.IO.Directory]::Move($global:HVKeepSide, "$($global:HVKeepSide)-away")
                $global:HVKeepDown = @($global:HVKeepNode)
            }
        }
        try { Complete-MoveCopy -Plan $plan -Cfg $Cfg -Stop @{ Vm = $null; Ran = $true; Beat = '' } -List $list } catch { $script:Said = "$_" }
        return $plan
    }

    # One file of APP-VM-01 at the source, and where its copy goes at the destination, as the list of a move by copy holds it.
    function script:Add-HVKeepPair {
        param([string]$Leaf, [string]$Kind)
        $from = Add-HVKeepFile -Path "$($script:Folder)\$Leaf" -Fqdn $global:HVKeepNode -Bytes 4096
        return @{ From = $from; To = (Get-HVKeepOpen -Path "V:\Hyper-V\APP-VM-01\$Leaf"); Kind = $Kind; Leaf = $Leaf }
    }
    $script:Cfg = @{ CopyVerify = 'hash'; PollSeconds = 1; GuestStopMinutes = 1 }

    # What the migration report names for the move of a plan, as TO LOOK AT shows it, once the record was written and read back.
    function script:Get-NotesOf {
        param($Plan)
        $entry = New-MoveEntry -Plan $Plan -Way 'to this server' -Group $null
        $entry.result = 'moved'
        $back = ConvertTo-MoveEntry -Entry ((ConvertTo-Json -InputObject $entry -Depth 6) | ConvertFrom-Json)
        return @(Get-MigrationNotes -Row @{ Entry = $back; Now = $null; Last = $false; Moved = $true })
    }
}
AfterAll { $global:HVKeepPlans = $null; $global:HVKeepSide = $null; Restore-HVEnvironment }

Describe 'The old disk files of the test VM of the proof' {
    # Given a cluster of Azure Local and this server with Windows Server, so that a VM moves by copy, and no proof yet; When "Prove the
    # path" makes its test VM and moves it here; Then nothing is asked about old disk files, and the old copy of the test VM is to go;
    # So that nobody is asked about files that hold nothing, and the wizard leaves no second copy of its own VM behind; As measured by
    # the questions asked, the plan that the move by copy got, the words of the move task, and the proof in the record.
    It 'S-KEEP-07: Prove the path never asks about the old disk files, and the old copy of its test VM goes' {
        Initialize-TwoEditions
        Clear-HVRun
        $global:HVWorld.MoveCalls.Clear()
        Set-HVAnswers @('1', '1', '1', 'y', 'y', 'y')
        Get-HVExit (Invoke-PhaseMove -Cfg $global:HVInCfg) | Should -Be 0
        @(Get-HVConsoleMatch $script:Ask).Count | Should -Be 0
        $global:HVKeepPlans.Count | Should -Be 1
        $global:HVKeepPlans[0].Name | Should -Be 'VM01-path'
        $global:HVKeepPlans[0].Keep | Should -BeFalse
        $global:HVKeepPlans[0].Words | Should -Match 'and its old disk files removed\.\z'
        Assert-HVInArrived -Name 'VM01-path' -State 'Off'
        "$((Get-HVProofRecord).proof.method)" | Should -Be 'copy'
    }
}

Describe 'The copies of a move by copy that failed, at a destination that does not answer' {
    BeforeEach { Initialize-HVKeep }

    # Given a move by copy that failed after it had made a file at the destination, and a destination that does not answer any more; When
    # what the run made is put back; Then the sentence names the copy as not removed, and with a destination that answers the copy goes
    # and the sentence says so; So that a half copy never stays there unseen; As measured by the sentence and the file.
    It 'S-COPYUNDO-5: a copy at a destination that does not answer is named, never said to be removed' {
        Mock Clear-MoveCopyPlanned { '' }
        $free = @('Q', 'R', 'T', 'U', 'W', 'X', 'Y' | Where-Object { -not [System.IO.Directory]::Exists("${_}:\") })[0]
        $lost = "${free}:\Hyper-V\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx"
        $undo = @{ Plan = (New-HVKeepPlan -Keep $false); Cfg = @{ CopyVerify = 'hash' }; Stop = @{ Ran = $false } }
        Undo-MoveCopy @undo -List @(@{ Kind = 'disk'; To = $lost; Made = $true }) |
            Should -BeExactly "Nothing was moved, but these copies could not be removed: $lost."
        $here = Add-HVKeepFile -Path 'V:\Hyper-V\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
        Undo-MoveCopy @undo -List @(@{ Kind = 'disk'; To = $here; Made = $true }) | Should -BeExactly 'Nothing was moved: the copies were removed.'
        [System.IO.File]::Exists($here) | Should -BeFalse
    }

    # Given a move by copy of two files, and at the destination a file of somebody else under the name of the second; When the files are
    # copied, and the copy is undone; Then the copy stops at that file, the undo removes the copy that this run made, and the file of
    # somebody else holds what it held; So that the way back never removes what the wizard did not make; As measured by both files.
    It 'S-COPYUNDO-6: the undo removes only what this run made: a file that was there before holds what it held' {
        $first = Add-HVKeepPair -Leaf "$global:HVKeepId.vmcx" -Kind 'configuration'
        $disk = Add-HVKeepPair -Leaf 'APP-VM-01.vhdx' -Kind 'disk'
        $null = New-Item -ItemType Directory -Path ([System.IO.Path]::GetDirectoryName($disk.To)) -Force
        [System.IO.File]::WriteAllText($disk.To, 'the disk of somebody else')
        { Copy-MoveFiles -List @($first, $disk) -Cfg $script:Cfg } | Should -Throw
        "$([bool]$first.Made)|$([bool]$disk.Made)|$([System.IO.File]::Exists($first.To))" | Should -Be 'True|False|True'
        @(Remove-MoveCopies -List @($first, $disk)).Count | Should -Be 0
        [System.IO.File]::Exists($first.To) | Should -BeFalse
        [System.IO.File]::ReadAllText($disk.To) | Should -BeExactly 'the disk of somebody else'
    }

    # Given a copy that this run made, at a destination where the look after the removal fails: its folder may not be listed; When the
    # copy is undone; Then the copy is returned as one that could not be removed; So that "gone" is never said of a file that nobody
    # could look at; As measured by what the undo returns.
    It 'S-COPYUNDO-7: a copy whose look after the removal fails is named, never said to be gone' {
        $file = Add-HVKeepPair -Leaf 'APP-VM-01.vhdx' -Kind 'disk'
        Copy-MoveFiles -List @($file) -Cfg $script:Cfg
        Mock Test-MovePathGone { throw 'Access to the path is denied.' }
        @(Remove-MoveCopies -List @($file)) | Should -Be @($file.To)
    }
}

Describe 'Old disk files that are still at the source after the typed yes' {
    BeforeEach { Initialize-HVKeep; $script:Said = '' }

    # Given a run whose typed yes asked to delete the old disk files; When a file cannot be deleted, the copies were compared by their
    # size only, or the VM does not start at this server; Then each file that is still at the source is named: in the WARN line, in the
    # entry of the move, and in the migration report under TO LOOK AT; So that a second copy never stays unseen; As measured by the
    # files, the lines, the entry as it is read back, and the note of the report.
    It 'S-KEEP-08: a file that is still at the source after a yes is named in the record and in the migration report' {
        $stuck = Get-HVKeepOpen -Path $global:HVKeepDisks[1] -Fqdn $global:HVKeepNode
        Mock Remove-Item { } -ParameterFilter { "$LiteralPath" -eq $stuck }
        $plan = Complete-AfterYes
        @(Get-HVKeepState)[0] | Should -Be 'gone'
        @($plan.Kept) | Should -Be @($global:HVKeepDisks[1])
        $line = '^WARN The old disk files on AZL-N1 could not be removed: ' + [regex]::Escape($global:HVKeepDisks[1])
        @(Get-HVLineMatch ($line + '\. They are not used any more\. ' + [regex]::Escape($script:Later))).Count | Should -Be 1
        @(Get-NotesOf -Plan $plan | Where-Object { $_ -like "old files kept at the source (AZL-N1): $($global:HVKeepDisks[1]).*" }).Count | Should -Be 1

        $plan = Complete-AfterYes -Cfg @{ CopyVerify = 'size' }
        @(Get-HVKeepState | Where-Object { $_ -eq 'gone' }).Count | Should -Be 0
        @($plan.Kept) | Should -Be $global:HVKeepDisks
        @(Get-HVLineMatch ('^WARN The old disk files on AZL-N1 are left .* by their size only: .*' + [regex]::Escape($script:Later))).Count | Should -Be 1
        @(Get-NotesOf -Plan $plan | Where-Object { $_ -like "*$($global:HVKeepDisks -join '; ')*" }).Count | Should -Be 1

        $plan = Complete-AfterYes -StartFails
        $script:Said | Should -Match 'did not start there .*Its old disk files are still on AZL-N1\.'
        @($plan.Kept) | Should -Be $global:HVKeepDisks
        @(Get-NotesOf -Plan $plan | Where-Object { $_ -like "*$($global:HVKeepDisks -join '; ')*" }).Count | Should -Be 1
    }

    # Given a run whose typed yes asked to delete the old disk files; When the node stops answering before they are removed; Then the line
    # says that they could not be looked at and may still be there, never that they are removed, and the entry of the move and the
    # migration report name them; So that a second copy on a node that comes back is not left there unseen; As measured by the line, the
    # files once the node answers again, the entry as it is read back, and the note of the report. A file that is gone reads as removed
    # also when the record cannot name its path.
    It 'S-KEEP-11: old files on a node that stops answering after the yes are named, never said to be removed' {
        $global:HVKeepSide = Get-HVKeepOpen -Path 'C:\' -Fqdn $global:HVKeepNode
        $plan = Complete-AfterYes -NodeLost
        [System.IO.Directory]::Move("$($global:HVKeepSide)-away", $global:HVKeepSide)
        $global:HVKeepDown = @()
        @(Get-HVKeepState | Where-Object { $_ -eq 'gone' }).Count | Should -Be 0
        @(Get-HVLineMatch 'are removed: the VM is the copy now').Count | Should -Be 0
        $line = '^WARN The old disk files on AZL-N1 could not be looked at after their removal \(AZL-N1 did not answer\), so they may still be ' +
            "there: $([regex]::Escape($global:HVKeepDisks -join '; '))\. They are not used any more\. $([regex]::Escape($script:Later))"
        @(Get-HVLineMatch $line).Count | Should -Be 1
        @($plan.Kept) | Should -Be $global:HVKeepDisks
        @(Get-NotesOf -Plan $plan | Where-Object { $_ -like "*$($global:HVKeepDisks -join '; ')*" }).Count | Should -Be 1

        $whole = $global:HVKeepDisks
        try {
            $global:HVKeepDisks = @('C:\ClusterStorage\Volume1\APP-VM-01\APP-VM-01.disk')
            $null = Complete-AfterYes
            @(Get-HVKeepState) | Should -Be @('gone')
        }
        finally { $global:HVKeepDisks = $whole }
        @(Get-HVLineMatch '^INFO The old disk files on AZL-N1 are removed: the VM is the copy now\.$').Count | Should -Be 1
    }

    # Given the folder that a VM left on its node; When old disk files are in it although the run was to remove them; Then the line of
    # task I.5 says that they were not removed, and never that the files of the VM are gone; As measured by the line.
    It 'S-KEEP-09: the line of the folder a VM left says when its old disk files were not removed' {
        Mock Get-NodeFolderFiles { @{ State = 'files'; Files = @('APP-VM-01-data.vhdx') } }
        Write-MoveLeftFolder -Fqdn $global:HVKeepNode -Path $script:Folder -Where 'AZL-N1' -Copy -Stayed
        $said = '^INFO left in .*: APP-VM-01-data\.vhdx \(old disk files of the VM were not removed: the record of the moves names them\)$'
        @(Get-HVLineMatch $said).Count | Should -Be 1
        @(Get-HVLineMatch 'the wizard removed only the files of the VM itself').Count | Should -Be 0
        Mock Get-NodeFolderFiles { @{ State = 'empty'; Files = @() } }
        Write-MoveLeftFolder -Fqdn $global:HVKeepNode -Path $script:Folder -Where 'AZL-N1' -Copy -Stayed
        @(Get-HVLineMatch '^INFO the folder .* holds no file now \(the old disk files that were not removed are not in this folder: ').Count |
            Should -Be 1
        # Task I.5 itself, after a typed yes whose old files stayed.
        foreach ($part in 'Assert-MoveArrived', 'Assert-MoveMacs', 'Get-MoveVerifyWarnings', 'Write-MoveStartLine', 'Assert-MoveGuestNow',
            'Get-MoveOthersText', 'Get-MoveMacSaid') { Mock $part { } }
        Mock Get-NodeFolderFiles { @{ State = 'files'; Files = @('APP-VM-01-data.vhdx') } }
        $plan = New-HVKeepPlan -Keep $false
        $plan.Kept = @($global:HVKeepDisks[-1])
        $ctx = @{ Node = @{ Fqdn = $global:HVKeepNode; Name = 'AZL-N1' }; Row = $plan.Row; Plan = $plan; Way = 'to this server'; Name = 'APP-VM-01' }
        $ctx += @{ Net = ''; Answer = ''; Run = @{ Others = @() } }
        Invoke-MoveVerify -Ctx $ctx -Id 'I.5'
        @(Get-HVLineMatch $said).Count | Should -Be 2
    }

    # Given the migration report; When it says how a move by copy is made; Then it says when old files stay, also after a yes, and that
    # TO LOOK AT names them; As measured by the words of the page.
    It 'S-KEEP-10: the migration report says that old files can stay after a yes too, and where they are named' {
        $how = (Get-MigrationHow -Cfg @{ CopyVerify = 'hash' }) -replace '\s+', ' '
        $how | Should -Match 'stay there unless the typed yes of the run asked to delete them\. After a yes a file can still stay: it could not be deleted, '
        $how | Should -Match 'the copies were compared by their size only, or the VM did not start at the destination\. '
        $how | Should -Match 'The column TO LOOK AT names the old files that stayed\.'
    }
    It 'a path that the record cannot name is said to be removed by hand' {
        $odd = @{ Kind = 'disk'; Source = 'C:\ClusterStorage\Volume1\APP-VM-01\APP-VM-01.disk' }
        $good = @{ Kind = 'disk'; Source = $global:HVKeepDisks[0] }
        $plan = New-HVKeepPlan -Keep $false
        Set-MovePlanKept -Plan $plan -List @($odd, $good)
        Get-MoveKeptLater -Plan $plan -Old @($good) | Should -Not -Match 'by hand'
        Get-MoveKeptLater -Plan $plan -Old @($odd, $good) | Should -Match 'It cannot name .*APP-VM-01\.disk: remove that by hand\.\z'
        Set-MovePlanKept -Plan $plan -List @($odd)
        Get-MoveKeptLater -Plan $plan -Old @($odd) | Should -Be 'The record of the moves cannot name them: remove them by hand once the VM is seen working.'
    }
    It 'the way back of a test VM of an earlier version: its old files are looked for on the node, not on this server' {
        $null = Add-HVKeepDisks
        $entry = New-HVKeepEntry -More @{ way = 'test back' }
        $run = New-HVKeepRun -Entries @($entry)
        Set-HVAnswers @('yes')
        Invoke-MoveKept -Run $run | Should -Be 0
        @(Get-HVLineMatch '^INFO APP-VM-01, moved on .*: 2 old file\(s\) kept on AZL-N1, 4 KB there now').Count | Should -Be 1
        @(Get-HVKeepState) | Should -Be @('gone', 'gone')
        $entry.keptGone | Should -Not -Be ''
    }
}
