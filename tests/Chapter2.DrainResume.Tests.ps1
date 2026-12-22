# Step 11 of chapter 2: a resume whose call breaks (S-DSTMP-10 to S-DSTMP-13), after the fifth review of 2.6.0. The cluster
# can resume a node while the answer never arrives: the connection breaks, or the window is closed. The state of the node
# then decides, and the start of the resume stands in the record for a later run. The stand-in is Helpers/Extra.Drain.ps1.
# No test reaches a real cluster. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Invoke-ResRun {
        param([string[]]$Answers)
        $global:HVDrain.Calls.Clear(); $global:HVLines.Clear(); $global:HVConsole.Clear()
        return (Invoke-HVEntryRun -Key 11 -Ids @('11.1', '11.2', '11.3', '11.4', '11.5', '11.6') -Answers $Answers)
    }
    function script:Get-ResRecord {
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.drain.json'
        return ([System.IO.File]::ReadAllText($path) | ConvertFrom-Json).records.'AZL-RUN'
    }
    # The stamps of the record as one text: is the start of the resume there, the resume, and is the return open?
    function script:Get-ResStamps {
        $record = Get-ResRecord
        return "$([bool]"$($record.resumeStartedAt)")|$([bool]"$($record.resumedAt)")|$($record.placementPending)"
    }
    function script:Get-ResText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    $script:Broken = 'Processing data from remote server RUN-N2 failed: the connection was closed.'
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVDrain -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

# In each test RUN-N1 was paused by this wizard, and taken out of the VM placement of Azure Local.
Describe 'Step 11: a resume whose call breaks' {
    BeforeEach {
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks
        Set-HVJoin; Install-HVJoinMocks; Set-HVDrain; Install-HVDrainMocks
        $script:DrainStorageTries = 3
        $null = Invoke-ResRun -Answers @('2', '1', 'RUN-N1', 'y')
    }

    # Given a cluster that resumes RUN-N1 while the connection breaks before the answer; When task 11.6 runs; Then a line
    # names the error and says that RUN-N1 is up, the task goes on, the node is resumed once and goes back into the VM
    # placement, and the row reads OK; So that an answer that got lost never leaves a node half way; As measured by the line,
    # the calls, the row and the record.
    It 'S-DSTMP-10: a resume that took effect while its call broke is taken as done, and the way back goes on' {
        $global:HVDrain.ResumeBreaksOnce = $script:Broken
        $back = Invoke-ResRun -Answers @('2', '2', 'RUN-N1')
        $back.Rows[5].Result | Should -Be 'OK'
        Get-ResText | Should -Match 'WARN The call that resumes RUN-N1 ended with an error \(Processing data from .+ was closed\.\), and RUN-N1 is up:'
        @($global:HVDrain.Calls) | Should -Be @('resume RUN-N1 on RUN-N2', 'placement in RUN-N1 on RUN-N2')
        Get-ResStamps | Should -Be 'True|True|False'
    }

    # Given the same, and a state of RUN-N1 that cannot be read right after it; When the task fails, and it is tried again
    # at once (r), or the step is chosen again in a later run; Then the record holds the start of the resume and the open
    # return; the second try finds the node up and goes on; and the later run says that this wizard started to resume
    # RUN-N1, and puts it back into the VM placement without a second resume; So that a node is never left out of the
    # placement without a word; As measured by the record, the line, the rows and the calls.
    It 'S-DSTMP-11: a resume whose end nobody could read is settled by the next try, or by a later run' {
        $global:HVDrain.ResumeBreaksOnce = $script:Broken
        $global:HVDrain.StateFailsOnce = 'Access is denied'
        $now = Invoke-ResRun -Answers @('2', '2', 'RUN-N1', 'r', 'RUN-N1')
        $now.Rows[5].Result | Should -Be 'OK'
        Get-ResStamps | Should -Be 'True|True|False'
        @($global:HVDrain.Placement.Nodes) | Should -Be @('RUN-N2', 'RUN-N1')

        Set-HVDrain
        $null = Invoke-ResRun -Answers @('2', '1', 'RUN-N1', 'y')
        $global:HVDrain.ResumeBreaksOnce = $script:Broken
        $global:HVDrain.StateFailsOnce = 'Access is denied'
        $cut = Invoke-ResRun -Answers @('2', '2', 'RUN-N1', '')
        $cut.Rows[5].Result | Should -Be 'FAIL'
        $cut.Rows[5].Detail | Should -Match 'the state of RUN-N1 could not be read after it \(Access is denied\): choose this step again'
        Get-ResStamps | Should -Be 'True|False|True'
        $since = ConvertTo-DrainTime (Get-ResRecord).resumeStartedAt
        $rest = Invoke-ResRun -Answers @('2', '1', 'RUN-N1')
        $said = "INFO RUN-N1 is up; this wizard started to resume it on $since, and how that ended was not noted\. Its return into the VM placement"
        Get-ResText | Should -Match $said
        $row = "RUN-N1 is up, and this wizard started to resume it on ${since}: task 11.6 puts it back into the VM placement of Azure Local"
        $rest.Rows[0].Detail | Should -Be $row
        @($global:HVDrain.Calls) | Should -Be @('placement in RUN-N1 on RUN-N2')
        "$(ConvertTo-DrainTime (Get-ResRecord).resumedAt)|$((Get-ResRecord).placementPending)" | Should -Be "$since|False"
        $null = Invoke-ResRun -Answers @('2', '1', 'no')
        ($global:HVConsole -join ' ') | Should -Not -Match 'What is done with RUN-N1'
    }

    # Given a cluster that refuses the resume, so that RUN-N1 stays paused; When task 11.6 runs, and the step is chosen again
    # with the cluster willing; Then the row names the refusal and that RUN-N1 is paused, the start is taken out of the
    # record, nothing goes into the VM placement, and the later run asks what is done with RUN-N1 and resumes it as ever, with
    # its workloads; So that a resume that never happened is not read as one; As measured by the rows, the record and the calls.
    It 'S-DSTMP-12: a resume that the cluster refused leaves the node paused by this wizard, and no trace of a start' {
        $global:HVDrain.ResumeRefused = 'The cluster could not resume the node.'
        $not = Invoke-ResRun -Answers @('2', '2', 'RUN-N1', '')
        $not.Rows[5].Result | Should -Be 'FAIL'
        $not.Rows[5].Detail | Should -Match 'the resume did not end as it must \(The cluster could not resume the node\.\): RUN-N1 is paused now'
        Get-ResStamps | Should -Be 'False|False|False'
        @($global:HVDrain.Calls) | Should -Be @('resume RUN-N1 on RUN-N2')
        $global:HVDrain.ResumeRefused = ''
        $back = Invoke-ResRun -Answers @('2', '2', 'RUN-N1')
        ($global:HVConsole -join ' ') | Should -Not -Match 'Who paused RUN-N1'
        $back.Rows[5].Result | Should -Be 'OK'
        @($global:HVDrain.Calls) | Should -Be @('resume RUN-N1 on RUN-N2', 'placement in RUN-N1 on RUN-N2')
    }

    # Given a record with the start of a resume whose end was not noted, and RUN-N1 paused now; When step 11 is chosen again;
    # Then it says so and asks who paused RUN-N1: with "this wizard" the resume brings its workloads home, with "somebody else"
    # it moves none, and the node goes back into the VM placement each time; So that only a pause of this wizard is ever
    # resumed with failback; As measured by the line, the question and the calls.
    It 'S-DSTMP-13: a node that is paused after a resume whose end was not noted is asked about, and moves nothing on a doubt' {
        foreach ($who in '1', '2') {
            if ($who -eq '2') { Set-HVDrain; $null = Invoke-ResRun -Answers @('2', '1', 'RUN-N1', 'y') }
            $global:HVDrain.ResumeBreaksOnce = $script:Broken
            $global:HVDrain.StateFailsOnce = 'Access is denied'
            $null = Invoke-ResRun -Answers @('2', '2', 'RUN-N1', '')
            Invoke-HVDrainPause -Node 'RUN-N1'
            $null = Invoke-ResRun -Answers @('2', $who, '2', 'RUN-N1')
            $said = 'this wizard paused it on \S+ and started to resume it on \S+, and how that ended was not noted\. RUN-N1 is paused now: it'
            Get-ResText | Should -Match $said -Because $who
            ($global:HVConsole -join ' ') | Should -Match 'Who paused RUN-N1\?' -Because $who
            $how = @{ '1' = ''; '2' = ' without failback' }[$who]
            @($global:HVDrain.Calls) | Should -Be @("resume RUN-N1 on RUN-N2$how", 'placement in RUN-N1 on RUN-N2') -Because $who
            Get-ResStamps | Should -Be 'True|True|False' -Because $who
        }
    }
}
