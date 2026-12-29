# Step 16 of chapter 2 for real, option B, part 4 (S-SYNC-30 to S-SYNC-40): what the second independent reader found. The room of the old volumes for all
# copied VMs together, until the last of them is cut over, and what a moment of silence, or a person at the old server, does in the middle of a cut-over.
# The stand-ins: Helpers/Extra.AcrossSync.ps1 and Extra.AcrossSyncMocks.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Two = '22222222-2222-4222-8222-222222222222'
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

Describe 'Step 16, option B: the old volumes until the last cut-over' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVAcross
        Install-HVSyncMocks
    }

    # Given a question that waited over night: the VM has written 70 GB since, and its old volume has 30 GB free; When it is answered with y, and once more
    # with r after room was made; Then the VM is not shut down the first time, its copy stays, and the second time it moves; So that Hyper-V never fills the
    # old volume when it puts the changes into the old disks, which would stop every VM there; As measured by the calls, the words and the blocks.
    It 'S-SYNC-30: a VM whose changes have no room in its old disks is not shut down' {
        Mock Get-AcrossMemoryStop {
            # the room changes between the tries: too little at the first, enough at the second
            $global:HVSync.Case = 1 + [int]$global:HVSync.Case
            $global:HVSync.Room = @(30)
            if ($global:HVSync.Case -gt 1) { $global:HVSync.Room = @(500) }
            return ''
        }
        $global:HVSync.Wrote['APP-VM-01'] = [double]70GB
        $run = Invoke-SyncRun -Answers 'y', 'y', 'r', ''
        $said = 'UserStorage_1 of AZL-OLD has only 30 GB free, and Hyper-V can need 80 GB there to put the changes of APP-VM-01 into its old disks'
        Get-SyncText | Should -Match "${said}: free some room, then try again\. Nothing was moved"
        Get-SyncResult $run | Should -Be 'OK' -Because (Get-SyncText)
        Get-SyncCount 'copy the disk of APP-VM-01 while Running' | Should -Be 1
        Assert-SyncWhole
    }

    # Given APP-VM-01 is copied and waits on its checkpoints, and APP-VM-02 on another volume is copied for hours after it; When the volume of the first
    # gets short; Then the copy of the first is given up, its checkpoints go, and the second goes on and is cut over; the first is not asked about, and its
    # line says why; So that a VM that waits never fills a volume at night; As measured by the calls, the checkpoints, the questions and the lines.
    It 'S-SYNC-31: the volume of a VM that waits for its cut-over is looked at while another one is copied' {
        $two = @($global:HVAcross.Rows | Where-Object { $_.name -eq 'APP-VM-02' })[0]
        $two.state = 'Running'; $two.running = $true
        $two.path = "$($two.path)" -replace 'UserStorage_1', 'UserStorage_2'
        foreach ($file in $two.files) { $file.Path = "$($file.Path)" -replace 'UserStorage_1', 'UserStorage_2' }
        Set-HVSync
        $global:HVAcross.Mark = @('APP-VM-01', 'APP-VM-02')
        Mock Get-AcrossPointStop { $global:HVSync.Wrote['APP-VM-01'] = [double]600GB; return '' } -ParameterFilter { $Ctx.Name -eq 'APP-VM-02' }
        $run = Invoke-SyncRun -Answers 'y', 'y', 'y', ''
        Get-SyncResult $run | Should -Be 'GAPS' -Because (Get-SyncText)
        $said = '.*UserStorage_1 of AZL-OLD has only 500 GB free, and the copied VMs have 600 GB of changes there'
        Get-SyncText | Should -Match "The copy of APP-VM-01 is given up: $said"
        Get-SyncText | Should -Match "APP-VM-01 \(now on AZL-N1\): not moved: its copy was given up: ${said}; it is back under the care of AZL-OLD"
        ($global:HVConsole -join ' ') | Should -Not -Match 'Cut APP-VM-01 over to AZN-01 of AZL-NEW now'
        @($global:HVSync.Points[$script:One]).Count | Should -Be 0
        (Get-HVSyncRow -Id $script:One).state | Should -Be 'Running'
        Get-HVSyncRow -Id $script:Two | Should -BeNullOrEmpty
        (Get-HVSyncRow -Id $script:Two -Cluster 'AZL-NEW').state | Should -Be 'Running'
    }

    # Given every copy is made in the night, and nobody is at the window; When the volume gets short an hour later, and somebody presses a key in the
    # morning; Then the copy is given up at that hour, and no question comes any more; and when the volume keeps its room, the key brings the question; So
    # that a question that waits fills no volume; As measured by the seconds that were waited, the checkpoints and the questions.
    It 'S-SYNC-32: until somebody presses a key the old volumes are looked at every minute (<Case>)' -ForEach @(
        @{ Case = 'the room goes'; Wrote = [double]600GB; Asked = $false }, @{ Case = 'the room stays'; Wrote = [double]1GB; Asked = $true }) {
        $global:HVCanReadKey = $true
        $global:HVSync.Later = $Wrote
        Mock Read-PendingKeys {
            if ($global:HVSync.Slept -ge 3600) { $global:HVSync.Wrote['APP-VM-01'] = $global:HVSync.Later }
            if ($global:HVSync.Slept -ge 7200) { return 'x' }
            # Alt, and the end of a key that changed the window: nobody has said anything
            return "$([char]0)"
        }
        $null = Invoke-SyncRun -Answers 'y', 'y', 'y', ''
        Get-SyncText | Should -Match 'Press Enter in this window when you want to cut the VMs over'
        (($global:HVConsole -join ' ') -match 'Cut APP-VM-01 over to AZN-01 of AZL-NEW now') | Should -Be $Asked
        @($global:HVSync.Points[$script:One]).Count | Should -Be 0
        if ($Asked) { Assert-SyncWhole; return }
        $global:HVSync.Slept | Should -BeLessThan 3800
        (Get-HVSyncRow -Id $script:One).state | Should -Be 'Running'
        Get-SyncText | Should -Match 'its copy was given up: .*UserStorage_1 of AZL-OLD has only 500 GB free'
    }

    # Given two VMs on two thin volumes of one storage pool, and one on a volume of its own; When the rooms are read; Then the first two volumes show what
    # the pool has left, and each counts the changes of both VMs; the third shows its own free space and its own changes; and a pool that cannot be read
    # changes nothing; So that a pool is not promised twice; As measured by the figures, with real files for the changes.
    It 'S-SYNC-33: volumes that share a storage pool share its room' {
        $script:Pool = 'pool'
        Mock Get-NodePoolRoom {
            if ($script:Pool -and "$($Volume.Disk)" -ne 'UserStorage_3') { return @{ Known = $true; Limit = 'pool'; FreeGB = 40 } }
            return @{ Known = $false; Limit = 'volume'; FreeGB = $null }
        }
        Mock Get-ClusterVolumes {
            foreach ($n in 1..4) { @{ Disk = "UserStorage_$n"; Path = "C:\ClusterStorage\UserStorage_$n"; FreeGB = 100 * $n } }
        }
        Mock Get-MoveFileLength { [int64]5GB }
        $vm = {
            param($Name, $Volume)
            $at = "C:\ClusterStorage\UserStorage_$Volume\$Name"
            $node = 'azl-n1.corp.example'
            @{ Id = $Name; Name = $Name; Node = @{ Fqdn = $node }; Plan = @{ From = $node }; Row = @{ files = @(@{ Path = "$at\a.vhdx" }) }
                Sync = @{ Gone = $false; Changes = @("$at\a_1.avhdx", "$at\a_2.avhdx") } }
        }
        $of = @((& $vm 'A' 1), (& $vm 'B' 2), (& $vm 'C' 3))
        $scan = @{ From = @{ Address = 'AZL-OLD'; Name = 'AZL-OLD'; Nodes = @(1, 2) }; Standing = $of }
        $rooms = @(Get-AcrossRooms -Scan $scan -Of $of)
        @($rooms | ForEach-Object { "$($_.Path[-1]) $($_.FreeGB) $($_.Changes) $($_.Pool)" }) | Should -Be @('1 40 20 True', '2 40 20 True', '3 300 10 False')
        $said = '\Athe storage pool under .*UserStorage_1 of AZL-OLD has only 40 GB free, beside its reserve'
        Get-AcrossRoomText -Cluster 'AZL-OLD' -Room $rooms[0] | Should -Match $said
        $script:Pool = ''
        $rooms = @(Get-AcrossRooms -Scan $scan -Of $of)
        @($rooms | ForEach-Object { "$($_.Path[-1]) $($_.FreeGB) $($_.Changes)" }) | Should -Be @('1 100 10', '2 200 10', '3 300 10')
    }

    # Given the volume of the new cluster is nearly full, for other VMs run there by now; When a file with changes is to be copied there, and when the
    # changes are to be put into the copied disks; Then neither is begun: the copy is given up in the first case, and stays in the second, with the VM
    # running; So that no VM that moved already stops for want of room; As measured by the calls and the words.
    It 'S-SYNC-38: the new volume is not filled either (<Case>)' -ForEach @(
        @{ Case = 'while it is copied'; Points = 2; Stops = 'V\.2b' }, @{ Case = 'at the cut-over'; Points = 3; Stops = 'V\.3' }) {
        $global:HVSync.Points2 = $Points
        Mock Get-AcrossNewStop { return '' }
        Mock Get-AcrossNewStop {
            return 'C:\ClusterStorage\UserStorage_1 of AZL-NEW has only 5 GB free, and 15 GB can be needed there for APP-VM-01'
        } -ParameterFilter { @($Ctx.Sync.Points).Count -ge $global:HVSync.Points2 }
        $run = Invoke-SyncRun -Answers 'y', 'y', '', 'y', 'y'
        Get-SyncResult $run | Should -Be 'FAIL' -Because (Get-SyncText)
        Get-SyncText | Should -Match "task $Stops failed: .*UserStorage_1 of AZL-NEW has only 5 GB free"
        Get-SyncCount 'stop APP-VM-01' | Should -Be 0
        # the new volume can count a half copy that was just deleted: it is asked again
        if ($Points -eq 2) { Get-SyncText | Should -Match 'It is begun again in 60 seconds, try 10 of 10' }
        (Get-HVSyncRow -Id $script:One).state | Should -Be 'Running'
    }

    # Given the new volume has 30 GB free; When 25 GB more of a VM are to be written, and when 15 GB are; Then the first is refused with the figures, and
    # the second is not; So that some GB always stay free there; As measured by the words.
    It 'S-SYNC-39: what a VM still needs on the new volume is held against its free space' {
        Mock Get-NodePoolRoom { return @{ Known = $false; Limit = 'volume'; FreeGB = $null } }
        Mock Get-ClusterVolumes {
            @{ Disk = 'v'; Path = 'C:\ClusterStorage\UserStorage_1'; FreeGB = 30 }
            @{ Disk = 'w'; Path = 'C:\ClusterStorage\UserStorage_2'; FreeGB = 900 }
        }
        $to = @{ Address = 'AZL-NEW'; Name = 'AZL-NEW'; Nodes = @(1) }
        $scan = @{ To = $to; Node = @{ Fqdn = 'azn-01.corp.example' } }
        $ctx = @{ Name = 'APP-VM-01'; Plan = @{ Folder = 'C:\ClusterStorage\UserStorage_1\APP-VM-01' }; Scan = $scan }
        $said = 'C:\ClusterStorage\UserStorage_1 of AZL-NEW has only 30 GB free, and 35 GB can be needed there for APP-VM-01'
        Get-AcrossNewStop -Ctx $ctx -Bytes 25GB | Should -Be $said
        Get-AcrossNewStop -Ctx $ctx -Bytes 15GB | Should -Be ''
    }

    # Given a VM that installs updates on its way down: the wizard stops waiting, and the VM goes off after that; When the person keeps its copy, tries
    # again, and leaves it at last; Then each time the window says that it is off and that nobody starts it, a try says to start it first, and its line at
    # the end says so too; So that no VM stays off without a word; As measured by the lines and the result.
    It 'S-SYNC-34: a VM that went off after its shut-down was given up is named, every time' {
        Mock Stop-MoveCopyVM {
            $row = Get-HVSyncRow -Id "$($Plan.Row.id)"
            $row.state = 'Off'; $row.running = $false
            throw 'APP-VM-01 is not off after 60 minutes (it is Running). Nothing was moved.'
        }
        $run = Invoke-SyncRun -Answers 'y', 'y', '', '', 'y', '', 'y', 'y'
        $said = Get-SyncText
        @($said -split 'APP-VM-01 is Off on AZL-N1, and nobody starts it again by itself').Count | Should -Be 3 -Because $said
        $said | Should -Match 'APP-VM-01 ran while it was copied, and is Off now: start it on AZL-N1, then try again'
        $said | Should -Match 'APP-VM-01 \(now on AZL-N1\): not moved: task V\.3 failed: .*it ran before, and is Off now: start it there'
        Get-SyncResult $run | Should -Be 'FAIL'
    }

    # Given the old server is silent for a moment while the VM is off; When the wizard looks whether somebody started the VM there; Then the server is asked
    # again, and the cut-over goes on; So that one lost answer does not throw the copy of a night away; As measured by the calls and the blocks.
    It 'S-SYNC-35: a moment of silence in the middle of a cut-over ends nothing' {
        $global:HVSync.Silent = 3
        $run = Invoke-SyncRun -Answers 'y', 'y', ''
        Get-SyncResult $run | Should -Be 'OK' -Because (Get-SyncText)
        $global:HVSync.Silent | Should -Be 0
        Get-SyncText | Should -Match 'does not answer: The RPC server is unavailable\. The copy is kept, and the server is asked again'
        Assert-SyncWhole
    }

    # Given somebody starts the VM at its old place and turns it off again while its last changes are read; When the read is over; Then the file is read
    # once more: with other blocks the VM stays where it is and runs again, and with the same ones it is cut over; So that nothing is lost that was written
    # in that moment; As measured by the place of the VM.
    It 'S-SYNC-36: a last file that was written in the middle of its read ends the cut-over (<Touch>)' -ForEach @(@{ Touch = 'write' }, @{ Touch = 'time' }) {
        $global:HVSync.Touch = $Touch
        $run = Invoke-SyncRun -Answers 'y', 'y', 'y'
        if ($Touch -eq 'time') { Get-SyncResult $run | Should -Be 'OK' -Because (Get-SyncText); Assert-SyncWhole; return }
        Get-SyncResult $run | Should -Be 'FAIL'
        Get-SyncText | Should -Match 'was changed after it was copied'
        Get-HVSyncRow -Id $script:One -Cluster 'AZL-NEW' | Should -BeNullOrEmpty
        (Get-HVSyncRow -Id $script:One).state | Should -Be 'Running'
    }

    # Given the last file of a VM is larger than what is read twice while a VM is off, and its server gives an old time for some seconds; When the wizard
    # looks whether the VM stood still; Then that file is read once more all the same, and the VM moves; So that a slow answer does not throw a copy away;
    # As measured by the blocks.
    It 'S-SYNC-40: a last file is read once more whatever its size' {
        $global:HVSync.Touch = 'time'
        $script:AcrossSync.Again = 1
        try { $run = Invoke-SyncRun -Answers 'y', 'y', '' } finally { $script:AcrossSync.Again = 4GB }
        Get-SyncResult $run | Should -Be 'OK' -Because (Get-SyncText)
        Get-SyncText | Should -Match 'it is read again and compared'
        Assert-SyncWhole
    }

    # Given the order to delete the checkpoints is carried out, and its answer is lost; When it is given again; Then there is nothing left to delete, the
    # end of the merge is waited for all the same, and the VM moves; So that a lost answer is no failure; As measured by the calls and the looks at the
    # disks.
    It 'S-SYNC-37: a lost answer to the end of the checkpoints is no failure' {
        $global:HVSync.Slow = 2
        Mock Remove-VMSnapshot {
            [void]$global:HVAcross.Calls.Add("checkpoints deleted all=$([bool]$IncludeAllChildSnapshots)")
            Remove-HVSyncPoints -Point $VMSnapshot
            throw 'The operation returned because the timeout period expired.'
        }
        $run = Invoke-SyncRun -Answers 'y', 'y', ''
        Get-SyncResult $run | Should -Be 'OK' -Because (Get-SyncText)
        Get-SyncCount 'checkpoints deleted all=True' | Should -Be 1
        $global:HVSync.Slow | Should -Be 0
        Assert-SyncWhole
    }
}
