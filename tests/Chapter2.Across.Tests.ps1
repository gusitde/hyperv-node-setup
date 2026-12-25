# Step 16 of chapter 2 for real: move VMs from Azure Local to Azure Local (S-ACROSS-1 to S-ACROSS-6). Task 16.2 scans
# both clusters, task 16.3 writes the report, task 16.4 moves the marked VMs, each through its tasks V.1 to V.5. The
# stand-ins: Helpers/Extra.Across.ps1 (two clusters; the move by copy of chapter 1 is one stand-in there, its own
# tests are the Move.Copy* files). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    function script:Invoke-AcrossRun { param([string[]]$Answers = @()) return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.3', '16.4' -Answers $Answers) }
    function script:Get-AcrossText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { "$($_.Id)" -eq $Id })[0] }
    function script:Get-AcrossWhere { param([string]$Name) return "$(@($global:HVAcross.Rows | Where-Object { $_.name -eq $Name })[0].computer)" }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: VMs move from one Azure Local system to another' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVAcross
        Install-HVAcrossMocks
    }

    # Given both clusters stand (AZL-OLD with APP-VM-01 running under its care, AZL-NEW with a workload volume) and
    # APP-VM-01 is marked; When the yes for that VM is given (the move, the shut-down, each of its tasks, and the typed
    # yes for its old disk files); Then the wizard takes it out of the care of AZL-OLD, moves it by the copy of chapter 1
    # straight from AZL-N1 to AZN-01 with every copy compared by its SHA-256, puts it under the care of AZL-NEW, reads it
    # back there alone, and then deletes the old disk file on AZL-N1; So that each VM is down once and copied once; As
    # measured by where the VM is, the order of the changes, the setting of the compare, and the entry of the record
    # with the time it was away and no kept file.
    It 'S-ACROSS-1: a marked VM goes straight to the other cluster by copy, once, and is read back there under its care' {
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        $text = Get-AcrossText
        $run.Exit | Should -Be 0 -Because $text
        Get-AcrossWhere 'APP-VM-01' | Should -BeExactly 'AZN-01'
        @($global:HVAcross.Calls) | Should -Be @("role-off AZL-OLD $($script:One)", 'ready APP-VM-01',
            'copy APP-VM-01 AZL-N1>AZN-01 direct=True verify=hash', 'role-on AZL-NEW APP-VM-01',
            'delete C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx')
        $global:HVAcross.Roles['AZL-OLD'].ContainsKey($script:One) | Should -BeFalse
        $global:HVAcross.Roles['AZL-NEW'][$script:One] | Should -BeExactly 'APP-VM-01'
        # the move engine gets every setting that its move by copy reads, at the default of the settings
        foreach ($key in 'GuestStopMinutes', 'PollSeconds', 'SettleSeconds') {
            $global:HVAcross.Cfg[$key] | Should -Be ([int](Get-SettingSpec -Key $key).Default) -Because $key
            $global:HVAcross.Cfg[$key] | Should -BeGreaterThan 0 -Because $key
        }
        "$($global:HVAcross.Cfg.CopyVerify)" | Should -BeExactly 'hash'
        $entry = @(Get-HVAcrossRecord)
        $entry.Count | Should -Be 1
        "$($entry[0].result)" | Should -BeExactly 'moved by copy (it was away for 01:35)'
        [int]$entry[0].seconds | Should -Be 95
        @($entry[0].kept).Count | Should -Be 0
        "$($entry[0].fromNode)>$($entry[0].toNode)" | Should -BeExactly 'AZL-N1>AZN-01'
        "$($entry[0].toFolder)" | Should -BeExactly 'C:\ClusterStorage\UserStorage_1\APP-VM-01'
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'OK'
        $text | Should -Match 'OK checked: APP-VM-01 is on AZN-01 of AZL-NEW alone, running, under the care of AZL-NEW'
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.cluster-move.html') | Should -BeTrue
    }

    # Given a cluster that takes the VMs whose node does not run Azure Local; When the step runs; Then line X-2 reads
    # MISSING with the Windows of that node, the report is written, and task 16.4 is left out with that line; So that
    # this step never moves a VM between two editions (step 5 does that, its own way); As measured by the lines, the
    # row of task 16.4 and the changes made (none).
    It 'S-ACROSS-2: a cluster that is no Azure Local system is said in its line, and no VM is moved' {
        $global:HVAcross.Sku['AZN-01'] = '8'
        $run = Invoke-AcrossRun -Answers 'y'
        $text = Get-AcrossText
        $text | Should -Match ('FAIL X-2 MISSING: AZL-NEW with 1 node\(s\): AZN-01 runs Microsoft Azure Stack HCI\. ' +
            'This step moves VMs between two Azure Local systems')
        (Get-AcrossRow $run '16.2').Result | Should -BeExactly 'GAPS'
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'SKIP'
        (Get-AcrossRow $run '16.4').Detail | Should -Match '^line X-2 of the scan reads MISSING'
        @($global:HVAcross.Calls).Count | Should -Be 0
        @(Get-HVAcrossRecord).Count | Should -Be 0
    }

    # Given a node of the cluster that the VMs leave that does not answer on TCP 445; When the scan runs; Then line
    # X-3 reads NOT CHECKED and names the node with its reason, and the VM of that node is in no list; So that no VM
    # is offered whose files this server cannot reach; As measured by the line and the lists.
    It 'S-ACROSS-3: a node whose files cannot be reached is named, and its VMs are not listed' {
        $global:HVAcross.Closed445 = @('AZL-N2')
        $global:HVAcross.Mark = @()
        $run = Invoke-AcrossRun -Answers 'y'
        $text = Get-AcrossText
        $text | Should -Match 'WARN X-3 NOT CHECKED: AZL-N2 of AZL-OLD: it does not answer on TCP 445 from this server'
        $text | Should -Match 'checked: read: AZL-OLD with 2 node\(s\) and 1 VM\(s\); AZL-NEW with 1 node\(s\); the place is AZN-01'
        (Get-AcrossRow $run '16.4').Detail | Should -BeExactly 'no VM was marked: nothing was moved'
        @($global:HVAcross.Calls).Count | Should -Be 0
    }

    # Given APP-VM-01 and APP-VM-02 marked, and a copy of APP-VM-01 that fails; When its role was removed and the
    # move fails; Then APP-VM-01 is still on AZL-N1, task R.1 is asked at once and puts it back under the care of
    # AZL-OLD after a yes, its entry says so, and APP-VM-02 is not started; So that no VM is left without the care of
    # its cluster in silence, and nothing goes on after a failure; As measured by the place, the roles, the changes in
    # their order, the entry and the exit.
    It 'S-ACROSS-4: a copy that fails leaves the VM where it was, its role is put back after a yes, and no further VM starts' {
        $global:HVAcross.Mark = @('APP-VM-01', 'APP-VM-02')
        $global:HVAcross.CopyFails = 'the copy of APP-VM-01.vhdx is not the file that was read (its SHA-256 differs)'
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y'
        $text = Get-AcrossText
        $run.Exit | Should -Be 3 -Because $text
        Get-AcrossWhere 'APP-VM-01' | Should -BeExactly 'AZL-N1'
        Get-AcrossWhere 'APP-VM-02' | Should -BeExactly 'AZL-N2'
        $global:HVAcross.Roles['AZL-OLD'][$script:One] | Should -BeExactly 'APP-VM-01'
        @($global:HVAcross.Calls)[0] | Should -BeExactly "role-off AZL-OLD $($script:One)"
        @($global:HVAcross.Calls)[-1] | Should -BeExactly 'role-on AZL-OLD APP-VM-01'
        @($global:HVAcross.Calls | Where-Object { $_ -like 'copy *' }).Count | Should -Be 1
        $entry = @(Get-HVAcrossRecord)
        $entry.Count | Should -Be 1
        "$($entry[0].result)" | Should -Match '^not moved: task V\.3 failed: the copy of APP-VM-01\.vhdx is not the file that was read'
        "$($entry[0].result)" | Should -Match '; it is back under the care of AZL-OLD$'
        $text | Should -Match 'INFO APP-VM-02 \(now on AZL-N2\): not started: a VM before it in this run failed'
    }

    # Given the folder of APP-VM-01 on the volume of AZL-NEW is there already and holds a file; When its check runs;
    # Then the check names the folder and the file and stops, no later task of the VM runs, and nothing is changed: no
    # role is removed, nothing is copied, and the record has no entry; So that a VM is never copied over what is there;
    # As measured by the line, the changes (none) and the record.
    It 'S-ACROSS-5: a reason found by the check of a VM stops its move before anything is changed' {
        $global:HVAcross.FolderState = 'files'
        $global:HVAcross.FolderFiles = @('APP-VM-01.vhdx')
        $run = Invoke-AcrossRun -Answers 'y', 'y'
        $text = Get-AcrossText
        $text | Should -Match 'WARN Stops the move: the folder for it on AZN-01 is there already and holds files: APP-VM-01\.vhdx'
        $text | Should -Match 'STOP checked: APP-VM-01 is not moved: 1 reason\(s\) stop it, each named above'
        @($global:HVAcross.Calls).Count | Should -Be 0
        @(Get-HVAcrossRecord).Count | Should -Be 0
        Get-AcrossWhere 'APP-VM-01' | Should -BeExactly 'AZL-N1'
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'GAPS'
    }

    # Given both VMs marked, one running and one off, and a no to the shut-down of running VMs; When the run goes on;
    # Then the running VM is left where it is with its role, and the VM that is off moves and gets a role of AZL-NEW
    # after its yes; So that a no to the shut-down costs no VM its uptime; As measured by the places, the roles and
    # the changes.
    It 'S-ACROSS-6: a no to the shut-down leaves a running VM where it is; a VM that is off moves' {
        $global:HVAcross.Mark = @('APP-VM-01', 'APP-VM-02')
        $run = Invoke-AcrossRun -Answers 'y', 'n', 'y', 'y'
        $text = Get-AcrossText
        Get-AcrossWhere 'APP-VM-01' | Should -BeExactly 'AZL-N1'
        Get-AcrossWhere 'APP-VM-02' | Should -BeExactly 'AZN-01'
        $global:HVAcross.Roles['AZL-OLD'][$script:One] | Should -BeExactly 'APP-VM-01'
        @($global:HVAcross.Calls) | Should -Be @('ready APP-VM-02', 'copy APP-VM-02 AZL-N2>AZN-01 direct=True verify=hash', 'role-on AZL-NEW APP-VM-02')
        $text | Should -Match 'INFO APP-VM-01 \(now on AZL-N1\): not moved: the shut-down of running VMs was declined'
        $text | Should -Match 'INFO APP-VM-02 \(now on AZN-01\): moved by copy \(it was off\)'
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'GAPS'
    }
}
