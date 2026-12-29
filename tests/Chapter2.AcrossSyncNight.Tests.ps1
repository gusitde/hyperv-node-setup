# Step 16 of chapter 2 for real, option B, part 5 (S-SYNC-41 to S-SYNC-44): a night with many VMs, in which one of them, or its server, does not do what it
# should. The stand-ins: Helpers/Extra.AcrossSync.ps1 and Extra.AcrossSyncMocks.ps1. Fictional names only. ASCII only.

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

Describe 'Step 16, option B: a night with many VMs' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVAcross
        Install-HVSyncMocks
        # APP-VM-01 is copied first and waits on its checkpoints, APP-VM-02 is copied after it, on another volume
        $two = @($global:HVAcross.Rows | Where-Object { $_.name -eq 'APP-VM-02' })[0]
        $two.state = 'Running'; $two.running = $true
        $two.path = "$($two.path)" -replace 'UserStorage_1', 'UserStorage_2'
        foreach ($file in $two.files) { $file.Path = "$($file.Path)" -replace 'UserStorage_1', 'UserStorage_2' }
        Set-HVSync
        $global:HVAcross.Mark = @('APP-VM-01', 'APP-VM-02')
    }

    # Given a VM that waits, and whose files cannot be read any more (its server went down, or somebody deleted its checkpoints); When another VM is copied
    # and cut over; Then that goes on, the first one counts as it was last read, and it is named once; So that one VM never ends the night of the others; As
    # measured by the place of the second VM and the lines.
    It 'S-SYNC-41: a waiting VM that cannot be read stops no other one' {
        $global:HVSync.Wrote['APP-VM-01'] = [double]5GB
        Mock Get-AcrossChangesNow {
            if (@($global:HVSync.Points[$script:Two]).Count -gt 0) { throw 'The network path was not found.' }
            return [double]5GB
        } -ParameterFilter { $Ctx.Name -eq 'APP-VM-01' }
        $null = Invoke-SyncRun -Answers 'y', 'n', 'y', 'y', 'y', ''
        (Get-HVSyncRow -Id $script:Two -Cluster 'AZL-NEW').state | Should -Be 'Running' -Because (Get-SyncText)
        @((Get-SyncText) -split 'The changes of APP-VM-01 could not be read just now').Count | Should -Be 2
        Get-AcrossChangesKnown -Ctx @{ Name = 'APP-VM-01'; Sync = @{ Known = [double]5GB; Unread = $true } } | Should -Be 5GB
        (Get-HVSyncRow -Id $script:One).state | Should -Be 'Running'
    }

    # Given the volume of a waiting VM gets short, and its checkpoints cannot be deleted at first (its server is silent, or a backup has one of its own);
    # When the copy is given up; Then the order is given again, now and at every look, the VM is counted for as long as it writes to its changes, and its
    # line at the end names what is left when it never worked; So that nobody takes a volume for safe that still fills; As measured by the orders, the end
    # of the run and the lines.
    It 'S-SYNC-42: checkpoints that cannot be deleted are tried again, and named at the end (<Case>)' -ForEach @(
        @{ Case = 'later'; Fails = 21 }, @{ Case = 'never'; Fails = 100000 }) {
        $global:HVSync.Refused = $Fails
        Mock Remove-VMSnapshot {
            if ($global:HVSync.Refused-- -gt 0) { throw 'The operation cannot be performed while the object is in use.' }
            Remove-HVSyncPoints -Point $VMSnapshot
        } -ParameterFilter { "$($VMSnapshot.VMId)" -eq $script:One }
        Mock Get-AcrossPointStop { $global:HVSync.Wrote['APP-VM-01'] = [double]600GB; return '' } -ParameterFilter { $Ctx.Name -eq 'APP-VM-02' }
        $null = Invoke-SyncRun -Answers 'y', 'y', 'y', ''
        $said = Get-SyncText
        (Get-HVSyncRow -Id $script:Two -Cluster 'AZL-NEW').state | Should -Be 'Running' -Because $said
        $said | Should -Match 'The copy of APP-VM-01 is given up'
        $left = "APP-VM-01 \(now on AZL-N1\): .*its checkpoints 'HyperV-Node copy \.\.\.' are still there: delete them in Hyper-V Manager"
        if ($Case -eq 'later') { $said | Should -Not -Match $left; @($global:HVSync.Points[$script:One]).Count | Should -Be 0; return }
        $said | Should -Match $left
    }

    # Given a volume that shows no free space at one look, and its real figure at the next; When a VM waits, and another one is copied; Then no copy is
    # given up; So that one wrong answer does not throw hours of copying away; As measured by the place of both VMs.
    It 'S-SYNC-43: one figure alone gives no copy up' {
        $global:HVSync.Looks = 0
        $global:HVSyncRooms = ${function:Get-AcrossGiveUp}
        Mock Get-AcrossGiveUp {
            $global:HVSync.Looks++
            if ($global:HVSync.Looks % 3 -eq 1) { return @{ Ctx = @($Scan.Standing)[0]; Why = 'it has only 0 GB free' } }
            return $null
        }
        $run = Invoke-SyncRun -Answers 'y', 'y', '', 'y', ''
        Get-SyncResult $run | Should -Be 'OK' -Because (Get-SyncText)
        Get-SyncText | Should -Not -Match 'is given up'
        foreach ($id in $script:One, $script:Two) { (Get-HVSyncRow -Id $id -Cluster 'AZL-NEW').state | Should -Be 'Running' }
    }

    # Given every VM on a short volume has given up already, and one of them still stands on its checkpoints; When the volume is looked at; Then nothing
    # more is given up, and the look ends; So that the run never turns in a circle; As measured by what the look says.
    It 'S-SYNC-44: a look ends when nothing is left to give up' {
        $ctx = @{ Id = 'a'; Name = 'A'; Sync = @{ Gone = $true; Stuck = $true; Points = @('x') } }
        Mock Get-AcrossRooms { return @{ Path = 'C:\ClusterStorage\UserStorage_1'; FreeGB = 1; Pool = $false; Of = @($ctx); Changes = 50 } }
        Mock Clear-AcrossSyncPoints { '' }
        $scan = @{ From = @{ Name = 'AZL-OLD' }; Standing = @($ctx); RoomUnread = $true }
        Get-AcrossGiveUp -Scan $scan | Should -BeNullOrEmpty
        Assert-AcrossRooms -Scan $scan
        $scan.RoomUnread | Should -BeFalse
        Should -Invoke Clear-AcrossSyncPoints -Times 1 -Exactly
    }
}
