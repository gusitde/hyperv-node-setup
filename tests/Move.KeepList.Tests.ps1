# Step 5, the choice "Remove the old files that earlier moves kept": its list (S-KEPTLIST-1 to S-KEPTLIST-3), as two runs
# from one end to the other showed it on 23 December 2026. It said nothing for a minute and a half, gave a size for files
# that it had not looked at, and called a node of another cluster one that it could not use. The files are real files in the
# temp folder of the test (Helpers/Extra.MoveKeep.ps1). Fictional names only. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The list of the old files that earlier moves kept' {
    BeforeEach { Initialize-HVKeep }

    # Given two moves that kept old files on AZL-N1; When the list is made; Then a line says first what is read and for how
    # many moves, the disks of the VMs of the cluster are read once for the whole list, and each move has its lines; and When
    # the files of the first VM are then removed; Then the disks are read once more, right before that removal; So that the
    # list never looks as if it had stopped, and no file is deleted by an old read; As measured by the order of the lines and
    # the number of times that the disks were read before and after the yes.
    It 'S-KEPTLIST-1: the list says what it reads, reads the disks in use once, and a removal reads them again' {
        $null = Add-HVKeepDisks
        $two = 'C:\ClusterStorage\Volume1\APP-VM-02\Virtual Hard Disks\APP-VM-02.vhdx'
        $null = Add-HVKeepFile -Path $two -Fqdn $global:HVKeepNode
        $second = New-HVKeepEntry -Kept @($two) -More @{ vm = 'APP-VM-02'; id = '7a2d3c4b-5e6f-4a71-9b8c-0d1e2f3a4b5c' }
        $run = New-HVKeepRun -Entries @((New-HVKeepEntry), $second)
        $global:HVKeepReads = 0
        Mock Get-MoveKeptUsed { $global:HVKeepReads++; @() }
        $null = @(Read-MoveKeptRows -Run $run)
        $global:HVKeepReads | Should -Be 1
        $said = @(Get-HVLineMatch '^INFO (Reading, for each of 2 move\(s\): its old files, where its VM is now|APP-VM-0[12], moved on )')
        $said.Count | Should -Be 3
        $said[0] | Should -Match '^INFO Reading, for each of 2 move'
        $global:HVKeepReads = 0
        Set-HVAnswers @('yes', 'no')
        Invoke-MoveKept -Run $run | Should -Be 2
        $global:HVKeepReads | Should -Be 2
        @(Get-HVKeepState) | Should -Be @('gone', 'gone')
        Test-HVKeepFile -Path $two -Fqdn $global:HVKeepNode | Should -BeTrue
    }

    # Given a move whose old files are on a node that this run does not use, and one whose files cannot be looked at; When
    # the list is made; Then their lines say "not looked at now" and give no size, and a move whose files were looked at has
    # its size; So that "0 KB there now" is never read as "nothing is left"; As measured by the lines.
    It 'S-KEPTLIST-2: files that were not looked at have no size in the list' {
        $null = Add-HVKeepDisks
        $away = New-HVKeepEntry -More @{ from = 'AZL-N9'; vm = 'APP-VM-09' }
        $null = @(Read-MoveKeptRows -Run (New-HVKeepRun -Entries @($away, (New-HVKeepEntry))))
        @(Get-HVLineMatch '^INFO APP-VM-09, moved on .*: 2 old file\(s\) kept on AZL-N9, not looked at now\.$').Count | Should -Be 1
        @(Get-HVLineMatch '^INFO APP-VM-01, moved on .*: 2 old file\(s\) kept on AZL-N1, 4 KB there now\.$').Count | Should -Be 1
        Clear-HVRun
        $global:HVKeepDown = @($global:HVKeepNode)
        $null = @(Read-MoveKeptRows -Run (New-HVKeepRun -Entries @(New-HVKeepEntry)))
        @(Get-HVLineMatch '^INFO APP-VM-01, moved on .*: 2 old file\(s\) kept on AZL-N1, not looked at now\.$').Count | Should -Be 1
        @(Get-HVLineMatch '0 KB').Count | Should -Be 0
    }

    # Given this run works with AZL-CLUSTER (AZL-N1, AZL-N2), and a move kept old files on OLD-N1, a node of another
    # cluster; When the list is made; Then the WARN line says that OLD-N1 is a node of another cluster than AZL-CLUSTER, that
    # step 5 with that cluster removes them while the VM is still on this server, and that a person removes them once it has moved on;
    # and for AZL-N9, a node of AZL-CLUSTER that step 5 does not use now, the line stays as it was; So that nobody looks for a fault
    # on a node that is well, or runs in a circle; As measured by the two WARN lines and the files (untouched).
    It 'S-KEPTLIST-3: old files on a node of another cluster are said so, not as a node that cannot be used' {
        $before = @(Add-HVKeepDisks)
        $entries = @((New-HVKeepEntry -More @{ from = 'OLD-N1'; vm = 'APP-VM-01' }), (New-HVKeepEntry -More @{ from = 'AZL-N9'; vm = 'APP-VM-09' }))
        $run = New-HVKeepRun -Entries $entries
        $run.Cluster = 'AZL-CLUSTER'
        $run.Link = @{ Nodes = @(@{ Name = 'AZL-N1' }, @{ Name = 'AZL-N2' }, @{ Name = 'AZL-N9' }) }
        Invoke-MoveKept -Run $run | Should -Be 1
        @(Get-HVLineMatch ('^WARN The old files of APP-VM-01 are not offered: its old files are on OLD-N1, a node of another cluster than AZL-CLUSTER, ' +
                'which this run works with: to remove them, choose step 5 again with the cluster of OLD-N1 while APP-VM-01 is still on this server\. ' +
                'Once it has moved on, they are removed there by hand\. Nothing of them is removed\.$')).Count |
            Should -Be 1
        @(Get-HVLineMatch '^WARN The old files of APP-VM-09 are not offered: its old files are on AZL-N9, and step 5 cannot use that node now\.').Count |
            Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
        @(Get-HVKeepState) | Should -Be $before
    }
}
