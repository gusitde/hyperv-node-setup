# The move by copy: the last looks at the source, when a look itself takes hours or its answer is lost (HyperVNode/Move/CopyNow.ps1). A disk
# that is read once more makes everything old that was seen before that read (S-COPYNOW-9); one lost answer of a look does not cost the copy
# (S-COPYNOW-10); a disk that something touches again and again ends the move (S-COPYNOW-11). After the order to take the VM off its
# source, an answer that is lost is told as one (S-COPYNOW-12), and a copy that stays registered can start by itself (S-COPYNOW-13).
# The invented world is that of Move.CopyNow.Tests.ps1 (Helpers/Extra.CopyNow.ps1). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Undone = ' Nothing was moved: the copies were removed.'
    $script:Both = 'APP-VM-01 is registered on this server, and it is still on AZL-N1'
    $script:Newer = "The one on AZL-N1 is the VM, with the newer data. Never start the one on this server, and take it away: "
    $global:HVNowSnap = 'C:\ClusterStorage\Volume1\APP-VM-01\Virtual Hard Disks\APP-VM-01_0F1E.avhdx'
}
AfterAll {
    Remove-Variable -Name HVNow, HVNowDisk, HVNowList, HVNowSnap -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The last look at the source of a copy' {
    # Given a copy whose disk shows another time at its source, so that it is read there once more, which takes hours for a large one; When the owner
    # makes a checkpoint of the VM during that read, starts it, or writes to its other disk; when the time changes only after the copy was
    # taken in, and the checkpoint is made during that read; and when nothing else happens; Then the first three are not taken in, the
    # fourth is not taken off AZL-N1, no file there is deleted, and the last one goes on after one read of that disk for both looks; and of two
    # disks with another time both are read before the next look; So that no look is trusted that is older than hours, and no disk is read
    # twice for the same time; As measured by the errors, what the run did, the reads and the files on AZL-N1.
    It 'S-COPYNOW-9: after a disk was read once more at its source, everything there is looked at again' {
        $snap = 'APP-VM-01 got a checkpoint on AZL-N1 while it was copied, or its disks were changed: what was written there since is not in the copy. ' +
            'Its disks there now: APP-VM-01_0F1E.avhdx; APP-VM-01-data.vhdx.'
        $runs = 'APP-VM-01 was started on AZL-N1 while it was copied (it is Running now): what it writes there is not in the copy.'
        $wrote = "APP-VM-01 ran on AZL-N1 while it was copied: its disk $($global:HVKeepDisks[1]) was written there after it was read, and that is not " +
            'in the copy.'
        $checkpoint = { $global:HVNow.Disks = @($global:HVNowSnap, $global:HVKeepDisks[1]) }
        $write = {
            if ($global:HVNow.Read -gt 1) { return }
            [System.IO.File]::WriteAllBytes((Get-HVNowDisk -Number 1), [byte[]](@(77) * 2048))
            Set-HVNowTime -Number 1
        }
        Set-HVNowWorld
        $twice = "$($script:Both). $snap $($script:Newer)$($global:HVNowAway)."
        foreach ($case in @(@('Owner', $checkpoint, "$snap$($script:Undone)", '', 1),
                @('Owner', { $global:HVNow.Vm.State = 'Running' }, "$runs$($script:Undone)", '', 1),
                @('Owner', $write, "$wrote$($script:Undone)", '', 2),
                @('OnImport', $checkpoint, $twice, 'taken in', 1),
                @('Owner', { }, 'moved', 'taken in, off the source', 1))) {
            Set-HVNowWorld
            $global:HVNow[$case[0]] = { Set-HVNowTime -Number 0 }
            $global:HVNow.OnRead = $case[1]
            Invoke-HVNowMove -Keep $false | Should -Be $case[2]
            ($global:HVNow.Did -join ', ') | Should -Be $case[3]
            $global:HVNow.Read | Should -Be $case[4]
            [System.IO.File]::Exists((Get-HVNowDisk -Number 0)) | Should -Be ($case[2] -ne 'moved')
        }
        Set-HVNowWorld
        $global:HVNow.Owner = { Set-HVNowTime -Number 0; Set-HVNowTime -Number 1 }
        $global:HVNow.OnRead = { $global:HVNow.Vm.State = 'Running' }
        Invoke-HVNowMove -Keep $false | Should -Be "$runs$($script:Undone)"
        $global:HVNow.Read | Should -Be 2
    }

    # Given a copy that is ready; When AZL-N1 answers that the VM is off, and does not answer the next question, for its disks, their size or their
    # time; and when that happens right after the copy was taken in; Then a line says that the server is asked again, the look is made once
    # more from its beginning, and the move goes on to its end; So that one lost answer behind the first one costs seconds, not the hours of
    # the copy; As measured by the line, the waits and what the run did.
    It 'S-COPYNOW-10: an answer that is lost in the middle of the last look is asked for again' {
        $line = '^WARN AZL-N1 does not answer: The network path was not found\. The copy is kept, and the server is asked again for some minutes\.$'
        foreach ($when in 'Owner', 'OnImport') {
            Set-HVNowWorld
            $global:HVNow[$when] = { $global:HVNow.Lose = 2 }
            Invoke-HVNowMove | Should -Be 'moved'
            "$(@(Get-HVLineMatch $line).Count) $($global:HVNow.Slept)" | Should -Be '1 2'
            ($global:HVNow.Did -join ', ') | Should -Be 'taken in, off the source'
        }
        Set-HVNowWorld
        Mock Get-MoveFileTime {
            if ($global:HVNow.LoseTime -gt 0) { $global:HVNow.LoseTime--; throw 'The network path was not found.' }
            [System.IO.File]::GetLastWriteTimeUtc($Path)
        }
        $global:HVNow.OnImport = { $global:HVNow.LoseTime = 1 }
        Invoke-HVNowMove | Should -Be 'moved'
        "$(@(Get-HVLineMatch $line).Count) $($global:HVNow.Slept) $($global:HVNow.Read)" | Should -Be '1 1 0'
    }

    # Given a copy whose disk shows another time at its source; When it shows another one again after each read of it; Then it is read three times
    # more, the copy is not taken in, and the error says that something there does not leave the disk alone; So that a backup program that
    # touches a disk every hour does not hold a VM off for days; As measured by the reads, the error and what the run did.
    It 'S-COPYNOW-11: a disk that is touched again and again at its source ends the move after three reads' {
        Set-HVNowWorld
        $global:HVNow.Owner = { Set-HVNowTime -Number 0 }
        $global:HVNow.OnRead = { Set-HVNowTime -Number 0 -Minutes (10 * $global:HVNow.Read) }
        $why = 'something touches APP-VM-01.vhdx on AZL-N1 again and again: its time was another one after each of 3 more reads, so nobody can say that ' +
            'the copy is still the same.'
        Invoke-HVNowMove -Keep $false | Should -Be "$why$($script:Undone)"
        "$($global:HVNow.Read) $($global:HVNow.Did.Count) $(Get-HVNowCopies)" | Should -Be '3 0 0'
    }
}

Describe 'The end of a VM at its source, when an answer is lost' {
    # Given a copy that was taken in, and the order to take the VM off AZL-N1, whose answer is an error; When AZL-N1 is silent from then on, with the VM
    # gone there and with the VM still there; when it answers again after three waits; and when the VM is still seen once and gone then; Then
    # the first two say that nobody knows whether it is gone and what holds in each case, and never that it is still there; and with an answer
    # the move goes on when the VM is gone, and says that both are off when it is there; So that nobody hunts for a VM that is gone, or
    # starts the older one; As measured by the errors, the waits and what the run did.
    It 'S-COPYNOW-12: when the order to take the VM off its source may have been carried out, the words say so' {
        foreach ($how in 'and is silent', 'and keeps silent') {
            Set-HVNowWorld
            $global:HVNow.Refuses = $how
            $words = 'APP-VM-01 is registered on this server. The order to take it off AZL-N1 ended with an error (The operation failed), and whether it is ' +
                'gone there could not be read (The RPC server is unavailable). Look there before one of them is started. If it is gone, the one on this ' +
                'server is the VM and can be started. If it is there and ran since its copy began, that one is the VM, and the copy is taken away: ' +
                "$($global:HVNowAway). If it is there and did not run, remove it there."
            Invoke-HVNowMove | Should -Be $words
            $global:HVNow.Slept | Should -Be 19
        }
        $stays = "$($script:Both), off on both: it could not be taken off there (The operation failed). The copy is the same. Remove it on AZL-N1."
        foreach ($case in @(@('and is silent', 3, 'moved'), @('and keeps silent', 3, $stays), @('and goes late', 0, 'moved'))) {
            Set-HVNowWorld
            $global:HVNow.Refuses = $case[0]
            $global:HVNow.Wakes = 3
            Invoke-HVNowMove | Should -Be $case[2]
            $global:HVNow.Slept | Should -Be $case[1]
            ($global:HVNow.Did -join ', ') | Should -Be 'taken in, off the source'
        }
    }

    # Given a VM that Hyper-V starts by itself with its server ('always start'); When it stays registered on both sides: it was started at its
    # source meanwhile, it could not be taken off there, or the answer of the import was lost; Then the words that say how the one too many is
    # taken away also say that it starts by itself with the next start of that server; and the same VM with another start action gets no
    # such words; So that nobody leaves it there until the next restart starts two of them; As measured by the errors.
    It 'S-COPYNOW-13: a VM that starts by itself and stays on both sides is to be taken away soon, and the words say why' {
        $soon = ' Do that soon: Hyper-V starts it there by itself with the next start of {0}.'
        foreach ($action in 'Start', 'StartIfRunning') {
            $here = ''; $there = ''
            if ($action -eq 'Start') { $here = $soon -f 'this server'; $there = $soon -f 'AZL-N1' }
            Set-HVNowWorld
            $global:HVNow.OnImport = { $global:HVNow.Vm.State = 'Running' }
            $end = Invoke-HVNowMove -StartAction $action
            $end.Substring($end.IndexOf('Never start the one')) | Should -Be "Never start the one on this server, and take it away: $($global:HVNowAway).$here"
            Set-HVNowWorld
            $global:HVNow.Refuses = 'and stays'
            $end = Invoke-HVNowMove -StartAction $action
            $end.Substring($end.IndexOf('The copy is the same')) | Should -Be "The copy is the same. Remove it on AZL-N1.$there"
            Set-HVNowWorld
            $global:HVNow.OnImport = { throw 'The RPC server is unavailable.' }
            $end = Invoke-HVNowMove -StartAction $action
            $end.Substring($end.IndexOf('Never start it there')) | Should -Be "Never start it there. Before the next try: $($global:HVNowAway).$here"
        }
    }
}
