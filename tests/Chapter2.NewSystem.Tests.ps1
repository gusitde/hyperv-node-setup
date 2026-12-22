# Step 14 of chapter 2, tasks 14.6 to 14.8 for real: the first settings of a system that was just installed, the
# clearing of its data drives, and its verification (S-NEW-1 to S-NEW-7, S-NEW-11, S-NEW-12). The stand-ins are Helpers/Extra.NewSystem.ps1
# for the new system, Extra.Idrac.ps1 and Extra.Install.ps1 for the tasks before: no test reaches a real server.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The answers of a run that starts with task 14.1: the certificate and the user of the iDRAC, then those of the tasks.
    function script:Invoke-NewRun {
        param([string[]]$Ids, [string[]]$Answers = @())
        $global:HVAnswers.Clear()
        return (Invoke-HVEntryRun -Key 14 -Ids (@('14.1') + $Ids) -Answers (@('y', 'root') + $Answers))
    }
    function script:Get-NewRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { $_.Id -eq $Id })[0] }
    function script:Get-NewAll { return (((@($global:HVLines) + @($global:HVConsole) + @($global:HVPrompts)) -join "`n") -replace '\s+', ' ') }
}
AfterAll {
    Remove-Variable -Name HVWho, HVIdrac, HVInstall, HVNew, HVServers, HVServerReads -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 14, tasks 14.6 to 14.8: the first settings, the data drives and the verification of the new system' {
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

    # Given a system that step 14 installed, in a later run; When task 14.6 runs and its question is answered with
    # yes; Then the password of its local administrator is asked once, the wizard signs in as the administrator of
    # that system (the name of the system before the name: a bare name is refused when the wizard's server is in a
    # domain), the system is proven by its service tag
    # before anything is set, Windows Update is locked, remote management is encrypted only, the time sources are the
    # DNS servers of the plan, and the row says so; So that the deployment finds the system as Microsoft's page asks
    # it; As measured by the order of the calls to the new system, what it holds after, the row and the lines.
    It 'S-NEW-1: task 14.6 proves the new system by its service tag, then sets the update lock, remote management and the time sources' {
        $run = Invoke-NewRun -Ids '14.6' -Answers 'y', ''
        $run.Exit | Should -Be 0
        (Get-NewRow $run '14.6').Result | Should -Be 'OK'
        $said = 'AZN-01: updates locked; remote management encrypted only; time from 2 source(s)'
        (Get-NewRow $run '14.6').Detail | Should -Be $said
        @($global:HVLines | Where-Object { $_ -eq 'INFO Its time sources: 10.10.50.2, 10.10.50.3.' }).Count | Should -Be 1
        @($global:HVNew.Calls) | Should -Be @('who', 'settings')
        $global:HVNew.Settings.Peers | Should -Be '10.10.50.2,0x8 10.10.50.3,0x8'
        $global:HVNew.Asked | Should -Be 1
        @($global:HVNew.Users | Select-Object -Unique) | Should -Be @('AZN-01\Administrator@10.10.50.11')
        (Get-NewAll) | Should -Match 'OK The new system answers as AZN-01, service tag ABC1231, installed 2026-12-17 12:00 UTC\.'
        (Get-NewAll) | Should -Not -Match 'Pass-word-of-the-test-1'
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 -and "$_" -notmatch ' iDRAC | certificate ' }) | Should -BeNullOrEmpty
    }

    # Given an address at which another server answers, a system that cannot be reached, and a clock that is far
    # off; When task 14.6 runs; Then the first two fail before anything is set, with both service tags or with the
    # reason, and the third fails at its read back; So that the settings never land on another server, and a wrong
    # clock is found here and not in the deployment; As measured by the rows and the calls that were not made.
    It 'S-NEW-2: another server at the address, or no answer, fails task 14.6 before anything is set; a clock that is off fails it after' {
        $global:HVNew.Who.Tag = 'XYZ9999'
        $other = Invoke-NewRun -Ids '14.6' -Answers 'y', ''
        (Get-NewRow $other '14.6').Result | Should -Be 'FAIL'
        $said = 'is the server with the service tag XYZ9999; the parameters name ABC1231 for AZN-01\. Nothing is done there'
        (Get-NewRow $other '14.6').Detail | Should -Match $said
        @($global:HVNew.Calls) | Should -Be @('who')
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.Reaches = $false
        $none = Invoke-NewRun -Ids '14.6' -Answers 'y', ''
        $said = 'the new system of AZN-01 could not be reached at 10\.10\.50\.11, port 5986, as its local administrator'
        (Get-NewRow $none '14.6').Detail | Should -Match $said
        @($global:HVNew.Calls).Count | Should -Be 0
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.ClockOff = 900
        $late = Invoke-NewRun -Ids '14.6' -Answers 'y', 'time-a.corp.example time-b.corp.example'
        (Get-NewRow $late '14.6').Result | Should -Be 'FAIL'
        (Get-NewRow $late '14.6').Detail | Should -Match 'its clock is (89\d|90\d) seconds from the clock of this server'
        $global:HVNew.Settings.Peers | Should -Be 'time-a.corp.example,0x8 time-b.corp.example,0x8'
    }

    # Given a fresh system whose four data drives are still in the pool of a cluster (Windows does not name such a drive
    # among its disks), two drives of that pool that stayed in another server, its system on the mirror of the boot
    # card, a USB drive and a virtual drive; When task 14.7 runs and the service tag is typed; Then the question counts
    # the four drives, the table names their pool, and in that one run the pool goes and exactly these four are empty;
    # the other disks are never named, and the row says so; and with another word nothing is cleared; So that only what
    # is no system is erased, all of it, and only on the word that names the server; As measured by the drives that
    # were cleared, what they hold after, the question, the table, the rows and the lines.
    It 'S-NEW-3: task 14.7 clears the data drives alone, after the typed service tag: never the system, a USB drive or a virtual drive' {
        $run = Invoke-NewRun -Ids '14.7' -Answers 'ABC1231'
        $run.Exit | Should -Be 0
        (Get-NewRow $run '14.7').Result | Should -Be 'OK'
        (Get-NewRow $run '14.7').Detail | Should -Be '4 data drive(s) of AZN-01 are empty; 4 drive(s) can be pooled; the disk of its system is as before'
        @($global:HVNew.Cleared) | Should -Be @(0, 1, 2, 3)
        @($global:HVNew.Drives.Pools).Count | Should -Be 0
        @($global:HVNew.Drives.Disks | Where-Object { $_.Style -ne 'RAW' } | ForEach-Object { $_.Number }) | Should -Be @(4, 5, 6)
        # read for the head, read again after the yes, and read back
        @($global:HVNew.Calls) | Should -Be @('who', 'drives', 'drives', 'clear', 'drives')
        $all = Get-NewAll
        @([regex]::Matches($all, 'EXAMPLE SSD 1600 SAS in the pool SU1_Pool')).Count | Should -Be 4
        $all | Should -Match 'Clear the 4 data drive\(s\) of AZN-01 \(service tag ABC1231\)\? What is on them is gone for good\.'
        $all | Should -Match 'They carry what a cluster left: the pool SU1_Pool with 2 virtual disk\(s\)\.'
        $all | Should -Not -Match 'DELLBOSS VD|Example Flash|Virtual CD'
        Set-HVIdrac
        Set-HVNewSystem
        $no = Invoke-NewRun -Ids '14.7' -Answers 'ABC1232'
        (Get-NewRow $no '14.7').Result | Should -Be 'STOP'
        @($global:HVNew.Cleared).Count | Should -Be 0
        @($global:HVNew.Calls) | Should -Not -Contain 'clear'
    }

    # Given a system that is a node of a cluster, a member of a domain, or carries the database of a cluster; and a
    # system whose data drives are empty already; When task 14.7 is reached; Then the first three fail before their
    # question with the reason, and the last is left out; and the read asks for the cluster without the warning
    # that Windows prints about cluster commands in a remote session; So that the drives of a system that is in
    # use are never cleared, nothing is asked where nothing is to do, and the console shows the wizard's own lines
    # alone; As measured by the rows, the questions not asked, and the text of the read.
    It 'S-NEW-4: a system that is no fresh install is never cleared; drives that are empty leave the task out' {
        $global:HVNew.Drives.Cluster = 'AZL-OLD'
        $global:HVNew.Drives.Service = 'Running'
        $node = Invoke-NewRun -Ids '14.7'
        (Get-NewRow $node '14.7').Result | Should -Be 'FAIL'
        $said = 'AZN-01 is no system that was just installed: it is a node of the cluster AZL-OLD; its cluster service is running\. Its drives are not cleared'
        (Get-NewRow $node '14.7').Detail | Should -Match $said
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.Drives.Domain = $true
        $global:HVNew.Drives.Database = $true
        $member = Invoke-NewRun -Ids '14.7'
        (Get-NewRow $member '14.7').Detail | Should -Match 'it carries the database of a cluster; it is a member of a domain'
        @($global:HVPrompts | Where-Object { $_ -match 'service tag' }).Count | Should -Be 0
        @($global:HVNew.Calls) | Should -Not -Contain 'clear'
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.Drives.Disks = @($global:HVNew.Drives.Disks | Where-Object { $_.Number -ge 4 })
        $global:HVNew.Drives.Disks += @(0..3 | ForEach-Object { New-HVNewDisk -Number $_ -Style 'RAW' -Parts 0 })
        $global:HVNew.Drives.Pools = @()
        $empty = Invoke-NewRun -Ids '14.7'
        (Get-NewRow $empty '14.7').Result | Should -Be 'SKIP'
        (Get-NewRow $empty '14.7').Detail | Should -Be 'the 4 data drive(s) of AZN-01 are empty already'
        "$script:NewDrivesRead" | Should -Match 'Get-Cluster -ErrorAction Stop -WarningAction SilentlyContinue'
    }

    # Given a server that was the paused node of an old cluster; When task 14.7 is reached; Then, with every volume
    # of that cluster online on its other nodes, the head says so and the drives are cleared after the typed tag;
    # with a volume that is not online, or a cluster that cannot be read, the task fails and clears nothing; So that
    # the copy on this server is erased only while the old cluster holds its data elsewhere; As measured by the head,
    # the rows and the numbers that were sent.
    It 'S-NEW-5: the drives of a paused node are cleared only while every volume of its old cluster is online on the other nodes' {
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1' } } })
        Set-HVNewPaused
        $global:HVNew.Old = @{ Name = 'AZL-OLD'; Node = 'OLD-N1'; Volumes = 3; Bad = '' }
        $run = Invoke-NewRun -Ids '14.7' -Answers 'ABC1231'
        (Get-NewRow $run '14.7').Result | Should -Be 'OK'
        $said = 'These drives were the share of OLD-N1 in the storage of the cluster AZL-OLD\. Read now, through another of'
        $said += ' its nodes: its 3 volume\(s\) are online there\.'
        (Get-NewAll) | Should -Match $said
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.Old = @{ Name = 'AZL-OLD'; Node = 'OLD-N1'; Volumes = 3; Bad = 'its volume(s) Volume2 are not online' }
        $bad = Invoke-NewRun -Ids '14.7'
        (Get-NewRow $bad '14.7').Result | Should -Be 'FAIL'
        $said = 'this server was the node OLD-N1 of the cluster AZL-OLD \(this wizard paused it on \S+\), and its volume\(s\) Volume2 are not online'
        (Get-NewRow $bad '14.7').Detail | Should -Match $said
        (Get-NewRow $bad '14.7').Detail | Should -Match 'Nothing is cleared'
        @($global:HVNew.Cleared).Count | Should -Be 0
    }

    # Given a new system that is as it must be; and one that started from a data drive, with a device without a
    # driver and without the address of the plan; When task 14.8 reads it; Then the first gives six lines that are
    # OK, and the second names each fault in its own line with what sets it right, and the row reads GAPS; So that a
    # server that only answers is never taken for a server that is right; As measured by the lines and the rows.
    It 'S-NEW-6: task 14.8 judges the new system in six lines: a system on a data drive, a device without a driver, a wrong address' {
        $run = Invoke-NewRun -Ids '14.8'
        (Get-NewRow $run '14.8').Result | Should -Be 'OK'
        @($global:HVLines | Where-Object { $_ -match '^OK V-[1-6] ' }).Count | Should -Be 6
        (Get-NewAll) | Should -Match 'OK V-1 disk 4, DELLBOSS VD'
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.Verify.StartModel = 'EXAMPLE SSD 1600'
        $global:HVNew.Verify.StartNumber = '0'
        $global:HVNew.Verify.Broken = @('Example Ethernet Controller')
        $global:HVNew.Verify.Addresses = @('169.254.10.20')
        $global:HVNew.Verify.CanPool = 3
        $wrong = Invoke-NewRun -Ids '14.8'
        $wrong.Exit | Should -Be 1
        (Get-NewRow $wrong '14.8').Result | Should -Be 'GAPS'
        $all = Get-NewAll
        $all | Should -Match 'V-1 MISSING: disk 0, EXAMPLE SSD 1600'
        $all | Should -Match 'V-2 MISSING: 3 of 4 drive\(s\) can be pooled'
        $all | Should -Match 'V-5 MISSING: 1 in error: Example Ethernet Controller'
        $all | Should -Match 'V-6 MISSING: its addresses: 169\.254\.10\.20'
        @($global:HVNew.Calls) | Should -Be @('who', 'verify', 'drivers')
    }

    # Given a server that this wizard installed, whose new system answers; When step 14 is chosen again; Then the
    # tasks that switch the server off, build its image and install it are left out with that reason, nothing is
    # sent to its iDRAC, and the tasks in the new system run; and when the new system no longer answers, the install
    # tasks are offered again; So that choosing the step again never switches off a system that was just installed;
    # As measured by the rows and the changes that were not sent.
    It 'S-NEW-7: chosen again after an install, the step leaves the install tasks out and goes on in the new system' {
        Save-InstallServerDone -Index '1'
        $run = Invoke-NewRun -Ids '14.3', '14.4', '14.5', '14.8'
        foreach ($id in '14.3', '14.4', '14.5') {
            (Get-NewRow $run $id).Result | Should -Be 'SKIP'
            $said = 'AZN-01 was installed by this wizard \(\d{4}-\d\d-\d\d \d\d:\d\d UTC\), and its new system answers at 10\.10\.50\.11'
            (Get-NewRow $run $id).Detail | Should -Match $said
        }
        (Get-NewRow $run '14.8').Result | Should -Be 'OK'
        @($global:HVInstall.Sent).Count | Should -Be 0
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.Reaches = $false
        $gone = Invoke-NewRun -Ids '14.3' -Answers 'something else'
        (Get-NewRow $gone '14.3').Result | Should -Be 'STOP'
    }

    # Given a new system whose data drives are cleared; When the disk that the system started from is not as it was
    # read before the clearing; Then task 14.7 fails and names what that disk was and what it is now, although every
    # data drive is empty; So that "the disk of its system is as before" is read and never assumed; As measured by
    # the row of the task and its sentence, and by the same sentence staying away when the disk is as it was.
    It 'S-NEW-11: task 14.7 reads the disk of the system before and after the clearing, and fails when it is not the same' {
        $global:HVNew.ClearHitsSystem = $true
        $run = Invoke-NewRun -Ids '14.7' -Answers 'ABC1231'
        $run.Exit | Should -Be 3
        (Get-NewRow $run '14.7').Result | Should -Be 'FAIL'
        $said = 'the disk of the system of AZN-01 is not as it was before the clearing '
        $said += '\(before: disk 4, DELLBOSS VD, GPT, 3 partition\(s\); now: disk 4, DELLBOSS VD, GPT, 0 partition\(s\)\)'
        (Get-NewAll) | Should -Match $said
        @($global:HVNew.Cleared) | Should -Be @(0, 1, 2, 3)
        Set-HVIdrac
        Set-HVNewSystem
        $good = Invoke-NewRun -Ids '14.7' -Answers 'ABC1231'
        (Get-NewRow $good '14.7').Result | Should -Be 'OK'
        (Get-NewRow $good '14.7').Detail | Should -Match 'the disk of its system is as before$'
    }

    # Given a server that this wizard installed and notes as installed, whose new system answers but started from a
    # data drive; When task 14.8 reads line V-1 as missing; Then the note that the server is installed is dropped,
    # the line says that choosing the step again installs the server again, and the next run offers the install
    # tasks instead of leaving them out; and a system on the mirror keeps its note; So that the advice of line V-1
    # can be followed; As measured by the kept note, the sentence of the line and the row of task 14.3.
    It 'S-NEW-12: a system that started from another disk than the mirror loses its installed note, so the step installs it again' {
        Save-InstallServerDone -Index '1'
        $fine = Invoke-NewRun -Ids '14.8'
        (Get-NewRow $fine '14.8').Result | Should -Be 'OK'
        (Get-InstallKept).done.Contains('1') | Should -BeTrue
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.Verify.StartModel = 'EXAMPLE SSD 1600'
        $global:HVNew.Verify.StartNumber = '0'
        $wrong = Invoke-NewRun -Ids '14.8'
        (Get-NewRow $wrong '14.8').Result | Should -Be 'GAPS'
        $all = Get-NewAll
        $all | Should -Match 'V-1 MISSING: disk 0, EXAMPLE SSD 1600\. The install is no longer noted as done: choose this step again, and it'
        $all | Should -Match 'installs the server again\.'
        (Get-InstallKept).done.Contains('1') | Should -BeFalse
        Set-HVIdrac
        Set-HVNewSystem
        $next = Invoke-NewRun -Ids '14.3' -Answers 'something else'
        (Get-NewRow $next '14.3').Result | Should -Not -Be 'SKIP'
        "$((Get-NewRow $next '14.3').Detail)" | Should -Not -Match 'was installed by this wizard'
    }

    # Given a parameters file in which step 9 named the time servers; When task 14.6 runs; Then nothing is asked about
    # the time, the line says where the time sources come from, and the new system gets exactly those; So that the
    # time servers are asked once, with the other parameters, and never in the middle of an install; As measured by
    # the questions, the line, what the new system holds after and the row.
    It 'S-NEW-13: task 14.6 takes the time servers that step 9 asked, and asks nothing about the time' {
        $file = Read-ChapterTwoParameters
        $network = [ordered]@{}
        foreach ($p in $file.network.PSObject.Properties) { $network[$p.Name] = $p.Value }
        $network.timeServers = @('dc01.corp.example', 'dc02.corp.example')
        Save-ChapterTwoParameters -Sections ([ordered]@{ network = $network })
        $run = Invoke-NewRun -Ids '14.6' -Answers 'y'
        (Get-NewRow $run '14.6').Result | Should -Be 'OK'
        (Get-NewRow $run '14.6').Detail | Should -Be 'AZN-01: updates locked; remote management encrypted only; time from 2 source(s)'
        $global:HVNew.Settings.Peers | Should -Be 'dc01.corp.example,0x8 dc02.corp.example,0x8'
        @($global:HVPrompts | Where-Object { "$_" -match 'time sources' }).Count | Should -Be 0
        $from = 'INFO The time sources are the time servers of the parameters (step 9): nothing is asked here.'
        @($global:HVLines | Where-Object { $_ -eq $from }).Count | Should -Be 1
    }
}
