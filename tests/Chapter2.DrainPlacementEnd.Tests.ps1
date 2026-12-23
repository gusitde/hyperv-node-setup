# Step 11 of chapter 2: the end of the task that changes the VM placement (S-DPLC-11 to S-DPLC-14), from the review of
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
