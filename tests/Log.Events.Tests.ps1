# The Windows events in the detail log (HyperVNode/Log/Events.ps1): when a step fails, the Warning-and-worse events of the
# named logs since the step began are EVENT lines; at the end every event of the run is in HyperV-Node_<stamp>.events.csv; a
# log that is not on the server is named once and is no error. Get-WinEvent is a stand-in here. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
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
            $FilterHashtable -and $FilterHashtable[0].Level -and $FilterHashtable[0].StartTime -ge $global:HVEventsFrom -and $MaxEvents -eq 50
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
            'Fabrikam-Not-There/Operational')
        @($facts | Where-Object { $_ -match '^the Windows events of the run: 4 written to ' }).Count | Should -Be 1
        @(Get-HVDetailKind -Path $path -Kind 'END') | Should -Match '^exit code 3 \(0x00000003\), total time '
    }
}
