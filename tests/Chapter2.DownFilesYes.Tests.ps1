# Step 17 of chapter 2, task 17.2: the typed yes, and for how long it counts (S-DOWN-46, S-DOWN-47). It covers the files that were there when
# it was typed. Task 17.6 reads all of it again before it releases a server: a file that came, was changed, went away or was exchanged since
# makes line U-2 MISSING. The stand-in: Helpers/Extra.DownFiles.ps1. No test reaches a server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Day = [DateTime]::Now.AddDays(-11).ToString('yyyy-MM-dd')
    $script:Backup = @('Weekly job on share Backup2', 'none', 'APP-VM-03', $script:Day)
    $script:One = '*|\\?\C:\ClusterStorage\Volume1\'; $script:Two = '*|\\?\C:\ClusterStorage\Volume2\'; $script:Drive = 'AZL-N2|\\?\C:\'
    # Task 17.2 with this answer to the question about the files, and the usual ones about the backup.
    function script:Invoke-YesRun {
        param([string[]]$Answers = (@('yes') + $script:Backup))
        foreach ($list in $global:HVAnswers, $global:HVLines, $global:HVConsole, $global:HVPrompts, $global:HVOldFiles.Asked) { $list.Clear() }
        $run = Invoke-HVEntryRun -Key 17 -Ids '17.2' -Answers $Answers
        return @{ Exit = $run.Exit; Row = @($run.Rows)[0]; Page = (($global:HVConsole -join ' ') -replace '\s+', ' ') }
    }
    # The line U-2 as task 17.6 reads it: everything is read again, and nothing is asked.
    function script:Get-YesLine {
        $line = @(Get-DownFileLines -Ctx @{} | Where-Object { $_.Id -eq 'U-2' })[0]
        return "$($line.Result): $($line.Found)"
    }
    # A time some minutes from now, or from an hour of the past ($Hours below 0).
    function script:Get-YesTime { param([double]$Hours = 0.05) return [DateTime]::UtcNow.AddHours($Hours).ToString('yyyy-MM-ddTHH:mm:ssZ') }
    function script:Get-YesFile { return [System.IO.File]::ReadAllText((Get-GuardFilePath -Kind 'takedown')) }
}
AfterAll { Remove-Variable -Name 'HVOldFiles', 'HVOldVolume' -Scope Global -ErrorAction SilentlyContinue; Restore-HVEnvironment }

Describe 'Step 17, task 17.2: the typed yes' {
    BeforeEach { Reset-HV; Install-HVMocks; Set-HVOldWorld; Install-HVOldFilesMocks; Set-HVOldRecords }

    # Given a yes that was typed, and every volume as it was then; When everything is read again; Then the yes counts and says who typed it, when
    # and for how much; a file that came, one that was written since, one that was exchanged for another of the same size, one that went away and one
    # that was moved in with its old date make the line MISSING, each with the name of its volume; So that nothing is erased that nobody agreed
    # to; As measured by U-2 after each change.
    It 'S-DOWN-46: a yes counts while the files are the same, and not for one that came, was changed, was exchanged or went away' {
        $null = Invoke-YesRun
        $files = $global:HVOldFiles.Files
        $was = @($files[$script:One])
        Get-YesLine | Should -Match ('\AOK: yes was typed by CORP\\hvadmin on [\d :-]+ UTC for 5 files, 505\.0 GB\. Since then no file came, changed ' +
            'or went away, but for logs and what is of Windows and of programs\z')
        $files[$script:One] = $was + "Exports\new.bak|10|$(Get-YesTime)"
        Get-YesLine | Should -Match ('\AMISSING: yes was typed by .+, but C:\\ClusterStorage\\Volume1: 1 of its files came or were written since ' +
            '\(C:\\ClusterStorage\\Volume1\\Exports\\new\.bak\)\z')
        $files[$script:One] = @($was -replace '2026-09-03', (Get-YesTime))
        Get-YesLine | Should -Match '1 of its files came or were written since \(C:\\ClusterStorage\\Volume1\\Exports\\customers\.bak\)'
        $files[$script:One] = @($was -replace '2026-09-03', '2026-09-04')
        Get-YesLine | Should -Match 'Volume1: its files are not the same \(then 3 files, 500\.0 GB; now 3 files, 500\.0 GB\): some went away, or were exchanged'
        $files[$script:One] = @($was | Select-Object -Skip 1)
        Get-YesLine | Should -Match 'Volume1: its files are not the same \(then 3 files, 500\.0 GB; now 2 files, 200\.0 GB\)'
        $files[$script:One] = $was + 'Exports\older.bak|10|2026-01-05'
        Get-YesLine | Should -Match '\AMISSING: .*Volume1: its files are not the same \(then 3 files, 500\.0 GB; now 4 files, 500\.0 GB\)'
        $files[$script:One] = $was
        Get-YesLine | Should -Match '\AOK: '
    }

    # Given a yes that was typed; When a log has grown and a program has written in its own folder since, when a volume is there that was not there then
    # or one is gone, and when a volume cannot be read; Then the first two change nothing, the new volume and the one that is gone make the line
    # MISSING, and the volume that is not read makes it NOT CHECKED; So that a yes does not end by itself every hour, and never covers what it was
    # not asked for; As measured by U-2.
    It 'S-DOWN-46: a log that grows ends no yes, a volume that is new does, and one that is not read leaves it open' {
        $global:HVOldFiles.Files[$script:One] += @('Logs\copy.log|10|2026-05-05')
        $null = Invoke-YesRun
        $global:HVOldFiles.Files[$script:One] = @($global:HVOldFiles.Files[$script:One] -replace 'copy\.log\|10\|2026-05-05', "copy.log|20|$(Get-YesTime)")
        $global:HVOldFiles.Files[$script:Drive] += "ProgramData\Agent\state.db|10|$(Get-YesTime)"
        Get-YesLine | Should -Match '\AOK: '
        $global:HVOldFiles.Fails[$script:Two] = 'The device is not ready.'
        Get-YesLine | Should -Match '\ANOT CHECKED: yes was typed by .+, but not all was read: C:\\ClusterStorage\\Volume2: it was not read'
        $global:HVOldFiles.Fails.Clear()
        Add-HVOldDisk -Node 'AZL-N2' -Number '4' -Id '{disk-4}' -Letter 'D' -Label 'Tools'
        Set-HVOldFiles 'AZL-N2' 'D:\' @('old.txt|10|2026-01-01')
        Get-YesLine | Should -Match '\AMISSING: yes was typed by .+, but D: of AZL-N2 was no part of it\z'
        $null = Invoke-YesRun
        Get-YesLine | Should -Match '\AOK: '
        $seen = $global:HVOldFiles.Nodes['AZL-N2']; $seen.Volumes = @($seen.Volumes | Where-Object { $_.Letter -ne 'D' })
        Get-YesLine | Should -Match '\AMISSING: yes was typed by .+, but D: of AZL-N2: the volume was there then, and is gone\z'
        $global:HVOldFiles.Fails[$script:Two] = 'The device is not ready.'
        Get-YesLine | Should -Match '\ANOT CHECKED: ' -Because 'what cannot be read may be there still'
    }

    # Given a system drive with a folder in which somebody wrote in the hours before the yes; When something small is written there after it, and then a
    # virtual disk comes; Then the small file changes nothing and the page names the folder that is not compared, and the virtual disk makes the
    # line MISSING; So that a yes can be kept at all on a server that runs, and a disk of a VM is never erased unseen; As measured by U-2.
    It 'S-DOWN-46: a folder that somebody writes to all the time is named and not compared, but a virtual disk in it is' {
        $global:HVOldFiles.Files[$script:Drive] += "Users\hvadmin\Desktop\notes.txt|10|$(Get-YesTime -Hours -3)"
        $run = Invoke-YesRun
        $loud = 'Not compared, because something writes there all the time: C:\\Users\\hvadmin on AZL-N2'
        $run.Page | Should -Match "OK U-2 yes was typed by .+ for 6 files, 505\.0 GB\. $loud"
        $global:HVOldFiles.Files[$script:Drive] += "Users\hvadmin\Desktop\more.txt|10|$(Get-YesTime)"
        Get-YesLine | Should -Match "\AOK: .+\. $loud\z"
        $global:HVOldFiles.Files[$script:Drive] += "Users\hvadmin\golden.vhdx|10|$(Get-YesTime)"
        Get-YesLine | Should -Match '\AMISSING: .+C: of AZL-N2: 1 of its files came or were written since \(C:\\Users\\hvadmin\\golden\.vhdx\)'
    }

    # Given an earlier yes, and a file that came since; When the task runs again and the question is answered with y, and then once more with yes; Then the
    # question says who agreed before and what came since, the y takes that yes back, and the new yes covers the new file; So that the last word
    # of a person counts, and he sees what is new; As measured by the question, the list and U-2.
    It 'S-DOWN-47: the question names the earlier yes and what came since, anything but yes takes it back, and a new yes covers it' {
        $null = Invoke-YesRun
        $global:HVOldFiles.Files[$script:One] += "Exports\new.bak|10|$(Get-YesTime)"
        $run = Invoke-YesRun -Answers (@('y') + $script:Backup)
        $run.Page | Should -Match ('In an earlier run yes was typed by CORP\\hvadmin on .+ UTC for 5 files, 505\.0 GB\. Type yes again to keep it: anything ' +
            'else takes it back\. That yes does not cover what is there now: C:\\ClusterStorage\\Volume1: 1 of its files came')
        $run.Page | Should -Match 'No yes was typed: .+ The yes of the earlier run is taken back\.'
        $run.Row.Detail | Should -Be '2 of 3 lines are OK; MISSING: U-2'
        (Get-YesFile) | Should -Match '"yes": +null'
        Get-YesLine | Should -Be 'MISSING: nobody typed yes for these files'
        $global:HVOldFiles.Files[$script:One] = @($global:HVOldFiles.Files[$script:One] -replace 'new\.bak\|10\|.*', 'new.bak|10|2026-10-10')
        (Invoke-YesRun).Row.Detail | Should -Be '3 of 3 lines are OK'
        Get-YesLine | Should -Match '\AOK: yes was typed by .+ for 6 files, 505\.0 GB\.'
    }

    # Given an earlier yes; When a session that cannot ask runs the task, when the window is lost while the question stands, and when no server
    # answers; Then nothing is asked or the answer counts for nothing, the list stays as it was, and the line says how the earlier yes stands now;
    # So that a run without a person neither agrees nor takes back; As measured by the questions, the text of the list and the row.
    It 'S-DOWN-47: a session that cannot ask, or in which nothing was read, leaves the earlier yes as it is' {
        $null = Invoke-YesRun
        $was = Get-YesFile
        Set-HVCanAsk $false
        $run = Invoke-YesRun -Answers @()
        "$($global:HVPrompts.Count) $($run.Row.Detail)" | Should -Be '0 3 of 3 lines are OK'
        $run.Page | Should -Match 'Nobody can answer in this session: nothing is asked, and what an earlier run noted stays as it is\.'
        Get-YesFile | Should -Be $was
        Set-HVCanAsk $true
        Set-HVEmptyAnswers 39
        $run = Invoke-YesRun -Answers @()
        $run.Page | Should -Not -Match 'taken back'
        Get-YesFile | Should -Be $was
        Set-HVEmptyAnswers 0
        foreach ($read in 'AZL-N1 node', 'AZL-N1 cluster', 'AZL-N2 node', 'AZL-N2 cluster') { $global:HVOldFiles.Fails[$read] = 'It is off.' }
        $run = Invoke-YesRun -Answers $script:Backup
        $run.Page | Should -Match 'No volume was read, so there is nothing that a yes could cover: it is not asked for\.'
        $run.Row.Detail | Should -Be '1 of 3 lines are OK; NOT CHECKED: U-1, U-2'
        (Read-DownFileYes).count | Should -Be 5
    }

    # Given a list of step 17 that cannot be read, or that another server wrote, or servers that are released already, or no old cluster that task 17.1
    # named; When the task runs; Then it ends before anything is read or asked, and says why, and the file is as before; So that no answer is lost by
    # writing over it, and nobody answers for a cluster that he was not shown; As measured by the row, the servers that were asked and the file.
    It 'S-DOWN-47: a list that cannot be read ends the task before anything is read, and a release leaves it out' {
        $path = Get-GuardFilePath -Kind 'takedown'
        [System.IO.File]::WriteAllText($path, '{ "files": ')
        $run = Invoke-YesRun
        "$($run.Exit) $($run.Row.Result) $($global:HVOldFiles.Asked.Count) $($global:HVPrompts.Count)" | Should -Be '3 FAIL 0 0'
        Get-YesFile | Should -Be '{ "files": '
        @(Get-DownFileLines -Ctx @{} | ForEach-Object { "$($_.Id) $($_.Result)" }) | Should -Be @('U-1 NOT CHECKED', 'U-2 NOT CHECKED', 'U-3 NOT CHECKED')
        [System.IO.File]::Delete($path)
        Set-HVRelease @{ 'ABC1232' = 'released' }
        $run = Invoke-YesRun
        "$($run.Row.Result) $($global:HVOldFiles.Asked.Count)" | Should -Be 'SKIP 0'
        $run.Row.Detail | Should -Match 'the servers are released already'
        [System.IO.File]::Delete($path)
        $global:HVOldFiles.Down.Name = ''
        $run = Invoke-YesRun
        "$($run.Row.Detail)|$($global:HVOldFiles.Asked.Count)" | Should -Be 'task 17.1 did not name the old cluster in this run|0'
    }
}
