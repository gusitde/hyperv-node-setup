# Step 5 (Move VMs) in a run for the new cluster, and what an earlier run left open with the old one (S-WHICH-5 to 9): what belongs to
# the other cluster is named and never judged from here, and where a VM is now decides. In these tests AZL-OLD of the stand-in world,
# which answers, plays the new cluster; HCI-01 is a server of the other one. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:Get-WhichSaid { return ((@($global:HVLines) -join ' ') -replace '\s+', ' ') }
    function script:Get-WhichSeen { return ((@($global:HVConsole) -join ' ') -replace '\s+', ' ') }
    # A VM of this server that came from HCI-01; $Result: the last word of the record about that move.
    function script:Set-WhichCame {
        param([string]$Result = 'moved', [string[]]$Kept = @())
        $vm = Add-HVOutVm -Name 'APP-CAME01' -State 'Off' -UsedGB 10
        $role = New-HVMoveGroupEntry -Name 'APP-CAME01' -Priority 3000
        $entry = New-HVMoveEntry -Vm $vm -Way 'to this server' -Result $Result -From 'HCI-01' -To "$env:COMPUTERNAME" -Group $role
        if ($Kept.Count -gt 0) { $entry['kept'] = $Kept }
        $null = Set-HVMoveProof -Care 'proven' -Moves @($entry)
    }
    # The parameters of chapter 2 as the catch-up leaves them: AZL-OLD is noted as formed.
    function script:Set-WhichFormed {
        $file = [ordered]@{ _note = 'a test'; _computer = "$env:COMPUTERNAME"; formed = [ordered]@{ cluster = 'AZL-OLD'; at = '2026-12-23 10:00 UTC' } }
        [System.IO.File]::WriteAllText((Get-OutputPath -Name 'HyperV-Node.newcluster.json'), (ConvertTo-Json -InputObject $file -Depth 4))
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'A run of step 5 for the new cluster, and what an earlier run left open with the other one' {
    BeforeEach { Initialize-HVOut -NoVms }

    # Given a VM that arrived on this server from a server of the other cluster while the window closed, so that its entry is open; When
    # step 5 runs for the new cluster and "from this server to the cluster" is chosen; Then the VM is judged by where it is: its entry is
    # settled, a line says that the other server was not asked, and the VM is marked and moved; So that no VM stays behind on this server
    # because its old cluster is gone; As measured by the record, the line and the exit code.
    It 'S-WHICH-5: a VM that is on this server moves on, although its last move with another cluster was cut off' {
        Set-WhichCame -Result 'role removed'
        Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y', 'y', 'y') | Should -Be 0
        Get-WhichSeen | Should -Not -Match 'an earlier run left it half done'
        @((Read-MoveRecord).Moves | ForEach-Object { "$($_.way): $($_.result)" }) | Should -Be @('to this server: moved', 'to the cluster: role made')
        Get-WhichSaid | Should -Match ('WARN APP-CAME01 arrived on this server after the run that moved it ended\. HCI-01, the server of that move, ' +
            'is no node of AZL-OLD and was not asked: APP-CAME01 must not be registered there as well\.')
    }

    # Given parameters of chapter 2 that are cut off, so that nobody can tell whether a new cluster is noted; When step 5 starts; Then a
    # line says so, with the cluster that this run works with and how another one is named; So that no VM goes to the old cluster by a
    # file that is broken; As measured by the line, and by its silence when the file is whole.
    It 'S-WHICH-6: a run says it when the note of the new cluster cannot be read, and which cluster it works with' {
        $null = Set-HVMoveProof -Care 'proven'
        [System.IO.File]::WriteAllText((Get-OutputPath -Name 'HyperV-Node.newcluster.json'), '{ "_computer": "HV-NODE-01", "formed": { "cluster": "AZL-NE')
        $null = Invoke-HVOutRun -Pick '4'
        Get-WhichSaid | Should -Match ('WARN Whether a new cluster is noted is not known: \S+HyperV-Node\.newcluster\.json cannot be read\. This run ' +
            'works with \S+, the cluster of the settings\. For another one: \.\\Setup-HyperVNode\.ps1 -ClusterName <its name>')
        Set-WhichFormed
        $global:HVLines.Clear()
        $null = Invoke-HVOutRun -Pick '4'
        Get-WhichSaid | Should -Not -Match 'Whether a new cluster is noted'
    }

    # Given a proof of an earlier version whose test VM went to a server of the other cluster; When "Prove the path" runs for the new
    # cluster; Then no line says that every node was asked: that server is named, with what to do with the VM there; So that a VM that
    # stands on the other cluster is not called lost; As measured by the lines.
    It 'S-WHICH-8: the test VM of a proof with another cluster is not called lost after asking the nodes of this one' {
        $trip = [ordered]@{ at = '2026-12-01 10:00'; vm = 'VM01'; id = '99999999-9999-4999-8999-999999999999'; way = 'test to the cluster'
            from = "$env:COMPUTERNAME"; to = 'HCI-01'; folder = ''; fromFolder = ''; state = 'Running'; startAction = ''; live = ''; group = $null
            cards = @(); result = 'moved'; note = ''; seconds = 1; net = ''; care = ''; careWhy = ''; clustered = $null }
        $null = Set-HVMoveProof -NoProof -Moves @($trip)
        $null = Invoke-HVOutRun -Pick '1' -Answers @('n', 'n', 'n') -Keys @('Enter')
        Get-WhichSaid | Should -Not -Match 'every node was asked'
        Get-WhichSaid | Should -Match 'was with HCI-01, which is no node of AZL-OLD and was not asked\. A new proof is made with AZL-OLD\.'
    }

    # Given old files that a move by copy kept on a server of the other cluster; When a run for the new cluster lists them; Then the line
    # says that step 5 with that server's cluster removes them while the VM is still here, and nothing of step 2; So that the advice can be
    # followed; As measured by the line.
    It 'S-WHICH-9: old files on a server of another cluster wait for step 5 with that cluster' {
        Set-WhichCame -Kept 'C:\ClusterStorage\UserStorage_1\APP-CAME01\APP-CAME01.vhdx'
        $null = Invoke-HVOutRun -Pick '4'
        Get-WhichSaid | Should -Match ('its old files are on HCI-01, a node of another cluster than AZL-OLD, which this run works with: ' +
            'to remove them, choose step 5 again with the cluster of HCI-01 while APP-CAME01 is still on this server\. Once it has moved on, ' +
            'they are removed there by hand\.')
    }

    # Given a new cluster whose servers lack the delegation, and settings that name another cluster; When step 5 is told the new one and
    # no server of it can be used; Then a line says that step 2 works with the cluster of the settings, and how the wizard is started for
    # the new one; without the new cluster in between it says nothing of it; So that step 2 is not run for the old cluster again; As
    # measured by the lines.
    It 'S-WHICH-10: when step 2 is missing for the new cluster, a line says how step 2 is started for it' {
        Set-WhichFormed
        $global:HVWorld.AD['HV-NODE-01'].Targets = @()
        $cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-FIRST'; MigrationNetwork = '10.10.50.0/24'; DriveLetter = 'V' }
        $cfg | Add-Member -NotePropertyName FromSaved -NotePropertyValue @('ClusterName') -Force
        Set-HVAnswers @('1')
        Get-HVExit (Invoke-PhaseMove -Cfg $cfg) | Should -Be 1
        Get-WhichSaid | Should -Match ('INFO Step 2 works with AZL-FIRST, the cluster of the settings\. For AZL-OLD, start the wizard with ' +
            '\.\\Setup-HyperVNode\.ps1 -ClusterName AZL-OLD and choose step 2 there\.')
        $global:HVLines.Clear()
        Get-HVExit (Invoke-PhaseMove -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD'; DriveLetter = 'V' })) | Should -Be 1
        Get-WhichSaid | Should -Match 'No node of AZL-OLD can be used by step 5'
        Get-WhichSaid | Should -Not -Match 'Step 2 works with'
    }
}

Describe 'A copy with a server of another cluster that was broken off' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Clear-HVRun
        $script:RecordPath = Join-Path $TestDrive 'HyperV-Node.moves.json'
        if (Test-Path -LiteralPath $script:RecordPath) { Remove-Item -LiteralPath $script:RecordPath -Force }
        Mock Get-MoveRecordPath { $script:RecordPath }
        Mock Get-MoveVM { throw 'nobody may ask a server for this copy' }
        Mock Get-ClusterVMGroup { throw 'nobody may ask a cluster for this copy' }
        # An open mark in the record, as Move/CopyMark.ps1 writes it before a VM is shut down for its copy; and the run for AZL-NEW.
        function script:Set-WhichMark {
            param([string]$Way, [string]$Folder)
            $mark = [ordered]@{ at = '2026-12-10 12:00'; vm = 'APP-COPY02'; id = '7a6b5c4d-3e2f-4a1b-9c8d-7e6f5a4b3c2d'; way = $Way
                node = 'azl-n1.corp.example'; nodeLabel = 'AZL-N1'; folder = $Folder; files = @('Virtual Hard Disks\APP-COPY02.vhdx'); state = 'Off'
                startAction = 'StartIfRunning'; ended = ''; result = '' }
            $record = Read-MoveRecord; $record.Copies = @($mark); Write-MoveRecordFile -Record $record
        }
        function script:New-WhichRun {
            param([string]$Node = 'AZN-01')
            $one = @{ Name = $Node; Fqdn = "$($Node.ToLower()).corp.example" }
            return @{ Record = (Read-MoveRecord); Nodes = @($one); Others = @(); Link = @{ Nodes = @($one) }; Cluster = 'AZL-NEW'
                ClusterAddress = 'azl-new.corp.example'; Left = @(); Repaired = 0 }
        }
    }

    # Given a copy to a server of the other cluster, or from one, that was broken off; When step 5 runs for the new cluster; Then the copy is
    # named with that server and with how it is repaired, no server and no cluster is asked for it, nothing is offered, and its mark stays
    # open, also after a cluster role was put back; a copy with a server of this cluster is looked at as before; So that no file of a
    # cluster that nobody asked is removed, and no VM there is said to be without its role; As measured by the lines, the prompts, the
    # record and the calls.
    It 'S-WHICH-7: a broken copy with a server of another cluster is named, and nothing is asked or offered for it' {
        foreach ($case in @('to the cluster', 'C:\ClusterStorage\Volume1\APP-COPY02', 'AZL-N1'), @('to this server', 'D:\Hyper-V\APP-COPY02', 'this server')) {
            Set-WhichMark -Way $case[0] -Folder $case[1]
            $global:HVLines.Clear()
            $run = New-WhichRun
            Invoke-MoveBroken -Run $run
            Request-MoveBrokenStartAfterRole -Run $run -Id '7a6b5c4d-3e2f-4a1b-9c8d-7e6f5a4b3c2d'
            Get-WhichSaid | Should -Be ("WARN The move by copy of APP-COPY02 to $($case[2]), begun 2026-12-10 12:00, was broken off. AZL-N1 is no node of " +
                'AZL-NEW, and this run does not ask it: nothing is offered for that copy here. Choose step 5 again and take the cluster of AZL-N1.')
            @($global:HVPrompts).Count | Should -Be 0
            @(Get-MoveCopyOpen -Record (Read-MoveRecord)).Count | Should -Be 1
        }
        Should -Invoke Get-MoveVM -Times 0 -Exactly
        $global:HVLines.Clear()
        Invoke-MoveBroken -Run (New-WhichRun -Node 'AZL-N1')
        Get-WhichSaid | Should -Match 'was broken off: the VMs of AZL-N1 could not be read \(nobody may ask a server for this copy\)'
    }
}
