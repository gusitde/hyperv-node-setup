# Step 14 of chapter 2, task 14.7 for real, where the clearing does not go as planned: Windows refuses, a drive goes
# away, or the numbers of the drives change (S-NEW-17, S-NEW-18); where the old cluster is asked first, however the
# name of the server was noted (S-NEW-19); and where nothing may be cleared, or not all of it: a read that is not whole
# (S-NEW-20), a disk that is no data drive (S-NEW-21, S-NEW-24), and what changed while the question stood open (S-NEW-22,
# S-NEW-23). The scripts of the task run against the stand-in of Helpers/Extra.NewDrives.ps1, which answers as Windows
# did with real pools: no test reaches a real server.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # Task 14.7 in a run that starts with task 14.1, on the new system that the block changed, answered with the tag.
    function script:Invoke-DrivesRun {
        param([scriptblock]$Change = {})
        Set-HVIdrac
        Set-HVNewSystem
        $null = & $Change
        $global:HVAnswers.Clear()
        $run = Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.7' -Answers 'y', 'root', 'ABC1231'
        return @($run.Rows | Where-Object { $_.Id -eq '14.7' })[0]
    }
    function script:Get-DrivesDirtyNumbers { return @($global:HVNew.Drives.Disks | Where-Object { $_.Style -ne 'RAW' } | ForEach-Object { $_.Number }) }
    function script:Get-DrivesText { return ((@($global:HVLines) + @($global:HVConsole)) -join ' ') -replace '\s+', ' ' }
    # The result of a run, what the clearing touched, and the pools that are left, as one text.
    function script:Get-DrivesEnd {
        param($Row)
        return "$($Row.Result)|$(@($global:HVNew.Cleared) -join ',')|$(@($global:HVNew.Drives.Pools) -join ',')"
    }
    # The data drives of the world with partitions and in no pool; the system, the USB drive and the virtual drive stay.
    function script:Set-DrivesPlain {
        $global:HVNew.Drives.Disks = @(0..3 | ForEach-Object { New-HVNewDisk -Number $_ }) + @($global:HVNew.Drives.Disks | Where-Object { $_.Number -ge 4 })
        $global:HVNew.Drives.Pools = @(); $global:HVNew.Drives.Spaces = @()
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVIdrac, HVInstall, HVNew, HVServers, HVServerReads, HVOldCluster, HVOldTags -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 14, task 14.7: what the clearing leaves is named, and only the drives that were shown are cleared' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 1
        Set-HVIdrac
        Install-HVIdracMocks
        Set-HVServers
        Install-HVServerMocks
        Set-HVInstall
        Install-HVInstallMocks
        Set-HVNewSystem
        Install-HVNewSystemMocks
    }

    # Given a pool that Windows does not remove; then one drive that it does not clear; then a drive that no longer
    # answers after the clearing; When task 14.7 has run on the typed service tag; Then each time the task fails and
    # names the pool or the drives by their numbers, with the words of Windows, and every other drive is empty; So that
    # a drive that is not empty is never reported as empty, and the person knows which one it is and why; As measured
    # by the rows and by what the drives hold after.
    It 'S-NEW-17: a pool that stays, a drive that is not cleared and a drive that is gone fail the task, each by name and with the reason' {
        $row = Invoke-DrivesRun { $global:HVNew.PoolStays = 'Access to a CIM resource was not available to the client.' }
        $row.Result | Should -Be 'FAIL'
        $said = 'the pool SU1_Pool is still on the drives of AZN-01 (disk 0, 1, 2, 3). Windows said: '
        $row.Detail | Should -Match ([regex]::Escape($said + 'the pool SU1_Pool: Access to a CIM resource was not available to the client.'))
        @($global:HVNew.Cleared).Count | Should -Be 0
        $row = Invoke-DrivesRun { $global:HVNew.ClearFails = @{ Number = 2; Words = 'The media is write protected.' } }
        $row.Result | Should -Be 'FAIL'
        $said = '1 data drive(s) of AZN-01 still hold a partition: disk 2. Windows said: disk 2: The media is write protected.'
        $row.Detail | Should -Match ([regex]::Escape($said))
        @($global:HVNew.Cleared) | Should -Be @(0, 1, 3)
        $row = Invoke-DrivesRun {
            $global:HVNew.OnClear = { $global:HVNew.Drives.Disks = @($global:HVNew.Drives.Disks | Where-Object { "$($_.Number)" -ne '3' }) }
        }
        $row.Result | Should -Be 'FAIL'
        $row.Detail | Should -Match ([regex]::Escape('1 data drive(s) of AZN-01 are not read any more: disk 3'))
        Get-DrivesDirtyNumbers | Should -Be @(4, 5, 6)
    }

    # Given data drives that hold partitions and are in no pool, one of them offline and one read-only, and a server
    # that restarts while the question stands open, so that the USB drive has the number that a data drive had; When the
    # service tag is typed; Then the head says that nothing of a storage pool is there, the four drives that were shown
    # are empty, by their unique ids, and the USB drive holds what it held; So that a number that changed hands never
    # erases another drive; As measured by the head, the row and what each drive holds after.
    It 'S-NEW-18: the drives are cleared by their unique ids: a USB drive that took the number of a data drive keeps what it holds' {
        $row = Invoke-DrivesRun {
            $data = @(0..3 | ForEach-Object { New-HVNewDisk -Number $_ })
            $data[1].Offline = $true
            $data[2].ReadOnly = $true
            $global:HVNew.Drives.Disks = $data + @($global:HVNew.Drives.Disks | Where-Object { $_.Number -ge 4 })
            $global:HVNew.Drives.Pools = @()
            $global:HVNew.Drives.Spaces = @()
            $global:HVNew.OnClear = { foreach ($d in @($global:HVNew.Drives.Disks | Where-Object { $_.Number -in 0, 5 })) { $d.Number = 5 - $d.Number } }
        }
        $row.Result | Should -Be 'OK'
        $row.Detail | Should -Be '4 data drive(s) of AZN-01 are empty; 4 drive(s) can be pooled; the disk of its system is as before'
        (@($global:HVLines + $global:HVConsole) -join ' ') -replace '\s+', ' ' | Should -Match 'They carry nothing of a storage pool\.'
        $usb = @($global:HVNew.Drives.Disks | Where-Object { $_.Bus -eq 'USB' })[0]
        "$($usb.Number)|$($usb.Style)|$($usb.Parts)" | Should -Be '0|MBR|1'
        $empty = @($global:HVNew.Drives.Disks | Where-Object { $_.Style -eq 'RAW' } | ForEach-Object { $_.Id } | Sort-Object)
        $empty | Should -Be @(0..3 | ForEach-Object { "ID-OF-DRIVE-$_" })
    }
}

Describe 'Step 14, task 14.7: what is not read whole, or is no data drive, is not cleared' {
    BeforeEach {
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks; Set-HVPlanFile -Servers 1; Set-HVIdrac; Install-HVIdracMocks
        Set-HVServers; Install-HVServerMocks; Set-HVInstall; Install-HVInstallMocks; Set-HVNewSystem; Install-HVNewSystemMocks
    }

    # Given the pool of an old cluster whose drives Windows does not name: the read of them fails, or gives none; then a
    # data drive without a unique id, and a USB drive with the id of a data drive; then virtual disks that cannot be read,
    # and a read that names only two of the four drives of the pool; When task 14.7 is reached; Then the first four fail
    # with the reason before the question, and nothing is cleared; the fifth says that the virtual disks were not read;
    # the last clears what was shown and fails with the drives that still hold a partition; So that a read that failed
    # is never taken for "nothing is there"; As measured by the rows, the drives that were cleared and the pool.
    It 'S-NEW-20: a read that is not whole stops the task or is named: never "empty already", and never a drive by a doubtful id' {
        $row = Invoke-DrivesRun { $global:HVNew.PoolReadFails = 'The WS-Management service cannot process the request.' }
        Get-DrivesEnd $row | Should -Be 'FAIL||SU1_Pool'
        $row.Detail | Should -Match 'The WS-Management service cannot process the request'
        $row = Invoke-DrivesRun { $global:HVNew.PoolNames = @() }
        Get-DrivesEnd $row | Should -Be 'FAIL||SU1_Pool'
        $row.Detail | Should -Match 'the pool SU1_Pool is there, and which drives of this server are in it could not be read\. No drive of AZN-01 is cleared'
        $row = Invoke-DrivesRun { Set-DrivesPlain; $global:HVNew.Drives.Disks[2].Id = '' }
        Get-DrivesEnd $row | Should -Be 'FAIL||'
        $row.Detail | Should -Match 'Windows gives disk 2 no unique id of its own, and the drives are cleared by that id\. No drive of AZN-01 is cleared'
        $row = Invoke-DrivesRun { Set-DrivesPlain; @($global:HVNew.Drives.Disks | Where-Object { $_.Bus -eq 'USB' })[0].Id = 'ID-OF-DRIVE-3' }
        Get-DrivesEnd $row | Should -Be 'FAIL||'
        $row.Detail | Should -Match 'Windows gives disk 3 no unique id of its own'
        @($global:HVPrompts | Where-Object { $_ -match 'service tag' }).Count | Should -Be 0
        $global:HVLines.Clear(); $global:HVConsole.Clear()
        $row = Invoke-DrivesRun { $global:HVNew.SpacesFail = 'Access denied' }
        $row.Result | Should -Be 'OK'
        Get-DrivesText | Should -Match 'the pool SU1_Pool and its virtual disks, which could not be read\.'
        $row = Invoke-DrivesRun { $global:HVNew.PoolNames = @(0, 1) }
        Get-DrivesEnd $row | Should -Be 'FAIL|0,1|'
        $row.Detail | Should -Match '2 data drive\(s\) of AZN-01 still hold a partition: disk 2, 3'
    }

    # Given data drives in the pool of an old cluster, and a USB drive in a pool of its own; then a pool that lies on the
    # data drives and on the USB drive; then a disk that another system lends over iSCSI, and the mirror of the boot card
    # while the system started from data drive 0; and a drive that its old pool left half behind; When task 14.7 runs on
    # the typed service tag; Then the first clears the four drives and leaves the pool of the USB drive, and says so; the
    # second fails and clears nothing; the third touches neither the lent disk nor the mirror; the last can be pooled
    # again; So that only the data drives of this server lose what they hold; As measured by the rows, the pools and the
    # drives that were cleared.
    It 'S-NEW-21: a pool on a USB drive, a disk that another system lends and the mirror of the boot card are never touched' {
        $usb = { New-HVNewDisk -Number 7 -Bus 'USB' -Model 'Example USB Backup' -Pool $args[0] }
        $row = Invoke-DrivesRun { $global:HVNew.Drives.Disks += (& $usb 'Backup_Pool'); $global:HVNew.Drives.Pools = @('SU1_Pool', 'Backup_Pool') }
        Get-DrivesEnd $row | Should -Be 'OK|0,1,2,3|Backup_Pool'
        Get-DrivesText | Should -Match 'the pool SU1_Pool with 2 virtual disk\(s\)\..*The pool Backup_Pool lies on disk 7 alone, .*: it stays\.'
        $row = Invoke-DrivesRun { $global:HVNew.Drives.Disks += (& $usb 'SU1_Pool') }
        Get-DrivesEnd $row | Should -Be 'FAIL||SU1_Pool'
        $row.Detail | Should -Match 'the pool SU1_Pool lies on the data drives and on disk 7, which this task never clears\. No drive of AZN-01 is cleared'
        $row = Invoke-DrivesRun {
            Set-DrivesPlain
            $global:HVNew.Drives.Disks += (New-HVNewDisk -Number 8 -Bus 'iSCSI' -Model 'EXAMPLE LUN')
            foreach ($d in $global:HVNew.Drives.Disks) { $d.System = $d.Boot = ($d.Number -eq 0) }
        }
        Get-DrivesEnd $row | Should -Be 'OK|1,2,3|'
        Get-DrivesText | Should -Match 'Another system lends disk 8 \(iSCSI\) to this server: it is not touched\.'
        $row = Invoke-DrivesRun { Set-DrivesPlain; $global:HVNew.Drives.Disks[1].Stale = $true }
        $row.Detail | Should -Match '\A4 data drive\(s\) of AZN-01 are empty; 4 drive\(s\) can be pooled;'
    }

    # Given a new system whose four data drives carry a partition, and two volumes that other systems lend it, over iSCSI and
    # over Fibre Channel, each with a partition too; When task 14.8 reads it; Then the four data drives are counted and named
    # as holding a volume, and the two lent ones are neither; So that the check never sends a person to clear a disk that
    # belongs to others; As measured by what the read gives back.
    It 'S-NEW-24: a disk that another system lends is not judged by the check of the new system' {
        Set-DrivesPlain
        $global:HVNew.Drives.Disks += (New-HVNewDisk -Number 8 -Bus 'iSCSI' -Model 'EXAMPLE LUN')
        $global:HVNew.Drives.Disks += (New-HVNewDisk -Number 9 -Bus 'Fibre Channel' -Model 'EXAMPLE LUN')
        $read = Invoke-HVNewStore -Text "$script:NewVerifyRead"
        "$($read.Data)|$(@($read.Others) -join ',')" | Should -Be '4|0,1,2,3'
    }

    # Given the question of task 14.7 standing open; When meanwhile the server joins a cluster (seen by the read after the
    # yes, or only by the clearing itself), or a drive of the table becomes the disk of the system (seen by the read, or
    # only by the clearing), and the service tag is typed then; Then the task fails with the reason, and the pool of the
    # running cluster and the disk of the system hold what they held; So that a yes that is hours old never erases what is
    # in use now; As measured by the rows, the drives that were cleared and the pool.
    It 'S-NEW-22: what changed while the question stood open is read again after the yes: a node of a cluster is never cleared' {
        $join = { $global:HVNew.Drives.Cluster = 'AZL-CLU01'; $global:HVNew.Drives.Service = 'Running'; $global:HVNew.Drives.Database = $true }
        $row = Invoke-DrivesRun { $global:HVNew.OnDrives[2] = $join }
        Get-DrivesEnd $row | Should -Be 'FAIL||SU1_Pool'
        $row.Detail | Should -Match 'AZN-01 is no system that was just installed: it is a node of the cluster AZL-CLU01.*Its drives are not cleared'
        @($global:HVNew.Calls) | Should -Not -Contain 'clear'
        $row = Invoke-DrivesRun { $global:HVNew.OnClear = $join }
        Get-DrivesEnd $row | Should -Be 'FAIL||SU1_Pool'
        $row.Detail | Should -Match 'the server is a node of a cluster now: nothing is cleared'
        $system = { foreach ($d in $global:HVNew.Drives.Disks) { $d.System = $d.Boot = ($d.Number -eq 2) } }
        $row = Invoke-DrivesRun { Set-DrivesPlain; $global:HVNew.OnDrives[2] = $system }
        Get-DrivesEnd $row | Should -Be 'FAIL||'
        $row.Detail | Should -Match 'disk 2 of AZN-01 changed since the question: it is gone, or no data drive any more\. Nothing is cleared'
        $row = Invoke-DrivesRun { Set-DrivesPlain; $global:HVNew.OnClear = $system }
        Get-DrivesEnd $row | Should -Be 'FAIL|0,1,3|'
    }

    # Given four data drives in the pool of an old cluster; When task 14.7 asks its question; Then the table of the drives,
    # each with its size, model, bus and what is on it, stands on the console before the question, and the command names
    # this server; So that the person says yes to drives that they have seen; As measured by the order of the lines on the
    # console.
    It 'S-NEW-23: the table of the drives stands above the question that clears them' {
        $row = Invoke-DrivesRun
        $row.Result | Should -Be 'OK'
        $all = @($global:HVConsole | ForEach-Object { "$_" -split "`r?`n" })
        $rows = @(0..($all.Count - 1) | Where-Object { $all[$_] -match '^\s+[0-3]\s+1490 GB\s+EXAMPLE SSD 1600\s+SAS\s+in the pool SU1_Pool' })
        $asked = @(0..($all.Count - 1) | Where-Object { $all[$_] -match 'Clear the 4 data drive\(s\) of AZN-01 \(service tag ABC1231\)\?' })
        "$($rows.Count)|$($asked.Count -gt 0)|$($rows[-1] -lt $asked[0])" | Should -Be '4|True|True'
        $all -join ' ' | Should -Match 'Clear-Disk -RemoveData -RemoveOEM \(on AZN-01, each drive by its unique id\)'
    }
}

Describe 'Step 14, task 14.7: the old cluster is asked before the drives of its node are cleared' {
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
        $global:HVOldCluster = @{ Asked = [System.Collections.Generic.List[string]]::new(); State = 'Online' }
        Mock Get-ChapterTwoClusterNames { @{ Name = 'AZL-OLD'; Place = 'OU=Old,DC=corp,DC=example' } }
        Mock Get-ChapterTwoClusterNodeGuesses { @('OLD-N1', 'OLD-N2') }
        Mock Find-ChapterTwoClusterNode { @($Guesses)[0] }
        Install-HVOldNodeMocks -Tags @{ 'OLD-N1' = 'ABC1231'; 'OLD-N2' = 'ABC1239' }
        Mock Get-ChapterTwoDrainCluster {
            $global:HVOldCluster.Asked.Add("$Node")
            return @{ Volumes = @(@{ Name = 'Volume1'; State = $global:HVOldCluster.State }); Disks = @(@{ Name = 'Volume1'; Health = 'Warning' }) }
        }
        # Task 14.7 for server 1 of the two, with the names that were noted; the state of the volume of the old cluster.
        function script:Invoke-OldRun {
            param([System.Collections.IDictionary]$Names = @{}, [string]$State = 'Online')
            Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = $Names } })
            $global:HVOldCluster.Asked.Clear(); $global:HVOldCluster.State = $State
            $global:HVLines.Clear(); $global:HVConsole.Clear(); $global:HVAnswers.Clear()
            Set-HVIdrac
            Set-HVNewSystem
            $run = Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.7' -Answers '1', 'y', 'root', 'ABC1231'
            return @($run.Rows | Where-Object { $_.Id -eq '14.7' })[0]
        }
        function script:Get-OldText { return ((@($global:HVLines) + @($global:HVConsole)) -join ' ') -replace '\s+', ' ' }
    }

    # Given a node that this wizard holds paused, and a server whose name was noted as a full DNS name; then a server
    # whose name nobody noted; then such a server while the paused node is noted as another server of the plan; and
    # then a file of the pause records that cannot be read; When task 14.7 is reached; Then in the first two the old
    # cluster is asked through its other node, the second says that the server may be the paused node, and with a volume
    # that is not online nothing is cleared, and the row says who paused the node; in the third it is not asked, and the
    # drives are cleared; in the fourth the step ends at task 14.1; So that the last good copy of a volume is never cleared because of
    # how a name was noted; As measured by the rows, the words, the node that was asked and the drives that were cleared.
    It 'S-NEW-19: the old cluster is asked before the drives are cleared, however the name of the server was noted' {
        Set-HVNewPaused
        $full = @{ '1' = 'old-n1.corp.example' }
        $bad = Invoke-OldRun -Names $full -State 'Offline'
        "$($bad.Result)|$(@($global:HVNew.Cleared).Count)|$($global:HVOldCluster.Asked -join '+')" | Should -Be 'FAIL|0|OLD-N2'
        $said = 'this server was the node OLD-N1 of the cluster AZL-OLD \(this wizard paused it on \S+\), and its volume\(s\) Volume1 are not online'
        $bad.Detail | Should -Match $said
        Set-HVNewPaused -Found
        $said = 'the cluster AZL-OLD \(step 11 found it paused on \S+, not by this wizard\), and its volume\(s\) Volume1 are not online'
        (Invoke-OldRun -Names $full -State 'Offline').Detail | Should -Match $said
        Set-HVNewPaused
        (Invoke-OldRun -Names $full).Result | Should -Be 'OK'
        $said = 'These drives were the share of OLD-N1 in the storage of the cluster AZL-OLD\. Read now, .* its 1 volume\(s\) are online there\.'
        Get-OldText | Should -Match $said
        $bad = Invoke-OldRun -State 'Offline'
        "$($bad.Result)|$(@($global:HVNew.Cleared).Count)|$($global:HVOldCluster.Asked -join '+')" | Should -Be 'FAIL|0|OLD-N2'
        $bad.Detail | Should -Match 'nobody noted the name of this server, so it may be the node OLD-N1 of the cluster AZL-OLD.*Nothing is cleared'
        (Invoke-OldRun).Result | Should -Be 'OK'
        Get-OldText | Should -Match 'its drives may be the share of OLD-N1 in the storage of the cluster AZL-OLD\.'
        $global:HVOldTags['OLD-N1'] = 'ABC1232'
        $other = Invoke-OldRun -Names @{ '2' = 'OLD-N1' } -State 'Offline'
        $global:HVOldTags['OLD-N1'] = 'ABC1231'
        "$($other.Result)|$(@($global:HVNew.Cleared).Count)|$($global:HVOldCluster.Asked.Count)" | Should -Be 'OK|4|0'
        [System.IO.File]::WriteAllText((Get-ChapterTwoDrainRecordPath), 'no record of this wizard')
        $lost = Invoke-OldRun -Names $full
        "$($lost.Result)|$(@($global:HVNew.Cleared).Count)" | Should -Be 'LEFT|0'
        Get-OldText | Should -Match 'nobody knows whether AZN-01 \(service tag ABC1231\) is still needed: .* cannot be read as the records of this wizard'
    }
}
