# The Windows events in the detail log (HyperVNode/Log/Events.ps1): when a step fails, the Warning-and-worse events of the
# named logs since the step began are EVENT lines; at the end every event of the run is in HyperV-Node_<stamp>.events.csv; a
# log that is not on the server is named once and is no error. Get-WinEvent is a stand-in here. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The stand-in of four logs (S-LOG-11): three events, none of the span (as Windows says it), refused, and one event.
    $none = New-Object System.Exception 'No events were found that match the specified selection criteria.'
    $script:HVNoEvents = New-Object System.Management.Automation.ErrorRecord($none, 'NoMatchingEventsFound,Microsoft.PowerShell.Commands.GetWinEventCommand',
        'ObjectNotFound', $null)
    function script:Get-HVFourLogs {
        param([string]$Log, [long]$Max)
        if ($Log -eq 'Fabrikam-Quiet/Admin') { throw $script:HVNoEvents }
        if ($Log -eq 'Fabrikam-Closed/Admin') { throw (New-Object System.UnauthorizedAccessException 'Attempted to perform an unauthorized operation.') }
        if ($Log -eq 'Fabrikam-One/Admin') { return @(New-HVEvent -Id 9) }
        return @($global:HVThree | Select-Object -First $Max)
    }
}
AfterAll {
    Close-DetailLog
    Restore-HVEnvironment
}

Describe 'The detail log: the Windows events of a failed step and of the run' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Close-DetailLog
    }
    AfterEach { Close-DetailLog }

    It 'S-LOG-9: a failed step: its Warning-and-worse events are EVENT lines; at the end all events are in the file; a missing log is one FACT' {
        # Given: two of the three named logs are on the server; each holds one Error or Warning event and one Information event
        $path = Open-HVDetailLog
        $global:HVEventsFrom = [DateTime]::Now
        $vmms = 'Microsoft-Windows-Hyper-V-VMMS'
        $global:HVEvents = @{
            'System'         = @((New-HVEvent -Message "The service stopped.`r`nIt was restarted."),
                (New-HVEvent -Provider 'EventLog' -Id 6013 -Level 4 -LevelName 'Information' -Message 'The system uptime is 600 seconds.'))
            "$vmms-Admin"    = @((New-HVEvent -Provider $vmms -Id 16010 -Level 3 -LevelName 'Warning' -Message ('x' * 500)),
                (New-HVEvent -Provider $vmms -Id 13002 -Level 4 -LevelName 'Information' -Message 'A new VM was made.'))
        }
        Mock Get-WinEvent {
            @($global:HVEvents.Keys | Where-Object { $ListLog -contains $_ } | ForEach-Object { [pscustomobject]@{ LogName = $_; IsEnabled = $true } })
        } -ParameterFilter { $ListLog }
        Mock Get-WinEvent {
            $all = @($global:HVEvents[$FilterHashtable[0].LogName])
            if ($FilterHashtable[0].Level) { $all = @($all | Where-Object { @($FilterHashtable[0].Level) -contains $_.Level }) }
            $all
        } -ParameterFilter { $FilterHashtable }
        Initialize-DetailEvents -Names @('System', "$vmms-Admin", 'Fabrikam-Not-There/Operational') -Max 50
        $step = New-FlowStep -Id '9.5' -Name 'Start the VM' -Action { throw 'the VM did not start' }
        # When: the step fails (its FAIL line is written), and later the run ends
        { $null = Invoke-FlowSteps -Title 'Probe' -Steps @($step) -Ctx @{ Exit = $null } } | Should -Not -Throw
        $events = @(Get-HVDetailKind -Path $path -Kind 'EVENT')
        Close-DetailLog -ExitCode 3 -Ended $true
        # Then: the two Warning-and-worse events are EVENT lines, in the order of their time, the message on one line and cut at 400
        $events.Count | Should -Be 2
        $error1 = '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z \| System \| Service Control Manager \| 7031 \| Error \| The service stopped\. It was restarted\.$'
        @($events | Where-Object { $_ -match $error1 }).Count | Should -Be 1
        $warning = @($events | Where-Object { $_ -match '\| Microsoft-Windows-Hyper-V-VMMS-Admin \| Microsoft-Windows-Hyper-V-VMMS \| 16010 \| Warning \| x+' })
        $warning.Count | Should -Be 1
        ($warning[0] -replace '^.*\| Warning \| ', '').Length | Should -BeLessOrEqual 400
        Should -Invoke Get-WinEvent -Times 2 -Exactly -ParameterFilter {
            $FilterHashtable -and $FilterHashtable[0].Level -and $FilterHashtable[0].StartTime -ge $global:HVEventsFrom -and $MaxEvents -eq 51
        }
        # Then: the events file holds every event of the run window, with its columns
        $csv = $path -replace '\.detail\.log$', '.events.csv'
        $rows = @(Import-Csv -LiteralPath $csv)
        $rows.Count | Should -Be 4
        @($rows[0].PSObject.Properties.Name) | Should -Be @('TimeUtc', 'Log', 'Provider', 'Id', 'Level', 'Machine', 'Message')
        $info = @($rows | Where-Object { $_.Log -eq 'System' -and $_.Id -eq '6013' -and $_.Level -eq 'Information' })
        @($info | Where-Object { $_.Machine -eq 'HV-NODE-01.corp.example' }).Count | Should -Be 1
        @($rows | Where-Object { $_.Log -eq 'Microsoft-Windows-Hyper-V-VMMS-Admin' }).Count | Should -Be 2
        # Then: the log that is not there is named once, in one FACT line, and nothing threw
        $facts = @(Get-HVDetailKind -Path $path -Kind 'FACT')
        @($facts | Where-Object { $_ -match 'Fabrikam-Not-There/Operational' }).Count | Should -Be 1
        $facts | Should -Contain ('Windows event logs read: 2 of 3, at most 50 events of a log in one read; left out (not on this server, or switched off): ' +
            'Fabrikam-Not-There/Operational. Only the events of this server are read: those of a node only after a step that failed on it.')
        @($facts | Where-Object { $_ -match '^the Windows events of the run: 4 written to ' }).Count | Should -Be 1
        @(Get-HVDetailKind -Path $path -Kind 'END') | Should -Match '^exit code 3 \(0x00000003\), total time '
    }

    # S-LOG-10 EventLogs * reads every enabled log that holds events of the run, less the logs of EventLogsSkip.
    #   Given   EventLogs * with the default of EventLogsSkip, and a server with a log written during the run, one written before
    #           it, one that is empty, one that is switched off, and two of the skip list that were written during the run,
    #   When    the run looks up its logs, and its events are written at the end; then again with EventLogs naming * and Security,
    #   Then    one FACT line says that every enabled log with events of the run is read, the most events of one read, the logs
    #           never read unless named, and that only this server's events are read; only the log written during the run is
    #           read, and the FACT line of the events file names it and the two logs that EventLogsSkip left out; a log of the
    #           skip list that EventLogs names is read,
    #   So that the events of every program are in the zip without a list to keep, and the logs that may hold what an account
    #           typed are read only when someone names them,
    #   As measured by the FACT lines and the logs that Get-WinEvent was asked for.
    It 'S-LOG-10: EventLogs * reads every enabled log with events of the run, less EventLogsSkip, and says which' {
        $path = Open-HVDetailLog
        $start = $script:DetailLog.StartLocal
        $global:HVLogs = @(
            [pscustomobject]@{ LogName = 'System'; IsEnabled = $true; RecordCount = 9; LastWriteTime = $start.AddMinutes(1) }
            [pscustomobject]@{ LogName = 'Application'; IsEnabled = $true; RecordCount = 9; LastWriteTime = $start.AddMinutes(-5) }
            [pscustomobject]@{ LogName = 'Fabrikam-Empty/Operational'; IsEnabled = $true; RecordCount = 0; LastWriteTime = $start.AddMinutes(1) }
            [pscustomobject]@{ LogName = 'Fabrikam-Off/Debug'; IsEnabled = $false; RecordCount = 3; LastWriteTime = $start.AddMinutes(1) }
            [pscustomobject]@{ LogName = 'Security'; IsEnabled = $true; RecordCount = 9; LastWriteTime = $start.AddMinutes(1) }
            [pscustomobject]@{ LogName = 'Microsoft-Windows-PowerShell/Operational'; IsEnabled = $true; RecordCount = 9; LastWriteTime = $start.AddMinutes(1) })
        Mock Get-WinEvent { @($global:HVLogs | Where-Object { $ListLog -contains '*' -or $ListLog -contains $_.LogName }) } -ParameterFilter { $ListLog }
        Mock Get-WinEvent { @(New-HVEvent) } -ParameterFilter { $FilterHashtable }
        $skip = @($script:Defaults.EventLogsSkip)
        Initialize-DetailEvents -Names @('*') -Skip $skip -Max 2000
        Save-DetailEvents
        $said = 'Windows event logs read: every enabled log that holds events of the run (EventLogs *), at most 2000 events of a log in one read; ' +
            'never read unless named (EventLogsSkip): Security, Microsoft-Windows-PowerShell/Operational, Windows PowerShell, ' +
            'PowerShellCore/Operational. Only the events of this server are read: those of a node only after a step that failed on it.'
        @(Get-HVDetailKind -Path $path -Kind 'FACT') | Should -Contain $said
        Should -Invoke Get-WinEvent -Times 1 -Exactly -ParameterFilter { $FilterHashtable }
        Should -Invoke Get-WinEvent -Times 1 -Exactly -ParameterFilter { $FilterHashtable -and $FilterHashtable[0].LogName -eq 'System' }
        $text = [System.IO.File]::ReadAllText($path)
        $text | Should -Match 'the Windows events of the run: 1 written to .+\r\n    read: System: 1 event\r\n'
        $text | Should -Match '    left out by EventLogsSkip, with events of the run: Security, Microsoft-Windows-PowerShell/Operational\r\n'

        Initialize-DetailEvents -Names @('*', 'Security') -Skip $skip -Max 2000
        Save-DetailEvents
        Should -Invoke Get-WinEvent -Times 1 -Exactly -ParameterFilter { $FilterHashtable -and $FilterHashtable[0].LogName -eq 'Security' }
        @(Get-HVDetailKind -Path $path -Kind 'FACT') | Should -Contain ('Windows event logs read: every enabled log that holds events of the run ' +
            '(EventLogs *), and Security, at most 2000 events of a log in one read; never read unless named (EventLogsSkip): ' +
            'Microsoft-Windows-PowerShell/Operational, Windows PowerShell, PowerShellCore/Operational. Only the events of this server are read: ' +
            'those of a node only after a step that failed on it.')
    }

    # S-LOG-11 Each log says what its read came to: a log with no events is told from a read that failed, and a cut one says so.
    #   Given   four named logs: one with three events and a most of two per read, one where Windows finds no event of the span,
    #           one that this account may not read, and one with one event,
    #   When    a step fails, and later the events of the run are written,
    #   Then    one more event than the most is asked for; the cut log keeps its newest two and says "the newest 2: more were
    #           logged"; the empty one "none in the span"; the refused one "not read (UnauthorizedAccessException)"; the last
    #           "1 event"; after the failed step one FACT line names only the cut and the refused log,
    #   So that a reader never takes a read that failed, or a cut one, for a quiet log,
    #   As measured by the FACT lines, the rows of the events file and the MaxEvents asked for.
    It 'S-LOG-11: each log says what its read came to: its events, none in the span, the newest only, or not read' {
        $path = Open-HVDetailLog
        $now = [DateTime]::Now
        $global:HVThree = @((New-HVEvent -Id 1 -Time $now.AddSeconds(3)), (New-HVEvent -Id 2 -Time $now.AddSeconds(2)),
            (New-HVEvent -Id 3 -Time $now.AddSeconds(1)))
        $names = @('Fabrikam-Busy/Admin', 'Fabrikam-Quiet/Admin', 'Fabrikam-Closed/Admin', 'Fabrikam-One/Admin')
        Mock Get-WinEvent { @($ListLog | ForEach-Object { [pscustomobject]@{ LogName = $_; IsEnabled = $true } }) } -ParameterFilter { $ListLog }
        Mock Get-WinEvent { Get-HVFourLogs -Log $FilterHashtable[0].LogName -Max $MaxEvents } -ParameterFilter { $FilterHashtable }
        Initialize-DetailEvents -Names $names -Max 2
        $step = New-FlowStep -Id '9.6' -Name 'Start the VM' -Action { throw 'the VM did not start' }
        $null = Invoke-FlowSteps -Title 'Probe' -Steps @($step) -Ctx @{ Exit = $null }
        Save-DetailEvents
        Should -Invoke Get-WinEvent -Times 8 -Exactly -ParameterFilter { $FilterHashtable -and $MaxEvents -eq 3 }
        $gap = 'the events of the step did not all come in: Fabrikam-Busy/Admin: the newest 2: more were logged; ' +
            'Fabrikam-Closed/Admin: not read (UnauthorizedAccessException)'
        @(Get-HVDetailKind -Path $path -Kind 'FACT') | Should -Contain $gap
        $text = [System.IO.File]::ReadAllText($path)
        foreach ($said in 'Fabrikam-Busy/Admin: the newest 2: more were logged', 'Fabrikam-Quiet/Admin: none in the span',
            'Fabrikam-Closed/Admin: not read (UnauthorizedAccessException)', 'Fabrikam-One/Admin: 1 event') {
            $text | Should -Match ('\r\n    read: ' + [regex]::Escape($said) + '\r\n')
        }
        $rows = @(Import-Csv -LiteralPath ($path -replace '\.detail\.log$', '.events.csv'))
        @($rows | Where-Object { $_.Log -eq 'Fabrikam-Busy/Admin' } | ForEach-Object { $_.Id }) | Sort-Object | Should -Be @('1', '2')
        @($rows | Where-Object { $_.Log -eq 'Fabrikam-One/Admin' }).Count | Should -Be 1
    }

    # S-LOG-12 Only this server's events are read; after a step that failed on a node, the node's events are read once, over a way that
    #           is open already, in a time limit.
    #   Given   a step on the node AZL-N1 that fails three times: before the node answered over WinRM in this run; after it answered (the
    #           Kerberos session of the link read), with the job on the node ending in time; and with a job that does not end within
    #           EventNodeSeconds (30),
    #   When    the step fails each time,
    #   Then    first one FACT line "not read: no way to AZL-N1 is open here" and no remote command; then one job on the node
    #           (Invoke-Command -AsJob with Kerberos, the function Read-DetailNodeLogs as it is, the logs of the run), its events as EVENT
    #           lines with the node's name and one FACT line with what each log came to, and the job removed; then "not read: AZL-N1
    #           did not answer within 30 s", the late job left to end on its own; the function that runs on the node keeps the newest
    #           events of a log and says that more were logged,
    #   So that what a node logged when a step failed on it is in the log, and the log opens no new way and never waits without end,
    #   As measured by the FACT and EVENT lines, the remote commands and their parameters, and the objects of Read-DetailNodeLogs.
    It 'S-LOG-12: after a step that failed on a node, its events are read once over a way already open, in a time limit, or it says why not' {
        $path = Open-HVDetailLog
        Mock Get-WinEvent { @() } -ParameterFilter { $ListLog }
        Mock Get-WinEvent { @() } -ParameterFilter { $FilterHashtable }
        Initialize-DetailEvents -Names @('*') -Skip @('Security') -Max 100 -NodeSeconds 30
        $global:HVJob = [pscustomobject]@{ Id = 7 }
        $global:HVJobRows = @([pscustomobject]@{ State = 'System: 1 event' }, [pscustomobject]@{ TimeUtc = '2026-01-31T10:16:00.000Z'; Log = 'System'
                Provider = 'Service Control Manager'; Id = 7031; Level = 'Error'; Machine = 'azl-n1.corp.example'; Message = 'The service stopped.' })
        # A job is a stand-in object here: the type of the parameter Job of the job commands is taken off.
        Mock Invoke-Command { $global:HVJob }
        Mock Wait-Job { $global:HVJob } -RemoveParameterType 'Job'
        Mock Receive-Job { $global:HVJobRows } -RemoveParameterType 'Job'
        Mock Remove-Job { } -RemoveParameterType 'Job'
        $ctx = @{ Exit = $null; Node = @{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' } }
        $step = New-FlowStep -Id '5.4' -Name 'Move the VM' -Action { throw 'the move failed' }
        $head = 'the events of AZL-N1 since the step began'
        $null = Invoke-FlowSteps -Title 'Probe' -Steps @($step) -Ctx $ctx
        @(Get-HVDetailKind -Path $path -Kind 'FACT') | Should -Contain "${head}: not read: no way to AZL-N1 is open here"
        Should -Invoke Invoke-Command -Times 0 -Exactly

        Mock New-CimSession { [pscustomobject]@{ Id = 1 } }
        foreach ($name in 'Get-CimInstance', 'Remove-CimSession') { Mock $name { } }
        $null = Read-KerberosCluster -Fqdn 'azl-n1.corp.example' -ClassName 'Win32_ComputerSystem'
        $null = Invoke-FlowSteps -Title 'Probe' -Steps @($step) -Ctx $ctx
        Should -Invoke Invoke-Command -Times 1 -Exactly -ParameterFilter {
            $ComputerName -eq 'azl-n1.corp.example' -and $AsJob -and $Authentication -eq 'Kerberos' -and
            "$ScriptBlock" -eq "${function:Read-DetailNodeLogs}" -and
            $ArgumentList[2] -eq $true -and @($ArgumentList[1]) -contains 'Security' -and $ArgumentList[4] -eq 100
        }
        Should -Invoke Wait-Job -Times 1 -Exactly -ParameterFilter { $Timeout -eq 30 }
        $event = '2026-01-31T10:16:00.000Z | AZL-N1 System | Service Control Manager | 7031 | Error | The service stopped.'
        @(Get-HVDetailKind -Path $path -Kind 'EVENT') | Should -Contain $event
        @(Get-HVDetailKind -Path $path -Kind 'FACT') | Should -Contain "$head, read over WinRM: 1 (Critical, Error and Warning): System: 1 event"
        Should -Invoke Remove-Job -Times 1 -Exactly

        Mock Wait-Job { $null } -RemoveParameterType 'Job'
        $null = Invoke-FlowSteps -Title 'Probe' -Steps @($step) -Ctx $ctx
        @(Get-HVDetailKind -Path $path -Kind 'FACT') | Should -Contain "${head}: not read: AZL-N1 did not answer within 30 s"
        Should -Invoke Remove-Job -Times 1 -Exactly

        Mock Get-WinEvent { @((New-HVEvent -Id 1), (New-HVEvent -Id 2)) } -ParameterFilter { $FilterHashtable }
        $got = @(Read-DetailNodeLogs -Names @('System') -Skip @() -All $false -SinceUtc ([DateTime]::UtcNow) -Max 1)
        @($got | Where-Object { $_.PSObject.Properties['State'] } | ForEach-Object { $_.State }) | Should -Be @('System: the newest 1: more were logged')
        $rows = @($got | Where-Object { -not $_.PSObject.Properties['State'] })
        $rows.Count | Should -Be 1
        "$($rows[0].Id)|$($rows[0].Log)|$($rows[0].Machine)" | Should -Be '1|System|HV-NODE-01.corp.example'
    }
}
