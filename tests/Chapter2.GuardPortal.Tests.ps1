# The guard of the servers when the new cluster was formed by hand, in the portal, on a server that this wizard had freed, and nobody has
# said so yet (letter C on the first page was not chosen): Azure has nothing at the place of the plan (S-GRD-15), only the record of
# step 16 names the cluster (S-GRD-16), the system that runs on the server answers under a name of its own (S-GRD-17), or it does not
# answer, or is switched off (S-GRD-18); the same for a server that step 13 never read, so that no name of it is noted (S-GRD-21, -22).
# And two rules of a release: a server that is a node of another cluster by now (S-GRD-19), and what a version says that releases none
# (S-GRD-20). The stand-ins are those of Chapter2.Guard.Tests.ps1: no test asks a real
# directory, or reaches a real server or a real iDRAC. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # What the guard says of server $Number of the plan: why it is refused, or 'taken'.
    function script:Get-PortalWord {
        param([int]$Number = 2)
        $guard = Get-ServerGuard -Tag "ABC123$Number" -Name "AZN-0$Number"
        if ($guard.Stop) { return $guard.Stop }
        return 'taken'
    }
    # Server 1, which step 13 read as OLD-N1, runs a cluster that somebody formed by hand: its system is AZN-R1 now, carries VMs, and its
    # iDRAC calls it so. The directory holds no account with the name of the plan.
    function script:Set-PortalCluster {
        param([string]$Cluster = 'AZL-REAL', [int]$VMs = 40)
        $global:HVGuard.There = $false
        $global:HVGuard.Nodes.Remove('OLD-N1')
        $global:HVGuard.Nodes.Remove('AZN-01')
        $global:HVGuard.Nodes['AZN-R1'] = @{ Cluster = $Cluster; Tag = 'ABC1231'; On = $true }
        $global:HVServers.Remove('OLD-N1')
        $global:HVServers['AZN-R1'] = New-HVServer -Number 1
        foreach ($pair in @(@('Name', 'AZN-R1'), @('Cluster', 'Running'), @('Node', 'Up'), @('VMs', $VMs))) {
            $global:HVServers['AZN-R1'].Facts[$pair[0]] = $pair[1]
        }
        $null = Save-ChapterTwoNameToday -Tag 'ABC1231' -Node 'OLD-N1'
        $global:HVIdrac.Says = 'AZN-R1'
    }
    # The record of step 16, with one move to each of these nodes, each named as cluster/node.
    function script:Save-PortalMoves {
        param([string[]]$To)
        $moves = @(foreach ($one in $To) {
                $cluster, $node = $one -split '/'
                @{ id = [guid]::NewGuid().Guid; name = 'APP-VM-01'; toCluster = $cluster; toNode = $node; result = 'moved' }
            })
        [System.IO.File]::WriteAllText((Get-AcrossRecordPath), (ConvertTo-Json -InputObject @{ moves = $moves } -Depth 4))
    }
    # Step 14 up to the clearing of the drives, for server 1, with every answer that its tasks would ask for: its rows. $Typed is what is
    # typed as the service tag at task 14.3.
    function script:Invoke-PortalStep {
        param([string]$Typed = 'ABC1231')
        foreach ($list in $global:HVAnswers, $global:HVConsole) { $list.Clear() }
        $answers = @('1', 'y', 'root', $Typed, 'y', '5', '1', '', 'ABC1231', 'ABC1231')
        return @((Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.3', '14.4', '14.5', '14.7' -Answers $answers).Rows)
    }
    # What a run did to the server: orders to its power, images made, drives cleared.
    function script:Get-PortalHarm {
        $power = @($global:HVInstall.Sent | Where-Object { $_ -like '*ComputerSystem.Reset*' }).Count
        return "$power $($global:HVInstall.Built) $(@($global:HVNew.Cleared).Count)"
    }
    function script:Get-PortalSaid { return ((@($global:HVConsole) -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVNew', 'HVServers', 'HVServerReads', 'HVGuard'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'A new cluster that was formed by hand, and that the wizard was not told of' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVGuard
        Set-HVGuardServer -Number 1
        Install-HVIdracMocks
        Install-HVServerMocks
        Install-HVInstallMocks
        Install-HVNewSystemMocks -OldRead
        Install-HVGuardWorld
        Mock Get-ChapterTwoDrainCluster { @{ Volumes = @(@{ Name = 'Volume1'; State = 'Online' }); Disks = @(@{ Name = 'Volume1'; Health = 'Healthy' }) } }
        Mock Test-ChapterTwoRemotePort { [bool]$global:HVGuard.Port }
    }

    # Given a window that is signed in to Azure, which has nothing at the place of the plan, and a directory that holds an account with the
    # name of the new cluster, that gives no answer, or that holds none; When the guard is asked for a server; Then the cluster counts
    # as formed with the account and without an answer, and the words say what frees the server in each of the two; and it counts as
    # not formed without an account; So that a cluster that was formed in another resource group is never taken for one that is not
    # there, and an account that a failed deployment left is no dead end; As measured by the reason and the end of the refusal.
    It 'S-GRD-15: Azure that has nothing at the place of the plan proves nothing alone: the directory decides' {
        $global:HVGuard.Azure = @{ Mode = ''; State = '' }
        $global:HVGuard.Nodes.Remove('AZN-01')
        $azure = 'Azure shows nothing of it at the place of the plan'
        Get-GuardFormedWhy -Place (Get-FormPlace) | Should -Be "$azure, but the directory holds an account of that name"
        $left = 'If it was never formed, that account is left over from a deployment that failed: whoever runs the directory takes it away\z'
        foreach ($n in 1, 2) { Get-PortalWord -Number $n | Should -Match "Its nodes must answer first\. $left" }
        $global:HVGuard.Directory = 'The server is not operational.'
        $silent = "$azure, and the directory could not be asked (The server is not operational)"
        Get-GuardFormedWhy -Place (Get-FormPlace) | Should -Be $silent
        Get-PortalWord | Should -Match 'Its nodes must answer first\. If it was never formed, the directory says so once it answers\z'
        $global:HVGuard.Directory = ''
        $global:HVGuard.There = $false
        "$(Get-GuardFormedWhy -Place (Get-FormPlace))" | Should -Be ''
        Get-PortalWord -Number 1 | Should -Be 'taken'
        # with the account and a node that answers, the node is refused and the paused one of the old cluster is judged by its own rule
        $global:HVGuard.There = $true
        $global:HVGuard.Nodes['AZN-02'] = @{ Cluster = 'AZL-NEW'; Tag = 'ABC1232'; On = $true }
        Get-PortalWord -Number 2 | Should -Match '\AAZN-02 \(service tag ABC1232\) is a node of the new cluster AZL-NEW, which carries the VMs\.'
        Get-PortalWord -Number 1 | Should -Match 'is the node OLD-N1 of the old cluster AZL-OLD, and has no release'
    }

    # Given a record of step 16 with moves to a cluster that no plan names, and one move back to the old cluster; When the guard is asked;
    # Then the node of the first one is refused, found through the node that the record names; a server of the old cluster is judged by
    # its own rule, whichever file knows that cluster as the old one; the server that step 11 holds paused stays free for the plan; and
    # while the nodes of the first cluster cannot be read, every server is refused, with the file to put aside when it is gone; So that
    # the server that carries the moved VMs is never erased, and a VM that was moved back locks no old server for good; As measured by
    # the words and the clusters that count.
    It 'S-GRD-16: a cluster that step 16 moved VMs to keeps its own nodes back, unless a file knows it as the old one' {
        Set-PortalCluster
        Get-PortalWord -Number 1 | Should -Be 'taken' -Because 'nothing names the cluster yet: task 14.3 has to see it (S-GRD-17)'
        Save-PortalMoves -To 'AZL-REAL/AZN-R1', 'AZL-OLD/OLD-N2', 'AZL-REAL/AZN-R1'
        $node = 'is a node of the new cluster AZL-REAL, which carries the VMs. The repair of a node is work with Microsoft Support'
        Get-PortalWord -Number 1 | Should -Be "AZN-01 (service tag ABC1231) $node"
        Get-PortalWord -Number 2 | Should -Match 'is the node OLD-N2 of the old cluster AZL-OLD, and has no release'
        $global:HVGuard.Nodes['AZN-R1'].Tag = 'ABC1239'
        Get-PortalWord -Number 1 | Should -Be 'taken' -Because 'the cluster runs on another server, and step 11 holds this one paused'
        $global:HVGuard.Nodes['AZN-R1'].On = $false
        $aside = 'If that cluster is gone for good, put the record of its moves aside \(.*HyperV-Node\.cluster-moves\.json\)\z'
        foreach ($n in 1, 2) { Get-PortalWord -Number $n | Should -Match "AZL-REAL counts as formed \(step 16 began to move VMs to it\).*$aside" }

        @(Get-GuardMovedTo) | Should -Be @('AZL-REAL') -Because 'the record of step 11 names AZL-OLD'
        [System.IO.File]::Delete((Get-ChapterTwoDrainRecordPath))
        @(Get-GuardMovedTo) | Should -Be @('AZL-OLD', 'AZL-REAL')
        Set-HVRelease -States @{ ABC1232 = 'released' }
        @(Get-GuardMovedTo) | Should -Be @('AZL-REAL') -Because 'the list of step 17 names AZL-OLD'
        [System.IO.File]::Delete((Get-GuardFilePath -Kind 'takedown'))
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-OLD'; node = 'OLD-N2' } })
        @(Get-GuardMovedTo) | Should -Be @('AZL-REAL') -Because 'the parameters name AZL-OLD'
        [System.IO.File]::WriteAllText((Get-AcrossRecordPath), 'no record of this wizard')
        $said = '\Anobody knows whether AZN-01 \(service tag ABC1231\) is still needed: .*cannot be read as the record of this step'
        Get-PortalWord -Number 1 | Should -Match $said
    }

    # Given the server that step 11 paused as OLD-N1, on which somebody formed a cluster by hand: OLD-N1 does not answer any more, and the
    # iDRAC calls the system AZN-R1. It carries VMs; or it has none, and runs its cluster; or its cluster service is stopped; the last
    # two also with a release that step 17 gave to OLD-N1; When step 14 is chosen for it, and every question is answered with its
    # service tag; Then task 14.3 reads AZN-R1 and fails before anything is sent; and a system without a VM and without a cluster is
    # shut down as ever; So that the only copy of the VMs is never erased because a file still holds the old name of its server; As
    # measured by the row of 14.3, no order to the power, no image and no cleared drive.
    It 'S-GRD-17: task 14.3 reads the system that the iDRAC names when the old name does not answer, and a pause or release does not count for it' {
        Set-PortalCluster
        $runs = 'AZN-R1 is a node of a cluster that runs, and this wizard has not paused it: it is never prepared\. .* It is not shut down\z'
        $silent = 'AZN-R1 is a node of a cluster, and its cluster service does not run: nobody can say .* It is not shut down\z'
        foreach ($case in @(@(40, 'Running', $false, 'AZN-R1 still has 40 VM\(s\): .* It is not shut down\z'), @(0, 'Running', $false, $runs),
                @(0, 'Stopped', $false, $silent), @(0, 'Running', $true, $runs), @(0, 'Stopped', $true, $silent))) {
            $facts = $global:HVServers['AZN-R1'].Facts
            $facts.VMs = $case[0]
            $facts.Cluster = $case[1]
            $facts.Database = $true
            if ($case[2]) { Set-HVRelease -States @{ ABC1231 = 'released'; ABC1232 = 'cleared'; ABC1233 = 'cleared' } }
            $rows = Invoke-PortalStep
            (@($rows | ForEach-Object { $_.Result }) -join ' ') | Should -Be 'OK FAIL LEFT LEFT LEFT' -Because "$($case[0..2] -join ', ')"
            $rows[1].Detail | Should -Match "\Ait could not be prepared: $($case[3])"
            Get-PortalHarm | Should -Be '0 0 0' -Because "$($case[0..2] -join ', ')"
        }
        [System.IO.File]::Delete((Get-GuardFilePath -Kind 'takedown'))
        $facts = $global:HVServers['AZN-R1'].Facts
        $facts.Cluster = 'none'
        $facts.Database = $false
        (Invoke-PortalStep)[1].Result | Should -Be 'OK'
        Get-PortalSaid | Should -Match 'Now: its system answers as AZN-R1, has no VM, and is no node that carries workloads\.'
    }

    # Given the same server, whose system answers on the network and cannot be read; or gives no answer; or is switched off; or is switched
    # on while the question of task 14.3 stands open; When step 14 is chosen for it; Then the first fails with what to do; the second
    # and the third ask for the service tag, name both systems and say that it can be a node of the new cluster, and without the tag
    # nothing is done; the fourth fails, for the typed tag was no word about a system that runs; and a server that is off is left out
    # without a question when its iDRAC names the noted system, or when an install of this wizard has begun there; So that a server that
    # nobody could read is erased only on the word of a person who was told; As measured by the rows, the words and no order to the power.
    It 'S-GRD-18: another system that nobody could read, or that is switched off, is told before its service tag is asked' {
        Set-PortalCluster
        $global:HVServers.Remove('AZN-R1')
        $global:HVGuard.Port = $true
        $row = (Invoke-PortalStep)[1]
        $row.Result | Should -Be 'FAIL'
        $two = 'step 13 read AZN-01 as OLD-N1, and its iDRAC calls the system that runs there AZN-R1 now'
        $row.Detail | Should -Match ": $two\. AZN-R1 answers, and could not be read"
        $row.Detail | Should -Match 'it can be a node of the new cluster\. Nothing is switched off\. .* shut it down there, and choose step 14 again\z'
        $global:HVGuard.Port = $false
        (Invoke-PortalStep -Typed '')[1].Result | Should -Be 'STOP'
        $said = 'Its iDRAC calls the system AZN-R1\. Step 13 read it as OLD-N1: another system may run there since, and it can be a node of the new cluster\.'
        Get-PortalSaid | Should -Match $said
        $global:HVIdrac.Power = 'Off'
        (Invoke-PortalStep -Typed '')[1].Result | Should -Be 'STOP'
        $asked = 'Go on with AZN-01 \(service tag ABC1231\), which is switched off\? The tasks after this one erase its system AZN-R1\.'
        Get-PortalSaid | Should -Match $asked
        Get-PortalSaid | Should -Match 'Its iDRAC calls the system that ran there last AZN-R1, and step 13 read it as OLD-N1: .* nobody read what it carries\.'
        Get-PortalHarm | Should -Be '0 0 0'
        $row = (Invoke-PortalStep)[1]
        "$($row.Result): $($row.Detail)" | Should -Be 'OK: AZN-01 is switched off'

        Set-HVGuardServer -Number 1 -Off
        foreach ($name in 'OLD-N1', 'old-n1.corp.example', '') {
            $global:HVIdrac.Says = $name
            (Invoke-PortalStep)[1].Result | Should -Be 'SKIP' -Because "the iDRAC says '$name'"
        }
        Save-ChapterTwoParameters -Sections ([ordered]@{ install = [ordered]@{ done = [ordered]@{} } })
        Set-HVGuardServer -Number 1
        $global:HVIdrac.Says = 'AZN-R1'
        $global:HVGuard.Reads = 0
        Mock Get-ChapterTwoServerPower { $global:HVGuard.Reads++; if ($global:HVGuard.Reads -eq 1) { 'Off' } else { 'On' } }
        $row = (Invoke-PortalStep)[1]
        $on = 'AZN-01 was off when its service tag was asked, and it is on now. Nothing was done: choose step 14 again'
        "$($row.Result): $($row.Detail)" | Should -Be "FAIL: $on"
        Get-PortalHarm | Should -Be '0 0 0'
    }

    # Given a server that step 13 never read, with a cluster on it that was built in the portal; When step 14 is chosen for it, and its system
    # can be read; answers on the network and refuses to be read; or gives no answer; Then the first fails for what the system carries; the
    # second fails and names it; and the third asks for the service tag and says that step 13 never read the server and that it can be a node
    # of the new cluster; So that a system is never called silent while it answers, and nobody types the tag of a server that only looks
    # empty; As measured by the rows, the words and no order to the power.
    It 'S-GRD-21: a server that step 13 never read is judged by the system that its iDRAC names, and is not called silent when it answers' {
        Set-PortalCluster
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{} } })
        (Invoke-PortalStep)[1].Detail | Should -Match '\Ait could not be prepared: AZN-R1 still has 40 VM\(s\): .* It is not shut down\z'
        $global:HVServers.Remove('AZN-R1')
        $global:HVGuard.Port = $true
        $row = (Invoke-PortalStep)[1]
        $row.Result | Should -Be 'FAIL'
        $row.Detail | Should -Match ': step 13 never read AZN-01, and its iDRAC calls the system that runs there AZN-R1 now\. AZN-R1 answers, and could not'
        $row.Detail | Should -Match 'it can be a node of the new cluster\. Nothing is switched off\.'
        $global:HVGuard.Port = $false
        (Invoke-PortalStep -Typed '')[1].Result | Should -Be 'STOP'
        $said = 'Its iDRAC calls the system AZN-R1\. Step 13 never read this server: nobody knows what this system carries, and it can be a node of the new'
        Get-PortalSaid | Should -Match $said
        Get-PortalHarm | Should -Be '0 0 0'
    }

    # Given the same server, switched off, with an iDRAC that names its system, or that names none; When step 14 is chosen for it; Then the first
    # asks for the service tag, names the system that would be erased and says that step 13 never read the server, and without the tag nothing
    # is done; and the second is left out as switched off already; So that the disks of a cluster that is switched off are not erased without a
    # word; As measured by the rows, the words and no order to the power.
    It 'S-GRD-22: a server that is off and that step 13 never read is not passed over when its iDRAC names a system' {
        Set-PortalCluster
        Save-ChapterTwoParameters -Sections ([ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{} } })
        $global:HVIdrac.Power = 'Off'
        (Invoke-PortalStep -Typed '')[1].Result | Should -Be 'STOP'
        Get-PortalSaid | Should -Match 'which is switched off\? The tasks after this one erase its system AZN-R1\.'
        $said = 'calls the system that ran there last AZN-R1, and step 13 never read this server\. It can be a node of the new cluster, and nobody read'
        Get-PortalSaid | Should -Match $said
        Get-PortalHarm | Should -Be '0 0 0'
        $global:HVIdrac.Says = ''
        $row = (Invoke-PortalStep -Typed '')[1]
        "$($row.Result): $($row.Detail)" | Should -Be 'SKIP: AZN-01 is switched off already'
    }

    # Given a server that step 17 released, which answers without a VM: as a node of its old cluster, with its cluster service stopped, and
    # as a node of another cluster that runs; When the guard is asked; Then the first two are taken, and the third is refused with the name
    # of that cluster; So that a release that is days old gives no server away that somebody put into another cluster since; As
    # measured by the words.
    It 'S-GRD-19: a release does not count for a server that is a node of another cluster by now' {
        $global:HVGuard.There = $false
        Set-HVRelease -States @{ ABC1232 = 'released'; ABC1233 = 'cleared' }
        Get-PortalWord | Should -Be 'taken'
        $global:HVGuard.Nodes['OLD-N2'].On = $false
        Get-PortalWord | Should -Be 'taken'
        $global:HVGuard.Nodes['OLD-N2'] = @{ Cluster = 'AZL-THIRD'; Tag = 'ABC1232'; On = $true }
        Get-PortalWord | Should -Be 'AZN-02 (service tag ABC1232) was released, and is a node of the cluster AZL-THIRD by now, which runs'
    }

    # Given a server of an old cluster that still stands, and one of an old cluster that cannot be read; When the guard refuses it in a version
    # whose task 17.6 is a dry run, and in one whose task 17.6 releases servers; Then the first says that it releases none, and what frees
    # the server once that cluster is gone; and the second says that step 17 releases it; So that nobody waits for a release that this
    # version does not give; As measured by the words, and by what the wizard knows of its own tasks.
    It 'S-GRD-20: the refusal names the release of step 17 only in a version that releases servers' {
        $global:HVGuard.There = $false
        Mock Test-ChapterTwoTaskReal { $false } -ParameterFilter { $Id -eq '17.6' }
        $none = 'This version releases no server of an old cluster that still stands \(task 17\.6 is a dry run\)\. Once it is gone for good'
        Get-PortalWord | Should -Match "is the node OLD-N2 of the old cluster AZL-OLD, and has no release\. $none, move its record aside"
        $global:HVGuard.There = $true
        Get-PortalWord | Should -Match 'Once it is gone for good, say so in the catch-up \(letter C on the first page\)\z'
        foreach ($node in 'OLD-N2', 'OLD-N3') { $global:HVGuard.Nodes[$node].On = $false }
        Get-PortalWord | Should -Match 'which could not be read now .*This version releases no server .* Once it is gone for good, say so in the catch-up'
        Mock Test-ChapterTwoTaskReal { $true } -ParameterFilter { $Id -eq '17.6' }
        $yes = 'Step 17 releases it once every VM has left the old cluster'
        Get-PortalWord | Should -Match "$yes\. If that cluster is gone for good, say so in the catch-up"
        $global:HVGuard.Nodes['OLD-N3'].On = $true
        Get-PortalWord | Should -Match "$yes\z"
        Test-ChapterTwoTaskReal -Id '17.1' | Should -BeTrue
        Test-ChapterTwoTaskReal -Id '99.9' | Should -BeFalse
    }
}
