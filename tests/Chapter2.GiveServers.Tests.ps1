# Step 8 of chapter 2, task 8.7 for real: administrator on the servers (S-GSRV-1 to S-GSRV-12). The task makes the
# account of the person who does the work a member of the group Administrators of this server and of each node of the
# old cluster that task 7.6 named, where it is not one yet, and gives it full control of that cluster when no entry of
# the cluster gives it that. It reads first, lists on the screen what it will give, asks for the sign-in name of the
# account, makes each change, notes it in the record, and reads every right back. The stand-ins: Helpers/Extra.Servers.ps1
# for the servers, Extra.Drain.ps1 for the cluster, Extra.Give.ps1 for the record. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Worker = 'CORP\helper'
    $script:Members = @("admin SID-helper on LOANER", 'admin SID-helper on RUN-N1', 'admin SID-helper on RUN-N2')
    function script:Get-SrvText { return ($global:HVConsole -join "`n") }
    $script:Typed = "  Type the account's sign-in name to do it (anything else: not done)"
    function script:Get-SrvTyped { return @($global:HVPrompts | Where-Object { $_ -eq $script:Typed }).Count }
    function script:Set-SrvFile {
        Set-HVGiveFile
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-RUN'; node = 'RUN-N1' } })
    }
    function script:Invoke-SrvRun { param([string[]]$Answers) return (Invoke-HVGrantRun -Answers $Answers -Ids '8.1', '8.7') }
}
AfterAll {
    Remove-Variable -Name HVWho, HVDrain, HVAdmins, HVSeen -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 8, task 8.7: the account is made an administrator of the servers' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Install-HVSubscriptionMocks
        Install-HVGiveMocks
        Install-HVDirectoryRightsMocks
        Set-HVDrain
        Install-HVDrainMocks
        Set-HVAdmins
        Install-HVAdminsMocks
        Install-HVAdminsChangeMocks
    }

    # Given an account that is in the group Administrators of none of this server and the two nodes of the old cluster,
    # a cluster that gives the administrators of its nodes full control; When task 8.7 runs and the sign-in name of the
    # account is typed; Then the three memberships are listed on the screen and nothing else, each is made, noted in
    # the record and read back, and the cluster gets no entry of its own; So that the account can pause a node and
    # take the old cluster down, with no more than that needs; As measured by the list, the question, the typed word,
    # the three changes, the record, the lines and the row.
    It 'S-GSRV-1: the three memberships are listed; the typed sign-in name makes them, notes them and reads them back' {
        Set-SrvFile
        $run = Invoke-SrvRun -Answers @('', $script:Worker)
        $run.Exit | Should -Be 0
        $run.Rows[1].Result | Should -Be 'OK'
        $run.Rows[1].Detail | Should -Be '3 right(s) given; all are held: 3 of 3 lines are OK'
        $text = Get-SrvText
        $flat = $text -replace '\s+', ' '
        $text | Should -Match "(?m)^  TASK 2/2  8\.7  Administrator on the servers  \[CHANGES THIS SERVER\]  \[CHANGES THE OLD CLUSTER'S NODES\]$"
        $flat | Should -Match 'To give now, to CORP\\helper, and nothing else:'
        $flat | Should -Match "- member of the group Administrators of $([regex]::Escape($env:COMPUTERNAME)), this server\."
        $flat | Should -Match '- member of the group Administrators of RUN-N1, a node of the old cluster AZL-RUN\.'
        $flat | Should -Match '- member of the group Administrators of RUN-N2, a node of the old cluster AZL-RUN\.'
        $flat | Should -Not -Match 'full control of the cluster'
        $flat | Should -Match 'Not given: a membership of any other group, and a right on any other server or cluster\.'
        $text | Should -Match 'Command: Add-LocalGroupMember -SID S-1-5-32-544 -Member \(the SID of CORP\\helper\)'
        $text | Should -Match '(?m)^  Give these 3 right\(s\) on this server and the old cluster AZL-RUN to CORP\\helper\?$'
        Get-SrvTyped | Should -Be 1
        @($global:HVAdmins.Changes) | Should -Be $script:Members
        $given = @(Get-HVGiven | ForEach-Object { "$($_.what)|$($_.name)|$($_.where)|$($_.to)|$($_.id)|$($_.by)" })
        $given | Should -Be @(@($env:COMPUTERNAME, 'RUN-N1', 'RUN-N2') | ForEach-Object {
                "server right|member of the group Administrators|$_|CORP\helper|S-1-5-32-544|CORP\admin" })
        foreach ($id in 'SV-1', 'SV-2', 'SV-3') { $text | Should -Match "(?m)^$id\s+.+\s+OK\s*$" }
        @($global:HVDrain.Calls).Count | Should -Be 0
        @($text -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given a cluster whose access list gives no entry full control, not even to the administrators of its nodes; When
    # task 8.7 runs; Then it also gives the account full control of the cluster, by one entry made on the node that the
    # cluster was read through, notes it and reads it back; So that the account can work on the cluster whatever its
    # access list held; As measured by the fourth change, the record and the row.
    It 'S-GSRV-2: a cluster that gives the administrators of its nodes no full control gets one entry for the account' {
        Set-SrvFile
        $global:HVAdmins.Access = @(@{ Name = 'BUILTIN\Administrators'; Sid = 'S-1-5-32-544'; Rights = 'Read'; Type = 'Allow' })
        $run = Invoke-SrvRun -Answers @('', $script:Worker)
        $run.Rows[1].Result | Should -Be 'OK'
        $run.Rows[1].Detail | Should -Be '4 right(s) given; all are held: 3 of 3 lines are OK'
        (Get-SrvText) -replace '\s+', ' ' | Should -Match '- full control of the cluster AZL-RUN, by an entry of its own\.'
        (Get-SrvText) | Should -Match 'Command: Add-LocalGroupMember and Grant-ClusterAccess'
        @($global:HVAdmins.Changes) | Should -Be ($script:Members + @('full CORP\helper via RUN-N1'))
        $last = @(Get-HVGiven)[-1]
        "$($last.what)|$($last.name)|$($last.where)|$($last.id)" | Should -Be 'server right|full control of the cluster|AZL-RUN|Grant-ClusterAccess -Full'
    }

    # Given the same account; When another word is typed, or nothing; Then nothing is changed, no record is written and
    # the step stops; So that the wrong account cannot be meant; As measured by no change and the row STOP.
    It 'S-GSRV-3: any other typed word changes nothing and writes no record; the step stops there' {
        foreach ($word in @('yes', 'CORP\admin', '')) {
            Reset-HVGive; Set-HVAdmins; Set-SrvFile
            $run = Invoke-SrvRun -Answers @('', $word)
            $run.Exit | Should -Be 2
            $run.Rows[1].Result | Should -Be 'STOP'
            @($global:HVAdmins.Changes).Count | Should -Be 0
            @(Get-HVGiven).Count | Should -Be 0
        }
    }

    # Given an account that is an administrator of the three servers already, itself or by a group of the directory,
    # in a cluster that gives the administrators of its nodes full control; When task 8.7 runs; Then it asks nothing,
    # changes nothing, and its head claims no change; So that a right that is there is never given twice; As measured
    # by the questions asked, no change, the head and the row.
    It 'S-GSRV-4: an account that holds every right already is asked nothing, and nothing is changed' {
        foreach ($sid in @('SID-helper', 'S-1-5-21-1-2-3-513')) {
            Reset-HVGive; Set-HVAdmins; Set-SrvFile
            Add-HVServersMember -Sid $sid
            $global:HVConsole.Clear()
            $run = Invoke-SrvRun -Answers @('')
            $run.Rows[1].Result | Should -Be 'OK'
            $run.Rows[1].Detail | Should -Be 'nothing to give; all are held: 3 of 3 lines are OK'
            @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 1
            @($global:HVAdmins.Changes).Count | Should -Be 0
            (Get-SrvText) | Should -Match '(?m)^  TASK 2/2  8\.7  Administrator on the servers$'
            (Get-SrvText) | Should -Match 'Command: \(nothing to give\)'
        }
    }

    # Given a node that refuses the change; When the rights are given; Then the task fails with the change and the
    # reason that the node gave, the record holds what was made before it, and a second try makes only what is still
    # missing; and Given a node that does not answer, or a cluster that refuses the account by an entry; Then the task
    # stops before its question with the reason; So that a refusal is said in plain words and nothing is given twice;
    # As measured by the FAIL sentences, the record and the changes.
    It 'S-GSRV-5: a refusal fails the task with its reason; the next try gives only the rest; what cannot be read stops it first' {
        Set-SrvFile
        $global:HVAdmins.Fails['add RUN-N2'] = 'Access is denied.'
        $run = Invoke-SrvRun -Answers @('', $script:Worker, '')
        $run.Exit | Should -Be 3
        $run.Rows[1].Result | Should -Be 'FAIL'
        $run.Rows[1].Detail | Should -Be "'member of the group Administrators of RUN-N2, a node of the old cluster AZL-RUN' was not given: Access is denied."
        @(Get-HVGiven).Count | Should -Be 2
        $global:HVAdmins.Fails.Clear()
        # the stand-in of Azure is signed in by now: task 8.1 asks first whether to go on with that account
        $global:HVConsole.Clear(); $global:HVPrompts.Clear()
        $again = Invoke-SrvRun -Answers @('y', $script:Worker)
        # only RUN-N2 is left to give: the head marks the nodes of the old cluster, and not this server
        (Get-SrvText) | Should -Match "(?m)^  TASK 2/2  8\.7  Administrator on the servers  \[CHANGES THE OLD CLUSTER'S NODES\]$"
        (Get-SrvText) | Should -Match '(?m)^  Give these 1 right\(s\) on the old cluster AZL-RUN to CORP\\helper\?$'
        Get-SrvTyped | Should -Be 1
        $again.Rows[1].Result | Should -Be 'OK'
        @($global:HVAdmins.Changes) | Should -Be $script:Members
        Reset-HVGive; Set-HVAdmins; Set-SrvFile
        $global:HVAdmins.Fails['RUN-N2'] = 'WinRM cannot complete the operation.'
        $unread = Invoke-SrvRun -Answers @('')
        $unread.Rows[1].Result | Should -Be 'FAIL'
        $said = 'the rights of CORP\\helper on the servers could not be read \(not read: RUN-N2 \(WinRM cannot complete the operation\.\)\)'
        $unread.Rows[1].Detail | Should -Match $said
        Reset-HVGive; Set-HVAdmins; Set-SrvFile
        $global:HVAdmins.Access += @{ Name = 'CORP\helper'; Sid = 'SID-helper'; Rights = 'Full'; Type = 'Deny' }
        $deny = Invoke-SrvRun -Answers @('')
        $deny.Rows[1].Detail | Should -Match 'AZL-RUN refuses the account by an entry for CORP\\helper: an administrator of AZL-RUN takes it away first'
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 1
        @($global:HVAdmins.Changes).Count | Should -Be 0
    }

    # Given task 8.1 did not run, one account gives the rights and does the work, or task 7.6 has not named the old
    # cluster; When task 8.7 comes up; Then it is left out with the reason and changes nothing; and the step names
    # task 8.7 among its real tasks; So that nobody takes a dry task for a real one, and an administrator is given
    # nothing they hold; As measured by the rows, the changes and the list of the step.
    It 'S-GSRV-6: the task is left out with the reason when 8.1 did not run, one account is both, or no old cluster is named' {
        Set-HVGiveFile -By 'both' -Worker 'CORP\admin' -Azure 'admin@corp.example'
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-RUN'; node = 'RUN-N1' } })
        $both = Invoke-SrvRun -Answers @('')
        $both.Rows[1].Result | Should -Be 'SKIP'
        $both.Rows[1].Detail | Should -Be 'one account gives the rights and does the work: this step makes that account an administrator nowhere'
        Reset-HVGive; Set-HVGiveFile
        $none = Invoke-SrvRun -Answers @('')
        $none.Rows[1].Result | Should -Be 'SKIP'
        $none.Rows[1].Detail | Should -Be 'task 7.6 has not named the old cluster yet: it asks which cluster is the old one'
        @($global:HVAdmins.Changes).Count | Should -Be 0
        $global:HVConsole.Clear(); $global:HVLines.Clear()
        Set-HVCanAsk $false
        $null = Invoke-ChapterTwoEntry -Key 8
        $list = 'TODO 8.7 Administrator on the servers (real in this version): Give the rights that are missing'
        @($global:HVLines | Where-Object { $_ -eq $list }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -like 'INFO 8.7 *: not done, task 8.1 did not run this time*' }).Count | Should -Be 1
    }
    # Given a parameters file whose old cluster is AZL-OLD, while the node that task 7.6 read it through answers now
    # as a node of AZL-RUN (the work builds the new cluster on a node that it freed); When task 8.7 is prepared; Then
    # it stops before its question with both names, and nothing is changed; So that no right is ever given on another
    # cluster than the one that was named; As measured by the reason, the questions, the changes and the record.
    It 'S-GSRV-7: a node that answers as another cluster than the one named stops the task before its question' {
        Set-HVGiveFile
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-OLD'; node = 'RUN-N1' } })
        $run = Invoke-SrvRun -Answers @('')
        $run.Rows[1].Result | Should -Be 'FAIL'
        $run.Rows[1].Detail | Should -Match 'RUN-N1 is a node of the cluster AZL-RUN now, not of AZL-OLD: task 7\.6 names the old cluster again'
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 1
        @($global:HVAdmins.Changes).Count | Should -Be 0
        @(Get-HVGiven).Count | Should -Be 0
    }
    # Given a node of the old cluster that is down; and then a node that another administrator makes the account an
    # administrator of after the question and before the giving; When task 8.7 runs; Then the first stops the task
    # before its question with the node and why, and changes nothing; and the second is given on the other servers
    # only, and every right reads back as held; So that a right is never given to a server that was not read, nor
    # twice; As measured by the reason, the questions, the changes and the row.
    It 'S-GSRV-8: a node that is down stops the task first; a right given in the meantime is not given again' {
        Set-SrvFile
        $global:HVDrain.Nodes['RUN-N2'].State = 'Down'
        $down = Invoke-SrvRun -Answers @('')
        $down.Rows[1].Result | Should -Be 'FAIL'
        $down.Rows[1].Detail | Should -Match 'could not be read \(not read: RUN-N2 \(it is down\)\)'
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 1
        @($global:HVAdmins.Changes).Count | Should -Be 0
        Reset-HVGive; Set-HVAdmins; Set-HVDrain; Set-SrvFile
        $global:HVAdmins.GainAfter['RUN-N2'] = 1
        $run = Invoke-SrvRun -Answers @('', $script:Worker)
        $run.Rows[1].Result | Should -Be 'OK'
        $run.Rows[1].Detail | Should -Be '2 right(s) given; all are held: 3 of 3 lines are OK'
        @($global:HVAdmins.Changes) | Should -Be @('admin SID-helper on LOANER', 'admin SID-helper on RUN-N1')
    }

    # Given a record that cannot be written after a change was made; When task 8.7 gives; Then it fails and names the
    # change that was made and the record to note it in, and gives nothing more; So that no change is left unnamed; As
    # measured by the reason and the changes.
    It 'S-GSRV-9: a record that cannot be written after a change fails the task and names the change that was made' {
        Set-SrvFile
        Mock Add-ChapterTwoGiven { throw 'The process cannot access the file because it is being used by another process.' }
        $run = Invoke-SrvRun -Answers @('', $script:Worker, '')
        $run.Rows[1].Result | Should -Be 'FAIL'
        $said = "this server' was given, and the record could not be written \(The process cannot access the file .+\): " +
            'note it in HyperV-Node\.rights-given\.json by hand'
        $run.Rows[1].Detail | Should -Match $said
        @($global:HVAdmins.Changes) | Should -Be @('admin SID-helper on LOANER')
    }
    # Given an account that is an administrator of RUN-N1 already, so that the question names this server and RUN-N2;
    # and another administrator who takes RUN-N1 away from it after the question; When task 8.7 gives; Then it gives
    # what the question named and nothing more, and the read-back says that RUN-N1 is missing; So that a typed name is
    # never stretched to a right it did not name; As measured by the changes and the row.
    It 'S-GSRV-11: a right lost after the question is not given: only what the question named is given' {
        Set-SrvFile
        Add-HVServersMember
        $global:HVAdmins.Here = @('SID-domain-admins')
        $global:HVAdmins.Nodes['RUN-N2'] = @('SID-domain-admins')
        $global:HVAdmins.LoseAfter['RUN-N1'] = 1
        $run = Invoke-SrvRun -Answers @('', $script:Worker, '')
        @($global:HVAdmins.Changes) | Should -Be @('admin SID-helper on LOANER', 'admin SID-helper on RUN-N2')
        $run.Rows[1].Result | Should -Be 'FAIL'
        $run.Rows[1].Detail | Should -Match 'after the giving, not every right reads as held: .*MISSING: SV-2'
    }
    # Given an account that is an administrator of this server already and of no node of the old cluster; When task 8.7
    # runs; Then the head marks the nodes alone, the question names the old cluster only, and the sign-in name is asked:
    # another word, or nothing, changes nothing and stops the step, and the name gives the two memberships; So that no
    # right on the old cluster is given without the typed name; As measured by the head, question, prompts and changes.
    It 'S-GSRV-12: with this server held already, the nodes are given only after the typed sign-in name' {
        foreach ($word in @('yes', '', $script:Worker)) {
            Reset-HVGive; Set-HVAdmins; Set-SrvFile; $global:HVConsole.Clear(); $global:HVPrompts.Clear()
            $global:HVAdmins.Here += 'SID-helper'
            $run = Invoke-SrvRun -Answers @('', $word)
            Get-SrvTyped | Should -Be 1
            (Get-SrvText) | Should -Match "(?m)^  TASK 2/2  8\.7  Administrator on the servers  \[CHANGES THE OLD CLUSTER'S NODES\]$"
            (Get-SrvText) | Should -Match '(?m)^  Give these 2 right\(s\) on the old cluster AZL-RUN to CORP\\helper\?$'
            if ($word -ne $script:Worker) { $run.Rows[1].Result | Should -Be 'STOP'; @($global:HVAdmins.Changes).Count | Should -Be 0 }
        }
        $run.Rows[1].Result | Should -Be 'OK'
        @($global:HVAdmins.Changes) | Should -Be @('admin SID-helper on RUN-N1', 'admin SID-helper on RUN-N2')
    }
}

Describe 'Step 8, task 8.7: the two changes on the servers themselves' {
    BeforeAll {
        # The commands of Windows that the changes call, stood in always: a function comes before a command of Windows
        # of the same name, so a mock that does not take still changes nothing on this computer, and the test fails.
        function global:Add-LocalGroupMember { [CmdletBinding()] param([string]$SID, $Member) throw 'test guard: no group is changed' }
        function global:Grant-ClusterAccess { [CmdletBinding()] param($User, [switch]$Full) throw 'test guard: no cluster is changed' }
    }
    AfterAll {
        Remove-Item -Path function:global:Add-LocalGroupMember, function:global:Grant-ClusterAccess -ErrorAction SilentlyContinue
    }

    # Given the commands of Windows and the remote session stood in; When the account is added on this server and on
    # a node, and given full control of the cluster on that node; Then this server is changed in place and the node
    # through its remote session, the group is named by its identifier S-1-5-32-544 and the account by its own, full
    # control goes to the account by name, and each command stops at its first error; So that the change is the one
    # the question named, in any language of Windows; As measured by the calls and the scripts.
    It 'S-GSRV-10: the account is added by its SID to S-1-5-32-544, here in place and on a node remotely; full control on the node' {
        $global:HVSeen = [System.Collections.Generic.List[string]]::new()
        Mock Add-LocalGroupMember { $global:HVSeen.Add("add $SID $Member") }
        Mock Grant-ClusterAccess { $global:HVSeen.Add("grant $User full $([bool]$Full)") }
        Mock Invoke-ChapterTwoOnServer { $global:HVSeen.Add("remote $Server $(@($Arguments) -join ',')"); & $Script @Arguments }
        Add-ChapterTwoServerAdmin -Sid 'S-1-5-21-9-9-9-1001'
        Add-ChapterTwoServerAdmin -Server 'RUN-N1' -Sid 'S-1-5-21-9-9-9-1001'
        Grant-ChapterTwoClusterFull -Node 'RUN-N1' -Account 'CORP\helper'
        $want = @('add S-1-5-32-544 S-1-5-21-9-9-9-1001', 'remote RUN-N1 S-1-5-21-9-9-9-1001', 'add S-1-5-32-544 S-1-5-21-9-9-9-1001',
            'remote RUN-N1 CORP\helper', 'grant CORP\helper full True')
        @($global:HVSeen) | Should -Be $want
        "$script:ServerAdminAddScript" | Should -Match 'Add-LocalGroupMember -SID ''S-1-5-32-544'' -Member \$Sid -ErrorAction Stop'
        "$script:ClusterFullScript" | Should -Match 'Grant-ClusterAccess -User \$Account -Full -ErrorAction Stop'
    }
}
