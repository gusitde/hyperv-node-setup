# Step 14 of chapter 2, task 14.7 for real: each guard of the clearing on its own. The script that clears the drives looks once
# more, at the last moment: is the server a node of a cluster by now (S-NEW-28), are all drives of a pool in this server among the
# ones that were asked about (S-NEW-29), and is a disk the one that Windows started from, or the one with its start files
# (S-NEW-30). Chapter2.NewSystemDrives.Tests.ps1 sets these marks together; here each stands alone. The scripts of the task run
# against the stand-in of Helpers/Extra.NewDrives.ps1: no test reaches a real server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # Task 14.7 on the world that the block changed, answered with the service tag of the server.
    function script:Invoke-GuardDrives {
        param([scriptblock]$Change = {})
        Set-HVIdrac
        Set-HVNewSystem
        $null = & $Change
        $global:HVAnswers.Clear()
        $run = Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.7' -Answers 'y', 'root', 'ABC1231'
        return @($run.Rows | Where-Object { $_.Id -eq '14.7' })[0]
    }
    # The result of a run, the drives that were cleared and the pools that are there after it, as one text.
    function script:Get-GuardEnd {
        param($Row)
        return "$($Row.Result)|$(@($global:HVNew.Cleared) -join ',')|$(@($global:HVNew.Drives.Pools) -join ',')"
    }
    # Four data drives that belong to no pool, next to the disks of the system.
    function script:Set-GuardPlain {
        $global:HVNew.Drives.Disks = @(0..3 | ForEach-Object { New-HVNewDisk -Number $_ }) + @($global:HVNew.Drives.Disks | Where-Object { $_.Number -ge 4 })
        $global:HVNew.Drives.Pools = @()
        $global:HVNew.Drives.Spaces = @()
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVIdrac, HVInstall, HVNew, HVServers, HVServerReads -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 14, task 14.7: each guard of the clearing on its own' {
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

    # Given a new system with the drives of an old pool, which becomes a node of a cluster after the question was answered: once only
    # the database of a cluster is there, once only its service runs; When the clearing starts; Then it refuses each time, no drive is
    # cleared and the pool is still there; So that the drives of a cluster at work are never cleared, whichever mark shows first; As
    # measured by the row, the drives and the pools.
    It 'S-NEW-28: the clearing refuses a node of a cluster by its database alone, and by its running service alone' {
        foreach ($mark in 'Database', 'Service') {
            $row = Invoke-GuardDrives {
                if ($mark -eq 'Database') { $global:HVNew.OnClear = { $global:HVNew.Drives.Database = $true } }
                else { $global:HVNew.OnClear = { $global:HVNew.Drives.Service = 'Running' } }
            }
            Get-GuardEnd $row | Should -Be 'FAIL||SU1_Pool' -Because $mark
            $row.Detail | Should -Match 'the server is a node of a cluster now: nothing is cleared' -Because $mark
        }
    }

    # Given the drives of an old pool, of which Windows names none any more at the moment of the clearing; When the clearing runs;
    # Then the pool stays, with its virtual disks, no drive is cleared, and the row says FAIL; So that a pool is never removed that
    # nobody can say belongs to the drives that were asked about; As measured by the row, the drives and the pools.
    It 'S-NEW-29: a pool of which no drive can be named when the clearing runs is not removed' {
        $row = Invoke-GuardDrives { $global:HVNew.OnClear = { $global:HVNew.PoolNames = @() } }
        Get-GuardEnd $row | Should -Be 'FAIL||SU1_Pool'
    }

    # Given four data drives, of which one is the disk that Windows started from and another one the disk with its start files; then,
    # in runs of their own, a drive that carries only one of the two marks, and only when the clearing itself looks; When the drives
    # are cleared; Then neither disk is on the list, and the clearing leaves out a disk with either mark; So that the wizard never
    # clears the system that it speaks to, also when Windows lies on two disks; As measured by the drives that were cleared.
    It 'S-NEW-30: the disk that Windows started from and the disk with its start files are left out, each by its own mark' {
        $row = Invoke-GuardDrives { Set-GuardPlain; foreach ($d in $global:HVNew.Drives.Disks) { $d.Boot = ($d.Number -eq 0); $d.System = ($d.Number -eq 1) } }
        "$($row.Result) | $($row.Detail)" | Should -Match '\AOK \| 2 data drive\(s\) of AZN-01 are empty'
        @($global:HVNew.Cleared) -join ',' | Should -Be '2,3'
        $null = Invoke-GuardDrives { Set-GuardPlain; $global:HVNew.OnClear = { foreach ($d in $global:HVNew.Drives.Disks) { $d.Boot = ($d.Number -eq 2) } } }
        @($global:HVNew.Cleared) -join ',' | Should -Be '0,1,3' -Because 'drive 2 is the one that Windows started from'
        $null = Invoke-GuardDrives { Set-GuardPlain; $global:HVNew.OnClear = { foreach ($d in $global:HVNew.Drives.Disks) { $d.System = ($d.Number -eq 2) } } }
        @($global:HVNew.Cleared) -join ',' | Should -Be '0,1,3' -Because 'drive 2 is the one with the start files'
    }
}
