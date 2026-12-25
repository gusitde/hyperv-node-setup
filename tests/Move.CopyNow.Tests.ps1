# The move by copy: what is read again at the moments on which the data of a VM hang (HyperVNode/Move/CopyNow.ps1). A VM is off for hours
# while it is copied, and its owner can start it at its old place meanwhile: it runs there when the copy is ready (S-COPYNOW-1), or it ran
# and wrote to a disk (S-COPYNOW-2); its files only look written, or its source does not say (S-COPYNOW-3); it is started right before it
# is taken off its source (S-COPYNOW-4). The window says so before the first file (S-COPYNOW-5), and a VM that is not the one any more
# that the question was about is not shut down (S-COPYNOW-6). It got a checkpoint at its old place, or another disk (S-COPYNOW-7), or its
# source is silent at the moment that counts (S-COPYNOW-8). The files are real files in the temp folder of the test
# (Helpers/Extra.MoveKeep.ps1): AZL-N1 is the source, this server the destination. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Cfg = @{ SettleSeconds = 0; PollSeconds = 1; GuestStopMinutes = 1; CopyVerify = 'hash' }
    # The VM at its source is an object whose state a test changes. At the destination there is one once the copy was taken in. Owner: what the
    # owner of the VM does while the copy of its last disk is read back; nothing holds its files at that moment. OnImport: right after the
    # copy was taken in. Fails: what the source says instead of an answer. Did: what the run did, in its order. Disks: the files that the VM
    # stands on at its source. Slept: how often the run waited; after as many waits as Wakes says the source answers again.
    function script:Set-NowWorld {
        param([string]$State = 'Off')
        Initialize-HVKeep
        $vm = [pscustomobject]@{ Name = 'APP-VM-01'; State = $State; Heartbeat = 'OkApplicationsHealthy' }
        $global:HVNow = @{ Vm = $vm; There = $null; Did = @(); Owner = { }; OnImport = { }; Fails = ''; Refuses = ''
            Disks = @($global:HVKeepDisks); Slept = 0; Wakes = 0 }
        Set-NowReads
        Mock Test-MoveCopyShutdown { $true }
        Mock Send-MoveCopyStop { $global:HVNow.Vm.State = 'Off'; $global:HVNow.Did += 'shut down' }
        Mock Import-MoveCopy {
            $global:HVNow.Did += 'taken in'
            $global:HVNow.There = [pscustomobject]@{ Name = 'APP-VM-01'; State = 'Off'; Heartbeat = '' }
            $null = & $global:HVNow.OnImport
        }
        Mock Start-VM { $global:HVNow.Did += 'started' }
        Mock Start-MoveCopyVM { $global:HVNow.Did += 'started here' }
        Mock Remove-VM {
            $global:HVNow.Did += 'off the source'
            if ($global:HVNow.Refuses -eq 'and runs') { $global:HVNow.Vm.State = 'Running' }
            elseif ($global:HVNow.Refuses -ne 'and stays') { $global:HVNow.Vm = $null }
            if ($global:HVNow.Refuses) { throw 'The operation failed.' }
        }
        $back = { $Completed -and "$Activity" -like 'Reading the copy of APP-VM-01-data.vhdx back*' }
        Mock Write-Progress { $null = & $global:HVNow.Owner } -ParameterFilter $back
    }
    # What the two servers answer when they are read, and the waits between two questions.
    function script:Set-NowReads {
        Mock Get-MoveDiskFiles { @($global:HVNow.Disks | ForEach-Object { @{ Path = $_; Parents = @() } }) }
        Mock Start-Sleep { $global:HVNow.Slept++; if ($global:HVNow.Slept -eq $global:HVNow.Wakes) { $global:HVNow.Fails = '' } }
        Mock Get-MoveVM {
            if ("$Fqdn" -ne $global:HVKeepNode) { return $global:HVNow.There }
            if ($global:HVNow.Fails) { throw $global:HVNow.Fails }
            return $global:HVNow.Vm
        }
        Mock Get-MovePlannedVM { }
    }
    # One move of APP-VM-01 from AZL-N1 to this server. Returns its error, or 'moved'; the list of its files stays in $script:List.
    function script:Invoke-NowMove {
        param([bool]$Keep = $true)
        $plan = New-HVKeepPlan -Keep $Keep
        $script:List = @(New-HVKeepList -Plan $plan)
        try { $null = Invoke-MoveCopySteps -Plan $plan -Cfg $script:Cfg -List $script:List -Run @{ Stage = '' } } catch { return "$_" }
        return 'moved'
    }
    function script:Get-NowDisk { param([int]$Number = 1) return (Get-HVKeepOpen -Path $global:HVKeepDisks[$Number] -Fqdn $global:HVKeepNode) }
    function script:Get-NowCopies { return @($script:List | Where-Object { [System.IO.File]::Exists($_.To) }).Count }
    $script:Away = "Get-VM -Id '$($global:HVKeepId)' | Remove-VM -Force; then delete the folder V:\Hyper-V\APP-VM-01"
}
AfterAll {
    Remove-Variable -Name HVNow, HVNowDisk -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'A VM that somebody uses at its source while it is copied' {
    # Given a VM that is copied from AZL-N1 to this server, one that was off and one that ran before; When its owner starts it on AZL-N1 while
    # the copy of its last disk is read back; Then the copy is not taken in, the VM stays on AZL-N1 as its owner left it, the copies are
    # removed, and the error says that it was started there and that the copy does not hold what it writes; So that the VM with the newest
    # data stays the only one; As measured by what the run did, the error and the files at the destination.
    It 'S-COPYNOW-1: a VM that runs at its source again when its copy is ready is not taken in, and stays where it runs' {
        foreach ($case in @(@('Off', '', 'Nothing was moved: the copies were removed.'),
                @('Running', 'shut down', 'Nothing was moved: the copies were removed, and APP-VM-01 runs where it was.'))) {
            Set-NowWorld -State $case[0]
            $global:HVNow.Owner = { $global:HVNow.Vm.State = 'Running' }
            $why = 'APP-VM-01 was started on AZL-N1 while it was copied (it is Running now): what it writes there is not in the copy.'
            Invoke-NowMove | Should -Be "$why $($case[2])"
            ($global:HVNow.Did -join ', ') | Should -Be $case[1]
            $global:HVNow.Vm.State | Should -Be 'Running'
            Get-NowCopies | Should -Be 0
        }
    }

    # Given the same move, with a yes to the removal of the old files; When the VM runs on AZL-N1 while the copy of its last disk is read
    # back, writes to a disk that was read before, and is off again, with a disk of the same size and with a larger one; Then the copy is
    # not taken in, the error names the disk, and the disk on AZL-N1 holds what was written; So that no older copy becomes the VM, and
    # no newer disk is deleted; As measured by the error, what the run did and the bytes of the disk.
    It 'S-COPYNOW-2: a VM that ran at its source and wrote to a disk is not taken in, and its newer disk stays' {
        foreach ($size in 2048, 4096) {
            Set-NowWorld
            $global:HVNowDisk = @((Get-NowDisk -Number 0), [byte[]](@(77) * $size))
            $global:HVNow.Owner = { [System.IO.File]::WriteAllBytes($global:HVNowDisk[0], $global:HVNowDisk[1]) }
            $why = "APP-VM-01 ran on AZL-N1 while it was copied: its disk $($global:HVKeepDisks[0]) was written there after it was read, and that is not " +
                'in the copy. Nothing was moved: the copies were removed.'
            Invoke-NowMove -Keep $false | Should -Be $why
            $global:HVNow.Did.Count | Should -Be 0
            [System.IO.File]::ReadAllBytes((Get-NowDisk -Number 0)) | Should -Be $global:HVNowDisk[1]
            Get-NowCopies | Should -Be 0
        }
    }

    # Given the same move; When nothing changes at the source; when a disk there shows another time and holds the same bytes; when the VM is not
    # on AZL-N1 any more at the end of its copy; and when AZL-N1 does not answer then; Then no disk is read once more in the first case; in
    # the second one that disk is read again, a line says so, and the move goes on; and the two others are not taken in; So that a large disk
    # is not read a second time for nothing, a time alone stops no move, and an answer that is missing proves nothing; As measured by the
    # line, the errors and what the run did.
    It 'S-COPYNOW-3: another time alone is read again and goes on; a source without the VM or without an answer stops the move' {
        $line = '^INFO The time of APP-VM-01\.vhdx is another one at the source than after its copy: it is read again and compared\.$'
        Set-NowWorld
        Invoke-NowMove | Should -Be 'moved'
        @(Get-HVLineMatch 'it is read again and compared').Count | Should -Be 0 -Because 'a second read of a large disk takes hours'
        Set-NowWorld
        $global:HVNowDisk = @((Get-NowDisk -Number 0))
        $global:HVNow.Owner = { [System.IO.File]::SetLastWriteTimeUtc($global:HVNowDisk[0], [DateTime]::UtcNow.AddMinutes(5)) }
        Invoke-NowMove | Should -Be 'moved'
        @(Get-HVLineMatch $line).Count | Should -BeGreaterThan 0
        ($global:HVNow.Did -join ', ') | Should -Be 'taken in, off the source'

        Set-NowWorld
        $global:HVNow.Owner = { $global:HVNow.Vm = $null }
        Invoke-NowMove | Should -Be 'APP-VM-01 is not on AZL-N1 any more. Nothing was moved: the copies were removed.'
        Set-NowWorld
        $global:HVNow.Owner = { $global:HVNow.Fails = 'The RPC server is unavailable.' }
        Invoke-NowMove | Should -Be 'The RPC server is unavailable. Nothing was moved: the copies were removed.'
        "$($global:HVNow.Did.Count) $(Get-NowCopies)" | Should -Be '0 0'
    }

    # Given a copy that was taken in; When the VM is started on AZL-N1 right then, or in the moment in which it shall be taken off AZL-N1 and
    # Hyper-V refuses that; when Hyper-V refuses it for another reason; when AZL-N1 cannot be read any more; and when the VM is gone from
    # AZL-N1 already, or its removal reports an error and was done; Then the error of the first two says that the one on AZL-N1 is the VM, and
    # how the other one is taken away; the third says that both are off and alike; the fourth says what to look at first; and the last two
    # end well; So that nobody removes the VM with the newer data because a sentence called it off; As measured by the errors and what the
    # run did.
    It 'S-COPYNOW-4: after the copy was taken in, the error says which of the two is the VM, from a read and not from a guess' {
        $both = 'APP-VM-01 is registered on this server, and it is still on AZL-N1'
        Set-NowWorld
        $global:HVNow.OnImport = { $global:HVNow.Vm.State = 'Running' }
        $newer = "$both. APP-VM-01 was started on AZL-N1 while it was copied (it is Running now): what it writes there is not in the copy. The one on " +
            "AZL-N1 is the VM, with the newer data. Never start the one on this server, and take it away: $($script:Away)."
        Invoke-NowMove | Should -Be $newer
        ($global:HVNow.Did -join ', ') | Should -Be 'taken in'
        Set-NowWorld
        $global:HVNow.Refuses = 'and runs'
        Invoke-NowMove | Should -Be $newer
        ($global:HVNow.Did -join ', ') | Should -Be 'taken in, off the source'
        Set-NowWorld
        $global:HVNow.Refuses = 'and stays'
        Invoke-NowMove | Should -Be "$both, off on both: it could not be taken off there (The operation failed). The copy is the same. Remove it on AZL-N1."
        Set-NowWorld
        $global:HVNow.OnImport = { $global:HVNow.Fails = 'The RPC server is unavailable.' }
        Invoke-NowMove | Should -Be ("$both, which could not be read any more (The RPC server is unavailable). Look at it there before one of them is " +
            "started. If it ran there since its copy began, it is the VM, and the copy is taken away: $($script:Away). If it did not, remove it on AZL-N1.")
        ($global:HVNow.Did -join ', ') | Should -Be 'taken in'
        Set-NowWorld
        $global:HVNow.OnImport = { $global:HVNow.Vm = $null }
        Invoke-NowMove | Should -Be 'moved'
        Set-NowWorld
        $global:HVNow.Refuses = 'and is gone'
        Invoke-NowMove | Should -Be 'moved'
        ($global:HVNow.Did -join ', ') | Should -Be 'taken in, off the source'
    }

    # Given a move by copy whose VM is off; When its copy begins; Then two lines say, before the first file is copied, that nobody may start the
    # VM at its source meanwhile, or make a checkpoint of it, and what would come of it, and that a click into the window holds the copy, with
    # the key that lets it go on; So that the people of the night know both; As measured by the lines and their order.
    It 'S-COPYNOW-5: before the first file, the window says that nobody may start the VM there, and not to click into the window' {
        Set-NowWorld
        Invoke-NowMove | Should -Be 'moved'
        $lines = @($global:HVLines)
        $first = @(0..($lines.Count - 1) | Where-Object { $lines[$_] -like 'INFO Copying the disk *' })[0]
        $lines[($first - 3)..($first - 1)] | Should -Be @(
            'INFO The copy of APP-VM-01 to this server starts now. Leave this window open until it has ended.',
            'INFO Nobody may start APP-VM-01 on AZL-N1 or make a checkpoint of it there meanwhile: the move would end with nothing moved.',
            'INFO Do not click into this window: Windows holds the copy while text is marked in it. Esc lets it go on.')
    }

    # Given the question of a move, which was about a VM in one state with its disks; When the answer comes, and the VM was started or shut down
    # since, a checkpoint was made, or a disk was added or taken off, or it is gone; Then the move ends before the shut-down and says what is
    # another one now; and an unchanged VM goes on; So that no VM is shut down without a yes to it, or for a copy that Hyper-V would not
    # take; As measured by the errors and no shut-down.
    It 'S-COPYNOW-6: a VM that is not the one any more that the question was about is not shut down' {
        Set-NowWorld
        Mock Get-MoveCopyList { @('a list') }
        Mock Assert-MoveFolderNow { }
        $ctx = @{ Id = $global:HVKeepId; Name = 'APP-VM-01'; Plan = (New-HVKeepPlan); Run = @{ Live = 'yes' } }
        $end = '. Nothing was moved: choose the move again.'
        $snap = 'C:\ClusterStorage\Volume1\APP-VM-01\Virtual Hard Disks\APP-VM-01_0F1E.avhdx'
        $disks = 'the disks of APP-VM-01 are not the files any more that its move was asked about (a checkpoint was made or deleted, or a disk was added or ' +
            'taken off): they are'
        foreach ($case in @(@('Off', { $global:HVNow.Vm.State = 'Running' }, 'APP-VM-01 was Off when its move was asked about, and is Running now'),
                @('Running', { $global:HVNow.Vm.State = 'Off' }, 'APP-VM-01 was Running when its move was asked about, and is Off now'),
                @('Running', { $global:HVNow.Disks = @($snap, $global:HVKeepDisks[1]) }, "$disks $snap; $($global:HVKeepDisks[1]) now"),
                @('Off', { $global:HVNow.Disks = @($global:HVKeepDisks[0]) }, "$disks $($global:HVKeepDisks[0]) now"))) {
            $global:HVNow.Vm = [pscustomobject]@{ Name = 'APP-VM-01'; State = $case[0]; Heartbeat = '' }
            $global:HVNow.Disks = @($global:HVKeepDisks)
            Get-MoveLiveNow -Ctx $ctx | Should -Be ''
            Get-MoveCopyReady -Plan $ctx.Plan -Cfg $script:Cfg | Should -Be 'a list' -Because 'nothing has changed yet'
            . $case[1]
            $said = ''
            try { $null = Get-MoveCopyReady -Plan $ctx.Plan -Cfg $script:Cfg } catch { $said = "$_" }
            $said | Should -Be "$($case[2])$end"
        }
        Get-MoveCopyChanged -Plan $ctx.Plan -Vm $null | Should -Be 'APP-VM-01 is not on AZL-N1 any more'
        $global:HVNow.Did.Count | Should -Be 0
    }

    # Given a VM that is copied from AZL-N1 to this server, with a yes to the removal of the old files; When a checkpoint of it is made on AZL-N1
    # while the copy of its last disk is read back, so that it writes to a new file from then on and the copied one is only its parent; when a
    # disk is added to it there, or taken off; and when the checkpoint is made right after the copy was taken in; Then the first three are not
    # taken in, the last one is not taken off AZL-N1 and the error says that the one there is the VM, and no file on AZL-N1 is deleted; So
    # that the newest data keeps its VM and the file under it; As measured by the errors, what the run did and the files on AZL-N1.
    It 'S-COPYNOW-7: a VM that got a checkpoint or another disk at its source is not taken in, and no file there is deleted' {
        Set-NowWorld
        $snap = 'C:\ClusterStorage\Volume1\APP-VM-01\Virtual Hard Disks\APP-VM-01-data_0F1E.avhdx'
        $why = 'APP-VM-01 got a checkpoint on AZL-N1 while it was copied, or its disks were changed: what was written there since is not in the copy. ' +
            'Its disks there now: {0}. '
        $none = $why + 'Nothing was moved: the copies were removed.'
        $twice = "APP-VM-01 is registered on this server, and it is still on AZL-N1. $why" + 'The one on AZL-N1 is the VM, with the newer data. ' +
            "Never start the one on this server, and take it away: $($script:Away)."
        foreach ($case in @('Owner', @($global:HVKeepDisks[0], $snap), $none, ''), @('Owner', @($global:HVKeepDisks + $snap), $none, ''),
            @('Owner', @($global:HVKeepDisks[1]), $none, ''), @('OnImport', @($global:HVKeepDisks[0], $snap), $twice, 'taken in')) {
            Set-NowWorld
            $global:HVNowDisk = @($case[1])
            $global:HVNow[$case[0]] = { $global:HVNow.Disks = $global:HVNowDisk }
            $names = @($case[1] | ForEach-Object { $_.Split('\')[-1] }) -join '; '
            Invoke-NowMove -Keep $false | Should -Be ($case[2] -f $names)
            ($global:HVNow.Did -join ', ') | Should -Be $case[3]
            foreach ($number in 0, 1) { [System.IO.File]::Exists((Get-NowDisk -Number $number)) | Should -BeTrue }
        }
    }

    # Given a copy that is ready; When AZL-N1 does not answer then and answers again after three waits; when that happens right after the copy was
    # taken in; and when it stays silent; Then one line says that the copy is kept and that the server is asked again, and the first two
    # moves go on to their end; and the third one ends after five minutes at most with nothing moved; So that one lost answer does not cost
    # the hours of a copy, and nothing waits for ever; As measured by the line, the waits and what the run did.
    It 'S-COPYNOW-8: a source that is silent for a moment is asked again, and the copy is kept' {
        $line = '^WARN AZL-N1 does not answer: The RPC server is unavailable\. The copy is kept, and the server is asked again for some minutes\.$'
        foreach ($when in 'Owner', 'OnImport') {
            Set-NowWorld
            $global:HVNow.Wakes = 3
            $global:HVNow[$when] = { $global:HVNow.Fails = 'The RPC server is unavailable.' }
            Invoke-NowMove | Should -Be 'moved'
            @(Get-HVLineMatch $line).Count | Should -Be 1
            $global:HVNow.Slept | Should -Be 3
            ($global:HVNow.Did -join ', ') | Should -Be 'taken in, off the source'
        }
        Set-NowWorld
        $global:HVNow.Owner = { $global:HVNow.Fails = 'The RPC server is unavailable.' }
        Invoke-NowMove | Should -Be 'The RPC server is unavailable. Nothing was moved: the copies were removed.'
        $global:HVNow.Slept | Should -Be 19
        Should -Invoke Start-Sleep -Times 25 -Exactly -ParameterFilter { $Seconds -eq 15 }
        $global:HVNow.Did.Count | Should -Be 0
    }
}
