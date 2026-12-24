# Step 17 of chapter 2, task 17.1 for real: which cluster is the old one, a server that is down and that nobody knows, roles that are stopped,
# roles of others, and a new cluster that cannot take a server (S-DOWN-30 to S-DOWN-34). Every run is task 17.1 as step 17 runs it. The
# stand-ins: Helpers/Extra.DownCheck.ps1 and Extra.DownCheckMocks.ps1. No test reaches a real server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    Install-HVDownCheckStubs
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVNew', 'HVServers', 'HVServerReads', 'HVGuard', 'HVJoin', 'HVDownCheck'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 17, task 17.1: which cluster, which servers, and what else is on it' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVDownCheck
        Install-HVDownCheckMocks
        $script:W = $global:HVDownCheck
    }

    # Given the directory names more than two clusters, and the wizard knows the old one from the record of step 11, or from the parameters file
    # alone, whose saved server is one of the new cluster by now; When 17.1 asks which one is the old one; Then the known one stands
    # first, the new one is not in the list, and each cluster is read through a server that names it; So that the check never reads
    # another cluster than the one that is taken down; As measured by the list, the one question, every session that was opened, and the row.
    It 'S-DOWN-30: the known old cluster stands first, and is read through a server that names it: <Why>' -ForEach @(
        @{ Why = 'the record of step 11 names it'; Do = { } }
        @{ Why = 'the parameters file names it'; Do = {
                [System.IO.File]::Delete((Get-ChapterTwoDrainRecordPath))
                Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-OLD'; node = 'AZN-01.corp.example' } }) } }
        @{ Why = 'its first servers are found in the directory'; Do = { [System.IO.File]::Delete((Join-Path (Get-HVFolder) 'HyperV-Node.scan.json'))
                Set-HVDownCheckNames 'APP-VM-01', 'APP-VM-02', 'APP-VM-03', 'PAYROLL-01' } }) {
        . $Do
        $script:W.Known = @(@{ Name = 'AZL-FAR'; Place = '' }) + $script:W.Known
        $run = Invoke-HVDownCheckRun
        $run.Row.Result | Should -Be 'OK'
        ($global:HVConsole -join "`n") | Should -Match '1\) AZL-OLD\s+2\) AZL-FAR\s+3\) another cluster: its name is typed'
        $global:HVPrompts | Should -Be @('    choice # [1]')
        $new = 'AZN-01 other; AZN-01 other; AZN-01 cluster; AZN-01 vms'
        ($script:W.Calls -join '; ') | Should -Be "$new; AZL-N2 other; AZL-N2 other; AZL-N2 cluster; AZL-N2 server; AZL-N3 server"
    }

    # Given the name of the new cluster is typed where the old one is asked; When 17.1 takes the answer; Then it refuses it and reads nothing;
    # So that the cluster that everybody works on is never the one that is checked as empty; As measured by the row, and no session at all.
    It 'S-DOWN-30: the new cluster is refused when its name is typed as the old one' {
        $run = Invoke-HVDownCheckRun -Answers '2', 'azl-new.corp.example'
        $run.Exit | Should -Be 3
        $run.Row.Result | Should -Be 'FAIL'
        $run.Row.Detail | Should -Match 'AZL-NEW is the new cluster, and the old one is asked here\. Nothing was read of it'
        $run.Down.Name | Should -Be ''
        $script:W.Calls.Count | Should -Be 0
    }

    # Given neither the scan nor the directory leads to a server of the old cluster that answers; When 17.1 looks for one; Then it asks for a name, takes
    # one that names the old cluster, and refuses a server of the new cluster and of any other; So that a typed name
    # is proven like every other; As measured by the server that the run keeps, and by the reason of each refusal.
    It 'S-DOWN-30: a server that is typed must be one of the old cluster' {
        [System.IO.File]::Delete((Join-Path (Get-HVFolder) 'HyperV-Node.scan.json'))
        $script:W.Near = @{}
        $script:W.Servers['AZL-N9'] = New-HVDownCheckServer -Cluster 'AZL-FAR' -Tag 'ABC1238' -Number 29
        $run = Invoke-HVDownCheckRun -Answers '', 'azl-n3'
        $global:HVPrompts[1] | Should -Be '  The name of one node of AZL-OLD, a computer name like AZL-N1 or azl-n1.corp.example'
        $run.Down.Node | Should -Be 'azl-n3.corp.example'
        @($run.Down.Nodes | Where-Object { $_.Read } | ForEach-Object { $_.Name }) | Should -Be @('AZL-N2', 'AZL-N3')
        $run = Invoke-HVDownCheckRun -Answers '', 'azn-01.corp.example'
        $run.Row.Result | Should -Be 'FAIL'
        $run.Row.Detail | Should -Match 'azn-01\.corp\.example is the name of a server of the new cluster: AZL-OLD is read through another one'
        $run = Invoke-HVDownCheckRun -Answers '', 'AZL-N9'
        $run.Row.Detail | Should -Match 'AZL-OLD could not be read: AZL-N9 is a server of the cluster AZL-FAR, and not of AZL-OLD'
        $run.Down.Name | Should -Be ''
    }

    # Given the first server kept its old name when it was installed for the new cluster; When 17.1 reads both clusters; Then the old one is read
    # through its other servers, and no session for the old one goes to that name; So that the new server never answers for the old one; As
    # measured by the sessions under that name, and by line T-2, which explains its silence by its service tag.
    It 'S-DOWN-30: a server that kept its old name is asked only as one of the new cluster' {
        $script:W.Servers['AZL-N1'] = $script:W.Servers['AZN-01']
        $script:W.Servers.Remove('AZN-01')
        $script:W.Clusters['AZL-NEW'].Nodes = [ordered]@{ 'AZL-N1' = @{ State = 'Up'; Serial = 'ABC1231' } }
        $servers = @((Read-ChapterTwoParameters).servers)
        $servers[0].name = 'AZL-N1'
        Save-ChapterTwoParameters -Sections ([ordered]@{ servers = $servers })
        $run = Invoke-HVDownCheckRun
        $run.Row.Result | Should -Be 'OK'
        @($script:W.Calls | Where-Object { $_ -like 'AZL-N1 *' }) | Should -Be @('AZL-N1 other', 'AZL-N1 other', 'AZL-N1 cluster', 'AZL-N1 vms')
        (Get-HVDownCheckLine $run 'T-2').Found | Should -Be ('read: AZL-N2, AZL-N3; AZL-N1 is down, and it is AZL-N1 of AZL-NEW by now: the service ' +
            'tag ABC1231 was read there')
    }

    # Given no server of the new cluster answers, or its name leads to another server; When 17.1 looks for the VMs; Then the lines that need the new
    # cluster read NOT CHECKED, no VM is called nowhere and nobody is asked to give one up; So that a new cluster that is off for an hour costs no
    # VM; As measured by the ids of the row, the reason in T-5, and the questions.
    It 'S-DOWN-30: a new cluster that does not answer leaves its lines NOT CHECKED: <Why>' -ForEach @(
        @{ Why = 'it is off'; Do = { $script:W.Servers['AZN-01'].On = $false }; Want = 'AZL-NEW could not be read \(AZN-01 could not be read' }
        @{ Why = 'its name leads to another server'; Do = { $script:W.Leads['AZN-01'] = 'HV-NODE-01' }; Want = 'AZL-NEW could not be read \(' }) {
        . $Do
        $run = Invoke-HVDownCheckRun -Answers '', 'AZN-01'
        Assert-HVDownCheckStop -Run $run -Id 'T-5' -Result 'NOT CHECKED' -Want $Want
        $run.Row.Detail | Should -Match 'NOT CHECKED: T-2, T-3, T-5, T-7, T-8, T-10, T-11, T-12'
        $global:HVPrompts.Count | Should -Be 2
        Get-HVDownCheckSaid | Should -Not -Match 'is found nowhere|FOUND NOWHERE'
    }

    # Given a server of the old cluster that is down and whose service tag nothing names; When 17.1 shows the server of the new cluster with its tag and a
    # person types the old name; Then its silence is explained, and the line says who said so and when; a wrong word leaves the stop; So that a
    # server that was installed again by hand does not block the work for ever, and nobody explains one by a mere key; As
    # measured by line T-2, the question, and what the run keeps of the server.
    It 'S-DOWN-31: an old server that nothing names by its service tag is explained by its typed name' {
        $script:W.Clusters['AZL-OLD'].Nodes['AZL-N1'].Serial = ''
        $run = Invoke-HVDownCheckRun -Answers '', 'AZN-01'
        Assert-HVDownCheckStop -Run $run -Id 'T-2' -Result 'NOT CHECKED' -Want ('\AAZL-N1 was not read \(it is down and does not answer\), and nothing ' +
            'names its service tag\z')
        $global:HVPrompts[1] | Should -Be '  Type the old name (AZL-N1) to do it (anything else: not done)'
        ($global:HVConsole -join ' ') -replace '\s+', ' ' | Should -Match ('Take it as known that AZN-01 \(service tag ABC1231\) is the server that ' +
            'was AZL-N1 of AZL-OLD\?')
        $run = Invoke-HVDownCheckRun -Answers '', ' azl-n1 '
        $run.Row.Result | Should -Be 'OK'
        (Get-HVDownCheckLine $run 'T-2').Found | Should -Match ('AZL-N1 is down, and it is AZN-01 of AZL-NEW by now \(service tag ABC1231\): .+ said so ' +
            'at 20\d\d-\d\d-\d\dT\d\d:\d\d:\d\dZ\z')
        "$($run.Down.Nodes[0].Tag) $($run.Down.Nodes[0].InNew) $($run.Down.Nodes[0].Read)" | Should -Be 'ABC1231 True False'
    }

    # Given two servers of the new cluster that no old one is known to have become; When the person says which one it was, or that nobody knows; Then only the
    # chosen one explains the silence; So that no server is taken for another; As measured by line T-2 and the tag that the run keeps.
    It 'S-DOWN-31: with two new servers a person says which one it was, or that nobody knows' {
        $script:W.Clusters['AZL-OLD'].Nodes['AZL-N1'].Serial = ''
        $script:W.Servers['AZN-02'] = New-HVDownCheckServer -Cluster 'AZL-NEW' -Tag 'ABC1238' -Number 12 -Version '24H2' -Build '26100.32230'
        $script:W.Clusters['AZL-NEW'].Nodes['AZN-02'] = @{ State = 'Up'; Serial = 'ABC1238' }
        $run = Invoke-HVDownCheckRun -Answers '', '3'
        ($global:HVConsole -join "`n") | Should -Match ('1\) AZN-01, service tag ABC1231\s+2\) AZN-02, service tag ABC1238\s+3\) none of them, or ' +
            'nobody knows')
        $global:HVPrompts.Count | Should -Be 2
        (Get-HVDownCheckLine $run 'T-2').Result | Should -Be 'NOT CHECKED'
        $run = Invoke-HVDownCheckRun -Answers '', '2', 'AZL-N1'
        (Get-HVDownCheckLine $run 'T-2').Found | Should -Match 'it is AZN-02 of AZL-NEW by now \(service tag ABC1238\)'
        $run.Down.Nodes[0].Tag | Should -Be 'ABC1238'
    }

    # Given the service tag of a server that is down stands in the notes of step 12, in the list of step 17, twice with two values, or with that of another
    # server; When 17.1 looks for the tag; Then a note takes the place of the question, and a tag that is not clear explains nothing; So that no
    # question is asked whose answer is there, and no doubt is taken for a proof; As measured by line T-2 and the count of the questions.
    It 'S-DOWN-31: a service tag that is noted is used, and one that is not clear explains nothing: <Why>' -ForEach @(
        @{ Why = 'step 12 noted it'; Result = 'OK'; Want = 'the service tag ABC1231 was read there'; Serial = ''; Do = {
                Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '1' = 'AZL-N1.corp.example' } } }) } }
        @{ Why = 'the list of step 17 has it'; Result = 'OK'; Want = 'the service tag ABC1231 was read there'; Serial = ''; Do = { & $List 'ABC1231' } }
        @{ Why = 'two values'; Result = 'NOT CHECKED'; Want = 'more than one service tag is known of it \(ABC1231, ABC1238\)'; Serial = 'ABC1231'
            Do = { & $List 'ABC1238' } }
        @{ Why = 'the tag of another server'; Result = 'NOT CHECKED'; Want = 'another old server is known with the same service tag ABC1232'
            Serial = 'ABC1232'; Do = { } }) {
        $List = { param($tag)
            $sections = [ordered]@{ cluster = [ordered]@{ name = 'AZL-OLD' }; nodes = @([ordered]@{ name = 'AZL-N1'; tag = $tag }) }
            Save-ChapterTwoFile -Path (Get-GuardFilePath -Kind 'takedown') -What 'the list of the test' -Note 'written by a test' -Sections $sections
        }
        $script:W.Clusters['AZL-OLD'].Nodes['AZL-N1'].Serial = $Serial
        . $Do
        $run = Invoke-HVDownCheckRun
        $line = Get-HVDownCheckLine $run 'T-2'
        $line.Result | Should -Be $Result
        $line.Found | Should -Match $Want
        $global:HVPrompts.Count | Should -Be 1
    }

    # Given roles of VMs that were stopped as a whole, so that Hyper-V shows their VMs nowhere: one on the old cluster, whose VM runs on the new one, and one on
    # the new cluster; When 17.1 looks for the VMs; Then the first is a VM on the old cluster, and the second is found, with files that were not read;
    # So that a VM that is only hidden is neither lost nor called gone; As measured by T-3 MISSING, T-5 OK and T-7 NOT CHECKED with the names.
    It 'S-DOWN-32: a VM whose role is stopped is there, on either cluster' {
        $script:W.Clusters['AZL-OLD'].Stopped = @(@{ Name = 'PAYROLL-01'; Number = 4; On = 'AZL-N2'; State = 'Offline' })
        $script:W.Clusters['AZL-NEW'].Stopped = @(@{ Name = 'APP-VM-02'; Number = 2; On = 'AZN-01'; State = 'Offline' })
        $script:W.Servers['AZN-01'].Vms = @($script:W.Servers['AZN-01'].Vms | Where-Object { $_.Name -ne 'APP-VM-02' })
        $run = Invoke-HVDownCheckRun
        Assert-HVDownCheckStop -Run $run -Id 'T-3' -Result 'MISSING' -Want ('\Aon AZL-N2: PAYROLL-01 \(its role is offline, and the same VM is on AZN-01 ' +
            'as well\)\z')
        (Get-HVDownCheckLine $run 'T-5').Found | Should -Be '4 of 4 VM(s) are found: 2 on AZL-NEW, 1 on this server, 1 still on AZL-OLD'
        (Get-HVDownCheckLine $run 'T-7').Result | Should -Be 'NOT CHECKED'
        (Get-HVDownCheckLine $run 'T-7').Found | Should -Be 'APP-VM-02 on AZL-NEW: its role is offline, so Hyper-V does not show where its files lie'
        @($run.Down.Nodes | ForEach-Object { $_.VMs }) | Should -Be @(-1, 1, 0)
        @($run.Down.Vms | Where-Object { $_.Name -eq 'PAYROLL-01' })[0].Where | Should -Be 'old'
    }

    # Given an old cluster with services of others beside its own roles: file servers, one of them with a name like one of the system, a program, and a
    # role that its VM has left; When 17.1 reads the roles; Then the step ends and each is named with its kind and its server, and none of the
    # cluster's own is; So that a service that somebody uses is seen before its servers are erased; As measured by STOP and line T-4.
    It 'S-DOWN-33: a role that is no part of the cluster itself ends the step' {
        $script:W.Clusters['AZL-OLD'].Roles += @(@('FS-01', 'FileServer', 'AZL-N3'), @('Azure Local Files', 'FileServer', 'AZL-N3'),
            @('SOFS-01', 'ScaleoutFileServer', 'AZL-N2'), @('SU1_FileServer', 'InfrastructureFileServer', 'AZL-N2'), @('Backup', 'GenericService', 'AZL-N2'),
            @('OLD-APP', 'VirtualMachine', 'AZL-N2'), @('CAUClusterRole', 'ClusterUpdateAgent', 'AZL-N2'))
        $run = Invoke-HVDownCheckRun
        Assert-HVDownCheckStop -Run $run -Id 'T-4' -Result 'MISSING' -Want ('\AFS-01 \(of the kind FileServer, online, on AZL-N3\); Azure Local Files ' +
            '\(of the kind FileServer, .+; SOFS-01 .+; SU1_FileServer .+; Backup \(of the kind GenericService, .+; ' +
            'OLD-APP \(the role of a VM, without a VM, online, on AZL-N2\)\z')
    }

    # Given an Azure Local system as the old cluster, with its services, its bridge to Azure and the agent of its VMs; When 17.1 reads it; Then
    # the step does not end: only the release waits, and the next tasks of the step get their turn; So that the wizard never removes
    # by itself what Microsoft Support removes; As measured by the row GAPS with T-10 alone, its text, and a second row of the step.
    It 'S-DOWN-33: the VMs and the agent of the system itself hold back only the release' {
        Set-HVDownCheckWindows '23H2' '25398.1189'
        $script:W.Clusters['AZL-OLD'].System.Version = '10.2411.3.2'
        $bridge = '0123456789abcdef0123456789abcdef01234567-control-plane-0-1a2b3c4d'
        $script:W.Servers['AZL-N2'].Vms = @(New-HVDownCheckVm $bridge 7)
        $agent = 'ca-77777777-7777-4777-8777-777777777777'
        $script:W.Clusters['AZL-OLD'].Roles += @(@($agent, 'GenericService', 'AZL-N3'),
            @('Azure Stack HCI Orchestrator Service Cluster Group', 'GenericService', 'AZL-N3'))
        $run = Invoke-HVDownCheckRun
        "$($run.Exit) $($run.Row.Result)" | Should -Be '1 GAPS'
        $run.Row.Detail | Should -Be 'nothing of yours needs AZL-OLD any more; 11 of 12 lines are OK; MISSING: T-10'
        (Get-HVDownCheckLine $run 'T-10').Found | Should -Be "the VM $bridge on AZL-N2; the agent $agent on AZL-N3"
        @((Invoke-HVEntryRun -Key 17 -Ids '17.1', '17.2' -Answers '').Rows).Count | Should -Be 2
    }
}
