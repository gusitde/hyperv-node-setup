# Step 14 of chapter 2, task 14.5 for real, when the install does not come through: an iDRAC that never reads
# the image, a new system that calls under another name, and a task that is reached without its image or on a
# server that is switched on (S-INS-7 to S-INS-9); and the number of the boot mirror that an earlier run kept
# (S-INS-13). The stand-in is Helpers/Extra.Install.ps1: no test reaches a real iDRAC, opens a port, builds an
# image or waits. Fictional names only. ASCII only.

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

Describe 'Step 14, task 14.5: an install that does not come through' {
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

    # Given an iDRAC that never reads the image from this server; When task 14.5 has watched for fifteen minutes;
    # Then the task fails and names the closed way and the picture of the screen, the server is told to start
    # from its own disk again, the image is taken out, and the step closes what it opened; So that a blocked port
    # is found in minutes and not after hours; As measured by the row, the minutes and the changes.
    It 'S-INS-7: an iDRAC that never reads the image fails task 14.5 after fifteen minutes, and everything is given back' {
        $global:HVInstall.ReadsFrom = 0
        $global:HVInstall.SignAt = 0
        $global:HVInstall.Server.Refused = [long]4
        $global:HVInstall.Server.LastRefused = '10.10.60.99'
        Set-InsNameToday
        $run = Invoke-InsRun
        $run.Exit | Should -Be 3
        (Get-InsRow $run '14.5').Result | Should -Be 'FAIL'
        $said = 'the server read nothing of the image in 15 minutes: the way of its iDRAC to this server \(port 47311\) is closed'
        (Get-InsRow $run '14.5').Detail | Should -Match $said
        (Get-InsRow $run '14.5').Detail | Should -Match 'a call from 10\.10\.60\.99 was refused'
        (Get-InsRow $run '14.5').Detail | Should -Match 'The last picture of its screen: .*screen\.png'
        $global:HVInstall.Minute | Should -Be 15
        # nothing was read, so the old system may start again: no note says that an install began
        (Read-ChapterTwoParameters).install.started.'1' | Should -BeNullOrEmpty
        @($global:HVInstall.Sent)[-2] | Should -Be 'PATCH iDRAC.Embedded.1 Normal'
        @($global:HVInstall.Sent)[-1] | Should -Be 'POST VirtualMedia.EjectMedia'
        $global:HVInstall.Closed | Should -Be 1
        $global:HVInstall.Media.Inserted | Should -BeFalse
    }

    # Given a new system that calls under another name than the planned one, and no other call; When task 14.5
    # watches to its time limit; Then the call is no sign of life, and the task fails at the limit with what the
    # server had read; So that a server that came up as something else is never taken as installed; As measured by
    # the row and the minutes.
    It 'S-INS-8: a call under another name is no sign of life: the task fails at its time limit' {
        $global:HVInstall.SignHost = 'WIN-A1B2C3'
        Set-InsNameToday
        $run = Invoke-InsRun
        (Get-InsRow $run '14.5').Result | Should -Be 'FAIL'
        $said = 'the new system gave no sign of life in 150 minutes \(read so far: .* GB, up to 100 percent into the image\)'
        (Get-InsRow $run '14.5').Detail | Should -Match $said
        $global:HVInstall.Minute | Should -Be 150
        # Windows Setup read the system image: the old system is gone, and the note says that the install began
        (Read-ChapterTwoParameters).install.started.'1' | Should -Match '\A\d{4}-\d\d-\d\d \d\d:\d\d UTC\z'
        @($global:HVInstall.Sent)[-1] | Should -Be 'POST VirtualMedia.EjectMedia'
    }

    # Given a run in which task 14.4 offered no image, or a server that is switched on; When task 14.5 is reached;
    # Then it is left out in the first case and fails in the second, and in both the server is neither started nor
    # told where to start from; So that the install never starts without its image and never under a running
    # system; As measured by the rows and the changes that were not sent.
    It 'S-INS-9: task 14.5 is left out without the image of this run, and fails on a server that is switched on' {
        $global:HVIdrac.Power = 'Off'
        $run = Invoke-InsRun -Ids '14.1', '14.5' -Answers 'y', 'root'
        (Get-InsRow $run '14.5').Result | Should -Be 'SKIP'
        (Get-InsRow $run '14.5').Detail | Should -Be 'task 14.4 has not offered an install image in this run'
        @($global:HVInstall.Sent).Count | Should -Be 0
        Reset-InsWorld
        $on = Invoke-InsRun -Ids '14.1', '14.4', '14.5' -Answers 'y', 'root', 'y', '5', '1', ''
        (Get-InsRow $on '14.5').Result | Should -Be 'FAIL'
        (Get-InsRow $on '14.5').Detail | Should -Match 'AZN-01 is not switched off \(it is On\): task 14\.3 shuts its system down first\. Nothing was started'
        @($global:HVInstall.Sent | Where-Object { $_ -match 'Reset|PATCH' }).Count | Should -Be 0
        $global:HVInstall.Closed | Should -Be 1
    }

    # Given a number of the boot mirror that an earlier run kept, and no read of the old system in this run; When
    # task 14.4 runs; Then the kept number is proposed and Enter takes it, and a number that is typed is taken in
    # its place; So that the person can give the disk that the installer named when it refused the kept one; As
    # measured by the question, and by the disk that the script and the answer file of the image name.
    It 'S-INS-13: a kept number of the boot mirror is proposed, and the number that the installer named can be typed in its place' {
        Save-InstallServerRead -Index '1' -Name 'OLD-N1' -Disk 5
        $global:HVIdrac.Power = 'Off'
        $null = Invoke-InsRun -Ids '14.1', '14.4' -Answers 'y', 'root', 'y', '', '1', ''
        $global:HVInstall.Stage['azl-pick.cmd'] | Should -Match 'select disk 5'
        (Get-InsAll) | Should -Match 'An earlier run read it as disk 5: Enter takes that number\.'
        Reset-InsWorld
        $global:HVIdrac.Power = 'Off'
        $null = Invoke-InsRun -Ids '14.1', '14.4' -Answers 'y', 'root', 'y', '8', '1', ''
        $global:HVInstall.Stage['azl-pick.cmd'] | Should -Match 'select disk 8'
        ([regex]::Matches($global:HVInstall.Stage['autounattend.xml'], '<DiskID>8</DiskID>')).Count | Should -Be 2
    }

    # Given a system that was read, carries nothing and does not act on the request of its iDRAC; When task 14.3
    # runs and the service tag is typed again at its second question; Then Windows is told from inside, under the
    # name that step 13 read, to shut down, the server is off and the row says how; when Windows does not shut down
    # either, the row says so and nothing is cut off; and without the second tag nothing more is done; So that a
    # person who stayed signed in does not stop the install of a server that carries nothing; As measured by the
    # rows, the lines and the calls.
    It 'S-INS-14: a system that was read and does not shut down is shut down from inside after its service tag is typed again' {
        Set-InsNameToday
        $global:HVInstall.ShutsDown = $false
        $run = Invoke-InsRun -Ids '14.1', '14.3' -Answers 'y', 'root', 'ABC1231', 'ABC1231'
        "$((Get-InsRow $run '14.3').Result)|$((Get-InsRow $run '14.3').Detail)" | Should -Be 'OK|AZN-01 is switched off (Windows was shut down from inside)'
        @($global:HVInstall.Inside) | Should -Be @('OLD-N1')
        @($global:HVInstall.Sent) | Should -Be @('POST ComputerSystem.Reset GracefulShutdown')
        $warn = 'WARN AZN-01 has not shut down in ten minutes. A person signed in to it can hold the request.'
        @($global:HVLines | Where-Object { $_ -eq $warn }).Count | Should -Be 1
        Reset-InsWorld
        Set-InsNameToday
        $global:HVInstall.ShutsDown = $false
        $global:HVInstall.InsideShutsDown = $false
        $still = Invoke-InsRun -Ids '14.1', '14.3' -Answers 'y', 'root', 'ABC1231', 'ABC1231'
        $said = 'AZN-01 is still On after Windows was told to shut down from inside: look at its screen'
        (Get-InsRow $still '14.3').Result | Should -Be 'FAIL'
        (Get-InsRow $still '14.3').Detail | Should -Match ([regex]::Escape($said) + '\z')
        Reset-InsWorld
        Set-InsNameToday
        $global:HVInstall.ShutsDown = $false
        $no = Invoke-InsRun -Ids '14.1', '14.3' -Answers 'y', 'root', 'ABC1231', 'n'
        (Get-InsRow $no '14.3').Detail | Should -Match 'did not switch off within ten minutes \(it is On\).*Nothing was forced\z'
        $global:HVInstall.Inside.Count | Should -Be 0
    }
}
