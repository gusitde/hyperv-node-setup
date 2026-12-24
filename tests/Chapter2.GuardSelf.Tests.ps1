# The guard of steps 13 and 14 for a server that no file names as an old one: what the server says of itself (S-GRD-11, -13), and what
# its iDRAC says of the system that runs there (S-GRD-12, -14). The other rules are in Chapter2.Guard and Chapter2.GuardRules. The servers, the
# clusters and the iDRAC are stand-ins, and nothing is switched off.
BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Get-SelfSays { param([int]$Number) return (Get-ServerGuard -Tag "ABC123$Number" -Name "AZN-0$Number").Stop }
    # A run of tasks 14.1 and 14.3 for server 1, whose iDRAC gives its system this name.
    function script:Invoke-SelfShut {
        param([string]$Says, [string[]]$Answers = @('y', 'root', 'ABC1231'))
        Set-HVIdrac
        Set-HVInstall
        $global:HVAnswers.Clear()
        $global:HVServerReads.Clear()
        $global:HVIdrac.Says = $Says
        $run = Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.3' -Answers $Answers
        return @($run.Rows | Where-Object { $_.Id -eq '14.3' })[0]
    }
    function script:Get-SelfSaid { return ((@($global:HVConsole) -join "`n") -replace '\s+', ' ') }
}
AfterAll {
    Remove-Variable -Name HVWho, HVIdrac, HVInstall, HVServers, HVServerReads, HVGuard -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The guard: a server that says itself that it is a node of a cluster that runs' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVGuard
        Set-HVGuardServer -Number 2
        Install-HVServerMocks
        Install-HVGuardWorld
        Mock Get-GuardOldClusters { return @($global:HVSelfOlds | Where-Object { $_ }) }
        $global:HVSelfOlds = @()
        $null = Save-ChapterTwoNameToday -Tag 'ABC1232' -Node 'OLD-N2'
    }
    AfterEach { Remove-Variable -Name HVSelfOlds -Scope Global -ErrorAction SilentlyContinue }

    # Given a server that step 13 read under the name OLD-N2, and no file that names an old cluster; When the guard is asked while OLD-N2 is a
    # node of a cluster that runs; Then the server is refused, and the cluster is named; and it is not refused once OLD-N2 is in no cluster
    # or does not answer; So that a running cluster loses no server only because the files do not know it; As measured by what the guard says.
    It 'S-GRD-11: a server that answers as a node of a running cluster is refused also when no file names that cluster' {
        Get-SelfSays 2 | Should -Be ('AZN-02 (service tag ABC1232) answers as OLD-N2, a node of the cluster AZL-OLD, which runs. Step 11 takes a server ' +
            'out of a cluster, and step 17 takes an old cluster down')
        $global:HVGuard.Nodes['OLD-N2'].Cluster = ''
        Get-SelfSays 2 | Should -BeNullOrEmpty
        $global:HVGuard.Nodes['OLD-N2'].Cluster = 'AZL-OLD'
        $global:HVGuard.Nodes['OLD-N2'].On = $false
        Get-SelfSays 2 | Should -BeNullOrEmpty
    }

    # Given the node that step 11 holds paused, which still answers as a node of its cluster; When the guard is asked before the new cluster is
    # formed, and after it; Then the node is taken before, and refused after; So that the path of steps 11 to 15 stays open, and the pause of
    # one node frees no server later; As measured by what the guard says.
    It 'S-GRD-13: the node that step 11 holds paused is taken only while the new cluster is not formed' {
        $global:HVSelfOlds = @(@{ Name = 'AZL-OLD'; Paused = @('OLD-N2'); Gone = '' })
        Set-HVGuardEarly
        Get-SelfSays 2 | Should -BeNullOrEmpty
        $global:HVSelfOlds = @(@{ Name = 'AZL-OLD'; Paused = @('OLD-N3'); Gone = '' })
        Get-SelfSays 2 | Should -Not -BeNullOrEmpty
        Set-HVGuard
        $null = Save-ChapterTwoNameToday -Tag 'ABC1232' -Node 'OLD-N2'
        $global:HVSelfOlds = @(@{ Name = 'AZL-OLD'; Paused = @('OLD-N2'); Gone = '' })
        Get-SelfSays 2 | Should -Not -BeNullOrEmpty
        # The rule alone: the one of the old clusters comes before it, and refuses most of these servers by their service tag.
        $ask = @{ Tag = 'ABC1232'; Who = 'AZN-02'; Formed = $false }
        $of = { param($paused) Get-GuardSelfStop -Ask $ask -Olds @(@{ Name = 'AZL-OLD'; Paused = @($paused); Gone = '' }) }
        & $of 'OLD-N2' | Should -BeNullOrEmpty
        & $of 'OLD-N3' | Should -Match 'AZN-02 answers as OLD-N2, a node of the cluster AZL-OLD' -Because 'another node is paused'
        $ask.Formed = $true
        & $of 'OLD-N2' | Should -Match 'AZN-02 answers as OLD-N2, a node of the cluster AZL-OLD' -Because 'the new cluster stands'
    }
}

Describe 'Task 14.3: a server that nobody read is read under the name that its iDRAC gives its system' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 1
        Set-HVIdrac
        Install-HVIdracMocks
        Set-HVServers
        Install-HVServerMocks
        Set-HVInstall
        Install-HVInstallMocks
        $global:HVServers['OLD-N1.corp.example'] = $global:HVServers['OLD-N1']
    }

    # Given a server that is on, that step 13 never read, and whose iDRAC names the system that runs there; When task 14.3 runs; Then that
    # system is read: with VMs, or as a node of a running cluster, it is not shut down, and without both it is shut down as one that was
    # read; So that a server with workloads is never taken for an empty one because no file names it; As measured by the rows, the reads
    # and the changes that the iDRAC got.
    It 'S-GRD-12: a server with VMs, or a node of a running cluster, is found by the name that its iDRAC says' {
        $global:HVServers['OLD-N1'].Facts.VMs = 5
        $row = Invoke-SelfShut -Says 'OLD-N1.corp.example' -Answers 'y', 'root'
        "$($row.Result): $($row.Detail)" | Should -Match '\AFAIL: .*OLD-N1\.corp\.example still has 5 VM\(s\).*It is not shut down'
        $global:HVInstall.Sent.Count | Should -Be 0
        $global:HVServers['OLD-N1'].Facts.VMs = 0
        $global:HVServers['OLD-N1'].Facts.Cluster = 'Running'
        $global:HVServers['OLD-N1'].Facts.Node = 'Up'
        $row = Invoke-SelfShut -Says 'OLD-N1.corp.example' -Answers 'y', 'root'
        "$($row.Result): $($row.Detail)" | Should -Match '\AFAIL: .*a node of a cluster that runs, and this wizard has not paused it'
        $global:HVInstall.Sent.Count | Should -Be 0
        $global:HVServers['OLD-N1'].Facts.Cluster = 'none'
        $global:HVServers['OLD-N1'].Facts.Node = ''
        (Invoke-SelfShut -Says 'OLD-N1.corp.example').Result | Should -Be 'OK'
        Get-SelfSaid | Should -Match 'its system answers as OLD-N1\.corp\.example, has no VM'
        "$((Read-ChapterTwoParameters).install.readBefore.'1')" | Should -Match '\AOLD-N1\.corp\.example, '
    }

    # Given an iDRAC that names no system, one that names a system which does not answer, one whose name reaches another server, and one
    # whose word is no name of a computer; When task 14.3 runs; Then nobody counts as read: the task says so, and names what the iDRAC
    # says; and no session is opened to a word that is no name; So that an old name in the iDRAC proves nothing; As measured by the
    # question, the reads and the lines.
    It 'S-GRD-14: a name of the iDRAC that does not lead to this server counts for nothing (<Case>)' -ForEach @(
        @{ Case = 'no name'; Says = ''; Reads = 0; Line = 'your word that it carries nothing\. A picture' }
        @{ Case = 'no answer'; Says = 'GONE-7'; Reads = 1; Line = 'your word that it carries nothing\. Its iDRAC calls the system GONE-7\.' }
        @{ Case = 'another server'; Says = 'OLD-N2'; Reads = 1; Line = 'your word that it carries nothing\. Its iDRAC calls the system OLD-N2\.' }
        @{ Case = 'no name of a computer'; Says = 'x; y'; Reads = 0; Line = 'your word that it carries nothing\. A picture' }
    ) {
        $row = Invoke-SelfShut -Says $Says
        $row.Result | Should -Be 'OK'
        $said = Get-SelfSaid
        $said | Should -Match 'Nobody could read what runs on it\.'
        $said | Should -Match $Line
        @($global:HVServerReads | Where-Object { $_ -like 'facts *' }).Count | Should -Be $Reads
        "$((Read-ChapterTwoParameters).install.readBefore.'1')" | Should -Be ''
    }
}
