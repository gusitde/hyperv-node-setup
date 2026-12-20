# Step 14 of chapter 2, tasks 14.3 to 14.5 for real: the old system of the server is shut down through its iDRAC,
# the install image of the server is built and offered to the iDRAC, and the server is installed from it and
# watched (S-INS-1 to S-INS-6 here; S-INS-7 to S-INS-9, the install that does not come through, are in
# Chapter2.InstallWatch.Tests.ps1; S-INS-10 and S-INS-11, the texts of the image, in Chapter2.InstallTexts.Tests.ps1).
# The stand-in is Helpers/Extra.Install.ps1: no test reaches a real iDRAC, opens a port, builds an image or waits.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The answers of a whole run: the certificate, the user of the iDRAC, the service tag (14.3), the yes of 14.4,
    # the image, the port (the proposed one), and the service tag again (14.5). A run that has not read the number
    # of the boot mirror from the old system is asked it after the yes of 14.4.
    function script:Invoke-InsRun {
        param([string[]]$Answers = @('y', 'root', 'ABC1231', 'y', '1', '', 'ABC1231'), [string[]]$Ids = @('14.1', '14.3', '14.4', '14.5'))
        return (Invoke-HVEntryRun -Key 14 -Ids $Ids -Answers $Answers)
    }
    function script:Get-InsFolder { param([string]$Tag = 'ABC1231') return (Join-Path (Join-Path (Get-HVFolder) 'HyperV-Node.install') $Tag) }
    function script:Get-InsRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { $_.Id -eq $Id })[0] }
    function script:Get-InsAll { return ((@($global:HVLines) + @($global:HVConsole) + @($global:HVPrompts)) -join "`n") }
    # A new server and a new install in the same test: answers that an earlier run left are dropped.
    function script:Reset-InsWorld {
        Set-HVIdrac
        Set-HVInstall
        $global:HVAnswers.Clear()
    }
    # The lines of the console from the head of task 14.3 on (task 14.1 has its own tests), one by one.
    function script:Get-InsOwnLines {
        $all = @(($global:HVConsole -join "`n") -split "`r?`n")
        $from = 0
        for ($i = 0; $i -lt $all.Count; $i++) { if ($all[$i] -match 'Shut down the old system') { $from = $i; break } }
        return @($all[$from..($all.Count - 1)])
    }
    function script:Set-InsNameToday {
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '1' = 'OLD-N1' } } })
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVIdrac, HVInstall, HVServers, HVServerReads -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 14, tasks 14.3 to 14.5: the server is shut down, offered its install image, and installed' {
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
    }

    # Given a server that is on, with no VM and no running cluster, and its iDRAC signed in to; When task 14.3 runs
    # and the service tag is typed; Then the system is asked once to shut down, nothing is forced, and the row says
    # that the server is off; and with another word typed nothing is sent at all; So that the old system ends only
    # on the word that names the server; As measured by the changes that the iDRAC got and the rows.
    It 'S-INS-1: task 14.3 shuts the old system down after the typed service tag, and sends nothing on another word' {
        Set-InsNameToday
        Save-InstallServerStarted -Index '1'
        $run = Invoke-InsRun -Ids '14.1', '14.3' -Answers 'y', 'root', 'ABC1231'
        $run.Exit | Should -Be 0
        (Get-InsRow $run '14.3').Result | Should -Be 'OK'
        (Get-InsRow $run '14.3').Detail | Should -Be 'AZN-01 is switched off'
        @($global:HVInstall.Sent) | Should -Be @('POST ComputerSystem.Reset GracefulShutdown')
        @($global:HVServerReads) | Should -Contain 'facts OLD-N1'
        (Get-InsAll) | Should -Match 'its system answers as OLD-N1, has no VM'
        ((Get-InsAll) -replace '\s+', ' ') | Should -Match 'Its boot mirror is disk 5 there: the install goes to that disk\.'
        (Read-ChapterTwoParameters).install.bootDisks.'1' | Should -Be 5
        (Read-ChapterTwoParameters).install.readBefore.'1' | Should -Match '\AOLD-N1, \d{4}-\d\d-\d\d \d\d:\d\d UTC\z'
        # the system answered: a note of an install that began there is stale, and is gone
        (Read-ChapterTwoParameters).install.started.'1' | Should -BeNullOrEmpty
        Reset-InsWorld
        $no = Invoke-InsRun -Ids '14.1', '14.3' -Answers 'y', 'root', 'ABC1232'
        $no.Exit | Should -Be 2
        (Get-InsRow $no '14.3').Result | Should -Be 'STOP'
        @($global:HVInstall.Sent).Count | Should -Be 0
        $global:HVIdrac.Power | Should -Be 'On'
    }

    # Given a server that still has VMs, or that is a node of a running cluster which this wizard has not paused;
    # When task 14.3 runs; Then the task fails before its question, nothing is sent to the iDRAC, and the step
    # ends; and a server that is off already is left as it is; So that a server that carries workloads is never
    # shut down from here; As measured by the rows, the questions and the changes that were not sent.
    It 'S-INS-2: a server with VMs, or a node that was not paused, is never shut down; a server that is off is left as it is' {
        Set-InsNameToday
        $global:HVServers['OLD-N1'].Facts.VMs = 2
        $run = Invoke-InsRun -Ids '14.1', '14.3', '14.4' -Answers 'y', 'root'
        $run.Exit | Should -Be 3
        (Get-InsRow $run '14.3').Result | Should -Be 'FAIL'
        (Get-InsRow $run '14.3').Detail | Should -Match 'OLD-N1 still has 2 VM\(s\).*It is not shut down'
        @($global:HVInstall.Sent).Count | Should -Be 0
        @($global:HVPrompts | Where-Object { $_ -match 'service tag' }).Count | Should -Be 0
        (Get-InsRow $run '14.4').Result | Should -Be 'LEFT'
        $global:HVInstall.Opened | Should -Be 0
        Reset-InsWorld
        $global:HVServers['OLD-N1'].Facts.VMs = 0
        $global:HVServers['OLD-N1'].Facts.Cluster = 'Running'
        $global:HVServers['OLD-N1'].Facts.Node = 'Up'
        $node = Invoke-InsRun -Ids '14.1', '14.3' -Answers 'y', 'root'
        (Get-InsRow $node '14.1').Result | Should -Be 'OK'
        (Get-InsRow $node '14.3').Result | Should -Be 'FAIL'
        (Get-InsRow $node '14.3').Detail | Should -Match 'this wizard has not paused it'
        @($global:HVInstall.Sent).Count | Should -Be 0
        # the name of today now reaches another server: the read worked, and proved the wrong server
        Reset-InsWorld
        $global:HVServers['OLD-N1'].Facts.Cluster = 'Stopped'
        $global:HVServers['OLD-N1'].Facts.Tag = 'XYZ9999'
        $other = Invoke-InsRun -Ids '14.1', '14.3' -Answers 'y', 'root'
        (Get-InsRow $other '14.3').Result | Should -Be 'FAIL'
        (Get-InsRow $other '14.3').Detail | Should -Match 'now reaches a server with the service tag XYZ9999, not ABC1231\. Nothing is switched off'
        @($global:HVInstall.Sent).Count | Should -Be 0
        $global:HVServers['OLD-N1'].Facts.Tag = 'ABC1231'
        Reset-InsWorld
        $global:HVIdrac.Power = 'Off'
        $off = Invoke-InsRun -Ids '14.1', '14.3' -Answers 'y', 'root'
        (Get-InsRow $off '14.1').Result | Should -Be 'OK'
        (Get-InsRow $off '14.3').Result | Should -Be 'SKIP'
        (Get-InsRow $off '14.3').Detail | Should -Be 'AZN-01 is switched off already'
        @($global:HVInstall.Sent).Count | Should -Be 0
    }

    # Given a system that was read and does not shut down; a system that does not answer and does not shut down;
    # and a server on which an install of this wizard has not ended; When task 14.3 runs; Then the first two are
    # asked and never forced, and the task fails after ten minutes; the second is shown by a picture of its screen;
    # the third alone is switched off hard, two minutes after it was asked, after the typed service tag; So that a
    # server which may carry workloads is never switched off under them, and the wizard can still take back a
    # server that runs its own installer; As measured by the rows, the lines and the changes that the iDRAC got.
    It 'S-INS-3: a system is asked and never forced, read or not; only the unfinished install of this wizard is switched off hard' {
        Set-InsNameToday
        $global:HVInstall.ShutsDown = $false
        $run = Invoke-InsRun -Ids '14.1', '14.3', '14.4' -Answers 'y', 'root', 'ABC1231', 'n'
        $run.Exit | Should -Be 3
        (Get-InsRow $run '14.3').Detail | Should -Match 'AZN-01 did not switch off within ten minutes \(it is On\).*Nothing was forced\z'
        @($global:HVInstall.Sent) | Should -Be @('POST ComputerSystem.Reset GracefulShutdown')
        Reset-InsWorld
        $global:HVServers.Remove('OLD-N1')
        $global:HVInstall.ShutsDown = $false
        $blind = Invoke-InsRun -Ids '14.1', '14.3' -Answers 'y', 'root', 'ABC1231'
        (Get-InsRow $blind '14.3').Result | Should -Be 'FAIL'
        $said = 'Nothing was forced\. Nobody could read it: switch it off at its iDRAC once you know that it carries'
        $said += ' nothing'
        (Get-InsRow $blind '14.3').Detail | Should -Match $said
        @($global:HVInstall.Sent) | Should -Be @('POST ComputerSystem.Reset GracefulShutdown')
        $global:HVInstall.Inside.Count | Should -Be 0
        $global:HVInstall.Screens | Should -Be 1
        $all = (Get-InsAll) -replace '\s+', ' '
        $all | Should -Match 'its system does not answer, so nobody read whether it still carries workloads\. It is asked to shut down, and nothing is forced'
        $all | Should -Match 'A picture of its screen, taken now: .*screen\.png'
        $all | Should -Match 'Shut down AZN-01 \(service tag ABC1231\) now\? Nobody could read what runs on it\.'
        Reset-InsWorld
        $global:HVInstall.ShutsDown = $false
        Save-InstallServerStarted -Index '1'
        $ours = Invoke-InsRun -Ids '14.1', '14.3' -Answers 'y', 'root', 'ABC1231'
        (Get-InsRow $ours '14.3').Result | Should -Be 'OK'
        @($global:HVInstall.Sent) | Should -Be @('POST ComputerSystem.Reset GracefulShutdown', 'POST ComputerSystem.Reset ForceOff')
        $global:HVInstall.Inside.Count | Should -Be 0
        $all = (Get-InsAll) -replace '\s+', ' '
        $all | Should -Match 'Switch off AZN-01 \(service tag ABC1231\) now\? An install of this wizard has not ended there\.'
        $all | Should -Match 'Windows Setup had read the system image, so its old system was cleaned from the boot mirror'
        @($global:HVLines | Where-Object { $_ -eq 'WARN AZN-01 has not shut down in two minutes. It is switched off hard now.' }).Count | Should -Be 1
        Reset-InsWorld
        $no = Invoke-InsRun -Ids '14.1', '14.3' -Answers 'y', 'root', 'something else'
        (Get-InsRow $no '14.3').Result | Should -Be 'STOP'
        @($global:HVInstall.Sent).Count | Should -Be 0
        # a note that is older than a day proves nothing any more: the server is asked, and not forced
        Reset-InsWorld
        $global:HVInstall.ShutsDown = $false
        Save-ChapterTwoParameters -Sections ([ordered]@{ install = [ordered]@{ started = [ordered]@{ '1' = '2020-01-01 10:00 UTC' } } })
        $stale = Invoke-InsRun -Ids '14.1', '14.3' -Answers 'y', 'root', 'ABC1231'
        (Get-InsRow $stale '14.3').Result | Should -Be 'FAIL'
        @($global:HVInstall.Sent) | Should -Be @('POST ComputerSystem.Reset GracefulShutdown')
    }

    # Given a server that is off and its iDRAC signed in to; When task 14.4 runs and its questions are answered;
    # Then the port with the link is proposed, the image is built for this server from the texts of the plan, the
    # port of this server is opened for the iDRAC and the new address alone, the iDRAC is given the image, and the
    # staged texts are deleted at once; and when the step ends the image is taken out, the port closed and the
    # image deleted, with the password in no line; So that the install needs no hand at the console and leaves no
    # password behind; As measured by the row, what the builder got, the changes, and the files that are left.
    It 'S-INS-4: task 14.4 builds the image of this server, offers it to the iDRAC, and the step closes and deletes it at its end' {
        $global:HVIdrac.Power = 'Off'
        # an image that a run for another server left when its window was closed
        $left = Join-Path (Get-InsFolder -Tag 'XYZ0001') 'media.iso'
        $null = [System.IO.Directory]::CreateDirectory((Get-InsFolder -Tag 'XYZ0001'))
        [System.IO.File]::WriteAllText($left, 'left by a run that was closed')
        $run = Invoke-InsRun -Ids '14.1', '14.4' -Answers 'y', 'root', 'y', '5', '1', ''
        $run.Exit | Should -Be 0
        [System.IO.File]::Exists($left) | Should -BeFalse
        @($global:HVPrompts | Where-Object { $_ -match 'The number of the boot mirror disk' }).Count | Should -Be 1
        (Get-InsRow $run '14.4').Result | Should -Be 'OK'
        (Get-InsRow $run '14.4').Detail | Should -Be 'the iDRAC holds the install image of AZN-01 (7 GB); port 47311 is open for it'
        $w = $global:HVInstall
        @($w.Allowed) | Should -Be @('10.10.60.11', '10.10.50.11')
        $w.Label | Should -Be 'AZL_ABC1231'
        $w.Source | Should -Be 'C:\Images\azl-example.iso'
        $insert = 'POST VirtualMedia.InsertMedia http://10.10.50.5:47311/word-of-the-run'
        @($w.Sent) | Should -Be @("$insert/probe.iso", "$insert/media.iso", 'POST VirtualMedia.EjectMedia')
        $w.Server.Probed | Should -Be 1
        $w.Stage['autounattend.xml'] | Should -Match '<ComputerName>AZN-01</ComputerName>'
        $w.Stage['autounattend.xml'] | Should -Not -Match 'Pass-word-of-the-test-1'
        ([regex]::Matches($w.Stage['autounattend.xml'], '<DiskID>5</DiskID>')).Count | Should -Be 2
        $w.Stage['azl-pick.cmd'] | Should -Match '(?m)^> %TEMP%\\azl-p\.txt echo select disk 5\r?$'
        $w.Stage['winpeshl.ini'] | Should -Match 'azl-pick\.cmd'
        $w.Stage['azl-first.ps1'] | Should -Match '020000000 ?1A3|02-00-00-00-01-A3|02:00:00:00:01:A3|0200000001A3'
        $w.Stage['azl-first.ps1'] | Should -Match "10\.10\.50\.11"
        $w.Stage['azl-first.ps1'] | Should -Match "Connect\('10\.10\.50\.5', 47311\)"
        $w.Stage['azl-first.ps1'] | Should -Match "'GET /word-of-the-run/alive\?host='"
        $w.Stage['azl-first.ps1'] | Should -Match "'Host: 10\.10\.50\.5:47311'"
        $w.Stage['azl-pick.cmd'] | Should -Match 'DELLBOSS'
        @($global:HVPrompts | Where-Object { $_ -match 'choice # \[3\]' }).Count | Should -Be 1
        $folder = Get-InsFolder
        [System.IO.Directory]::Exists((Join-Path $folder 'stage')) | Should -BeFalse
        [System.IO.File]::Exists((Join-Path $folder 'media.iso')) | Should -BeFalse
        $w.Opened | Should -Be 1
        $w.Closed | Should -Be 1
        $w.Media.Inserted | Should -BeFalse
        (Get-InsAll) | Should -Not -Match 'Pass-word-of-the-test-1'
        @($global:HVLines | Where-Object { $_ -eq 'INFO The install image is deleted, and the port for it is closed again.' }).Count | Should -Be 1
        $global:HVIdrac.Power | Should -Be 'Off'
    }

    # Given an image that cannot be built, or two passwords that are not the same three times; When task 14.4 runs;
    # Then the task fails, the iDRAC holds nothing (it was only offered the probe of the way, which it refuses), and
    # what was opened on this server is closed again and nothing with a password is left; So that a failed build
    # leaves this server as it was; As measured by the row, the changes that were sent, the port and the files.
    It 'S-INS-5: a build that fails, or no password, fails task 14.4 and leaves nothing open and nothing written' {
        $global:HVIdrac.Power = 'Off'
        $global:HVInstall.BuildFails = $true
        $run = Invoke-InsRun -Ids '14.1', '14.4', '14.5' -Answers 'y', 'root', 'y', '5', '1', '', 'n'
        $run.Exit | Should -Be 3
        (Get-InsRow $run '14.4').Result | Should -Be 'FAIL'
        (Get-InsRow $run '14.4').Detail | Should -Match 'no start file for an unattended install'
        @($global:HVInstall.Sent) | Should -Be @('POST VirtualMedia.InsertMedia http://10.10.50.5:47311/word-of-the-run/probe.iso')
        $global:HVInstall.Media.Inserted | Should -BeFalse
        $global:HVInstall.Opened | Should -Be 1
        $global:HVInstall.Closed | Should -Be 1
        $folder = Get-InsFolder
        [System.IO.Directory]::Exists((Join-Path $folder 'stage')) | Should -BeFalse
        [System.IO.File]::Exists((Join-Path $folder 'media.iso')) | Should -BeFalse
        Reset-InsWorld
        $global:HVIdrac.Power = 'Off'
        $global:HVInstall.Typed = @('Pass-word-of-the-test-1', 'another-Word-2', 'Pass-word-of-the-test-1', 'another-Word-2', 'Too-short-13', '')
        $none = Invoke-InsRun -Ids '14.1', '14.4' -Answers 'y', 'root', 'y', '5', '1', ''
        @($global:HVLines | Where-Object { $_ -eq 'WARN Azure Local would refuse this password: it is shorter than 14 characters.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'WARN The two passwords are not the same.' }).Count | Should -Be 2
        (Get-InsRow $none '14.4').Result | Should -Be 'FAIL'
        (Get-InsRow $none '14.4').Detail | Should -Match 'no password was given for the local administrator: nothing was built'
        $global:HVInstall.Opened | Should -Be 0
        $global:HVInstall.Built | Should -Be 0
        (Get-InsAll) | Should -Not -Match 'Pass-word-of-the-test-1|another-Word-2|Too-short-13'
        $kinds = ConvertTo-SecureString -String 'only-small-and-signs' -AsPlainText -Force
        (Get-InstallSecretProblem -Secret $kinds) | Should -Be 'it needs all four of: capital letters, small letters, digits, other signs'
    }

    # Given a server that is on, its image offered; When tasks 14.3 to 14.5 run and both service tags are typed;
    # Then the server is shut down, told to start once from the virtual drive and switched on, watched until its
    # new system calls under its planned name, told to start from its own disk again, and the image taken out;
    # and the row says that the new system answers; So that the whole install is done by the wizard alone; As
    # measured by the order of the changes that the iDRAC got, the pictures, the row and the lines.
    It 'S-INS-6: tasks 14.3 to 14.5 install the server: one start from the image, the watch, and the drive given back' {
        Set-InsNameToday
        $run = Invoke-InsRun
        $global:HVInstall.Stage['azl-pick.cmd'] | Should -Match 'select disk 5'
        ((Get-InsAll) -replace '\s+', ' ') | Should -Match 'Before it was switched off, its system was read as OLD-N1, \d{4}-'
        (Read-ChapterTwoParameters).install.readBefore.'1' | Should -BeNullOrEmpty
        (Read-ChapterTwoParameters).install.started.'1' | Should -BeNullOrEmpty
        @($global:HVPrompts | Where-Object { $_ -match 'The number of the boot mirror disk' }).Count | Should -Be 0
        $run.Exit | Should -Be 0
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'OK', 'OK')
        (Get-InsRow $run '14.5').Detail | Should -Be 'AZN-01 runs its new system and answers at 10.10.50.11; the virtual drive is empty again'
        @($global:HVInstall.Sent) | Should -Be @('POST ComputerSystem.Reset GracefulShutdown',
            'POST VirtualMedia.InsertMedia http://10.10.50.5:47311/word-of-the-run/probe.iso',
            'POST VirtualMedia.InsertMedia http://10.10.50.5:47311/word-of-the-run/media.iso', 'PATCH iDRAC.Embedded.1 VCD-DVD',
            'POST ComputerSystem.Reset On', 'PATCH iDRAC.Embedded.1 Normal', 'POST VirtualMedia.EjectMedia')
        $global:HVInstall.Minute | Should -Be 3
        $global:HVInstall.Screens | Should -Be 2
        @($global:HVLines | Where-Object { $_ -match '^INFO Minute \d+: read so far: ' }).Count | Should -Be 2
        @($global:HVLines | Where-Object { $_ -eq 'OK The new system of AZN-01 called: it runs under its name and its address.' }).Count | Should -Be 1
        [System.IO.File]::Exists((Join-Path (Get-InsFolder) 'screen.png')) | Should -BeTrue
        [System.IO.File]::Exists((Join-Path (Get-InsFolder) 'media.iso')) | Should -BeFalse
        $global:HVInstall.Closed | Should -Be 1
        $global:HVIdrac.SignedOut | Should -Be 1
        # The one line that is a path is as long as the folder of the test is deep: it is not counted.
        @($global:HVLines | Where-Object { "$_".Length -gt 100 -and "$_" -notmatch ' iDRAC | certificate |screen\.png' }) | Should -BeNullOrEmpty
        @(Get-InsOwnLines | Where-Object { "$_".Length -gt 104 -and "$_" -notmatch 'screen\.png' }) | Should -BeNullOrEmpty
    }
}
