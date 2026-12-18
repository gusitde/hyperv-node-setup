# Step 7 of chapter 2, task 7.6 for real: the rights of the account on the servers (S-SRVR-1 to S-SRVR-9). The
# task asks which cluster is the old one and reads whether the account of the person who does the work is an
# administrator of this server and of every node of that cluster, and may manage the cluster. It changes nothing.
# What cannot be read, and what the readers themselves return: Chapter2.RightsServersUnread.Tests.ps1.
# The stand-ins: Helpers/Extra.Servers.ps1, Extra.Drain.ps1 and Extra.AddNode.ps1 for the cluster, Extra.Who.ps1
# for the directory. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVDrain, HVAdmins -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 7, task 7.6: the rights of the account on the servers are read' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVJoin
        Install-HVJoinMocks
        Set-HVDrain
        Install-HVDrainMocks
        Set-HVAdmins
        Install-HVAdminsMocks
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-545', 'S-1-5-21-1-2-3-513') }
        Set-HVGiveFile
    }

    # Given an account that is in the group Administrators of this server and of both nodes, in a cluster that
    # gives its nodes' administrators full control; When task 7.6 runs and the old cluster is chosen; Then three
    # lines read OK, every server is read once, the old cluster is kept in the parameters file, and nothing is
    # changed; So that the work on the old cluster can begin; As measured by the row, the lines, the reads, the
    # file and the changes.
    It 'S-SRVR-1: an administrator of this server and of every node reads three lines OK, and the old cluster is kept' {
        Add-HVServersMember
        $run = Invoke-HVServersRun
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be '3 of 3 lines are OK'
        # the question is the one of this task, not the one of step 11, whose function it uses
        $console = $global:HVConsole -join "`n"
        $console | Should -Match 'Which cluster is the old cluster, whose nodes are read\?'
        $console | Should -Not -Match 'Which cluster has the node that is paused\?'
        $lines = Get-HVServersLines
        $lines['SV-1'] | Should -Match '^OK SV-1 CORP\\helper is an administrator of \S+\.$'
        $lines['SV-2'] | Should -Be 'OK SV-2 CORP\helper is an administrator of 2 of 2 node(s): RUN-N1, RUN-N2.'
        $lines['SV-3'] | Should -Be 'OK SV-3 full control of AZL-RUN, as an administrator of its node RUN-N1.'
        @($global:HVAdmins.Reads) | Should -Be @('admins', 'admins RUN-N1', 'admins RUN-N2', 'access RUN-N1')
        $file = Read-ChapterTwoParameters
        "$($file.oldCluster.name)" | Should -Be 'AZL-RUN'
        "$($file.oldCluster.node)" | Should -Be 'RUN-N1'
        @($global:HVLines | Where-Object { $_ -eq 'INFO The rights of CORP\helper are read: on this server and on the nodes of AZL-RUN.' }).Count | Should -Be 1
        @($global:HVAdmins.Changes).Count | Should -Be 0
        @($global:HVDrain.Calls).Count | Should -Be 0
        @(($global:HVConsole -join "`n") -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given an account that is in no group Administrators; When the task runs; Then the three lines are MISSING,
    # each names the server or the cluster and says who gives it, the row reads GAPS and the step goes on;
    # So that the administrator knows what to give before the work; As measured by the row and the lines.
    It 'S-SRVR-2: an account that is no administrator reads MISSING for each, with what gives it' {
        $run = Invoke-HVServersRun
        $run.Exit | Should -Be 1
        $run.Rows[0].Result | Should -Be 'GAPS'
        $run.Rows[0].Detail | Should -Be '0 of 3 lines are OK; MISSING: SV-1, SV-2, SV-3'
        $text = (($global:HVLines -join ' ') -replace '\s+', ' ')
        $give = 'An administrator of the servers gives it: step 8 does not give it in this version \(task 8\.7 is a dry run\)\.'
        $text | Should -Match ('FAIL SV-1 MISSING: CORP\\helper is not in the group Administrators of \S+\. ' + $give)
        $text | Should -Match ('FAIL SV-2 MISSING: CORP\\helper is no administrator of RUN-N1, RUN-N2\. ' + $give)
        $text | Should -Match ('FAIL SV-3 MISSING: no entry of AZL-RUN gives CORP\\helper full control\. ' + $give)
    }

    # Given an account that is an administrator only through a group of the directory; When the task runs; Then
    # the lines read OK; So that an account is not asked for a right that its group already gives it; As measured
    # by the row.
    It 'S-SRVR-3: an account that is an administrator through one of its groups reads OK' {
        $global:HVAdmins.Groups['SID-helper'] = @('S-1-5-21-1-2-3-513', 'S-1-5-21-1-2-3-1105')
        Add-HVServersMember -Sid 'S-1-5-21-1-2-3-1105'
        $run = Invoke-HVServersRun
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be '3 of 3 lines are OK'
    }

    # Given a node that cannot be read, a node that is down, and a cluster whose access list cannot be read; When
    # the task runs; Then the lines that need them read NOT CHECKED with the reason, never OK; So that a right is
    # never taken as held on a guess; As measured by the rows and the lines.
    It 'S-SRVR-4: a server or a cluster that cannot be read leaves its line NOT CHECKED, never OK' {
        Add-HVServersMember
        $global:HVAdmins.Fails['RUN-N2'] = 'Access is denied.'
        $global:HVAdmins.Fails['access'] = 'The cluster service is not running.'
        $run = Invoke-HVServersRun
        $run.Rows[0].Result | Should -Be 'GAPS'
        $run.Rows[0].Detail | Should -Be '1 of 3 lines are OK; NOT CHECKED: SV-2, SV-3'
        $text = (($global:HVLines -join ' ') -replace '\s+', ' ')
        $text | Should -Match 'WARN SV-2 NOT CHECKED: not read: RUN-N2 \(Access is denied\.\)\.'
        $text | Should -Match 'WARN SV-3 NOT CHECKED: who may manage AZL-RUN could not be read: The cluster service is not running\.'
        Set-HVAdmins
        Add-HVServersMember
        $global:HVDrain.Nodes['RUN-N2'].State = 'Down'
        $null = Invoke-HVServersRun
        (($global:HVLines -join ' ') -replace '\s+', ' ') | Should -Match 'WARN SV-2 NOT CHECKED: not read: RUN-N2 \(it is down\)\.'
    }

    # Given an entry of the cluster that refuses a group of the account, and then an entry that gives the account
    # itself full control; When the task runs; Then the refusal is MISSING and names the entry, and the entry of
    # its own reads OK also for an account that is no administrator of the node; So that the line says what the
    # cluster itself will do; As measured by the lines.
    It 'S-SRVR-5: an entry that refuses the account is said, and an entry of its own gives full control' {
        Add-HVServersMember
        $global:HVAdmins.Access += @{ Name = 'CORP\Domain Users'; Sid = 'S-1-5-21-1-2-3-513'; Rights = 'Full'; Type = 'Deny' }
        $null = Invoke-HVServersRun
        $text = (($global:HVLines -join ' ') -replace '\s+', ' ')
        $refused = 'FAIL SV-3 MISSING: AZL-RUN refuses the account by an entry for CORP\\Domain Users\. '
        $text | Should -Match ($refused + 'An administrator of AZL-RUN takes that entry away first\.')
        Set-HVAdmins
        $global:HVAdmins.Access += @{ Name = 'CORP\helper'; Sid = 'SID-helper'; Rights = 'Full'; Type = 'Allow' }
        $null = Invoke-HVServersRun
        (Get-HVServersLines)['SV-3'] | Should -Be 'OK SV-3 full control of AZL-RUN, by the entry for CORP\helper.'
    }

    # Given a session that cannot ask, a server without the commands for Active Directory, or a parameters file
    # without the answers of task 7.2; When the task runs;
    # Then it is left out with the reason and reads no server; So that no right is read for an account that was
    # not named; As measured by the rows and the reads.
    It 'S-SRVR-6: without the answers of task 7.2, or without a person to ask, the task is left out and reads nothing' {
        Set-HVCanAsk $false
        $run = Invoke-HVServersRun -Answers @()
        $run.Rows[0].Result | Should -Be 'SKIP'
        $run.Rows[0].Detail | Should -Be 'this session cannot ask: the old cluster is chosen at the console of the server'
        Set-HVCanAsk $true
        $global:HVWho.Tools = 'not there'
        $run = Invoke-HVServersRun
        $run.Rows[0].Result | Should -Be 'SKIP'
        $run.Rows[0].Detail | Should -Be 'a tool for it is not on this server (RSAT-AD-PowerShell): task 7.1 installs it'
        $global:HVWho.Tools = 'there'
        [System.IO.File]::Delete((Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json'))
        $run = Invoke-HVServersRun
        $run.Rows[0].Result | Should -Be 'SKIP'
        $run.Rows[0].Detail | Should -Be 'task 7.2 has not said yet who does the work: it writes the account whose rights are read here'
        @($global:HVAdmins.Reads).Count | Should -Be 0
    }
    # Given the account that runs the wizard, whose session holds the group Administrators of this server, and
    # then another account that the directory has in the Administrators of the domain; neither is in the group
    # Administrators of a node, and the cluster gives its nodes' administrators full control; When the task runs;
    # Then the cluster line is MISSING for both; So that the built-in group of one computer is never taken for
    # that of another; As measured by the lines.
    It 'S-SRVR-7: the group Administrators of this server, or of the domain, never counts for a node or for the cluster' {
        $global:HVWho.Runs = 'CORP\helper'
        $global:HVAdmins.Here += 'SID-helper'
        Mock Get-ChapterTwoRunningGroups { @('S-1-5-32-544', 'S-1-5-32-545', 'S-1-5-21-1-2-3-513') }
        $run = Invoke-HVServersRun
        $run.Rows[0].Detail | Should -Be '1 of 3 lines are OK; MISSING: SV-2, SV-3'
        $text = (($global:HVLines -join ' ') -replace '\s+', ' ')
        $text | Should -Match 'OK SV-1 CORP\\helper is an administrator of \S+\.'
        $text | Should -Match 'FAIL SV-3 MISSING: no entry of AZL-RUN gives CORP\\helper full control\.'
        Should -Invoke Get-ChapterTwoDirectoryGroups -Times 0 -Exactly
        $global:HVWho.Runs = 'CORP\consultant'
        Set-HVAdmins
        $global:HVAdmins.Groups['SID-helper'] = @('S-1-5-21-1-2-3-513', 'S-1-5-32-544')
        $global:HVLines.Clear()
        $run = Invoke-HVServersRun
        $run.Rows[0].Detail | Should -Be '0 of 3 lines are OK; MISSING: SV-1, SV-2, SV-3'
    }

    # Given a cluster that is read through a node named another way than the cluster names it, then a node whose
    # group could not be read while another node has the account, then no node that has it while one was not
    # read; When the task runs; Then the cluster line is OK through the node that has the account, and NOT CHECKED
    # when nothing is known, never MISSING; So that the line does not hang on a name; As measured by the lines.
    It 'S-SRVR-8: the cluster line names the node that has the account, and is NOT CHECKED when that is not known' {
        Add-HVServersMember
        $null = Invoke-HVServersRun -Answers @('3', 'AZL-RUN', 'run-n1.corp.example')
        (Get-HVServersLines)['SV-3'] | Should -Be 'OK SV-3 full control of AZL-RUN, as an administrator of its node RUN-N1.'
        @($global:HVAdmins.Reads)[-1] | Should -Be 'access run-n1.corp.example'
        "$((Read-ChapterTwoParameters).oldCluster.node)" | Should -Be 'run-n1.corp.example'
        Set-HVAdmins
        Add-HVServersMember
        $global:HVAdmins.Fails['RUN-N1'] = 'Access is denied.'
        $global:HVLines.Clear()
        $null = Invoke-HVServersRun
        (Get-HVServersLines)['SV-3'] | Should -Be 'OK SV-3 full control of AZL-RUN, as an administrator of its node RUN-N2.'
        Set-HVAdmins
        $global:HVAdmins.Fails['RUN-N1'] = 'Access is denied.'
        $global:HVLines.Clear()
        $null = Invoke-HVServersRun
        $text = (($global:HVLines -join ' ') -replace '\s+', ' ')
        $unknown = 'WARN SV-3 NOT CHECKED: AZL-RUN gives the administrators of its nodes full control, and the group '
        $text | Should -Match ($unknown + 'Administrators of RUN-N1 was not read\. Read it again when every node answers\.')
    }

    # Given an entry of the cluster that lets the account read only; When the task runs; Then the cluster line is
    # MISSING; So that reading is not taken for managing; As measured by the line.
    It 'S-SRVR-9: an entry that lets the account read only is not full control' {
        $global:HVAdmins.Access += @{ Name = 'CORP\helper'; Sid = 'SID-helper'; Rights = 'Read'; Type = 'Allow' }
        $null = Invoke-HVServersRun
        (($global:HVLines -join ' ') -replace '\s+', ' ') | Should -Match 'FAIL SV-3 MISSING: no entry of AZL-RUN gives CORP\\helper full control\.'
    }
}
