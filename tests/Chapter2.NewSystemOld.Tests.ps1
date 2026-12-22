# Step 14 of chapter 2, task 14.7 for real: what stops the clearing of the drives when a read is all there is to go by. The old
# cluster of the drives when none of its other nodes answers, when its read fails, and when it changes while the question stands
# open (S-NEW-25); a system whose only mark is a cluster service that starts by itself, and one that shows no data drive
# (S-NEW-26); and a read after the clearing that does not add up (S-NEW-27). The scripts of the task run against the stand-in of
# Helpers/Extra.NewDrives.ps1: no test reaches a real server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # Task 14.7 for server 1 of the two, on the world that the block changed, answered with the service tag of the server.
    function script:Invoke-OldDrives {
        param([scriptblock]$Change = {})
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVOldCluster = @{ Reads = 0; State = 'Online'; Fails = $false; Nobody = $false }
        $null = & $Change
        $global:HVAnswers.Clear()
        $run = Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.7' -Answers '1', 'y', 'root', 'ABC1231'
        return @($run.Rows | Where-Object { $_.Id -eq '14.7' })[0]
    }
    # The result of a run, the drives that were cleared, and the reads of the old cluster, as one text.
    function script:Get-OldEnd { param($Row) return "$($Row.Result)|$(@($global:HVNew.Cleared) -join ',')|$($global:HVOldCluster.Reads)" }
}
AfterAll {
    Remove-Variable -Name HVWho, HVIdrac, HVInstall, HVNew, HVServers, HVServerReads, HVOldCluster -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 14, task 14.7: a read that gives no safe answer clears nothing' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 2
        Set-HVIdrac
        Install-HVIdracMocks
        Set-HVServers
        Install-HVServerMocks
        Set-HVInstall
        Install-HVInstallMocks
        Set-HVNewSystem
        Install-HVNewSystemMocks -OldRead
        Mock Get-ChapterTwoClusterNames { @{ Name = 'AZL-OLD'; Place = 'OU=Old,DC=corp,DC=example' } }
        Mock Get-ChapterTwoClusterNodeGuesses { @('OLD-N1', 'OLD-N2') }
        Mock Find-ChapterTwoClusterNode { if ($global:HVOldCluster.Nobody) { return '' }; @($Guesses)[0] }
        Mock Get-ChapterTwoDrainCluster {
            $global:HVOldCluster.Reads++
            if ($global:HVOldCluster.Fails) { throw 'the remote session ended' }
            return @{ Volumes = @(@{ Name = 'Volume1'; State = $global:HVOldCluster.State }); Disks = @(@{ Name = 'Volume1'; Health = 'Warning' }) }
        }
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1' } } })
    }

    # Given a server that was the paused node of an old cluster; first no other node of that cluster answers, then its read fails,
    # then one of its volumes goes offline while the question stands open; When task 14.7 runs and the service tag is typed where
    # it is asked; Then each time the task fails with the reason and clears nothing, and in the last case the cluster was read a
    # second time after the yes; with a cluster that stays online the drives are cleared; So that the last good copy of a volume is
    # never cleared on a read that failed or is out of date; As measured by the rows, the drives and the reads of the old cluster.
    It 'S-NEW-25: an old cluster that cannot be read, or that loses a volume while the question stands open, keeps the drives' {
        Set-HVNewPaused
        $last = 'its drives hold what may be the last good copy\. Nothing is cleared'
        $row = Invoke-OldDrives { $global:HVOldCluster.Nobody = $true }
        Get-OldEnd $row | Should -Be 'FAIL||0'
        $row.Detail | Should -Match "none of its other nodes could be read: $last"
        $row = Invoke-OldDrives { $global:HVOldCluster.Fails = $true }
        Get-OldEnd $row | Should -Be 'FAIL||1'
        $row.Detail | Should -Match "none of its other nodes could be read: $last"
        $row = Invoke-OldDrives { $global:HVNew.OnDrives[2] = { $global:HVOldCluster.State = 'Offline' } }
        Get-OldEnd $row | Should -Be 'FAIL||2'
        $row.Detail | Should -Match "its volume\(s\) Volume1 are not online: $last"
        Get-OldEnd (Invoke-OldDrives) | Should -Be 'OK|0,1,2,3|2'
    }

    # Given a new system whose cluster service starts by itself and that has no other mark of a node; and one on which no data
    # drive shows: only the disk of its system, a USB drive and a virtual one, and then also a drive with partitions on a bus that
    # no data drive is on; When task 14.7 is reached; Then the first fails before its question, and the others are left out with
    # words that say that no data drive shows, never that the drives are empty; So that nobody takes "I see none" for "they are
    # empty"; As measured by the rows, the questions and the drives.
    It 'S-NEW-26: a cluster service that starts by itself stops the task, and a system without a data drive is not called empty' {
        $row = Invoke-OldDrives { $global:HVNew.Drives.Start = 'Auto' }
        $row.Result | Should -Be 'FAIL'
        $row.Detail | Should -Match 'AZN-01 is no system that was just installed: its cluster service starts by itself\. Its drives are not cleared'
        $none = {
            $global:HVNew.Drives.Disks = @($global:HVNew.Drives.Disks | Where-Object { $_.Number -ge 4 })
            $global:HVNew.Drives.Pools = @(); $global:HVNew.Drives.Spaces = @()
        }
        $other = { & $none; $global:HVNew.Drives.Disks += (New-HVNewDisk -Number 7 -Bus 'ATA') }
        foreach ($world in $none, $other) {
            $row = Invoke-OldDrives $world
            $want = 'no data drive of AZN-01 shows: this task clears drives on SAS, SATA, NVMe, SCM, RAID alone'
            "$($row.Result)|$($row.Detail)" | Should -Be "SKIP|$want"
        }
        @($global:HVNew.Cleared).Count | Should -Be 0
        @($global:HVPrompts | Where-Object { $_ -match 'Clear the' }).Count | Should -Be 0
    }

    # Given four drives that are cleared; When the read after the clearing names a pool and none of its drives, or gives two of the
    # drives one id; Then the task fails with the reason, although every drive it read is empty; So that OK is only said of drives
    # that were all read; As measured by the row and the drives.
    It 'S-NEW-27: a read after the clearing that does not add up fails the task' {
        $row = Invoke-OldDrives { $global:HVNew.OnDrives[3] = { $global:HVNew.Drives.Pools = @('LEFT_Pool') } }
        Get-OldEnd $row | Should -Be 'FAIL|0,1,2,3|0'
        $row.Detail | Should -Match 'the pool LEFT_Pool is there, and which drives of this server are in it could not be read'
        $twice = { foreach ($d in $global:HVNew.Drives.Disks) { if ($d.Number -eq 3) { $d.Id = 'ID-OF-DRIVE-2' } } }
        $row = Invoke-OldDrives { $global:HVNew.OnDrives[3] = $twice }
        $row.Result | Should -Be 'FAIL'
        Get-OldEnd (Invoke-OldDrives) | Should -Be 'OK|0,1,2,3|0'
    }
}
