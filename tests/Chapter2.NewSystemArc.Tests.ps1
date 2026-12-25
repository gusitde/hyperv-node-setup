# Step 14 of chapter 2, task 14.9 for real: the new system registers itself with Azure Arc (S-NEW-8 to S-NEW-10,
# S-NEW-14 to S-NEW-16), and notes the version that was chosen for it (S-IMG-4, S-IMG-5).
# The stand-ins are Helpers/Extra.NewSystem.ps1 for the new system and for Azure, Extra.Idrac.ps1 for task 14.1:
# no test reaches a real server or Azure. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Invoke-ArcRun {
        param([string[]]$Answers = @('y'))
        $global:HVAnswers.Clear()
        return (Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.9' -Answers (@('y', 'root') + $Answers))
    }
    function script:Get-ArcRow { param($Run) return @($Run.Rows | Where-Object { $_.Id -eq '14.9' })[0] }
    function script:Get-ArcAll { return (((@($global:HVLines) + @($global:HVConsole) + @($global:HVPrompts)) -join "`n") -replace '\s+', ' ') }
    # The looks at the registration that the task wrote, without their time: one line each.
    function script:Get-ArcLooks {
        return @($global:HVLines | Where-Object { $_ -match '^INFO \d\d:\d\dZ AZN-01: ' } | ForEach-Object { $_ -replace '^INFO \d\d:\d\dZ ', '' })
    }
    # A fresh server and window for the next case of a test.
    function script:Reset-ArcCase { Set-HVIdrac; Set-HVNewSystem; $global:HVLines.Clear(); $global:HVCalls.Clear() }
}
AfterAll {
    Remove-Variable -Name HVWho, HVIdrac, HVInstall, HVNew, HVServers, HVServerReads, HVShownAt -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 14, task 14.9: the new system registers itself with Azure Arc' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 1
        Set-HVIdrac
        Install-HVIdracMocks
        Set-HVNewSystem
        Install-HVNewSystemMocks
    }

    # Given a new system that is not registered, and a window that is signed in to Azure; When task 14.9 runs and its
    # question is answered with yes; Then Microsoft's command runs on the server with the tenant, the subscription,
    # the resource group and the region of the parameters and with the sign-in of this window, the task waits until
    # the server says that it succeeded, reads in Azure that the machine is connected, and the sign-in stands in no
    # line; So that the server is known to Azure before the cluster is formed; As measured by what was sent to the
    # server, the row and the lines.
    It 'S-NEW-8: task 14.9 registers the new system with the values of the parameters, waits for the server, and reads Azure back' {
        $run = Invoke-ArcRun
        $run.Exit | Should -Be 0
        (Get-ArcRow $run).Result | Should -Be 'OK'
        (Get-ArcRow $run).Detail | Should -Be 'Azure lists the machine AZN-01 in rg-azl-old as Connected; its Arc agent is 1.64'
        @($global:HVNew.ArcSent) | Should -Be @('aaaaaaaa-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', 'rg-azl-old', 'eastus')
        $global:HVNew.ArcToken | Should -Be 'sign-in-of-the-test'
        @($global:HVNew.Calls) | Should -Be @('who', 'register')
        $global:HVNew.SignIns | Should -Be 0
        $all = Get-ArcAll
        $all | Should -Not -Match 'sign-in-of-the-test|Pass-word-of-the-test-1'
        $all | Should -Match 'Register AZN-01 with Azure Arc in the resource group rg-azl-old\? Only a new install undoes it\.'
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 -and "$_" -notmatch ' iDRAC | certificate ' }) | Should -BeNullOrEmpty
    }

    # Given a registration that the server says has failed; one whose agent is older than Azure needs; and one that
    # the server calls done while Azure does not list the machine; When task 14.9 has run; Then each fails with its
    # own reason, although Microsoft's command ended without an error; So that a registration that did not come
    # through is never taken for one that did; As measured by the rows.
    It 'S-NEW-9: a registration that failed, an agent that is too old, or a machine that Azure does not list fails the task' {
        $global:HVNew.ArcEnds = @{ Status = 'Failed'; Connected = $false; Version = '' }
        $failed = Invoke-ArcRun
        (Get-ArcRow $failed).Result | Should -Be 'FAIL'
        (Get-ArcRow $failed).Detail | Should -Match 'the registration failed on AZN-01: its start script says Failed'
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.ArcEnds = @{ Status = 'Succeeded'; Connected = $true; Version = '1.46' }
        $old = Invoke-ArcRun
        (Get-ArcRow $old).Result | Should -Be 'FAIL'
        (Get-ArcRow $old).Detail | Should -Match 'the Arc agent of AZN-01 is 1\.46, older than 1\.63: Azure then does not see the version of its system'
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.ListedAfter = 'Disconnected'
        $unlisted = Invoke-ArcRun
        (Get-ArcRow $unlisted).Result | Should -Be 'FAIL'
        (Get-ArcRow $unlisted).Detail | Should -Match "the server says that it is registered, and Azure lists AZN-01 as 'Disconnected'"
    }

    # Given a machine that Azure lists as connected already; a window that is not signed in to Azure; and a session
    # that ends while the command runs, because the server restarts; When task 14.9 is reached; Then the first is
    # left out and nothing is sent; the second signs in after the question and registers; the third waits for the
    # server and ends well; So that a registered server is never registered twice, and a restart of the server is
    # no failure; As measured by the rows, the sign-ins and what was sent.
    It 'S-NEW-10: a registered server is left out; a window without a sign-in signs in; a session that ends is waited out' {
        $global:HVNew.Listed = 'Connected'
        $there = Invoke-ArcRun -Answers @()
        (Get-ArcRow $there).Result | Should -Be 'SKIP'
        (Get-ArcRow $there).Detail | Should -Be 'Azure lists the machine AZN-01 in rg-azl-old as Connected already'
        @($global:HVNew.Calls) | Should -Not -Contain 'register'
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.SignedIn = ''
        $fresh = Invoke-ArcRun
        (Get-ArcRow $fresh).Result | Should -Be 'OK'
        $global:HVNew.SignIns | Should -Be 1
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.ArcDrops = $true
        $dropped = Invoke-ArcRun
        (Get-ArcRow $dropped).Result | Should -Be 'OK'
        $text = 'WARN The session to the server ended before the command did: the server may restart for an update. The task waits.'
        @($global:HVLines | Where-Object { $_ -eq $text }).Count | Should -Be 1
    }

    # Given a registration that fails, one that ends without a connected agent, one in which Microsoft's command names no version, and one
    # whose session breaks off after the command named the version that was chosen from its list; When task 14.9 has run, and later the
    # server is installed again; Then the first three note nothing, the fourth notes the version under the service tag of the server,
    # with the time, and the new install takes the note away; So that step 18 knows the version of a server, which the number of
    # its Windows alone does not say; As measured by the note in the parameters file after each of them.
    It 'S-IMG-4: the version that was chosen for a server is noted when its registration succeeded, until its next install' {
        $note = { (Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json).install.version.ABC1231 }
        $said = @('Available solution updates:', '1. 12.2606.1003.205', 'Selected version: 12.2606.1003.205', 'the last line of the command')
        foreach ($status in 'Failed', 'Succeeded') {
            Reset-ArcCase
            $global:HVNew.ArcSays = $said
            $global:HVNew.ArcEnds = @{ Status = $status; Connected = $false; Version = '' }
            (Get-ArcRow (Invoke-ArcRun)).Result | Should -Be 'FAIL'
            & $note | Should -BeNullOrEmpty -Because "$status, and no agent is connected"
        }
        Reset-ArcCase
        (Get-ArcRow (Invoke-ArcRun)).Result | Should -Be 'OK'
        & $note | Should -BeNullOrEmpty
        Reset-ArcCase
        $global:HVNew.ArcSays = $said
        $global:HVNew.ArcBreaks = $true
        (Get-ArcRow (Invoke-ArcRun)).Result | Should -Be 'OK'
        @($global:HVLines | Where-Object { $_ -like 'WARN The session to the server ended before the command did*' }).Count | Should -Be 1
        (& $note).version | Should -Be '12.2606.1003.205'
        (& $note).at | Should -Match '\A\d{4}-\d\d-\d\d \d\d:\d\d UTC\z'
        (Get-InstallVersionNote -Index '1').version | Should -Be '12.2606.1003.205'
        Get-InstallVersionNote -Index '2' | Should -BeNullOrEmpty
        Save-InstallServerStarted -Index '1'
        & $note | Should -BeNullOrEmpty
    }

    # Given a first run of Microsoft's command in which one version was named, then another, and which ends when the update of the system is
    # installed and the registration has not begun; When the command runs again after r, says that there are no updates, and registers
    # the server; Then the version is noted after the first run already, it is the last one that was named, and the second run
    # leaves it; So that the version is known although the run that registered the server named none; As measured by the note
    # after both runs, and by the version of the note when the question for r is open.
    It 'S-IMG-5: the version is noted once the update is installed, and a later run that names none leaves it' {
        $note = { "$((Get-Content -LiteralPath (Get-ChapterTwoParametersPath) -Raw | ConvertFrom-Json).install.version.ABC1231.version)" }
        $global:HVNew.ArcUpdate = 'stops'
        $global:HVNew.ArcSays = @('Selected version: 12.2605.1003.9', 'Selected version: 12.2606.1003.205', 'Update completed successfully.')
        $script:AtAgain = @()
        Mock Read-Answer {
            if ($global:HVNew.ArcRuns -eq 1) { $script:AtAgain += & $note; $global:HVNew.ArcSays = @('No updates available.', 'the last line') }
            Get-HVNextAnswer -Prompt $Prompt
        }
        $run = Invoke-ArcRun -Answers 'y', 'r'
        (Get-ArcRow $run).Result | Should -Be 'OK'
        $global:HVNew.ArcRuns | Should -Be 2
        $script:AtAgain | Should -Be @('12.2606.1003.205')
        & $note | Should -Be '12.2606.1003.205'
    }

    # Given Microsoft's command that writes its lines one after another, a menu of updates and its question among
    # them, and a registration that the server does not answer at the first look, reports with a part at the second
    # and as done at the third; When task 14.9 runs; Then each line of the command is shown as it comes, as
    # "Microsoft: " and the line, in its order, before the next is written: by the task, by the script that runs the
    # command on the new system (which shows no sign-in), and by the runner of the new system; and every look
    # writes one line with its time in UTC and what it read at that look: no answer,
    # or the state of the registration with its parts and the agent of Azure Arc; So that the person sees what
    # Microsoft's command does and asks, and no look of the wait is silent or repeats an older look; As measured by
    # the lines in their order, the count of the lines shown when each next line is written (in the task, in the
    # script on the new system and in the runner), the masked sign-in line, and the length of every line.
    It 'S-NEW-14: Microsoft''s lines are shown as they come, and every look at the registration writes what it read' {
        $menu = @('Available solution updates:', '1. 12.2611.1004.13', 'Please select an update option (1-1)')
        $global:HVNew.ArcSays = @($menu)
        $global:HVNew.ArcParts = @('ArcConfiguration InProgress')
        $global:HVNew.ArcReadFails = 1
        $run = Invoke-ArcRun
        (Get-ArcRow $run).Result | Should -Be 'OK'
        @($global:HVLines | Where-Object { $_ -like 'INFO Microsoft: *' }) | Should -Be @($menu | ForEach-Object { "INFO Microsoft: $_" })
        $looks = @($global:HVLines | Where-Object { $_ -match '^INFO \d\d:\d\dZ AZN-01: ' } | ForEach-Object { $_ -replace '^INFO \d\d:\d\dZ ', '' })
        $looks | Should -Be @('AZN-01: no answer from the server: it may restart for an update',
            'AZN-01: registration InProgress (ArcConfiguration InProgress); Arc agent: not there', 'AZN-01: registration Succeeded; Arc agent: connected')
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 -and "$_" -notmatch ' iDRAC | certificate ' }) | Should -BeNullOrEmpty
        $shown = @($global:HVNew.ShownAt)
        @(1, 2 | ForEach-Object { $shown[$_] - $shown[$_ - 1] }) | Should -Be @(1, 1) -Because 'the task shows each line before the next comes'
        # the script that runs on the new system: Microsoft's lines leave it one by one, and without the sign-in
        $global:HVShownAt = [System.Collections.Generic.List[int]]::new()
        Mock Invoke-AzStackHciArcInitialization {
            foreach ($line in "signed in with $ArmAccessToken", 'two', 'three') { $global:HVShownAt.Add($global:HVLines.Count); $line }
        }
        $given = @('tenant', 'subscription', 'group', 'region', (ConvertTo-GuestSecret -Held @{ Text = 'sign-in-of-the-test' }))
        $null = @(& $script:NewArcRegister @given | ForEach-Object { Write-Line 'INFO' "Microsoft: $_" })
        $steps = @(1, 2 | ForEach-Object { $global:HVShownAt[$_] - $global:HVShownAt[$_ - 1] })
        $steps | Should -Be @(1, 1) -Because 'the script gives each line back as it comes'
        @($global:HVLines | Where-Object { $_ -eq 'INFO Microsoft: signed in with (the sign-in)' }).Count | Should -Be 1
        (@($global:HVLines) -join "`n") | Should -Not -Match 'sign-in-of-the-test'
        # the runner itself: what the remote command writes reaches the caller line by line, not at the end
        $runner = (Get-Command -Name Invoke-ChapterTwoOnNewServer -CommandType Function).ScriptBlock
        $global:HVShownAt.Clear()
        Mock Invoke-Command { foreach ($line in 'one', 'two', 'three') { $global:HVShownAt.Add($global:HVLines.Count); $line } }
        $who = New-Object System.Management.Automation.PSCredential -ArgumentList 'AZN-01\Administrator', (New-Object System.Security.SecureString)
        $null = @(& $runner -Server @{ Address = '10.10.50.11'; Credential = $who } -Script { 'x' } | ForEach-Object { Write-Line 'INFO' "Microsoft: $_" })
        @(1, 2 | ForEach-Object { $global:HVShownAt[$_] - $global:HVShownAt[$_ - 1] }) | Should -Be @(1, 1) -Because 'each line is shown before the next comes'
    }

    # Given a registration whose command first installs Microsoft's update of the system, and a restart that brings the
    # new build up, after which the start script says Succeeded with the registration not begun and no agent of Azure
    # Arc is there; When task 14.9 waits, whether a look saw the restart or only the session of the command did; Then
    # the wait ends at the first look that reads so, and the task fails with the two builds and the way on; and the
    # answer r runs the command a second time, which reads the build again and registers the server, although a look
    # times out and the next still reads the state of the first run; So that nobody waits an hour and a half for a
    # registration that does not come by itself; As measured by the looks, the waits, the reason, the runs of the
    # command and the rows.
    It 'S-NEW-15: after the update and its restart the wait ends at once, with the builds, and r runs the command again' {
        $global:HVNew.ArcUpdate = 'stops'
        $global:HVNew.ArcAfter = 1
        $global:HVNew.ArcReadFails = 1
        $run = Invoke-ArcRun -Answers @('y', '')
        (Get-ArcRow $run).Result | Should -Be 'FAIL'
        $said = "the task ran, but its result is not there: Microsoft's update is installed on AZN-01 (build 26100.32230 before " +
            "the command, 26100.34034 now), and its registration has not begun: it does not go on by itself. " +
            "Answer r to run Microsoft's command again, and choose the version that is installed"
        (Get-ArcRow $run).Detail | Should -Be $said
        $looks = @(Get-ArcLooks)
        $looks.Count | Should -Be 2
        $looks[0] | Should -Be 'AZN-01: no answer from the server: it may restart for an update'
        $looks[1] | Should -Match '^AZN-01: registration Succeeded \(update Succeeded, '
        @($global:HVCalls | Where-Object { $_ -like 'Start-Sleep*' }).Count | Should -Be 1
        # the restart seen by the session of the command alone: the server is back before the first look
        Reset-ArcCase
        $global:HVNew.ArcUpdate = 'stops'
        $global:HVNew.ArcAfter = 1
        $global:HVNew.ArcDrops = $true
        $dropped = Invoke-ArcRun -Answers @('y', '')
        (Get-ArcRow $dropped).Detail | Should -Match 'its registration has not begun: it does not go on by itself'
        @(Get-ArcLooks).Count | Should -Be 1
        # r: the command runs a second time and registers the server
        Reset-ArcCase
        $global:HVNew.ArcUpdate = 'stops'
        $global:HVNew.ArcAfter = 1
        $global:HVNew.ArcReadFails = 1
        $again = Invoke-ArcRun -Answers @('y', 'r')
        (Get-ArcRow $again).Result | Should -Be 'OK'
        @($global:HVNew.Calls | Where-Object { $_ -eq 'register' }).Count | Should -Be 2
        @($global:HVLines | Where-Object { $_ -like 'INFO 14.9 *: trying again.' }).Count | Should -Be 1
        @(Get-ArcLooks | Where-Object { $_ -like '*no answer*' }).Count | Should -Be 2 -Because 'a look of the second run timed out too'
        $stuck = [regex]::Matches((($global:HVLines -join ' ') -replace '\s+', ' '), 'ArcRegistration NotStarted\); Arc agent: not there').Count
        $stuck | Should -Be 2 -Because 'the second run read the state of the first run once, and did not end its wait for it'
    }

    # Given the same update and the same state, but no new build came up; and given a registration that goes on by
    # itself after the update and its restart, whose start script reads InProgress with its registration begun, or
    # not begun yet; When task 14.9 waits; Then the first is waited out to the end and fails as an unfinished
    # registration, without the way of r; and the others are waited for until the machine is connected, with one run
    # of the command; So that the wait is cut short only when the new build is up and the start script is done
    # without its registration; As measured by the looks, the reasons, the runs of the command and the rows.
    It 'S-NEW-16: without a new build, or with a registration that goes on by itself, the wait is not cut short' {
        $global:HVNew.ArcUpdate = 'no-build'
        $global:HVNew.ArcAfter = 1
        $run = Invoke-ArcRun -Answers @('y', '')
        (Get-ArcRow $run).Result | Should -Be 'FAIL'
        (Get-ArcRow $run).Detail | Should -Match "AZN-01 is not registered: its start script says 'Succeeded'"
        @(Get-ArcLooks).Count | Should -Be 180
        foreach ($parts in @(@('update Succeeded', 'ArcRegistration InProgress'), @('update Succeeded', 'ArcRegistration NotStarted'))) {
            Reset-ArcCase
            $global:HVNew.ArcUpdate = 'goes-on'
            $global:HVNew.ArcAfter = 3
            $global:HVNew.ArcParts = $parts
            $on = Invoke-ArcRun
            (Get-ArcRow $on).Result | Should -Be 'OK'
            @($global:HVNew.Calls | Where-Object { $_ -eq 'register' }).Count | Should -Be 1
            @(Get-ArcLooks).Count | Should -Be 3
        }
    }
}
