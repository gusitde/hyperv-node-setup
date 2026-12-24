# A move by copy that is broken off (Move/CopyMark.ps1, Move/CopyRun.ps1, Phases/MoveBroken.ps1, Phases/MoveBrokenFix.ps1,
# Start/PhaseState.ps1): its mark is in the record before the VM is shut down and is closed at its end; a copy that is broken off
# says where the VM and the files are, and the next start names it from what the servers show and offers the two repairs. The
# record and the files of the copy are real files in the test drive; a "node" is a folder there. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = '7a6b5c4d-3e2f-4a1b-9c8d-7e6f5a4b3c2d'
    $script:Folder = 'C:\ClusterStorage\Volume1\APP-COPY02'
    $script:List = @(@{ Kind = 'configuration'; Leaf = '7A6B.vmcx' }, @{ Kind = 'disk'; Leaf = 'APP-COPY02.vhdx' })
    function script:New-CopyPlan {
        $row = [pscustomobject]@{ name = 'APP-COPY02'; id = $script:Id; startAction = 'StartIfRunning'; files = @(); cards = @() }
        $plan = New-MovePlan -Row $row -Vm ([pscustomobject]@{ State = 'Running' }) -From '' -FromLabel '' -To 'azl-n1.corp.example' `
            -ToLabel 'AZL-N1' -Folder $script:Folder
        $plan.Method = 'copy'; $plan.Record = Read-MoveRecord
        return $plan
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'A move by copy that is broken off' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Clear-HVRun
        $script:RecordPath = Join-Path $TestDrive 'HyperV-Node.moves.json'
        if (Test-Path -LiteralPath $script:RecordPath) { Remove-Item -LiteralPath $script:RecordPath -Force }
        Mock Get-MoveRecordPath { $script:RecordPath }
        Mock Get-MoveCopyReady { $script:List }
        Mock Stop-MoveCopyVM { $global:HVMarksAtStop = @((Read-MoveRecord).Copies).Count; @{ Vm = $null; Ran = $true; Beat = '' } }
        foreach ($name in 'Get-MoveCopyStale', 'Import-MoveCopy', 'Complete-MoveCopy') { Mock $name { } }
        Mock ConvertTo-MoveCopyPath { if ($Fqdn) { Join-Path $TestDrive ('node\' + $Path.Substring(3)) } else { $Path } }
        # The files of the copy are real files in the test drive: the file commands reach them (the world mocks every drive path).
        $script:Drive = "$TestDrive"
        $inDrive = { "$LiteralPath" -like "$($script:Drive)*" }
        Mock Test-Path { $a = @{ LiteralPath = $LiteralPath }; if ($PathType) { $a.PathType = $PathType }; & $global:RealTestPath @a } -ParameterFilter $inDrive
        Mock Remove-Item { & $global:RealRemoveItem -LiteralPath $LiteralPath -Force } -ParameterFilter $inDrive
        function script:New-CopyFile { param([string]$Path) $null = [System.IO.Directory]::CreateDirectory((Split-Path -Path $Path -Parent))
            [System.IO.File]::WriteAllBytes($Path, [byte[]](@(7) * 4096)) }
    }

    # S-BROKEN-1 The copy is on record before the VM is shut down, and a copy that is broken off says where everything is.
    #   Given   a VM that runs on this server and moves by copy to a node,
    #   When    the move runs to its end; and when a second move is broken off during the copy (no catch runs, only the finally),
    #   Then    its mark is in the record file before the shut-down, with the VM, its id, the way, the node, the folder, the files the
    #           copy writes there, its state and its start action; the mark is closed with "moved" at the end; the broken copy
    #           leaves its mark open and ends with exactly two WARN lines: where the VM is and in what state, where the files lie,
    #           and that the next start offers both repairs; then one INFO line on the lines of the stop in the log,
    #   So that a copy broken off by a closed window or Ctrl+C is never forgotten, and the person knows at once what is where,
    #   As measured by the record file read at the shut-down and after the move, and the last three lines written.
    It 'S-BROKEN-1: the mark is written before the shut-down, closed at the end, and a broken copy ends with its two WARN lines' {
        Mock Copy-MoveFiles { }
        $null = Invoke-VMCopyMove -Plan (New-CopyPlan) -Cfg @{}
        $global:HVMarksAtStop | Should -Be 1
        $mark = @((Read-MoveRecord).Copies)[0]
        $mark.vm | Should -Be 'APP-COPY02'
        $mark.id | Should -Be $script:Id
        $mark.way | Should -Be 'to the cluster'
        $mark.node | Should -Be 'azl-n1.corp.example'
        $mark.folder | Should -Be $script:Folder
        @($mark.files) | Should -Be @('Virtual Machines\7A6B.vmcx', 'Virtual Hard Disks\APP-COPY02.vhdx')
        "$($mark.state)|$($mark.startAction)|$($mark.result)" | Should -Be 'Running|StartIfRunning|moved'
        $mark.ended | Should -Not -BeNullOrEmpty

        Mock Copy-MoveFiles { break cut }
        :cut foreach ($once in 1) { $null = Invoke-VMCopyMove -Plan (New-CopyPlan) -Cfg @{} }
        @(Get-MoveCopyOpen -Record (Read-MoveRecord)).Count | Should -Be 1
        $last = @($global:HVLines)[-3..-1]
        $last[0] | Should -Be ('WARN The copy was broken off. APP-COPY02 is on this server, whole and off: it was shut down for its copy ' +
            '(it was Running before).')
        $last[1] | Should -Be ("WARN The files of the broken copy lie in $($script:Folder) on AZL-N1: no file was copied whole. The next start of the " +
            'wizard names this copy and offers to start APP-COPY02 again on this server, and to remove these files.')
        $last[2] | Should -BeLike "INFO The lines 'TerminatingError(): *' in the log of the console belong to this stop and are not errors: *"
        Get-PhaseLiveMoves | Should -Match '^broken off: the move by copy of APP-COPY02 \(began .+\) did not end$'
    }

    # S-BROKEN-2 The next start names the broken copy from what the servers show now and offers the two repairs, each on its own.
    #   Given   an open mark of a copy of a VM that ran, the VM off on this server and not on the node, and the two files of the copy
    #           in its folder on the node,
    #   When    the page of step 5 reads it and the person says y to the start and types yes to the removal; then the same with a VM
    #           of the node that has a disk in that folder; then with no node to ask; then with a node whose VMs cannot be read,
    #   Then    one WARN line says what is where, with the size of each file; an INFO line says before the read of the VMs of every
    #           node what is read and why; the VM is started and read back; only the two files
    #           and the then empty folders are removed, and the mark is closed; a folder in use, or one that no node was asked
    #           about, is not offered; a read that fails offers nothing,
    #   So that a broken copy is repaired by the wizard, and never at the cost of a file that a VM uses,
    #   As measured by the lines, the questions, Start-VM, the files and folders in the test drive, and the record file.
    It 'S-BROKEN-2: the next start reads the broken copy now and offers the start and the removal, each on its own' {
        Mock Copy-MoveFiles { break cut }
        :cut foreach ($once in 1) { $null = Invoke-VMCopyMove -Plan (New-CopyPlan) -Cfg @{} }
        $base = Join-Path $TestDrive 'node\ClusterStorage\Volume1\APP-COPY02'
        $made = foreach ($f in 'Virtual Machines\7A6B.vmcx', 'Virtual Hard Disks\APP-COPY02.vhdx') { Join-Path $base $f }
        foreach ($f in $made) { New-CopyFile -Path $f }
        $global:HVCopyState = 'Off'
        Mock Get-MoveVM { if ($Fqdn) { $null } else { [pscustomobject]@{ Name = 'APP-COPY02'; State = $global:HVCopyState } } }
        Mock Start-VM { $global:HVCopyState = 'Running' }
        Mock Get-VM { @() }
        $run = @{ Record = Read-MoveRecord; Nodes = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }); Others = @() }
        Set-HVAnswers @('y', 'yes')
        Invoke-MoveBroken -Run $run
        $read = '^WARN The move by copy of APP-COPY02 to AZL-N1, begun .+, was broken off\. Read now: it is registered on this server, Off \(it was ' +
            'Running before the move\); no VM of its id is on AZL-N1; files of the copy in .+ \(a size does not say that a file is whole\): ' +
            '.+7A6B\.vmcx \(4 KB\), .+APP-COPY02\.vhdx \(4 KB\)\.$'
        @(Get-HVLineMatch $read).Count | Should -Be 1
        $info = '^INFO Reading every VM of every node of the cluster \(AZL-N1\) now, with its disks: the files of the broken copy of APP-COPY02 ' +
            'are offered for removal only when no VM has its configuration or a disk in .+APP-COPY02\.$'
        @(Get-HVLineMatch $info).Count | Should -Be 1
        @(Get-HVConsoleMatch 'Start APP-COPY02 again on this server\?').Count | Should -Be 1
        @(Get-HVConsoleMatch 'Remove the files of the broken copy of APP-COPY02 on AZL-N1\?').Count | Should -Be 1
        Should -Invoke Start-VM -Times 1 -Exactly
        Test-Path -LiteralPath (Join-Path $TestDrive 'node\ClusterStorage\Volume1\APP-COPY02') | Should -BeFalse
        @(Get-MoveCopyOpen -Record (Read-MoveRecord)).Count | Should -Be 0

        :cut foreach ($once in 1) { $null = Invoke-VMCopyMove -Plan (New-CopyPlan) -Cfg @{} }
        foreach ($f in $made) { New-CopyFile -Path $f }
        $global:HVCopyState = 'Off'
        Mock Get-VM { @([pscustomobject]@{ Name = 'APP-OTHER01'; ConfigurationLocation = 'C:\ClusterStorage\Volume1\APP-OTHER01'; Path = '' }) }
        Mock Get-MoveDiskFiles { @(@{ Path = "$($script:Folder)\Virtual Hard Disks\APP-COPY02.vhdx"; Parents = @() }) }
        Clear-HVRun
        Set-HVAnswers @('n')
        Invoke-MoveBroken -Run @{ Record = Read-MoveRecord; Nodes = $run.Nodes; Others = @() }
        @(Get-HVLineMatch '^WARN The files of the broken copy of APP-COPY02 are not offered for removal: the VM APP-OTHER01 has its').Count | Should -Be 1
        @(Get-HVConsoleMatch 'Remove the files of the broken copy').Count | Should -Be 0
        foreach ($f in $made) { Test-Path -LiteralPath $f | Should -BeTrue }
        Clear-HVRun
        Set-HVAnswers @('n')
        Invoke-MoveBroken -Run @{ Record = Read-MoveRecord; Nodes = @(); Others = @() }
        @(Get-HVLineMatch 'not offered for removal: no node of the cluster can be asked whether one of its VMs uses').Count | Should -Be 1

        Mock Get-MoveVM { throw 'The node does not answer' } -ParameterFilter { $Fqdn }
        Clear-HVRun
        Invoke-MoveBroken -Run @{ Record = Read-MoveRecord; Nodes = $run.Nodes; Others = @() }
        @(Get-HVLineMatch 'could not be read \(The node does not answer\)\. Nothing is offered for it until it can be read\.$').Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
    }
    # S-BROKEN-3 A broken copy of flow I: the VM is on its node without its cluster role, and the role comes back before the start.
    #   Given   an open mark of a copy from the node AZL-N1 to this server of a VM that ran, the VM off on AZL-N1 and not on this
    #           server, and the cluster showing no role for it (flow I took it off at I.2, before the copy),
    #   When    the first page and the page of step 5 read it; then once its role is back and y is answered; then with a role
    #           that cannot be read,
    #   Then    the line says that it is WITHOUT its cluster role and that 'Finish what was left' (task R.1) puts it back, and no
    #           start is asked, an INFO line names that repair (offered on the same page) first; with the role back the line names it, the start is asked,
    #           the cluster starts the VM (Start-ClusterGroup) and it is read back, and the mark is closed; a role that cannot be
    #           read is said so ("its cluster role could not be read"), and no start is asked,
    #   So that a VM is never started on its node without the cluster's care, and the person meets the two repairs in the order
    #           that works,
    #   As measured by the lines, the questions, the cluster commands and their names, and the record file.
    It 'S-BROKEN-3: a broken copy of flow I names the missing role, offers its repair first, and the start only once the role is back' {
        $id = '3c2b1a09-8f7e-4d6c-5b4a-392817161514'
        $mark = [ordered]@{ at = '2026-12-10 12:00'; vm = 'APP-IN01'; id = $id; way = 'to this server'; node = 'azl-n1.corp.example'
            nodeLabel = 'AZL-N1'; folder = 'D:\Hyper-V\APP-IN01'; files = @(); state = 'Running'; startAction = 'StartIfRunning'; ended = ''; result = '' }
        $record = Read-MoveRecord; $record.Copies = @($mark); Write-MoveRecordFile -Record $record
        $global:HVInVm = [pscustomobject]@{ Name = 'APP-IN01'; State = 'Off'; IsClustered = $false }
        Mock Get-MoveVM { if ($Fqdn) { $global:HVInVm } else { $null } }
        Mock Get-ClusterVMGroup { $null }
        $run = @{ Nodes = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }); Others = @(); ClusterAddress = 'azl-clu.corp.example'
            Left = @(@{ Entry = @{ id = $id; vm = 'APP-IN01' }; Offer = $true; Lock = $true }) }
        Write-MoveBrokenLines
        Should -Invoke Get-ClusterVMGroup -ParameterFilter { $Cluster -eq 'azl-n1.corp.example' } -Times 1 -Exactly
        Clear-HVRun
        Invoke-MoveBroken -Run ($run + @{ Record = Read-MoveRecord })
        $line = "^WARN The move by copy of APP-IN01 to this server, begun 2026-12-10 12:00, was broken off\. Read now: it is registered on AZL-N1, " +
            "Off \(it was Running before the move\), WITHOUT its cluster role \(the move took it off before the copy\): 'Finish what was left' on the " +
            'page of step 5 puts the role back \(task R\.1\); no VM of its id is on this server; no file of the copy is left in D:\\Hyper-V\\APP-IN01\.$'
        @(Get-HVLineMatch $line).Count | Should -Be 1
        $first = "^INFO The cluster role of APP-IN01 comes back first: choose 'Finish what was left: put APP-IN01 back under the cluster's " +
            "care' \(task R\.1\)\. Right after it, the same pass asks to start APP-IN01 again on AZL-N1\.$"
        @(Get-HVLineMatch $first).Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
        @(Get-MoveCopyOpen -Record (Read-MoveRecord)).Count | Should -Be 1

        Mock Get-ClusterVMGroup { @{ Name = 'APP-IN01'; State = 'Offline' } }
        Mock Start-ClusterGroup { $global:HVInVm = [pscustomobject]@{ Name = 'APP-IN01'; State = 'Running'; IsClustered = $true } }
        Clear-HVRun
        Set-HVAnswers @('y')
        Invoke-MoveBroken -Run ($run + @{ Record = Read-MoveRecord })
        @(Get-HVLineMatch "Off \(it was Running before the move\), with its cluster role 'APP-IN01'; no VM of its id").Count | Should -Be 1
        @(Get-HVConsoleMatch 'Start APP-IN01 again on AZL-N1\?').Count | Should -Be 1
        Should -Invoke Start-ClusterGroup -ParameterFilter { $Cluster -eq 'azl-clu.corp.example' -and $Name -eq 'APP-IN01' } -Times 1 -Exactly
        @(Get-HVLineMatch '^OK checked: APP-IN01 runs again on AZL-N1\.$').Count | Should -Be 1
        @(Get-MoveCopyOpen -Record (Read-MoveRecord)).Count | Should -Be 0

        $record = Read-MoveRecord; $record.Copies = @($mark); Write-MoveRecordFile -Record $record
        $global:HVInVm = [pscustomobject]@{ Name = 'APP-IN01'; State = 'Off'; IsClustered = $true }
        Mock Get-ClusterVMGroup { throw 'The cluster service is not running.' }
        Clear-HVRun
        Invoke-MoveBroken -Run ($run + @{ Record = Read-MoveRecord })
        @(Get-HVLineMatch 'Off \(it was Running before the move\), and its cluster role could not be read \(The cluster service is not running\);').Count |
            Should -Be 1
        @(Get-HVLineMatch '^INFO APP-IN01 is not offered a start on AZL-N1 while its cluster role cannot be read').Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
    }

    # S-BROKEN-4 The record keeps every open mark and the last 400 closed ones.
    #   Given   a record with 2 open marks among 405 closed ones, the oldest closed first,
    #   When    a new mark is saved before a copy,
    #   Then    the record file holds the 2 open marks, the last 400 closed ones and the new mark, in their order: the 5 oldest
    #           closed ones are gone, and an open mark older than all of them is kept,
    #   So that the record does not grow without end and never forgets a copy that was broken off,
    #   As measured by the marks in the record file.
    It 'S-BROKEN-4: the record keeps every open mark and the last 400 closed ones' {
        $marks = for ($i = 1; $i -le 407; $i++) {
            $ended = '2026-12-01 10:00'; if ($i -in 1, 200) { $ended = '' }
            [ordered]@{ at = '2026-12-01 09:00'; vm = "APP-K$i"; id = ('00000000-0000-4000-8000-{0:d12}' -f $i); way = 'to the cluster'
                node = 'azl-n1.corp.example'; nodeLabel = 'AZL-N1'; folder = 'C:\ClusterStorage\Volume1\K'; files = @(); state = 'Off'
                startAction = 'Nothing'; ended = $ended; result = '' }
        }
        $record = Read-MoveRecord; $record.Copies = @($marks); Write-MoveRecordFile -Record $record
        $record = Read-MoveRecord
        $new = [ordered]@{ at = '2026-12-02 09:00'; vm = 'APP-NEW'; id = '00000000-0000-4000-8000-999999999999'; way = 'to the cluster'
            node = 'azl-n1.corp.example'; nodeLabel = 'AZL-N1'; folder = 'C:\ClusterStorage\Volume1\N'; files = @(); state = 'Off'
            startAction = 'Nothing'; ended = ''; result = '' }
        Save-MoveCopyMark -Record $record -Mark $new
        $names = @((Read-MoveRecord).Copies | ForEach-Object { "$($_.vm)" })
        $names.Count | Should -Be 403
        $names[0] | Should -Be 'APP-K1'
        $names[1] | Should -Be 'APP-K7'
        $names[-1] | Should -Be 'APP-NEW'
        @($names | Where-Object { $_ -in 'APP-K2', 'APP-K3', 'APP-K4', 'APP-K5', 'APP-K6' }).Count | Should -Be 0
        @(Get-MoveCopyOpen -Record (Read-MoveRecord) | ForEach-Object { "$($_.vm)" }) | Should -Be @('APP-K1', 'APP-K200', 'APP-NEW')
    }

    # S-BROKEN-5 Once task R.1 gave the role back, the start of a broken copy's VM is offered in the same pass, and a page that only
    #           repaired says so on the first page.
    #   Given   an open mark of a copy from AZL-N1 to this server of a VM that ran, now off on AZL-N1 with its cluster role back, no
    #           file of the copy left; a task R.1 that ends OK for its entry; a page of step 5 that repaired one broken copy and
    #           then "Back to the first page",
    #   When    the start after the role is offered and y is answered; task R.1 runs as "Finish what was left"; step 5 ends; the
    #           first page reads the note,
    #   Then    the cluster starts the VM, it is read back, the mark is closed and counted as repaired; R.1 offers that start for
    #           the id of its entry; the note of the step holds 1 repaired copy, and the first page reads "stopped by you;
    #           repaired: 1 broken copy" for exit code 2: the repair is never dropped,
    #   So that a VM of flow I is running again after one pass of the page, and the first page says what was done,
    #   As measured by the cluster command, the OK line, the record file, the call of the start, the note and the text.
    It 'S-BROKEN-5: the start comes right after R.1, and a page that repaired says so on the first page' {
        $id = '4d3c2b1a-0f9e-4d8c-7b6a-5f4e3d2c1b0a'
        $mark = [ordered]@{ at = '2026-12-10 12:00'; vm = 'APP-IN05'; id = $id; way = 'to this server'; node = 'azl-n1.corp.example'
            nodeLabel = 'AZL-N1'; folder = 'D:\Hyper-V\APP-IN05'; files = @(); state = 'Running'; startAction = 'StartIfRunning'; ended = ''; result = '' }
        $record = Read-MoveRecord; $record.Copies = @($mark); Write-MoveRecordFile -Record $record
        $global:HVInVm = [pscustomobject]@{ Name = 'APP-IN05'; State = 'Off'; IsClustered = $true }
        Mock Get-MoveVM { if ($Fqdn) { $global:HVInVm } else { $null } }
        Mock Get-ClusterVMGroup { @{ Name = 'APP-IN05'; State = 'Offline' } }
        Mock Start-ClusterGroup { $global:HVInVm = [pscustomobject]@{ Name = 'APP-IN05'; State = 'Running'; IsClustered = $true } }
        $run = @{ Nodes = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }); Others = @(); ClusterAddress = 'azl-clu.corp.example'
            Record = Read-MoveRecord; Repaired = 0 }
        Set-HVAnswers @('y')
        Request-MoveBrokenStartAfterRole -Run $run -Id $id
        Should -Invoke Start-ClusterGroup -ParameterFilter { $Cluster -eq 'azl-clu.corp.example' -and $Name -eq 'APP-IN05' } -Times 1 -Exactly
        @(Get-HVLineMatch '^OK checked: APP-IN05 runs again on AZL-N1\.$').Count | Should -Be 1
        @(Get-MoveCopyOpen -Record (Read-MoveRecord)).Count | Should -Be 0
        $run.Repaired | Should -Be 1

        Mock Invoke-FlowSteps { @{ Exit = 0; Rows = @([pscustomobject]@{ Id = 'R.1'; Result = 'OK'; Detail = '' }) } }
        Mock Request-MoveBrokenStartAfterRole { }
        Mock Save-MoveRecord { $true }
        $entry = @{ id = $id; vm = 'APP-IN05'; way = 'to this server'; result = 'role removed'; group = @{ name = 'APP-IN05' } }
        Invoke-MoveFinish -Run $run -Entry $entry | Should -Be 0
        Should -Invoke Request-MoveBrokenStartAfterRole -Times 1 -Exactly -ParameterFilter { $Id -eq $id }

        foreach ($name in 'Test-MovePhaseGates', 'Open-MoveRecord', 'Invoke-ClusterToolsFlow') { Mock $name { $null } }
        Mock Read-MoveRunFacts { }
        Mock Write-MovePhasePage { $Run.Repaired = 1 }
        Mock Select-MovePhaseFlow { @{ Flow = ''; Entry = $null } }
        Mock Set-PhaseRepaired { $global:HVRepaired = $Count }
        $global:HVRepaired = 0
        Invoke-PhaseMove -Cfg (New-HVCfg) | Should -Be 2
        $global:HVRepaired | Should -Be 1
        Get-PhaseStateText -State @{ '5' = [pscustomobject]@{ code = 2; at = '2026-12-10 12:40 UTC+01:00'; repaired = 1 } } -Phase 5 |
            Should -BeExactly 'stopped by you; repaired: 1 broken copy (step ended 2026-12-10 12:40 UTC+01:00)'
    }
}
