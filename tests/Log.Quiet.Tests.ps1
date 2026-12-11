# The look-ups where "not there" is expected are asked quietly, so that the run's log (the transcript) holds no
# TerminatingError line for them: the VM by its id on the side where it is not (Move/Facts.ps1), the cluster under its own
# name at the start of phase 5 (Phases/Move.ps1), the permissions of a folder that step 1.8 makes later
# (Start/Folder.ps1), and a Windows event log with no event of the span (Log/Events.ps1). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    if (-not (Get-Command -Name Get-Cluster -ErrorAction SilentlyContinue)) {
        function global:Get-Cluster { [CmdletBinding()] param([string]$Name) }
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Look-ups that expect "not there"' {
    BeforeEach {
        Reset-HV
        $global:HVQuietHere = [guid]'0f0e0d0c-0b0a-4909-8807-060504030201'
    }

    # S-QUIET-1 A look-up that expects "not there" writes no error into the run's log.
    #   Given   a VM that is on one side only, a cluster that does not answer under its own name, and a folder of the test
    #           VM that step 1.8 has not made yet,
    #   When    phase 5 looks for the VM by its id on both sides, asks the cluster under its name, and step 1.8 reads the
    #           owner and the permissions of the folder,
    #   Then    no such look-up is made with -ErrorAction Stop (that is what writes "PS>TerminatingError" into the
    #           transcript), Get-Acl is not run on a path that is not there, and every answer stays what it was,
    #   So that the log of a run shows real faults only, and nobody chases an expected "not there",
    #   As measured by the -ErrorAction of each Get-VM -Id and Get-Cluster call, the count of Get-Acl calls, and the
    #           answers: the VM found on its side and $null on the other, False for the cluster, no owner and no finding.
    It 'S-QUIET-1: the VM by its id, the cluster by its name and a folder not yet made are looked up quietly' {
        Mock Get-VM {
            if ($PesterBoundParameters.ContainsKey('Id') -and "$Id" -ne "$global:HVQuietHere") {
                Write-Error -Message "Hyper-V was unable to find a virtual machine with id '$Id'." -Category ObjectNotFound
                return
            }
            [pscustomobject]@{ VMId = $global:HVQuietHere; Name = 'VM01' }
        }
        (Get-MoveVM -Id "$global:HVQuietHere" -Fqdn 'node1.contoso.test').Name | Should -Be 'VM01'
        Get-MoveVM -Id '1a2b3c4d-5e6f-4a1b-9c2d-3e4f5a6b7c8d' -Fqdn 'node1.contoso.test' | Should -BeNullOrEmpty
        $loud = { $PesterBoundParameters['ErrorAction'] -eq 'Stop' -and $PesterBoundParameters.ContainsKey('Id') }
        Should -Invoke Get-VM -Times 0 -Exactly -ParameterFilter $loud
        Should -Invoke Get-VM -Times 2 -Exactly -ParameterFilter { -not $PesterBoundParameters.ContainsKey('Id') } -Because 'the list decides, a hit too'

        Mock Get-Cluster { Write-Error -Message 'The cluster service is not running on clu01.' -Category ObjectNotFound }
        Test-MoveClusterAnswers -Address 'clu01.contoso.test' | Should -BeFalse
        Should -Invoke Get-Cluster -Times 0 -Exactly -ParameterFilter { $PesterBoundParameters['ErrorAction'] -eq 'Stop' }
        Mock Get-Cluster { [pscustomobject]@{ Name = 'clu01' } }
        Test-MoveClusterAnswers -Address 'clu01.contoso.test' | Should -BeTrue

        Mock Get-Acl { throw "Cannot find path '$LiteralPath' because it does not exist." }
        $later = Join-Path $TestDrive 'Hyper-V\VM01'
        Get-ItemOwner -Path $later | Should -BeNullOrEmpty
        @(Get-ItemTrustFindings -Path $later).Count | Should -Be 0
        Should -Invoke Get-Acl -Times 0 -Exactly
        $null = Get-ItemOwner -Path "$TestDrive"
        Should -Invoke Get-Acl -Times 1 -Exactly -Because 'a folder that is there is still read'
    }

    # S-QUIET-2 A read of the Windows events that finds none writes nothing into the run's log; a log that cannot be read is said once.
    #   Given   three named logs: one where Windows finds no event of the span (it says so as an error, as Windows does), one that
    #           this account may not read (an error written as Windows writes it), and one whose read stops with an error,
    #   When    a step fails, and the events of the step are read,
    #   Then    Get-WinEvent is never asked with -ErrorAction Stop (that is what writes "PS>TerminatingError" into the transcript); the
    #           quiet log gives no record and "none in the span"; the two others give no record and "not read (<type>)"; one FACT
    #           line names the two and not the quiet one, and no line of the detail log is an ERROR,
    #   So that the run's log holds real faults only, and a log that could not be read is still told apart from a quiet one,
    #   As measured by the -ErrorAction of each Get-WinEvent call, the states of the reads, and the FACT and ERROR lines.
    It 'S-QUIET-2: a log with no event of the span is read quietly; a log that cannot be read is said once' {
        Install-HVMocks
        $path = Open-HVDetailLog
        $none = New-Object System.Exception 'No events were found that match the specified selection criteria.'
        $global:HVNone = New-Object System.Management.Automation.ErrorRecord($none, 'NoMatchingEventsFound,Microsoft.PowerShell.Commands.GetWinEventCommand',
            'ObjectNotFound', $null)
        $denied = New-Object System.UnauthorizedAccessException 'Attempted to perform an unauthorized operation.'
        $global:HVDenied = New-Object System.Management.Automation.ErrorRecord($denied, 'LogReadFailed', 'PermissionDenied', $null)
        $names = @('Fabrikam-Quiet/Admin', 'Fabrikam-Closed/Admin', 'Fabrikam-Broken/Admin')
        Mock Get-WinEvent { @($ListLog | ForEach-Object { [pscustomobject]@{ LogName = $_; IsEnabled = $true } }) } -ParameterFilter { $ListLog }
        Mock Get-WinEvent {
            $log = "$($FilterHashtable[0].LogName)"
            if ($log -eq 'Fabrikam-Quiet/Admin') { Write-Error -ErrorRecord $global:HVNone; return }
            if ($log -eq 'Fabrikam-Closed/Admin') { Write-Error -ErrorRecord $global:HVDenied; return }
            throw (New-Object System.IO.InvalidDataException 'The event log file is corrupted.')
        } -ParameterFilter { $FilterHashtable }
        $since = [DateTime]::Now.AddMinutes(-1)
        $quiet = Read-DetailEvents -Log 'Fabrikam-Quiet/Admin' -Since $since -Max 5
        "$(@($quiet.Records).Count)|$($quiet.State)" | Should -Be '0|none in the span'
        (Read-DetailEvents -Log 'Fabrikam-Closed/Admin' -Since $since -Max 5).State | Should -Be 'not read (UnauthorizedAccessException)'
        (Read-DetailEvents -Log 'Fabrikam-Broken/Admin' -Since $since -Max 5).State | Should -Be 'not read (InvalidDataException)'
        Initialize-DetailEvents -Names $names -Max 5
        $step = New-FlowStep -Id '9.6' -Name 'Start the VM' -Action { throw 'the VM did not start' }
        $null = Invoke-FlowSteps -Title 'Probe' -Steps @($step) -Ctx @{ Exit = $null }
        Should -Invoke Get-WinEvent -Times 0 -Exactly -ParameterFilter { $FilterHashtable -and $PesterBoundParameters['ErrorAction'] -eq 'Stop' }
        $gap = 'the events of the step did not all come in: Fabrikam-Closed/Admin: not read (UnauthorizedAccessException); ' +
            'Fabrikam-Broken/Admin: not read (InvalidDataException)'
        @(Get-HVDetailKind -Path $path -Kind 'FACT' | Where-Object { $_ -like 'the events of the step*' }) | Should -Be @($gap)
        @(Get-HVDetailKind -Path $path -Kind 'ERROR' | Where-Object { $_ -match 'Get-WinEvent|No events were found' }).Count | Should -Be 0
        Close-DetailLog
    }
}
