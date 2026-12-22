# Step 14 of chapter 2, task 14.7 for real, where the clearing does not go as planned: Windows refuses, a drive goes
# away, or the numbers of the drives change (S-NEW-17, S-NEW-18). The scripts of the task run against the stand-in of
# Helpers/Extra.NewDrives.ps1, which answers as Windows did with real pools: no test reaches a real server.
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
}
AfterAll {
    Remove-Variable -Name HVWho, HVIdrac, HVInstall, HVNew, HVServers, HVServerReads -Scope Global -ErrorAction SilentlyContinue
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
