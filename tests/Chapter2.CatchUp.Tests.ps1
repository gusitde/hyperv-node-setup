# The catch-up (letter C of the first page), whole runs: a cluster that was built without this wizard is read, its real values take the
# place of the planned ones, and what is left is listed (S-CATCH-2, 4, 6, 8 to 10, 13 to 18). The stand-in is Helpers/Extra.CatchUp.ps1:
# no test reaches a real cluster, a real directory or a real server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Get-CuFile { return (Read-ChapterTwoParameters) }
    function script:Get-CuPage { return [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.catchup.html')) }
    # The rows of the list of what is left, as the page has them: work | how much | state | step
    function script:Get-CuPieces {
        $page = Get-CuPage
        $table = [regex]::Match($page, '(?s)<tr><th>WORK</th>.*?</table>').Value
        $rows = @([regex]::Matches($table, '<tr><td>(.*?)</td></tr>') | ForEach-Object { $_.Groups[1].Value -replace '</td><td>', ' | ' })
        return @($rows | ForEach-Object { [System.Net.WebUtility]::HtmlDecode($_) })
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVAcross, HVCatchUp -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The catch-up with a cluster that was built without this wizard' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
    }

    # Given a plan, a record of step 11 and a cluster that somebody built by hand with other names; When C is chosen and answered; Then
    # its six tasks run in order and all read OK, and nothing that changes a server, a VM or a cluster is called; So that it can be run
    # at any time, also while the workloads run; As measured by the rows, the exit code and the calls of the stand-ins.
    It 'S-CATCH-2: six tasks run, each reads OK, and nothing that changes a server is called' {
        Invoke-HVCatchUp | Should -Be 0
        $rows = @(Get-HVConsoleMatch '^  CU\.\d  ')
        $rows.Count | Should -Be 6
        @($rows | Where-Object { $_ -match ' OK ' }).Count | Should -Be 6
        @($global:HVAcross.Calls).Count | Should -Be 0
        @(Get-HVChangeCalls) | Should -BeNullOrEmpty
        $lines = @(@($global:HVConsole -join "`n") -split "`r?`n")
        @($lines | Where-Object { $_ -match '^  (OK|INFO|WARN|FAIL) ' -and $_.Length -gt 118 }) | Should -BeNullOrEmpty
    }

    # Given a cluster that runs no Azure Local system, and one that is known as the old one; When it is named as the new cluster; Then the
    # task fails with the reason, can be tried again in place, and nothing is written; So that the old cluster is never taken for the
    # new one; As measured by the lines, the questions and the files.
    It 'S-CATCH-4: a cluster that is no Azure Local system, or that is the old one, is refused, and nothing is written' {
        $before = Get-HVCatchUpFiles
        $global:HVJoin.System = @{ Version = ''; Switchless = '' }
        Invoke-HVCatchUp -Answers @('1', '') | Should -Be 3
        Get-HVCatchUpText | Should -Match 'AZL-REAL runs Azure Stack HCI 24H2 and is no Azure Local system: it is not the new cluster of this work'
        Invoke-HVCatchUp -Answers @('2', 'azl-old', '') | Should -Be 3
        Get-HVCatchUpText | Should -Match 'azl-old is the old cluster \(the record of step 11 names it\): the new one is asked here'
        Invoke-HVCatchUp -Answers @('2', 'azl-old', 'r', '1') | Should -Be 3
        @($global:HVJoin.Reads | Where-Object { $_ -like 'System*' }).Count | Should -Be 2 -Because 'after r the question comes again'
        $after = Get-HVCatchUpFiles
        foreach ($name in $before.Keys) { $after[$name] | Should -BeExactly $before[$name] }
    }

    # Given that every VM has left the old cluster and somebody took it down; When "there is no old cluster any more" is chosen; Then the
    # list says that its VMs and its end are done, the file names no old cluster any more, and no VM counts as unknown; and the same
    # answer is refused while a server of that cluster still answers; So that a late run ends clean, and no server of a cluster that
    # runs is set free; As measured by the list, the file and the refusal.
    It 'S-CATCH-6: when there is no old cluster any more, its VMs and its end read done; while it answers, it is not gone' {
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-OLD'; node = 'AZL-N1' } })
        Invoke-HVCatchUp -Answers @('1', '3', '') | Should -Be 3
        Get-HVCatchUpText | Should -Match 'AZL-OLD still answers, through its server AZL-N1: it is not gone\.'
        "$((Get-CuFile).oldCluster.name)" | Should -Be 'AZL-OLD'
        $global:HVJoin.Of.Remove('AZL-N1')
        $global:HVAcross.Clusters.Remove('AZL-OLD')
        Invoke-HVCatchUp -Answers @('1', '3', 'y') | Should -Be 0
        $pieces = @(Get-CuPieces)
        $pieces[2] | Should -Be 'The VMs of the old cluster | there is no old cluster any more | done | 16'
        $pieces[4] | Should -Be 'The old cluster is taken down | there is none any more | done | 17'
        "$((Get-CuFile).oldCluster.name)" | Should -Be ''
        Get-HVCatchUpText | Should -Not -Match 'K-1|K-2'
    }

    # Given a plan with other names than the cluster has; When the question of task CU.5 is answered yes; Then the file holds the real
    # names, tags and addresses, the place in Azure and in the directory and the time servers, the servers that join later stay as
    # planned, the note of a server stays with it, the range of the six addresses is gone because the address of the cluster does not
    # lie in it, the values that nobody read stay, and the file as it was lies beside it; So that the later steps go by what is there;
    # As measured by the file and its copy.
    It 'S-CATCH-8: after a yes the file holds the real values, the planned servers stay, and the file as it was lies beside it' {
        Save-ChapterTwoNameToday -Tag 'ABC1232' -Node 'azl-n1.corp.example'
        $was = (Get-HVCatchUpFiles)['HyperV-Node.newcluster.json']
        Invoke-HVCatchUp | Should -Be 0
        $file = Get-CuFile
        "$($file.cluster.name) $($file.cluster.serversAtStart) $($file.cluster.serversInTheEnd) $($file.cluster.unitPath)" |
            Should -Be 'AZL-REAL 1 3 OU=AZL-REAL,OU=Clusters,DC=corp,DC=example'
        @($file.servers | ForEach-Object { "$($_.order) $($_.name) $($_.serviceTag) $($_.idrac) $($_.address)" }) | Should -Be @(
            '1 REAL-01 ABC1231 10.10.60.11 10.10.50.81', '2 AZN-02 ABC1232 10.10.60.12 10.10.50.12', '3 AZN-03 ABC1233 10.10.60.13 10.10.50.13')
        "$($file.prepare.namesToday.2)" | Should -Be 'azl-n1.corp.example'
        "$($file.azure.resourceGroup) $($file.azure.region) $($file.azure.subscriptionName)" | Should -Be 'rg-azl-real westeurope Production'
        "$($file.directory.unit) $($file.directory.unitPlace)" | Should -Be 'AZL-REAL OU=Clusters,DC=corp,DC=example'
        @($file.network.timeServers) | Should -Be @('time.example', 'dc-01.corp.example')
        "$($file.network.servicesFirst)$($file.network.servicesLast)" | Should -Be ''
        "$($file.cluster.vault) $($file.cluster.deploymentAccount)" | Should -Be 'azl-new-kv azl-new-deploy'
        "$($file.formed.cluster) $($file.formed.by)" | Should -Be 'AZL-REAL the catch-up'
        "$($file.oldCluster.name) $($file.oldCluster.node)" | Should -Be 'AZL-OLD AZL-N1'
        $copies = @([System.IO.Directory]::GetFiles((Get-HVFolder), 'HyperV-Node.newcluster.before-catchup-*.json'))
        $copies.Count | Should -Be 1
        [System.IO.File]::ReadAllText($copies[0]) | Should -BeExactly $was
        $text = Get-HVCatchUpText
        $text | Should -Match 'the address of AZL-REAL is 10\.10\.50\.90: it was built with another range\.'
        $text | Should -Match 'INFO Kept as it was: HyperV-Node\.newcluster\.before-catchup-\d{8}-\d{6}\.json'
        $text | Should -Match 'they stay as planned: [^.]*the name of the vault[^.]*\.'
        foreach ($kept in 'the name of the deployment account', 'the time zone', 'the iDRAC of server 1') {
            $text | Should -Match "stay as planned: [^.]*$kept"
        }
        $text | Should -Not -Match 'stay as planned: [^.]*(server 2|server 3|noted as formed|the old cluster)'
    }

    # Given the same run; When the question of task CU.5 is answered no; Then no file is changed and no copy is made, the row reads that
    # nothing was changed, the list of what is left still comes, it says that the file has the planned names, and the run ends as stopped by
    # you, not as done; So that a look costs nothing; As measured by the bytes of the files, the row, the list and the exit code.
    It 'S-CATCH-9: a no changes no file, and the list still comes' {
        $before = Get-HVCatchUpFiles
        Invoke-HVCatchUp -Answers @('1', '', 'n') | Should -Be 2
        $after = Get-HVCatchUpFiles
        foreach ($name in $before.Keys) { $after[$name] | Should -BeExactly $before[$name] }
        @([System.IO.Directory]::GetFiles((Get-HVFolder), '*before-catchup*')).Count | Should -Be 0
        (Get-HVConsoleMatch '^  CU\.5  .* SKIP ').Count | Should -Be 1
        @(Get-CuPieces)[1] | Should -Be 'The real values of AZL-REAL go into the parameters file | it still has the planned ones | left | C (task CU.5)'
    }

    # Given the steps before a cluster without a good note, one of them begun and stopped, and another one that this wizard finished; When
    # yes was given; Then the first page says of the others that they are done without this wizard, and the one with its own note keeps it,
    # and the marks as they were lie beside the file; So that the page tells the truth; As measured by the lines of the page and the copy.
    It 'S-CATCH-10: the steps that a cluster has behind it are marked as done without this wizard, and a step that it did itself keeps its note' {
        Save-PhaseResult -Phase 11 -Code 0
        Save-PhaseResult -Phase 12 -Code 0
        Save-PhaseResult -Phase 13 -Code 1
        $was = [System.IO.File]::ReadAllText((Get-PhaseStatePath))
        Invoke-HVCatchUp | Should -Be 0
        $copies = @([System.IO.Directory]::GetFiles((Get-HVFolder), 'HyperV-Node.phases.before-catchup-*.json'))
        $copies.Count | Should -Be 1
        [System.IO.File]::ReadAllText($copies[0]) | Should -BeExactly $was
        Get-HVCatchUpText | Should -Match 'After a yes the first page says of step 7, 8, 10, 13, 14, 15: done without this wizard\.'
        $lines = @(Get-FirstPageEntries -State (Read-PhaseState))
        $lines[11].Text | Should -Match '^Step 12 - Hand over the paused node +done \(step ended '
        foreach ($n in 7, 8, 10, 13, 14, 15) { $lines[$n - 1].Text | Should -Match "^Step $n - .* done without this wizard \(seen \d{4}-\d\d-\d\d\)$" }
        @($lines[11..14] | ForEach-Object { $_.Mark }) | Should -Be @('done', 'done', 'done', 'done')
    }

    # Given the two clusters, one VM on this server and three planned servers; When task CU.6 runs; Then the list names each piece of the
    # work with what it comes to, its state and its step, in the order of the work, a server of the old cluster by the name that the
    # plan gives it; So that the work goes on at the right place; As measured by the rows of the page and the line on what comes next.
    It 'S-CATCH-13: the list names every piece of the work in its order, with its state and its step' {
        Invoke-HVCatchUp | Should -Be 0
        @(Get-CuPieces) | Should -Be @('AZL-REAL is built | 1 server(s), version 12.2611.1004.13 | done | 12 to 15',
            'The real values of AZL-REAL go into the parameters file | it has them | done | C (task CU.5)',
            'The VMs of AZL-OLD move to AZL-REAL | 2 VM(s), 1 of them run with 4 GB of memory; 40 GB on disk | left | 16',
            ('The VMs that wait on this server move to AZL-REAL | 1 VM(s), 1 of them run with 4 GB of memory; 40 GB on disk; ' +
                '1 other VM(s) here are yours to decide: LOCAL-VM-1 | left | 5'),
            'The old cluster is taken down | 2 server(s) | left | 17',
            'AZL-N1 (service tag ABC1232) joins AZL-REAL | as AZN-02, 10.10.50.12 | left | 13, 14, 18',
            'The planned server AZN-03 joins AZL-REAL | as AZN-03, 10.10.50.13 | left | 13, 14, 18')
        Get-HVCatchUpText | Should -Match 'What comes next: The VMs of AZL-OLD move to AZL-REAL \(step 16\)\.'
        $global:HVAcross.Rows = @($global:HVAcross.Rows | Where-Object { "$($_.computer)" -ne 'AZL-N1' })
        Invoke-HVCatchUp -Answers @('', '') | Should -Be 0
        Get-HVCatchUpText | Should -Match 'wait on this server move to AZL-REAL \(step 5\)\. Step 5 asks which cluster is meant: take AZL-REAL\.'
    }

    # Given a server of the old cluster whose VMs cannot be read, and then an old cluster that does not answer at all; When the run ends;
    # Then its VMs read NOT KNOWN and never done, the row of the task reads GAPS, and the run goes on to the list; So that no VM is
    # forgotten; As measured by the rows and the exit code.
    It 'S-CATCH-14: what could not be read is NOT KNOWN, and never done' {
        $global:HVAcross.Rows = @($global:HVAcross.Rows | Where-Object { "$($_.computer)" -ne 'AZL-N1' })
        Mock Get-MoveRows -ParameterFilter { $Label -eq 'AZL-N1' } { throw 'Access is denied.' }
        Invoke-HVCatchUp | Should -Be 1
        @(Get-CuPieces)[2] | Should -Be ('The VMs of AZL-OLD move to AZL-REAL | no VM was read; the VMs of AZL-N1 could not be read ' +
            '(Access is denied) | NOT KNOWN | 16')
        Get-HVCatchUpText | Should -Match 'K-2 NOT CHECKED: 0 VM\(s\), .*the VMs of AZL-N1 could not be read \(Access is denied\)\.'
        $global:HVAcross.Clusters.Remove('AZL-OLD')
        $global:HVJoin.Of.Remove('AZL-N1')
        Invoke-HVCatchUp -Answers @('', '', 'y') | Should -Be 1
        @(Get-CuPieces)[2] | Should -Match '^The VMs of AZL-OLD move to AZL-REAL \| it could not be read: .* \| NOT KNOWN \| 16$'
        @(Get-CuPieces)[4] | Should -Be 'The old cluster is taken down | it could not be read | NOT KNOWN | 17'
        Get-HVCatchUpText | Should -Match 'K-1 NOT CHECKED: AZL-OLD could not be read'
    }

    # Given a run that was answered yes; When C is chosen once more; Then the cluster that is noted stands first and Enter takes it, task
    # CU.5 asks nothing and says that nothing is new, and no file is written; So that it can be run after every move; As measured by the
    # questions, the row and the bytes of the file.
    It 'S-CATCH-15: chosen again, it asks only the two clusters and writes no parameters' {
        $null = Invoke-HVCatchUp
        $before = Get-HVCatchUpFiles
        Invoke-HVCatchUp -Answers @('', '') | Should -Be 0
        @($global:HVPrompts).Count | Should -Be 2
        Get-HVCatchUpConsole | Should -Match 'not done, nothing is new: the parameters file says already what was read'
        $after = Get-HVCatchUpFiles
        foreach ($name in $before.Keys) { $after[$name] | Should -BeExactly $before[$name] }
        @(Get-CuPieces)[1] | Should -Match '\| it has them \| done \|'
    }

    # Given a parameters file of another server, and then one that cannot be read; When C is chosen; Then nothing is written over it, task
    # CU.5 is left out with what to do, and the list still comes; So that the plan of somebody is never lost; As measured by the bytes.
    It 'S-CATCH-16: a parameters file of another server, or one that cannot be read, is never written over' {
        $path = Get-ChapterTwoParametersPath
        $good = [System.IO.File]::ReadAllText($path)
        foreach ($case in @(@($good.Replace('HV-NODE-01', 'HV-NODE-09'), 'was written by another server'), @('{ "cluster": ', 'cannot be read'))) {
            [System.IO.File]::WriteAllText($path, $case[0])
            Invoke-HVCatchUp -Answers @('1', '') | Should -Be 1
            [System.IO.File]::ReadAllText($path) | Should -BeExactly $case[0]
            Get-HVCatchUpText | Should -Match "WARN the parameters file .* $($case[1])"
            (Get-HVConsoleMatch '^  CU\.5  .* SKIP ').Count | Should -Be 1
            (Get-HVConsoleMatch '^  CU\.6  .* GAPS ').Count | Should -Be 1
        }
    }

    # Given a finished run; When its page is opened; Then it holds the list, every line of the run and what was found different, says how
    # many pieces are left, and has no script in it; So that it can be handed to a colleague; As measured by its text.
    It 'S-CATCH-17: the page holds the list, the lines and the values that differed, and no script' {
        $null = Invoke-HVCatchUp
        $page = Get-CuPage
        foreach ($id in 'C-1', 'C-2', 'C-4', 'C-5', 'K-1', 'K-2', 'K-3', 'K-4', 'K-5') { $page | Should -Match ">$id</td>" }
        $page | Should -Match '5 piece\(s\) left</span>'
        $page | Should -Match '<td>the name of server 1</td><td>AZN-01</td><td>REAL-01</td>'
        $page | Should -Not -Match '(?i)<script'
    }

    # Given a session in which nobody can answer; When C is started; Then nothing is asked, read or written, and the exit code is 1; So
    # that a scheduled start changes no plan; As measured by the prompts, the reads and the files.
    It 'S-CATCH-18: a session that cannot ask asks, reads and writes nothing' {
        Set-HVCanAsk $false
        $before = Get-HVCatchUpFiles
        Invoke-HVCatchUp | Should -Be 1
        @($global:HVPrompts).Count | Should -Be 0
        @($global:HVJoin.Asked).Count | Should -Be 0
        $after = Get-HVCatchUpFiles
        foreach ($name in $before.Keys) { $after[$name] | Should -BeExactly $before[$name] }
        [System.IO.File]::Exists((Join-Path (Get-HVFolder) 'HyperV-Node.catchup.html')) | Should -BeFalse
    }
}
