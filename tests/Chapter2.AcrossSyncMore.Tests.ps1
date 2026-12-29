# Step 16 of chapter 2 for real, option B, part 3 (S-SYNC-20 to S-SYNC-29): what an independent reader of the first version found. Many VMs on one new node,
# very large ones, busy ones, and people who work on the old cluster meanwhile. The stand-ins: Helpers/Extra.AcrossSync.ps1 and Extra.AcrossSyncMocks.ps1.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    function script:Invoke-SyncRun {
        param([string[]]$Answers = @())
        return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.4', '16.5' -Answers (@('n', 'y') + $Answers))
    }
    function script:Get-SyncText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-SyncResult { param($Run) return "$(@($Run.Rows | Where-Object { "$($_.Id)" -eq '16.5' })[0].Result)" }
    function script:Get-SyncCount { param([string]$Call) return @($global:HVAcross.Calls | Where-Object { $_ -eq $Call }).Count }
    function script:Assert-SyncWhole {
        $row = Get-HVSyncRow -Id $script:One -Cluster 'AZL-NEW'
        $row.state | Should -Be 'Running' -Because (Get-SyncText)
        Get-HVSyncBlocks -Fqdn 'azn-01.corp.example' -Path "$($row.files[0].Path)" | Should -BeExactly $global:HVSync.AtStop[$script:One]
    }
}
AfterAll {
    Remove-Variable -Name HVAcross, HVSync, HVSyncReal -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16, option B: many VMs, large ones and busy ones' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVAcross
        Install-HVSyncMocks
    }

    # Given the new node had memory for the VM when it was checked, and has none left when it is to be cut over, for other VMs run there by now; When the
    # cut-over is answered with y, and once more with r after some memory was freed; Then the VM is not shut down the first time, its copy stays, and the
    # second time it moves; So that no VM ends off on a new node that is full; As measured by the calls and the blocks.
    It 'S-SYNC-20: a VM that does not fit into the memory of the new node any more is not shut down' {
        $global:HVSync.Memory = @(64, 64, 3, 64)
        $run = Invoke-SyncRun -Answers 'y', 'y', 'r', ''
        $said = 'AZN-01 has only 3 GB of memory free now, and APP-VM-01 needs 6 GB to run there: free some, then try again\. Nothing was moved'
        Get-SyncText | Should -Match $said
        Get-SyncResult $run | Should -Be 'OK' -Because (Get-SyncText)
        Get-SyncCount 'copy the disk of APP-VM-01 while Running' | Should -Be 1
        Assert-SyncWhole
    }

    # Given other VMs write so much that the old volume runs out of room while a VM is copied; When the next file is begun; Then the copy ends at once and
    # is not tried again, the checkpoints and the copy are gone, and the VM runs; So that no other VM on that volume stops for want of room; As measured by
    # the calls and the text.
    It 'S-SYNC-21: the copy ends before the old volume is full' {
        Mock Get-AcrossPointStop { $global:HVSync.Wrote['APP-VM-01'] = [double]600GB; return '' }
        $run = Invoke-SyncRun -Answers 'y', 'y'
        Get-SyncResult $run | Should -Be 'FAIL'
        $said = 'has only 500 GB free, and the copied VMs have 600 GB of changes there: the copy ends here, before the VMs on that volume stop'
        Get-SyncText | Should -Match $said
        Get-SyncText | Should -Not -Match 'It is begun again in'
        Get-SyncCount 'stop APP-VM-01' | Should -Be 0
        @($global:HVSync.Points[$script:One]).Count | Should -Be 0
        (Get-HVSyncRow -Id $script:One).state | Should -Be 'Running'
    }

    # Given a file of 4 TB is read for a day; When its progress bar is renewed; Then what the run wants to look at is looked at once a minute, and an error
    # there ends the read; So that the room is watched during one long file too, and not only between two; As measured by how often it was looked at.
    It 'S-SYNC-22: a long read is interrupted when the look at the volume says so' {
        $script:Looks = 0
        $script:MoveReadLook = { $script:Looks++; if ($script:Looks -ge 3) { throw 'no room' } }
        $watch = [pscustomobject]@{ Elapsed = [TimeSpan]::FromSeconds(10) }
        $bar = @{ What = 'x'; Every = 1; Watch = $watch; Shown = [double]0; Look = 60 }
        $stream = [pscustomobject]@{ Length = [int64]4TB }
        foreach ($second in 10, 61, 62, 119, 121) { $watch.Elapsed = [TimeSpan]::FromSeconds($second); Write-MoveReadBar -Bar $bar -Stream $stream -Done 1GB }
        $script:Looks | Should -Be 2
        $watch.Elapsed = [TimeSpan]::FromSeconds(200)
        { Write-MoveReadBar -Bar $bar -Stream $stream -Done 1GB } | Should -Throw 'no room'
        # a look that took a quarter of an hour (it waited for a merge) does not keep the next one away for hours
        $script:MoveReadLook = { $watch.Elapsed = [TimeSpan]::FromSeconds(1300) }
        $watch.Elapsed = [TimeSpan]::FromSeconds(400)
        Write-MoveReadBar -Bar $bar -Stream $stream -Done 1GB
        $bar.Look | Should -Be 1900
        $script:MoveReadLook = $null
    }

    # Given a database that wrote 110 GB while it was copied, and little in its last round; When its cut-over is asked; Then the question names the time
    # that all of it needs on both sides; and when that has grown a lot by the time of the answer, it is asked again: with n the VM runs on with its copy,
    # and after r and y it is cut over; So that nobody turns a database off for an hour with a yes to some minutes; As measured by the questions and the
    # calls.
    It 'S-SYNC-23: the question names how long the VM is off, and it is asked again when that has grown' {
        $global:HVSync.Wrote['APP-VM-01'] = [double]1GB
        Mock Get-AcrossPointStop { $global:HVSync.Wrote['APP-VM-01'] = [double]110GB; return '' } -ParameterFilter { $Ctx.Sync.Shown -gt 0 }
        $run = Invoke-SyncRun -Answers 'y', 'y', 'n', 'r', 'y', 'y', ''
        $said = $global:HVConsole -join ' '
        $said | Should -Match 'Cut APP-VM-01 over to AZN-01 of AZL-NEW now\? It goes off for about 2 min\.'
        $said | Should -Match 'APP-VM-01 would be off for about 77 min\. Cut it over all the same\?'
        Get-SyncText | Should -Match 'APP-VM-01 is not cut over now, by your answer\. It runs on, and its copy stays'
        Get-SyncResult $run | Should -Be 'OK' -Because (Get-SyncText)
        Get-SyncCount 'copy the disk of APP-VM-01 while Running' | Should -Be 1
        Assert-SyncWhole
    }

    # Given somebody sees the VM off on the old node and starts it there while Hyper-V works on its old disks; When the next look is made; Then the cut-over
    # ends, the copy is taken away, and the VM runs on where it was started; So that nothing that it writes from then on is lost, and it never runs twice;
    # As measured by the place of the VM and the calls.
    It 'S-SYNC-24: a VM that somebody starts at its old place during its cut-over stays there' {
        $global:HVSync.Slow = 3
        $global:HVSync.Starts = $true
        $run = Invoke-SyncRun -Answers 'y', 'y', 'y'
        Get-SyncResult $run | Should -Be 'FAIL'
        Get-SyncText | Should -Match 'APP-VM-01 was started on AZL-N1 during its cut-over'
        Get-HVSyncRow -Id $script:One -Cluster 'AZL-NEW' | Should -BeNullOrEmpty
        (Get-HVSyncRow -Id $script:One).state | Should -Be 'Running'
        Get-SyncCount 'register APP-VM-01 on AZN-01' | Should -Be 0
    }

    # Given Hyper-V does not come to an end with the old disks; When the time for it is over; Then the VM is started again where it was, and nothing was
    # moved; So that a VM is off for minutes and not for hours when the storage of the old cluster is sick; As measured by the text, the calls, and the time
    # that 100 GB of changes are given.
    It 'S-SYNC-25: a merge that does not end is given up, and the VM is started again' {
        Mock Get-AcrossMergeMinutes { 0 }
        $global:HVSync.Slow = 1000000
        $run = Invoke-SyncRun -Answers 'y', 'y', 'y'
        Get-SyncResult $run | Should -Be 'FAIL'
        Get-SyncText | Should -Match 'Hyper-V has not put the changes into the old disks of APP-VM-01 after 0 minutes\. Nothing was moved'
        Get-SyncCount 'start APP-VM-01 again on AZL-N1' | Should -Be 1
    }

    # Given changes of 100 GB on two disks; When the time for them is reckoned; Then it is a quarter of an hour and what 50 MB a second need, and the disks
    # themselves count nothing; So that a large merge is not given up while it still runs well; As measured by the minutes.
    It 'S-SYNC-26: the time for the old disks grows with the changes' {
        $disk = { param([int64]$Changes) @{ Base = 'x'; Pieces = @(@{ Bytes = [int64]4TB }, @{ Bytes = $Changes }) } }
        Get-AcrossMergeMinutes -Ctx @{ Sync = @{ Disks = @((& $disk 60GB), (& $disk 40GB)) } } | Should -Be 50
        Get-AcrossMergeMinutes -Ctx @{ Sync = @{ Disks = @((& $disk 1MB)) } } | Should -Be 16
    }

    # Given the changes cannot be copied at the cut-over, and the person stops there with Enter; When the wizard goes on; Then it asks whether the copy is
    # thrown away, and with Enter again the cut-over is offered once more and works; So that a short fault never throws the copy of a night away without a
    # yes; As measured by the questions and the calls (the disk was copied once).
    It 'S-SYNC-27: a cut-over that failed before the shut-down never throws the copy away unasked' {
        Mock Test-MoveCopyHard {
            if ($global:HVSync.Case) { return $false }
            $global:HVSync.Case = 'done'
            $global:HVSync.Fails = 'changes of APP-VM-01 while Running'
            $global:HVSync.FailsLeft = 10
            return $false
        } -ParameterFilter { @($global:HVSync.Points["$($Plan.Row.id)"] | Where-Object { $_ }).Count -gt 0 }
        $run = Invoke-SyncRun -Answers 'y', 'y', '', '', 'y', ''
        ($global:HVConsole -join ' ') | Should -Match 'Leave APP-VM-01 on AZL-OLD, and take its copy on AZN-01 away\?'
        Get-SyncResult $run | Should -Be 'OK' -Because (Get-SyncText)
        Get-SyncCount 'copy the disk of APP-VM-01 while Running' | Should -Be 1
        Assert-SyncWhole
    }

    # Given the VM is registered on the new node, and then its start there fails; When the task ends; Then it is not offered to be tried again, and the line
    # of the VM says the true reason; So that nobody reads that the copy was taken away while it is the VM; As measured by the console and the text.
    It 'S-SYNC-28: once the VM is registered on the new node the cut-over is not tried again' {
        Mock Start-MoveCopyVM { throw 'Not enough memory in the system to start the virtual machine' }
        $run = Invoke-SyncRun -Answers 'y', 'y', 'r'
        Get-SyncResult $run | Should -Be 'FAIL'
        ($global:HVConsole -join ' ') | Should -Not -Match 'Task V\.3 Cut over can be tried again here'
        Get-SyncText | Should -Match 'Not enough memory in the system to start the virtual machine'
        Get-SyncText | Should -Not -Match 'its copy is not there any more'
    }

    # Given a cluster that does not answer for a moment while a file of hours is copied, and later has no room left; When the volumes are looked at; Then
    # the first is only said, the copy goes on, and the second ends it; So that a short fault of the network never throws hours of copying away; As measured
    # by what the copy does.
    It 'S-SYNC-29: a look at the old volumes that fails ends no copy, and one that finds no room does' {
        $ctx = @{ Id = 'x'; Name = 'X'; Sync = @{ Full = '' }; Scan = @{ RoomUnread = $false } }
        $script:AcrossLook = @{ Calls = 0; Ctx = $ctx; File = @{ Made = $false; To = 'x' } }
        Mock Get-AcrossGiveUp {
            $script:AcrossLook.Calls++
            if ($script:AcrossLook.Calls -eq 2) { throw 'The RPC server is unavailable.' }
            if ($script:AcrossLook.Calls -ge 4) { return @{ Ctx = $script:AcrossLook.Ctx; Why = 'no room' } }
        }
        Mock Get-MoveFileLength { [int64]1 }
        Mock Get-AcrossNewStop { '' }
        Mock Copy-MoveFiles { & $script:MoveReadLook; return @{ Bytes = 5 } }
        $at = @{ Ctx = $script:AcrossLook.Ctx; File = $script:AcrossLook.File; Look = $true }
        (Invoke-AcrossSyncTry @at).Bytes | Should -Be 5
        Get-SyncText | Should -Match 'could not be read just now \(The RPC server is unavailable\)\. It is read again\.'
        { Invoke-AcrossSyncTry @at } | Should -Throw 'no room: the copy ends here*'
        $script:MoveReadLook | Should -BeNullOrEmpty
    }
}
