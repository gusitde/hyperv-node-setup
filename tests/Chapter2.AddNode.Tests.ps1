# Entry 29 of chapter 2, step 29.1 for real: the cluster that gets a new server (S-ADD-1 to S-ADD-9). The step asks
# which cluster is meant, finds one of its nodes, reads the cluster through that node and judges what must hold
# before a server joins. The stand-in: Helpers/Extra.AddNode.ps1. No test reaches a real cluster or a real
# directory. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # Step 29.1 alone, with the answers of the person; the cluster that the step kept is in $script:AddCtx.
    function script:Invoke-AddRun {
        param([string[]]$Answers = @('2'))
        Set-HVAnswers $Answers
        $data = @((Get-ChapterTwoEntry -Key 29).Steps | Where-Object { "$($_.Id)" -eq '29.1' })
        $script:AddCtx = @{ Exit = $null; Restart = $false }
        return (Invoke-ChapterTwoSteps -Steps @($data | ForEach-Object { New-ChapterTwoFlowStep -Data $_ }) -Ctx $script:AddCtx)
    }
    function script:Get-AddText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-AddConsole { return ($global:HVConsole -join "`n") }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Entry 29, step 29.1: the cluster that gets a new server is read from the cluster itself' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVJoin
        Install-HVJoinMocks
    }

    # Given a directory that knows two clusters, and four computers next to their names, one switched off and one a
    # node of the other cluster; When step 29.1 runs and the second cluster is chosen from the list; Then a node of
    # it is found without a name being typed, the cluster is read through that node, six lines read OK, and what a
    # new server must match is shown; So that the facts of the join come from the cluster and not from memory; As
    # measured by the computers that were asked, the reads, the lines, the two tables and the cluster that is kept.
    It 'S-ADD-1: the cluster is chosen from a list, a node of it is found by itself, and six lines read OK' {
        $run = Invoke-AddRun
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be '6 of 6 lines are OK'
        @($global:HVJoin.Asked) | Should -Be @('OFF-N9', 'OLD-N1', 'RUN-N1')
        @($global:HVJoin.Reads) | Should -Be @('Base RUN-N1', 'System RUN-N1', 'Azure RUN-N1', 'Network RUN-N1', 'Storage RUN-N1')
        $text = Get-AddText
        $text | Should -Match 'OK C-1 AZL-RUN in the domain corp\.example runs Azure Stack HCI 24H2 \(26100\.1000\); its system is of'
        $text | Should -Match 'its system is of version 12\.2606\.1003\.205\.'
        $text | Should -Match 'OK C-2 2 of 2 node\(s\) are up: RUN-N1, RUN-N2\.'
        $text | Should -Match 'OK C-3 it has 2 node\(s\): the new server becomes node 3 \(Microsoft: 16 at most, one at a time\)\.'
        $text | Should -Match 'OK C-4 the system is registered and connected; Azure Arc on RUN-N1 is connected; region westeurope, resource'
        $text | Should -Match 'region westeurope, resource group rg-azl-run\.'
        $text | Should -Match 'OK C-5 the pool SU1_Pool is healthy; 2 of 2 volume\(s\) are healthy; no storage job runs\.'
        $text | Should -Match 'OK C-6 storage runs on Port3, Port4, VLANs 711, 712, through switches: Microsoft takes one more node so\.'
        $console = Get-AddConsole
        $console | Should -Match '(?m)^Cluster\s+AZL-RUN in the domain corp\.example, read on its node RUN-N1\s*$'
        $console | Should -Match '(?m)^System\s+Azure Stack HCI 24H2 \(26100\.1000\), version 12\.2606\.1003\.205\s*$'
        $console | Should -Match '(?m)^Node 2\s+RUN-N2: up, Server R1, service tag ABC1242\s*$'
        $console | Should -Match '(?m)^Witness\s+Cloud Witness, online\s*$'
        $console | Should -Match '(?m)^Subscription\s+11111111-1111-1111-1111-111111111111\s*$'
        $console | Should -Match '(?m)^Extension\s+LcmController 30\.2604\.0\.1243\s*$'
        $console | Should -Match '(?m)^Network storage\s+Port3, Port4: storage, VLANs 711, 712, through switches\s*$'
        $console | Should -Match '(?m)^Management\s+10\.10\.50\.21/24, gateway 10\.10\.50\.1, DNS 10\.10\.50\.2, 10\.10\.50\.3\s*$'
        $console | Should -Match '(?m)^Drives of RUN-N1\s+2 x SSD 373 GB; 6 x HDD 1118 GB\s*$'
        $console | Should -Match '(?m)^Image\s+Azure Local of version 12\.2606\.1003\.205, the version of the cluster\s*$'
        $console | Should -Match '(?m)^Network ports\s+named as on the nodes: Port1, Port2, Port3, Port4\s*$'
        $console | Should -Match '(?m)^Service tag\s+none of ABC1241, ABC1242: a node is never added to its own cluster\s*$'
        $script:AddCtx.Cluster.Name | Should -Be 'AZL-RUN'
        $script:AddCtx.Cluster.System.Version | Should -Be '12.2606.1003.205'
        @($global:HVLines | Where-Object { $_.Length -gt 100 }).Count | Should -Be 0
        @($console -split "`r?`n" | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given a cluster of two nodes whose system says that its storage ports are cabled server to server; When step
    # 29.1 reads it; Then line C-6 is MISSING with Microsoft's rule, and the row reads GAPS; So that nobody tries to
    # join a server to a cluster that Microsoft does not scale out; As measured by the line, the row and the exit.
    It 'S-ADD-2: a cluster of two nodes with storage cabled server to server takes no node: the line says Microsoft''s rule' {
        $global:HVJoin.System.Switchless = 'True'
        $run = Invoke-AddRun
        $run.Exit | Should -Be 1
        $run.Rows[0].Result | Should -Be 'GAPS'
        $run.Rows[0].Detail | Should -Be '5 of 6 lines are OK; MISSING: C-6'
        $text = Get-AddText
        $text | Should -Match 'FAIL C-6 MISSING: storage runs on Port3, Port4, VLANs 711, 712, cabled server to server \(the system says: switchless\)'
        $text | Should -Match 'switchless\), and the cluster has 2 nodes\.'
        $text | Should -Match 'Microsoft adds no node to a system whose storage ports are cabled server to server \(switchless\): to grow, such a'
        $text | Should -Match 'such a cluster is deployed again, with its storage on switches\. No node is added to it here\.'
        (Get-AddConsole) | Should -Match '(?m)^Network storage\s+Port3, Port4: storage, VLANs 711, 712, cabled server to server\s*$'
    }

    # Given a cluster of two nodes whose system does not say how its storage ports are cabled; When step 29.1 reads
    # it; Then line C-6 is NOT CHECKED, never OK; So that a rule that could not be read is not taken as kept; As
    # measured by the line and the row.
    It 'S-ADD-3: a system that does not say how its storage is cabled is NOT CHECKED, never OK' {
        $global:HVJoin.System.Switchless = ''
        $run = Invoke-AddRun
        $run.Rows[0].Detail | Should -Be '5 of 6 lines are OK; NOT CHECKED: C-6'
        $text = Get-AddText
        $text | Should -Match 'WARN C-6 NOT CHECKED: storage runs on Port3, Port4, VLANs 711, 712; the system does not say whether these ports'
        $text | Should -Match 'whether these ports are cabled server to server\. Read the cables'
    }

    # Given a cluster of one node; When step 29.1 reads it with a storage network, cabled either way, and then
    # without one; Then with a storage network line C-6 reads OK, as Microsoft's page lists one node to two with and
    # without a switch, and without one it is MISSING and names what sets it; So that the one case Microsoft lists
    # without a switch is not refused; As measured by the lines.
    It 'S-ADD-4: one node that becomes two is taken with and without a switch; a node without a storage network is told what sets it' {
        $global:HVJoin.Base = New-HVJoinBase -Nodes 1
        $global:HVJoin.System.Switchless = 'True'
        $run = Invoke-AddRun
        $run.Rows[0].Detail | Should -Be '6 of 6 lines are OK'
        $text = Get-AddText
        $text | Should -Match 'OK C-6 storage runs on Port3, Port4, VLANs 711, 712; one node becomes two: Microsoft''s page takes that with and'
        $text | Should -Match 'takes that with and without a switch\.'
        $text | Should -Match 'OK C-3 it has 1 node\(s\): the new server becomes node 2 '
        $global:HVLines.Clear()
        $global:HVJoin.Network.Intents = @($global:HVJoin.Network.Intents | Where-Object { -not $_.Storage })
        $none = Invoke-AddRun
        $none.Rows[0].Detail | Should -Be '5 of 6 lines are OK; MISSING: C-6'
        $text = Get-AddText
        $text | Should -Match 'FAIL C-6 MISSING: the cluster has no storage network yet\. A node that was deployed alone gets its storage network'
        $text | Should -Match 'before the join: Microsoft''s page on adding a node, Set-StorageNetworkIntent\.'
    }

    # Given a cluster with a node that is paused, then one of 16 nodes, then one whose pool is degraded while a job
    # runs; When step 29.1 reads each; Then the line of each is MISSING and names what was found; So that a join is
    # not started on a cluster that cannot take it; As measured by the lines.
    It 'S-ADD-5: a node that is not up, a full cluster and storage that is not at rest are each MISSING, by name' {
        $global:HVJoin.Base.Nodes[1].State = 'Paused'
        $run = Invoke-AddRun
        $run.Rows[0].Detail | Should -Be '5 of 6 lines are OK; MISSING: C-2'
        $text = Get-AddText
        $text | Should -Match 'FAIL C-2 MISSING: RUN-N2 is paused\. Bring every node up first: a cluster with a node that is down or paused'
        $global:HVLines.Clear()
        $global:HVJoin.Base = New-HVJoinBase -Nodes 16
        $null = Invoke-AddRun
        (Get-AddText) | Should -Match 'FAIL C-3 MISSING: it has 16 nodes: Microsoft takes 16 at most\. A system of that size takes no more node\.'
        $global:HVLines.Clear()
        $global:HVJoin.Base = New-HVJoinBase
        $global:HVJoin.Storage.PoolHealth = 'Warning'
        $global:HVJoin.Storage.Volumes[1].Health = 'Warning'
        $global:HVJoin.Storage.Jobs = 2
        $null = Invoke-AddRun
        $text = Get-AddText
        $text | Should -Match 'FAIL C-5 MISSING: the pool SU1_Pool is warning; the volume UserStorage_1 is warning; 2 storage job\(s\) run\. Wait'
        $text | Should -Match 'Wait until the storage is healthy and at rest'
    }

    # Given a cluster whose registration with Azure cannot be read, and then one that is not connected; When step
    # 29.1 reads it; Then the line of Azure is NOT CHECKED with the reason, or MISSING with the state, the other
    # lines stand, and the table of what a new server must match leaves out the row that was not read; So that one
    # read that fails neither hides the others nor reads as OK; As measured by the lines, the row and the tables.
    It 'S-ADD-6: a part that cannot be read is NOT CHECKED with its reason and leaves the other parts standing' {
        $global:HVJoin.Fails['Azure'] = 'The command azcmagent was not found on the node.'
        $run = Invoke-AddRun
        $run.Rows[0].Result | Should -Be 'GAPS'
        $run.Rows[0].Detail | Should -Be '5 of 6 lines are OK; NOT CHECKED: C-4'
        (Get-AddText) | Should -Match 'WARN C-4 NOT CHECKED: it could not be read: The command azcmagent was not found on the node\. Read it again'
        $console = Get-AddConsole
        $console | Should -Match '(?m)^Azure\s+not read: The command azcmagent was not found on the node\.\s*$'
        $console | Should -Not -Match '(?m)^Azure Arc\s'
        $console | Should -Match '(?m)^Image\s+Azure Local of version'
        $global:HVLines.Clear()
        $global:HVJoin.Fails = @{}
        $global:HVJoin.Azure.Connection = 'Disconnected'
        $null = Invoke-AddRun
        $text = Get-AddText
        $text | Should -Match 'FAIL C-4 MISSING: the system is registered and disconnected; Azure Arc on RUN-N1 is connected\. A new server is'
        $text | Should -Match 'A new server is registered in Azure next to the cluster'
    }

    # Given a cluster that the list does not have and whose node is typed, where the computer that is named is a
    # node of another cluster, and then one that does not answer; When step 29.1 runs; Then it fails with what was
    # found, and nothing more is read there; So that the facts of one cluster are never taken for another's; As
    # measured by the row and the reads.
    It 'S-ADD-7: a node of another cluster, and a computer that does not answer, end the step: nothing more is read' {
        $run = Invoke-AddRun -Answers @('3', 'AZL-FAR', 'OLD-N1')
        $run.Exit | Should -Be 3
        $run.Rows[0].Result | Should -Be 'FAIL'
        $run.Rows[0].Detail | Should -Match 'OLD-N1 is a node of the cluster AZL-OLD, not of AZL-FAR: nothing more was read'
        @($global:HVJoin.Reads) | Should -Be @('Base OLD-N1')
        @($global:HVJoin.Asked).Count | Should -Be 0
        $global:HVJoin.Reads.Clear()
        $gone = Invoke-AddRun -Answers @('3', 'AZL-FAR', 'GONE-N1')
        $gone.Rows[0].Result | Should -Be 'FAIL'
        $gone.Rows[0].Detail | Should -Match 'GONE-N1 could not be read as a node of a cluster \(Connecting to remote server GONE-N1 failed'
        $gone.Rows[0].Detail | Should -Match 'your account must be an administrator of it'
    }

    # Given a directory that cannot be read, and then one where no computer next to the name of the cluster answers
    # as its node; When step 29.1 runs; Then the name of the cluster, or of one node, is asked and typed, a name that
    # is no computer name is asked again, and the cluster is read; So that the step works where the directory does
    # not help; As measured by the lines, the questions and the row.
    It 'S-ADD-8: where the directory does not help, the cluster and one node are named by hand' {
        $global:HVJoin.KnownFails = 'Unable to contact the server.'
        $run = Invoke-AddRun -Answers @('AZL-RUN', '10.10.50.21', 'RUN-N2')
        $run.Rows[0].Detail | Should -Be '6 of 6 lines are OK'
        $unread = 'WARN The clusters of Active Directory could not be read (Unable to contact the server.).'
        @($global:HVLines | Where-Object { $_ -eq $unread }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -like "WARN '10.10.50.21' cannot be used: a computer name like*" }).Count | Should -Be 1
        @($global:HVJoin.Reads)[0] | Should -Be 'Base RUN-N2'
        $global:HVLines.Clear()
        $global:HVJoin.KnownFails = ''
        $global:HVJoin.Guesses = @('OFF-N9', 'OLD-N1')
        $typed = Invoke-AddRun -Answers @('2', 'RUN-N1')
        $typed.Rows[0].Detail | Should -Be '6 of 6 lines are OK'
        (Get-AddConsole) | Should -Match 'No node of AZL-RUN was found by itself: name one\.'
        # A cluster that is typed with its full name is the same cluster: the node names it by its first part alone.
        $full = Invoke-AddRun -Answers @('3', 'azl-run.corp.example', 'RUN-N1')
        $full.Rows[0].Result | Should -Be 'OK'
        $full.Rows[0].Detail | Should -Be '6 of 6 lines are OK'
    }

    # Given a cluster of Windows Server, which has no system of Azure Local, and then a session that cannot ask;
    # When step 29.1 runs; Then the first line is MISSING and says that this entry is not for it, only three lines
    # are judged, and without a person the step is left out with the reason; So that the way of Azure Local is not
    # tried on a cluster that is none; As measured by the lines and the rows.
    It 'S-ADD-9: a cluster that is no Azure Local system gets three lines and is told so; without a person the step is left out' {
        $global:HVJoin.System = @{ Version = ''; Switchless = '' }
        $global:HVJoin.Base.Windows = 'Windows Server 2022 Datacenter 21H2'
        $run = Invoke-AddRun
        $run.Rows[0].Detail | Should -Be '2 of 3 lines are OK; MISSING: C-1'
        $text = Get-AddText
        $text | Should -Match 'FAIL C-1 MISSING: AZL-RUN in the domain corp\.example runs Windows Server 2022 Datacenter 21H2 \(26100\.1000\): it is'
        $text | Should -Match 'it is no Azure Local system\. This entry adds a server the way of Azure Local\.'
        Set-HVCanAsk $false
        $mute = Invoke-AddRun -Answers @()
        $mute.Rows[0].Result | Should -Be 'SKIP'
        $mute.Rows[0].Detail | Should -Be 'this session cannot ask: the cluster is chosen at the console of the server'
    }
}
