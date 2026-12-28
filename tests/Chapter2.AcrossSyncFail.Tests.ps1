# Step 16 of chapter 2 for real, option B, part 2 (S-SYNC-8 to S-SYNC-16): what goes wrong while a VM is copied, and at its cut-over. In every case the
# VM runs at the end where it was, with everything that it wrote, and nothing of the wizard is left behind. The stand-ins: Helpers/Extra.AcrossSync.ps1 and
# Extra.AcrossSyncMocks.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Disk = 'C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
    function script:Invoke-SyncRun {
        param([string[]]$Answers = @())
        return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.4', '16.5' -Answers (@('n', 'y') + $Answers))
    }
    function script:Get-SyncText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-SyncRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { "$($_.Id)" -eq $Id })[0] }
    function script:Get-SyncFiles {
        param([string]$Cluster)
        $root = Join-Path $global:HVSync.Root $Cluster
        if (-not (Test-Path -LiteralPath $root)) { return @() }
        return @([System.IO.Directory]::GetFiles($root, '*', 'AllDirectories') | ForEach-Object { $_.Substring($root.Length + 1) } | Sort-Object)
    }
    # The VM runs on the old cluster, its disk stands alone with the newest block that it wrote, and nothing of the wizard is on either side.
    function script:Assert-SyncBack {
        param([string]$Because)
        $row = Get-HVSyncRow -Id $script:One
        $row.state | Should -Be 'Running' -Because $Because
        Get-HVSyncRow -Id $script:One -Cluster 'AZL-NEW' | Should -BeNullOrEmpty -Because $Because
        @($row.files | ForEach-Object { "$($_.Path)" }) | Should -Be @($script:Disk) -Because $Because
        @(Get-SyncFiles 'AZL-OLD' | Where-Object { $_ -like '*.avhdx' }) | Should -BeNullOrEmpty -Because $Because
        Get-SyncFiles 'AZL-NEW' | Should -BeNullOrEmpty -Because $Because
        $blocks = Get-HVSyncBlocks -Fqdn 'azl-n1.corp.example' -Path $script:Disk
        $blocks | Should -Match "=$($global:HVSync.Turn)(?: |\z)" -Because $Because
    }
}
AfterAll {
    Remove-Variable -Name HVAcross, HVSync, HVSyncReal -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16, option B: what goes wrong leaves the VM as it was' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVAcross
        Install-HVSyncMocks
    }

    # Given two marked VMs, and the network to the new cluster is gone for good during the copy of the first; When its last try fails; Then the first runs
    # on as it was, with its role back after a yes, its half copy and the checkpoints are gone, and the second is not started; So that a failure of the copy
    # costs nothing; As measured by the VM, the files of both sides, the role and the lines.
    It 'S-SYNC-8: a copy that fails while the VM runs is taken away, and the VM never went off' {
        $two = @($global:HVAcross.Rows | Where-Object { $_.name -eq 'APP-VM-02' })[0]
        $two.state = 'Running'; $two.running = $true
        $global:HVAcross.Mark = @('APP-VM-01', 'APP-VM-02')
        $global:HVSync.Fails = 'changes of APP-VM-01 while Running'
        $run = Invoke-SyncRun -Answers 'y', 'y'
        (Get-SyncRow $run '16.5').Result | Should -Be 'FAIL'
        @($global:HVAcross.Calls | Where-Object { $_ -like 'stop*' }) | Should -BeNullOrEmpty
        Assert-SyncBack -Because (Get-SyncText)
        $global:HVAcross.Roles['AZL-OLD'][$script:One] | Should -BeExactly 'APP-VM-01'
        Get-SyncText | Should -Match 'APP-VM-02 \(now on AZL-N2\): not started: a VM before it in this run failed'
        Get-SyncText | Should -Match 'APP-VM-01 \(now on AZL-N1\): not moved: task V\.2b failed: The specified network name is no longer available'
    }

    # Given a VM that was copied; When a task of its cut-over fails after it went off: the copy of its last changes, the check of the copied files, the
    # merge there, or the registration; Then it is started again where it was, with everything that it wrote, its copy and the checkpoints are gone, and the
    # line says that nothing was moved; So that a failed cut-over costs minutes, and no data; As measured by the VM, the files and the text, for each case.
    It 'S-SYNC-9: a cut-over that fails after the shut-down starts the VM again where it was (<Case>)' -ForEach @(
        @{ Case = 'changes of APP-VM-01 while Off' }, @{ Case = 'chain' }, @{ Case = 'merge' }, @{ Case = 'register' },
        @{ Case = 'configuration of APP-VM-01 while Off' }) {
        $global:HVSync.Fails = $Case
        $global:HVSync.Astray = ($Case -eq 'chain')
        $run = Invoke-SyncRun -Answers 'y', 'y', '', 'y'
        (Get-SyncRow $run '16.5').Result | Should -Be 'FAIL'
        Assert-SyncBack -Because (Get-SyncText)
        $calls = @($global:HVAcross.Calls)
        $calls.IndexOf('start APP-VM-01 again on AZL-N1') | Should -BeGreaterThan $calls.IndexOf('stop APP-VM-01')
        Get-SyncText | Should -Match 'APP-VM-01 \(now on AZL-N1\): not moved: task V\.3 failed: .*Nothing was moved: the copies were removed'
    }

    # Given a VM that was copied, and a backup makes a checkpoint of it before it is cut over; When the cut-over is answered with y; Then the VM is not shut
    # down, the checkpoint of the backup stays, and so do those of the wizard, with the words how to delete them; So that nobody's checkpoint is deleted by
    # this step; As measured by the calls and the lines.
    It 'S-SYNC-10: a checkpoint that somebody else makes stops the cut-over before the VM goes off' {
        Mock Test-MoveCopyHard {
            $id = "$($Plan.Row.id)"
            if (@($global:HVSync.Points[$id] | Where-Object { $_.Name -eq 'Backup' }).Count -eq 0) { New-HVSyncPoint -Id $id -Name 'Backup' }
            return $false
        } -ParameterFilter { @($global:HVSync.Points["$($Plan.Row.id)"] | Where-Object { $_ }).Count -gt 0 }
        $null = Invoke-SyncRun -Answers 'y', 'y', '', 'y'
        @($global:HVAcross.Calls | Where-Object { $_ -like 'stop*' -or $_ -like 'checkpoints deleted*' }) | Should -BeNullOrEmpty
        @($global:HVSync.Points[$script:One] | ForEach-Object { $_.Name }) | Should -Contain 'Backup'
        Get-SyncText | Should -Match "APP-VM-01 has a checkpoint that is not the wizard's \('Backup'\): delete it first\. Nothing was moved"
        Get-SyncText | Should -Match "has a checkpoint that is not the wizard's \('Backup'\), and none is deleted\): delete them in Hyper-V Manager"
        (Get-HVSyncRow -Id $script:One).state | Should -Be 'Running'
    }

    # Given a VM whose checkpoints are turned off, and in another run an old volume with 10 GB free; When option B checks it; Then it is not moved, the reason
    # names what to set right, and nothing is changed; So that the old volume, on which other VMs run, is never filled by a copy; As measured by the calls
    # and the reason.
    It 'S-SYNC-11: without checkpoints, or without room for its changes, a VM is not begun' {
        $global:HVSync.Type = 'Disabled'
        $null = Invoke-SyncRun -Answers 'y'
        @($global:HVAcross.Calls) | Should -BeNullOrEmpty
        Get-SyncText | Should -Match 'Stops the move: its checkpoints are turned off.*Set-VM -CheckpointType Production'
        $global:HVSync.Type = 'Production'
        $global:HVAcross.Asked = 0
        Mock Get-ClusterVolumes {
            $free = 500
            if ("$Cluster" -eq 'AZL-OLD') { $free = 10 }
            $volume = @{ Name = 'v'; Disk = 'UserStorage_1'; Path = 'C:\ClusterStorage\UserStorage_1'; State = 'Online'; SizeGB = 1000; Infra = $false }
            $volume.FreeGB = $free
            @($volume)
        }
        $null = Invoke-SyncRun -Answers 'y'
        @($global:HVAcross.Calls) | Should -BeNullOrEmpty
        Get-SyncText | Should -Match 'its changes are written to its old volume, and C:\\ClusterStorage\\UserStorage_1 has only 10 GB free: 24 GB are needed'
    }

    # Given a run that was cut off left its checkpoints on APP-VM-01; When option B is chosen again; Then they are named and deleted after a yes, and stay
    # after a no; So that a VM does not stand on forgotten checkpoints until its volume is full; As measured by the calls and the files.
    It 'S-SYNC-12: the checkpoints of a run that was cut off are offered for deletion (<Answer>)' -ForEach @(
        @{ Answer = 'n'; Left = 2 }, @{ Answer = 'y'; Left = 0 }) {
        New-HVSyncPoint -Id $script:One -Name 'HyperV-Node copy 1'
        New-HVSyncPoint -Id $script:One -Name 'HyperV-Node copy 2'
        $global:HVAcross.Mark = @()
        $null = Invoke-SyncRun -Answers $Answer
        Get-SyncText | Should -Match 'APP-VM-01 still has 2 checkpoint\(s\) of the wizard on AZL-N1: a run of this task was cut off'
        @(Get-SyncFiles 'AZL-OLD' | Where-Object { $_ -like '*.avhdx' }).Count | Should -Be $Left -Because (Get-SyncText)
    }

    # Given the copied changes do not find the copied disk by themselves, and Hyper-V takes some looks to put the changes into the old disk; When the VM is
    # cut over; Then each file is told which one stands below it, the old disks are waited for, and the disk there holds everything; So that a chain never
    # leads to
    # a file of another folder; As measured by what was told, and the blocks.
    It 'S-SYNC-13: a copied chain is put right on the other node, and the old disks are waited for' {
        $global:HVSync.Astray = $true
        $global:HVSync.Slow = 6
        $run = Invoke-SyncRun -Answers 'y', 'y', ''
        (Get-SyncRow $run '16.5').Result | Should -Be 'OK' -Because (Get-SyncText)
        $global:HVSync.Slow | Should -Be 0
        $global:HVSync.Put.Count | Should -BeGreaterThan 1
        $row = Get-HVSyncRow -Id $script:One -Cluster 'AZL-NEW'
        Get-HVSyncBlocks -Fqdn 'azn-01.corp.example' -Path "$($row.files[0].Path)" | Should -BeExactly $global:HVSync.AtStop[$script:One]
    }

    # Given a VM that does not go off at its cut-over; When its shut-down is given up; Then it is not moved, nothing was registered, and its copy and the
    # checkpoints are gone; So that a VM that hangs in its shut-down is not left half moved; As measured by the calls and the files.
    It 'S-SYNC-14: a VM that does not go off is not cut over' {
        $global:HVSync.Fails = 'stop'
        $null = Invoke-SyncRun -Answers 'y', 'y', '', 'y'
        @($global:HVAcross.Calls | Where-Object { $_ -like 'register*' -or $_ -like 'merge*' }) | Should -BeNullOrEmpty
        Assert-SyncBack -Because (Get-SyncText)
        Get-SyncText | Should -Match 'APP-VM-01 is not off after 60 minutes'
    }

    # Given a file that was copied is written again on the old node before the cut-over (a merge of somebody, say), or has only another time; When the VM is
    # to be cut over; Then with another content it is not shut down, and with the same content it is read again, compared, and cut over; So that the copy
    # is the VM, byte for byte; As measured by the calls and the lines.
    It 'S-SYNC-15: a copied file that changed at its old place stops the cut-over, one that is the same does not (<Case>)' -ForEach @(
        @{ Case = 'other'; Went = 0 }, @{ Case = 'same'; Went = 1 }) {
        $global:HVSync.Case = $Case
        Mock Test-MoveCopyHard {
            $open = Get-HVSyncOpen -Fqdn "$($Plan.From)" -Path "$($Plan.Row.path)\Virtual Hard Disks\APP-VM-01.vhdx"
            $text = [System.IO.File]::ReadAllText($open)
            if ($global:HVSync.Case -eq 'other') { $text = $text -replace 'b0=0', 'b0=9' }
            [System.IO.File]::WriteAllText($open, $text)
            [System.IO.File]::SetLastWriteTimeUtc($open, [DateTime]::UtcNow.AddMinutes(5))
            return $false
        } -ParameterFilter { @($global:HVSync.Points["$($Plan.Row.id)"] | Where-Object { $_ }).Count -gt 0 }
        $null = Invoke-SyncRun -Answers 'y', 'y', '', ''
        @($global:HVAcross.Calls | Where-Object { $_ -eq 'stop APP-VM-01' }).Count | Should -Be $Went -Because (Get-SyncText)
        $said = 'APP-VM-01\.vhdx was changed after it was copied\. Nothing was moved'
        if ($Case -eq 'other') { Get-SyncText | Should -Match $said } else { Get-SyncText | Should -Not -Match $said }
    }

    # Given the changes that a checkpoint makes lie as files <the disk>_<an id>.avhdx in the folder of a half copy; When the step says whose files these are;
    # Then they count as a part of that copy, and a file with another name does not; So that a person can delete what a run left, and nothing else; As
    # measured by the two lists.
    It 'S-SYNC-16: the files with changes of a half copy are known as its part' {
        $files = @('APP-VM-01.vhdx', 'APP-VM-01_c3fa9813-ce6f-4347-9825-0d1511db37d3.avhdx', 'OTHER_c3fa9813-ce6f-4347-9825-0d1511db37d3.avhdx', 'notes.txt')
        $sort = Split-AcrossFolder -Files $files -Kept @() -Disks @('APP-VM-01.vhdx') -Id $script:One
        $sort.Copy | Should -Be @($files[0], $files[1])
        $sort.Other | Should -Be @($files[2], $files[3])
    }

    # Given the network is gone for a moment while the disk of a VM is copied, and again while its changes are; When the copy goes on; Then each is begun again
    # by itself after a line that says so, no half copy is in the way, and the VM is cut over with everything that it wrote; So that a copy of a whole night
    # does not end on one short fault; As measured by the lines, the result and the blocks.
    It 'S-SYNC-17: a copy that is broken off is begun again by itself (<Of>)' -ForEach @(@{ Of = 'disk' }, @{ Of = 'changes' }) {
        $global:HVSync.Fails = "$Of of APP-VM-01 while Running"
        $global:HVSync.FailsLeft = 2
        $run = Invoke-SyncRun -Answers 'y', 'y', ''
        (Get-SyncRow $run '16.5').Result | Should -Be 'OK' -Because (Get-SyncText)
        Get-SyncText | Should -Match 'was broken off \(The specified network name is no longer available\)\. It is begun again in 60 seconds, try 3 of 10'
        $row = Get-HVSyncRow -Id $script:One -Cluster 'AZL-NEW'
        Get-HVSyncBlocks -Fqdn 'azn-01.corp.example' -Path "$($row.files[0].Path)" | Should -BeExactly $global:HVSync.AtStop[$script:One]
    }

    # Given a VM that was copied, and the changes since then cannot be copied at its cut-over, ten times in a row; When the task fails and is tried again
    # with r; Then the VM still ran, its copy was kept, what was missing is copied, and it is cut over; So that a fault before the shut-down costs no copy
    # of hours; As measured by the calls (the disk was copied once), the result and the blocks.
    It 'S-SYNC-18: a cut-over that fails before the shut-down keeps the copy, and is tried again' {
        Mock Test-MoveCopyHard {
            $global:HVSync.Fails = 'changes of APP-VM-01 while Running'
            $global:HVSync.FailsLeft = 10
            return $false
        } -ParameterFilter { @($global:HVSync.Points["$($Plan.Row.id)"] | Where-Object { $_ }).Count -gt 0 }
        $run = Invoke-SyncRun -Answers 'y', 'y', 'r', ''
        (Get-SyncRow $run '16.5').Result | Should -Be 'OK' -Because (Get-SyncText)
        @($global:HVAcross.Calls | Where-Object { $_ -eq 'copy the disk of APP-VM-01 while Running' }).Count | Should -Be 1
        $row = Get-HVSyncRow -Id $script:One -Cluster 'AZL-NEW'
        Get-HVSyncBlocks -Fqdn 'azn-01.corp.example' -Path "$($row.files[0].Path)" | Should -BeExactly $global:HVSync.AtStop[$script:One]
    }

    # Given Hyper-V deletes the copied changes itself once they are in the disk, as real servers do, or leaves them there; When the VM is cut over; Then it goes
    # on in both cases, and no file with changes is left; So that a file that is gone already never ends a cut-over (seen in the first real run); As measured by
    # the result and the files.
    It 'S-SYNC-19: copied changes that Hyper-V has deleted itself end no cut-over (tidy: <Tidy>)' -ForEach @(@{ Tidy = $true }, @{ Tidy = $false }) {
        $global:HVSync.Tidy = $Tidy
        $run = Invoke-SyncRun -Answers 'y', 'y', ''
        (Get-SyncRow $run '16.5').Result | Should -Be 'OK' -Because (Get-SyncText)
        @(Get-SyncFiles 'AZL-NEW' | Where-Object { $_ -like '*.avhdx' }) | Should -BeNullOrEmpty
    }
}
