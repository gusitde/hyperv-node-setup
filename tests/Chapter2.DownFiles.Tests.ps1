# Step 17 of chapter 2, task 17.2 for real: what is still stored on the old servers is shown before anybody agrees that it is erased
# (S-DOWN-04, and the lines U-1 to U-3 of S-DOWN-41 and S-DOWN-42). The walk of one volume is in Chapter2.DownFilesWalk.Tests.ps1, what the
# servers say of their volumes in Chapter2.DownFilesRead.Tests.ps1, the yes in Chapter2.DownFilesYes.Tests.ps1 and the backup in
# Chapter2.DownBackup.Tests.ps1. The stand-in: Helpers/Extra.DownFiles.ps1. No test reaches a server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Day = [DateTime]::Now.AddDays(-11).ToString('yyyy-MM-dd')
    $script:Backup = @('Weekly job on share Backup2', 'none', 'APP-VM-03', $script:Day)
    # Task 17.2 with these answers: its exit code, its row, the lines that it said as one text, and the page as it stood on the console.
    function script:Invoke-FilesRun {
        param([string[]]$Answers)
        foreach ($list in $global:HVAnswers, $global:HVLines, $global:HVConsole, $global:HVPrompts, $global:HVOldFiles.Asked) { $list.Clear() }
        $run = Invoke-HVEntryRun -Key 17 -Ids '17.2' -Answers $Answers
        return @{ Exit = $run.Exit; Row = @($run.Rows | Where-Object { $_.Id -eq '17.2' })[0]; Said = (($global:HVLines -join ' ') -replace '\s+', ' ')
            Page = ($global:HVConsole -join "`n") }
    }
    # Whether these texts stand on the page, one below the other.
    function script:Test-PageOrder {
        param([string]$Page, [string[]]$Texts)
        $last = -1
        foreach ($text in $Texts) {
            $at = $Page.IndexOf($text)
            if ($at -le $last) { return "'$text' is missing, or stands too early" }
            $last = $at
        }
        return 'in order'
    }
    function script:Get-ListNow { return (Read-GuardFile -Kind 'takedown') }
}
AfterAll { Remove-Variable -Name 'HVOldFiles', 'HVOldVolume' -Scope Global -ErrorAction SilentlyContinue; Restore-HVEnvironment }

Describe 'Step 17, task 17.2: what is still stored on the old servers' {
    BeforeEach { Reset-HV; Install-HVMocks; Set-HVOldWorld; Install-HVOldFilesMocks; Set-HVOldRecords }

    # Given shared volumes with one file that no record explains and two kept files, one file on the system drive of a node, one cluster disk
    # that is no shared volume, and one volume that cannot be read; When task 17.2 lists them, once with yes typed and once without, the second
    # time with every volume read; Then both unexplained files and the disk stand first and the volume reads NOT CHECKED, and in both runs 17.4,
    # 17.5 and 17.6 are left out; So that nobody loses a file that he was not shown, and nothing goes on after a no; As measured by the order
    # of the lines, the file of the system drive in the list, the reason that names the volume or the missing yes, the lines that task 17.6
    # reads, no release, and no script on a server but the three that read.
    It 'S-DOWN-04: what nobody explains stands first, a volume that was not read is NOT CHECKED, and without a yes nothing goes on' {
        $global:HVOldFiles.Fails['*|\\?\C:\ClusterStorage\Volume2\'] = 'The device is not ready.'
        $run = Invoke-FilesRun -Answers (@('yes') + $script:Backup)
        $run.Exit | Should -Be 1
        $run.Row.Result | Should -Be 'GAPS'
        $run.Row.Detail | Should -Be '1 of 3 lines are OK; NOT CHECKED: U-1, U-2'
        $order = 'Cluster Disk 2 is a cluster disk and no shared volume', 'E:\Scans\scan-2025.tar', 'C:\ClusterStorage\Volume1\Exports\customers.bak',
            'C:\Temp\notes.txt', 'OLD FILES THAT MOVES KEPT', 'PAYROLL-01.vhdx', 'APP-VM-03.vhdx', 'EVERY VOLUME', 'WHAT WAS NOT READ'
        Test-PageOrder -Page $run.Page -Texts $order | Should -Be 'in order'
        $run.Page | Should -Match '300\.0 GB 2026-09-03 00:00 shared +C:\\ClusterStorage\\Volume1\\Exports\\customers\.bak'
        $run.Said | Should -Match 'WARN U-1 NOT CHECKED: 1 not read: C:\\ClusterStorage\\Volume2: it was not read \(AZL-N1: The device is not ready\)\.'
        $run.Said | Should -Match 'WARN U-2 NOT CHECKED: yes was typed by CORP\\hvadmin on .* for 5 files, 505\.0 GB, but not all was read: C:\\Clu'
        $run.Said | Should -Match 'Until all three lines are OK, tasks 17\.4, 17\.5 and 17\.6 are left out\.'
        @((Get-DownRun -Ctx @{}).FileLines | ForEach-Object { "$($_.Id) $($_.Result)" }) | Should -Be @('U-1 NOT CHECKED', 'U-2 NOT CHECKED', 'U-3 OK')
        $global:HVOldFiles.Fails.Clear()
        $no = Invoke-FilesRun -Answers (@('no') + $script:Backup)
        $no.Exit | Should -Be 1
        $no.Row.Detail | Should -Be '2 of 3 lines are OK; MISSING: U-2'
        $no.Said | Should -Match 'FAIL U-2 MISSING: nobody typed yes for these files\.'
        $no.Said | Should -Match 'No yes was typed: nothing may be erased yet\..* The yes of the earlier run is taken back\.'
        (Get-ListNow)['files'].yes | Should -BeNullOrEmpty
        (Get-ListNow)['released'] | Should -BeNullOrEmpty
        @(Get-HVChangeCalls).Count | Should -Be 0
        @($global:HVOldFiles.Asked | Where-Object { $_ -notmatch '\AAZL-N[12] (cluster|node|walk .*)\z' }).Count | Should -Be 0
    }

    # Given the same servers with every volume read; When yes is typed and the backup is named; Then the three lines are OK, the list holds what was
    # read and who said yes, and the page names what was not looked at; So that task 17.6 can go on, and a person can read later what was
    # agreed to; As measured by the row, the lines, the section files, and the width of the console.
    It 'S-DOWN-04: with every volume read, a yes and a restored backup the three lines are OK, and the list says what was agreed to' {
        $run = Invoke-FilesRun -Answers (@('yes') + $script:Backup)
        $run.Exit | Should -Be 0
        $run.Row.Detail | Should -Be '3 of 3 lines are OK'
        $run.Said | Should -Match ('OK U-1 9 volume\(s\) on 2 server\(s\), without the Windows folders: no record of a move explains 3 files, 305\.0 GB; ' +
            'moves kept 2 files, 200\.0 GB\. What was not looked at is named on the page of task 17\.2: 3 thing\(s\)\.')
        $run.Said | Should -Match 'OK U-2 yes was typed by CORP\\hvadmin on \d{4}-\d\d-\d\d \d\d:\d\d UTC for 5 files, 505\.0 GB\.'
        $run.Said | Should -Not -Match 'tasks 17\.4, 17\.5 and 17\.6 are left out'
        $files = (Get-ListNow)['files']
        "$($files.unexplained) $($files.kept) $($files.bytes) $($files.disks) $($files.shares) $($files.system)" | Should -Be '3 2 542239623168 1 0 6'
        @($files.unread).Count | Should -Be 0
        "$($files.yes.by) $($files.yes.count) $($files.yes.bytes)" | Should -Be 'CORP\hvadmin 5 542239623168'
        $run.Page | Should -Match 'C:\\Windows of AZL-N2: the Windows folder itself\.'
        $run.Page | Should -Match 'AZL-N3: it is a node of the new cluster now, so it is not asked\.'
        @($global:HVOldFiles.Asked | Where-Object { $_ -match 'AZL-N3' }).Count | Should -Be 0
        @($run.Page -split "`r?`n" | Where-Object { $_.Length -gt 104 }).Count | Should -Be 0
    }

    # Given a shared volume of which one folder is closed, and then one whose read is not over when its time is; When the volumes are read; Then
    # U-1 is NOT CHECKED both times and names the volume, the folder and the reason; So that nobody takes what was read for all there is; As
    # measured by U-1, the row of the volume, and what the yes is said not to cover.
    It 'S-DOWN-41: a closed folder, or a read that ran out of time, makes U-1 NOT CHECKED with the name of the volume' {
        $global:HVOldFiles.Closed['*|\\?\C:\ClusterStorage\Volume1\'] = @('Exports')
        $run = Invoke-FilesRun -Answers (@('yes') + $script:Backup)
        $run.Said | Should -Match ('U-1 NOT CHECKED: 1 not read: C:\\ClusterStorage\\Volume1: 1 folder\(s\) could not be opened: ' +
            'C:\\ClusterStorage\\Volume1\\Exports \(Access to the path .* is denied\)\.')
        $run.Page | Should -Match 'C:\\ClusterStorage\\Volume1 +0 files, 0 KB +2 files, 200\.0 GB +0 files, 0 KB +NOT CHECKED'
        ($run.Page -replace '\s+', ' ') | Should -Match 'NOT CHECKED, so a yes does not cover it: C:\\ClusterStorage\\Volume1: 1 folder'
        $global:HVOldFiles.Closed.Clear()
        $script:DownFileMinutes = -1
        try { $late = Invoke-FilesRun -Answers (@('yes') + $script:Backup) } finally { $script:DownFileMinutes = 30 }
        $late.Said | Should -Match 'U-1 NOT CHECKED: 5 not read: the cluster disk Cluster Disk 2: the read was ended after -1 minutes, with 0 files counted'
        $late.Row.Detail | Should -Be '1 of 3 lines are OK; NOT CHECKED: U-1, U-2'
    }

    # Given a shared volume that the server which owns it cannot read now, while another one can, and a link on a volume; When the volumes are
    # read; Then it is read through the other server and counts as read, and the link is named and not followed; So that one server that
    # stumbles does not hide what is there, and no file counts twice; As measured by the servers that were asked, and by U-1.
    It 'S-DOWN-41: a shared volume is read through another server when its owner cannot, and a link is named' {
        $global:HVOldFiles.Fails['AZL-N2|\\?\C:\ClusterStorage\Volume2\'] = 'The device is not ready.'
        Set-HVOldFiles '*' 'C:\ClusterStorage\Volume2\' @('Data\list.csv|1024|2026-03-01', 'Data\elsewhere|link')
        $run = Invoke-FilesRun -Answers (@('yes') + $script:Backup)
        $run.Row.Detail | Should -Be '3 of 3 lines are OK'
        @($global:HVOldFiles.Asked | Where-Object { $_ -match 'Volume2' }) |
            Should -Be @('AZL-N2 walk \\?\C:\ClusterStorage\Volume2\', 'AZL-N1 walk \\?\C:\ClusterStorage\Volume2\')
        $run.Said | Should -Match 'INFO C:\\ClusterStorage\\Volume2: 1 link\(s\) to another place: C:\\ClusterStorage\\Volume2\\Data\\elsewhere\.'
    }

    # Given a drive with programs of which one holds a virtual disk and another a file of 2 GB, a closed folder of Windows, and a start partition that
    # cannot be opened; When the drive is read; Then the virtual disk stands in the list like any other file, the big file stands there as one of a
    # program, the rest is one sum, and the folder and the partition are named as not looked at while U-1 stays OK; So that a file of a person is
    # not lost among those of Windows, and what every server closes does not stop the work for ever; As measured by the list and by U-1.
    It 'S-DOWN-42: a virtual disk and a big file among programs are listed, and what Windows closes is named without stopping the work' {
        $global:HVOldFiles.Files['AZL-N1|\\?\C:\'] += @('Program Files\Agent\golden.vhdx|10737418240|2026-04-01',
            'ProgramData\Store\data.db|2147483648|2026-04-02', 'System Volume Information\tracking.log|20480|2026-04-03')
        $global:HVOldFiles.Closed['AZL-N1|\\?\C:\'] = @('System Volume Information')
        $global:HVOldFiles.Fails['AZL-N1|\\?\Volume{efi-AZL-N1}\'] = 'Access is denied.'
        $run = Invoke-FilesRun -Answers (@('yes') + $script:Backup)
        $run.Row.Detail | Should -Be '3 of 3 lines are OK'
        $run.Page | Should -Match '10\.0 GB +2026-04-01 00:00 AZL-N1 +C:\\Program Files\\Agent\\golden\.vhdx'
        $run.Page | Should -Match '2\.0 GB +2026-04-02 00:00 AZL-N1, a program +C:\\ProgramData\\Store\\data\.db'
        $run.Page | Should -Match 'C: of AZL-N1 +1 file, 10\.0 GB +0 files, 0 KB +2 files, 2\.0 GB +but for 1 closed folder\(s\) of Windows'
        $run.Said | Should -Match 'Of Windows and of programs are these folders: Program Files; ProgramData; System Volume Information\. What somebody keeps'
        $run.Page | Should -Match 'the start partition \(EFI\) of AZL-N1 +not looked at'
        $run.Said | Should -Match 'the start partition \(EFI\) of AZL-N1: it was not read \(AZL-N1: Access is denied\)\.'
        $run.Said | Should -Match 'C: of AZL-N1: 1 folder\(s\) of Windows or of a program, closed to this account: C:\\System Volume Information\.'
    }

    # Given two servers with file shares and encrypted volumes, and one of them that does not say its shares; When task 17.2 runs; Then every share
    # is named with its servers and its folder, the encrypted volumes are named with the command that shows their keys, no key is asked for,
    # and the shares that were not read make U-1 NOT CHECKED; So that a person knows who may still come for a file and what he must keep to
    # read an old drive; As measured by the page, U-1, and the scripts, in which no command of BitLocker stands.
    It 'S-DOWN-42: the file shares and the encrypted volumes are named, and no key is read' {
        $nodes = $global:HVOldFiles.Nodes
        $nodes['AZL-N1'].Shares = @(@{ Name = 'Scans'; Path = 'E:\Scans' }, @{ Name = 'Homes'; Path = 'C:\ClusterStorage\Volume1\Homes' })
        $nodes['AZL-N2'].Shares = @(@{ Name = 'Homes'; Path = 'C:\ClusterStorage\Volume1\Homes' })
        $nodes['AZL-N1'].Locks = @('\\?\Volume{shared-1}\', '\\?\Volume{windows-AZL-N1}\')
        $run = Invoke-FilesRun -Answers (@('yes') + $script:Backup)
        $run.Row.Detail | Should -Be '3 of 3 lines are OK'
        $run.Page | Should -Match 'Homes +AZL-N1, AZL-N2 +C:\\ClusterStorage\\Volume1\\Homes'
        $run.Page | Should -Match 'Scans +AZL-N1 +E:\\Scans'
        (Get-ListNow)['files'].shares | Should -Be 2
        $run.Said | Should -Match 'Encrypted with BitLocker: C: of AZL-N1; C:\\ClusterStorage\\Volume1\. A drive of them can be read outside'
        $run.Page | Should -Match "\(Get-BitLockerVolume -MountPoint 'C:'\)\.KeyProtector"
        "$script:DownFileClusterRead $script:DownFileNodeRead $script:DownFileWalk" | Should -Not -Match 'BitLocker|KeyProtector|RecoveryKey|Password'
        $nodes['AZL-N2'].SharesWhy = 'The service has not been started.'
        $half = Invoke-FilesRun -Answers (@('yes') + $script:Backup)
        $half.Said | Should -Match 'U-1 NOT CHECKED: 1 not read: AZL-N2: its file shares were not read \(The service has not been started\)\.'
    }
}
