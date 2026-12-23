# Step 11 of chapter 2: the end of the task that changes the VM placement (S-DPLC-11 to S-DPLC-16), from the reviews of
# 23 December 2026: Windows holds a password for that task, so it must never stay on a node, whatever becomes of the
# wizard's window; and a return into the placement is done only when the placement holds the node. No test reaches a
# server or makes a task of Windows. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Prefix = 'HyperV-Node-Setup-'
    # The object of Windows that makes a task, as far as the wizard uses it: it notes what it was given.
    function script:New-PlcScheduler {
        $time = [pscustomobject]@{ StartBoundary = ''; EndBoundary = '' }
        $act = [pscustomobject]@{ Path = ''; Arguments = '' }
        $task = [pscustomobject]@{ Principal = [pscustomobject]@{ RunLevel = 0 }
            Settings = [pscustomobject]@{ ExecutionTimeLimit = ''; DeleteExpiredTaskAfter = '' }
            Triggers = (New-PlcMaker -Makes $time); Actions = (New-PlcMaker -Makes $act); Time = $time; Act = $act }
        $folder = [pscustomobject]@{ }
        $folder | Add-Member -MemberType ScriptMethod -Name RegisterTaskDefinition -Value {
            $global:HVPlc.Made = @($args)
            $made = [pscustomobject]@{ }
            $made | Add-Member -MemberType ScriptMethod -Name Run -Value { $global:HVPlc.Ran++ } -PassThru
        }
        $service = [pscustomobject]@{ Task = $task; Folder = $folder }
        $service | Add-Member -MemberType ScriptMethod -Name Connect -Value { }
        $service | Add-Member -MemberType ScriptMethod -Name NewTask -Value { $this.Task }
        $service | Add-Member -MemberType ScriptMethod -Name GetFolder -Value { $this.Folder }
        return $service
    }
    function script:New-PlcMaker {
        param($Makes)
        return ([pscustomobject]@{ Makes = $Makes } | Add-Member -MemberType ScriptMethod -Name Create -Value { $this.Makes } -PassThru)
    }
    function script:Start-PlcTask {
        $secret = ConvertTo-SecureString -String 'Pass-word-of-the-test-1' -AsPlainText -Force
        $account = New-Object System.Management.Automation.PSCredential('CORP\cluster-admin', $secret)
        & $script:PlacementStartScript -Id "${script:Prefix}aaaaaaaaaaaa" -Encoded 'QQA=' -Account $account -Minutes 20 -Prefix $script:Prefix
    }
}
AfterAll {
    Remove-Variable -Name HVDrain, HVWho, HVJoin, HVPlc -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The VM placement: the task never stays on the node' {
    BeforeEach {
        Reset-HV; Install-HVMocks
        $global:HVPlc = @{ Made = @(); Ran = 0; Old = @(); Gone = @(); Files = @() }
        $script:Scheduler = New-PlcScheduler
        Mock New-Object -ParameterFilter { $ComObject -eq 'Schedule.Service' } { $script:Scheduler }
        Mock Get-ScheduledTask { $global:HVPlc.Old }
        Mock Unregister-ScheduledTask { $global:HVPlc.Gone += $TaskName }
        Mock Remove-Item { $global:HVPlc.Files += $Path }
    }

    # Given a node with a task that an earlier run left; When the wizard starts a new one; Then the old one is taken away
    # with its files, and the new one has no time to start by itself, a limit for its run, and an end after which Windows
    # removes it; So that a closed window or a node that goes down leaves no password behind; As measured by the task.
    It 'S-DPLC-11: an old task is taken away, and Windows removes the new one by itself when nobody else does' {
        $global:HVPlc.Old = @([pscustomobject]@{ TaskName = "${script:Prefix}bbbbbbbbbbbb"; State = 'Ready' })
        Start-PlcTask
        $global:HVPlc.Gone | Should -Be @("${script:Prefix}bbbbbbbbbbbb")
        $global:HVPlc.Files | Should -Be @("C:\Windows\Temp\$script:Prefix*.json*")
        $global:HVPlc.Made[0] | Should -Be "${script:Prefix}aaaaaaaaaaaa"
        @($global:HVPlc.Made[3..5]) | Should -Be @('CORP\cluster-admin', 'Pass-word-of-the-test-1', 1)
        $task = $global:HVPlc.Made[1]
        $task.Principal.RunLevel | Should -Be 1
        $task.Settings.ExecutionTimeLimit | Should -Be 'PT21M'
        $task.Settings.DeleteExpiredTaskAfter | Should -Be 'PT0S'
        [datetime]$task.Time.StartBoundary | Should -BeLessThan (Get-Date).AddHours(-1)
        ([datetime]$task.Time.EndBoundary - (Get-Date)).TotalMinutes | Should -BeGreaterThan 21
        ([datetime]$task.Time.EndBoundary - (Get-Date)).TotalMinutes | Should -BeLessThan 26
        $task.Act.Arguments | Should -Match '-EncodedCommand QQA=\z'
        $global:HVPlc.Ran | Should -Be 1
    }

    # Given the command of an earlier run that still works on the node, for its window was closed; When the wizard starts a
    # new one; Then nothing is started or taken away, and the reason says to wait; So that two of Microsoft's commands never
    # work on one node at the same time; As measured by the message and the calls.
    It 'S-DPLC-12: while the command of an earlier run still works, no second one is started' {
        $global:HVPlc.Old = @([pscustomobject]@{ TaskName = "${script:Prefix}bbbbbbbbbbbb"; State = 'Running' })
        { Start-PlcTask } | Should -Throw 'the command of an earlier run still works on *: try again when it has ended'
        $global:HVPlc.Gone.Count + $global:HVPlc.Files.Count + $global:HVPlc.Ran | Should -Be 0
    }

    # Given a command that works; When the run is stopped from outside, as Ctrl+C does; Then the task is ended and taken
    # away on the node; So that nobody has to look for it; As measured by the calls of a run that was stopped.
    It 'S-DPLC-13: Ctrl+C ends the task and takes it away' {
        $stand = @'
function Write-Line { param($Level, $Text) Add-Mark "$Level $Text" }
function Invoke-ChapterTwoOnServer { param($Server, $Script, $Arguments, $Seconds)
    if ("$Script" -eq "$script:PlacementStartScript") { Add-Mark "start $($Arguments[0])"; return }
    if ("$Script" -eq "$script:PlacementEndScript") { Add-Mark "end $($Arguments[0])"; return }
    Add-Mark 'waiting'; Start-Sleep -Seconds 60 }
$script:PlacementSeconds = 0
'@
        $run = @{ Source = @('../AzureLocalCluster/Drain/Placement.ps1'); Stand = $stand; MarkFile = (Join-Path $TestDrive 'placement-marks.txt') }
        $marks = @(Invoke-HVStoppedRun @run -Call 'Invoke-ChapterTwoPlacementOut -Via RUN-N2 -Node RUN-N1 -Account $null')
        $marks.Count | Should -Be 3
        $marks[0] | Should -Match "\Astart $script:Prefix[0-9a-f]{12}\z"
        $marks[2] | Should -Be ($marks[0] -replace '\Astart', 'end')
    }
}

Describe 'The VM placement: what the wizard asks of the node about the task' {
    BeforeEach {
        Reset-HV; Install-HVMocks
        $global:HVPlc = @{ Done = @(); Tasks = @('the-task'); Seconds = @(); Clock = 0; State = 'Ready' }
        $script:File = Join-Path $TestDrive "answer-$([guid]::NewGuid().ToString('N')).json"
        Mock Get-ScheduledTask { if ($global:HVPlc.Tasks -contains $TaskName) { [pscustomobject]@{ State = $global:HVPlc.State } } }
        Mock Get-ScheduledTaskInfo { [pscustomobject]@{ LastTaskResult = 267009 } }
        Mock Stop-ScheduledTask { $global:HVPlc.Done += "stop $TaskName"; [System.IO.File]::AppendAllText($script:File, ' until it was stopped') }
        Mock Unregister-ScheduledTask { $global:HVPlc.Done += "away $TaskName"; $global:HVPlc.Tasks = @() }
        # The stand-in of the helpers deletes nothing that has a drive letter. The two files of this test go for real.
        Mock Remove-Item { & $global:RealRemoveItem -LiteralPath $LiteralPath -Force:$Force } -ParameterFilter { "$LiteralPath" -like "$script:File*" }
    }

    # Given the task on the node, in each of its states, with and without its answer; When the wizard looks; Then it gets
    # the state, what Windows says of the last run, and the answer, or that the task is gone; and When the wizard ends the
    # task; Then the task is stopped before anything else, what it had written by then is given back, and neither the task,
    # its answer nor half an answer is left; and a task that is still there is an error; So that no password stays on the
    # node, and nothing is said to have ended that still works; As measured by the calls, the answers and the files.
    It 'S-DPLC-15: a look tells the state and the answer, and the end stops the task, takes it away and leaves no file' {
        foreach ($state in 'Running', 'Ready') {
            $global:HVPlc.State = $state
            $look = & $script:PlacementReadScript -Id 'the-task' -File $script:File
            "$($look.State)|$($look.Result)|$($look.Answer)" | Should -BeExactly "$state|267009|"
        }
        [System.IO.File]::WriteAllText($script:File, 'the answer')
        [System.IO.File]::WriteAllText("$script:File.new", 'half')
        (& $script:PlacementReadScript -Id 'the-task' -File $script:File).Answer | Should -BeExactly 'the answer'
        & $script:PlacementEndScript -Id 'the-task' -File $script:File | Should -BeExactly 'the answer until it was stopped'
        $global:HVPlc.Done | Should -Be @('stop the-task', 'away the-task')
        [System.IO.File]::Exists($script:File) -or [System.IO.File]::Exists("$script:File.new") | Should -BeFalse
        (& $script:PlacementReadScript -Id 'the-task' -File $script:File).State | Should -BeExactly 'gone'
        $global:HVPlc.Tasks = @('the-task')
        Mock Unregister-ScheduledTask { }
        { & $script:PlacementEndScript -Id 'the-task' -File $script:File } | Should -Throw 'the task the-task is still there'
    }

    # Given a command that ends between the last look and the time limit; When the wizard ends the task; Then the answer
    # that it had written counts, and the task does not fail; and each look gives up after half a minute, for a node that
    # does not answer must not stretch the limit; So that a node that is out is never called one that is not; As measured by
    # the nodes that are given back, and the seconds that each look was given.
    It 'S-DPLC-16: an answer that comes right at the time limit counts, and no look takes longer than half a minute' {
        Mock Start-Sleep { $global:HVPlc.Clock += 400 }
        Mock Get-PlacementSeconds { $global:HVPlc.Clock }
        Mock Invoke-ChapterTwoOnServer {
            if ("$Script" -eq "$script:PlacementReadScript") { $global:HVPlc.Seconds += $Seconds; return @{ State = 'Running'; Result = ''; Answer = '' } }
            if ("$Script" -eq "$script:PlacementEndScript") { return '{"Nodes":["RUN-N2"],"Error":""}' }
        }
        $account = New-Object System.Management.Automation.PSCredential('CORP\cluster-admin', (New-Object System.Security.SecureString))
        @(Invoke-ChapterTwoPlacementOut -Via 'RUN-N2' -Node 'RUN-N1' -Account $account) | Should -Be @('RUN-N2')
        $global:HVPlc.Seconds | Should -Be @(30, 30, 30)
    }
}

Describe 'The VM placement: a return is done when the placement holds the node' {
    BeforeEach {
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks
        Set-HVJoin; Install-HVJoinMocks; Set-HVDrain; Install-HVDrainMocks
        $script:DrainStorageTries = 3
    }

    # Given a way back that ends well while the placement does not hold the node; When task 11.6 runs; Then it fails and
    # names the nodes that are in, and the return stays open in the record; So that the next run offers it again; As
    # measured by the row and the record.
    It 'S-DPLC-14: a node that is not in the placement after the way back leaves the return open' {
        $ids = @('11.1', '11.2', '11.3', '11.4', '11.5', '11.6')
        $null = Invoke-HVEntryRun -Key 11 -Ids $ids -Answers '2', '1', 'RUN-N1', 'y'
        Mock Invoke-ChapterTwoPlacementIn { @('RUN-N2') }
        $back = Invoke-HVEntryRun -Key 11 -Ids $ids -Answers '2', '2', 'RUN-N1'
        $back.Rows[5].Result | Should -Be 'FAIL'
        $back.Rows[5].Detail | Should -Match 'RUN-N1 is not in the VM placement of Azure Local after Microsoft''s command \(it holds RUN-N2\)'
        $record = ([System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.drain.json')) | ConvertFrom-Json).records.'AZL-RUN'
        $record.placementPending | Should -BeTrue
        "$($record.placementInAt)" | Should -Be ''
    }
}
