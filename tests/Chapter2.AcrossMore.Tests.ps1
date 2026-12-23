# Step 16 of chapter 2 for real, part 2 (S-ACROSS-7 to S-ACROSS-14): the confirmations, the record, the care of the
# cluster that takes a VM, the switches, the cluster commands, and what a run that was cut off left. The stand-ins:
# Helpers/Extra.Across.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    function script:Invoke-AcrossRun {
        param([string[]]$Answers = @(), [string[]]$Ids = @('16.2', '16.3', '16.4'))
        return (Invoke-HVEntryRun -Key 16 -Ids $Ids -Answers $Answers)
    }
    function script:Get-AcrossText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { "$($_.Id)" -eq $Id })[0] }
    function script:Get-AcrossWhere { param([string]$Name) return "$(@($global:HVAcross.Rows | Where-Object { $_.name -eq $Name })[0].computer)" }
    function script:Get-AcrossRecordFile { return (Join-Path (Get-HVFolder) 'HyperV-Node.cluster-moves.json') }
    # An entry that a run which was cut off left: APP-VM-01 was on its way from AZL-N1 to AZN-01.
    function script:Set-AcrossStarted {
        $folder = 'C:\ClusterStorage\UserStorage_1\APP-VM-01'
        $entry = [ordered]@{ id = $script:One; name = 'APP-VM-01'; fromCluster = 'AZL-OLD'; fromNode = 'AZL-N1'; fromFolder = $folder
            toCluster = 'AZL-NEW'; toNode = 'AZN-01'; toFolder = $folder; startedAt = '2026-12-20T10:00:00Z'; endedAt = ''
            result = 'started'; state = 'Running'; role = 'APP-VM-01'; seconds = 0 }
        [System.IO.File]::WriteAllText((Get-AcrossRecordFile), ([ordered]@{ moves = @($entry) } | ConvertTo-Json -Depth 4))
    }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: the confirmations, the record and what is left' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVAcross
        Install-HVAcrossMocks
    }

    # Given Azure Local's cloud layer runs on the cluster that the VMs leave; When APP-VM-01 is marked and the
    # confirmation is answered with y, not with the typed word yes; Then it is not moved and nothing is changed for it;
    # and with the typed word yes it moves; So that a VM that may have been made in Azure never moves on a slip of a
    # key; As measured by the place, the changes and the line of the VM.
    It 'S-ACROSS-7: where the cloud layer runs, a VM moves only after the typed word yes for it' {
        $global:HVAcross.Cloud = 'yes'
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y'
        Get-AcrossText | Should -Match 'INFO APP-VM-01 \(now on AZL-N1\): not moved: not confirmed'
        @($global:HVAcross.Calls).Count | Should -Be 0
        ($global:HVConsole -join ' ') | Should -Match 'APP-VM-01 was NOT made in Azure: move it\?'
        Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks
        $global:HVAcross.Cloud = 'yes'
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'yes', 'y', 'y', 'y'
        $run.Exit | Should -Be 0 -Because (Get-AcrossText)
        Get-AcrossWhere 'APP-VM-01' | Should -BeExactly 'AZN-01'
    }

    # Given the same cluster is named as the one that the VMs leave and as the one that takes them; When the scan
    # runs; Then it fails with one sentence and reads no VM, and the report and the move are left out; So that a move
    # inside one cluster is never tried by copy; As measured by the rows and the changes (none).
    It 'S-ACROSS-8: one cluster named twice ends the scan, and nothing else runs' {
        $global:HVAcross.Ask = @('AZL-OLD', 'AZL-OLD')
        $run = Invoke-AcrossRun
        $run.Exit | Should -Be 3
        (Get-AcrossRow $run '16.2').Detail | Should -BeExactly ('AZL-OLD was named twice: the cluster that takes the VMs must be another one ' +
            'than the cluster that they leave')
        @($run.Rows | Where-Object { $_.Id -eq '16.4' -and $_.Result -eq 'OK' }).Count | Should -Be 0
        @($global:HVAcross.Calls).Count | Should -Be 0
        Should -Invoke Get-MoveRows -Times 0 -Exactly
    }

    # Given a file under the name of the record that this step did not write; When the first task that changes
    # something for APP-VM-01 comes up; Then it fails before the role is removed, the file is not written over, and
    # the VM is where it was with its role; So that no VM is changed without its entry in the record; As measured by
    # the changes (none), the file and the role.
    It 'S-ACROSS-9: a record that cannot be read stops a move before its first change' {
        [System.IO.File]::WriteAllText((Get-AcrossRecordFile), 'not what this step wrote')
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y'
        $run.Exit | Should -Be 3
        @($global:HVAcross.Calls).Count | Should -Be 0
        [System.IO.File]::ReadAllText((Get-AcrossRecordFile)) | Should -BeExactly 'not what this step wrote'
        $global:HVAcross.Roles['AZL-OLD'][$script:One] | Should -BeExactly 'APP-VM-01'
        Get-AcrossText | Should -Match 'FAIL Task V\.2 Out of the care of AZL-OLD failed: .*cannot be read as the record of this step, and is not written over'
    }

    # Given APP-VM-01 has moved; When the question of task V.4 is answered with no; Then the VM stays on AZN-01
    # without a role of AZL-NEW, task V.5 and the line of the VM say so in capitals, the entry says so (and names the
    # old disk file that the Enter at task V.7 kept), and the row of task 16.4 reads GAPS; So that a VM without a
    # cluster's care is never reported as done; As measured by the role, the lines, the entry and the row.
    It 'S-ACROSS-10: a VM that moved and got no role of its new cluster is said so, and the task is not OK' {
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'n'
        $text = Get-AcrossText
        Get-AcrossWhere 'APP-VM-01' | Should -BeExactly 'AZN-01'
        $global:HVAcross.Roles['AZL-NEW'].ContainsKey($script:One) | Should -BeFalse
        $text | Should -Match 'WARN checked: APP-VM-01 is on AZN-01 of AZL-NEW alone, running, WITHOUT the care of AZL-NEW'
        "$(@(Get-HVAcrossRecord)[0].result)" | Should -BeExactly ('moved by copy (it was away for 01:35); it is WITHOUT the care of AZL-NEW; ' +
            'its old disk files stay on AZL-N1: C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx')
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'GAPS'
    }

    # Given the node that takes the VMs has no switch of the name that the card of APP-VM-01 is on, and one switch of
    # its own; When APP-VM-01 is marked; Then the list shows it with a warning, the one switch of the node is taken
    # for that name with a line that says so, and the move carries that choice; So that a card never arrives on a
    # switch that nobody saw; As measured by the lines and the plan that reached the move.
    It 'S-ACROSS-11: a switch name that the node lacks gets a switch of the node, said before the move' {
        $global:HVAcross.NodeSwitches['AZN-01'] = @('ComputeSwitch')
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y'
        $text = Get-AcrossText
        $run.Exit | Should -Be 0 -Because $text
        $text | Should -Match ("INFO APP-VM-01 on AZL-N1: a card needs a switch on AZN-01 and none is chosen: 'Network Adapter' " +
            "\(on 'ConvergedSwitch\(compute\)' now\)")
        $text | Should -Match "it is connected to 'ComputeSwitch' there"
        $text | Should -Match "INFO AZN-01 has no switch named 'ConvergedSwitch\(compute\)': a card on it needs another switch there\."
        $text | Should -Match "INFO The switch on AZN-01 for 'ConvergedSwitch\(compute\)': ComputeSwitch \(the only one, so it is taken without a question\)"
        @($global:HVAcross.Calls | Where-Object { $_ -like 'copy *' })[0] | Should -BeExactly ('copy APP-VM-01 AZL-N1>AZN-01 direct=True verify=hash ' +
            'switch:ConvergedSwitch(compute)>ComputeSwitch')
        Get-AcrossWhere 'APP-VM-01' | Should -BeExactly 'AZN-01'
    }

    # Given the cluster commands are not on this server; When task 16.1 is answered with yes; Then it installs them
    # and reads them back, and the scan reads both clusters; with them there already the task is left out and says
    # so; and a scan without them fails with the sentence that names task 16.1; So that the step never reads a
    # cluster half; As measured by the rows and the install calls.
    It 'S-ACROSS-12: the cluster commands are installed after a yes, left alone when they are there, and needed by the scan' {
        Mock Install-ClusterTools { [void]$global:HVAcross.Calls.Add('install'); $global:HVAcross.Tools = $true; $false }
        Mock Test-PrereqLoads { @{ Ok = $true; Why = '' } }
        $global:HVAcross.Tools = $false
        $global:HVAcross.Mark = @()
        $run = Invoke-AcrossRun -Answers 'y', 'y' -Ids '16.1', '16.2'
        (Get-AcrossRow $run '16.1').Result | Should -BeExactly 'OK'
        (Get-AcrossRow $run '16.2').Result | Should -BeExactly 'OK'
        @($global:HVAcross.Calls) | Should -Be @('install')
        Set-HVAcross
        $run = Invoke-AcrossRun -Ids '16.1'
        (Get-AcrossRow $run '16.1').Detail | Should -BeExactly 'the cluster commands are on this server already'
        Set-HVAcross
        $global:HVAcross.Tools = $false
        $run = Invoke-AcrossRun -Ids '16.2'
        (Get-AcrossRow $run '16.2').Detail | Should -Match ('^the cluster commands are not on this server, and no volume of a cluster can be ' +
            'read without them: task 16\.1 installs them')
    }

    # Given the record holds an entry of APP-VM-01 that still says started; When the VM is found on AZL-N1 alone;
    # Then task 16.4 says in a WARN line what the earlier run began, and the VM is offered again; and When it is found
    # on two nodes; Then it is kept out of the list with that sentence and is not moved, and nobody is asked whether that
    # is settled; So that what a run that was cut off left is never passed in silence; As measured by the lines, the lists,
    # the questions and the changes.
    It 'S-ACROSS-13: what a run that was cut off left is said, and a VM that is not whole on one node is not offered' {
        Set-AcrossStarted
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y'
        $text = Get-AcrossText
        $text | Should -Match 'WARN An earlier run began to move APP-VM-01 from AZL-N1 to AZN-01 on 2026-12-20T10:00:00Z and did not end\.'
        Get-AcrossWhere 'APP-VM-01' | Should -BeExactly 'AZN-01'
        $run.Exit | Should -Be 0 -Because $text
        Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks
        Set-AcrossStarted
        $global:HVAcross.Rows += (New-HVAcrossRow -Name 'APP-VM-01' -Id $script:One -On 'AZN-01' -State 'Off')
        $null = Invoke-AcrossRun -Answers 'y'
        $text = Get-AcrossText
        $text | Should -Match 'a run of this step began to move it on 2026-12-20T10:00:00Z and did not end: it is on AZL-N1 and on AZN-01 now'
        ($global:HVConsole -join ' ') | Should -Not -Match 'Is the move of APP-VM-01'
        @($global:HVAcross.Calls).Count | Should -Be 0
    }

    # Given the cluster that takes the VMs has two nodes, AZN-01 is chosen, and AZN-02 holds another VM named
    # APP-VM-01; When the scan judges APP-VM-01 and when its check runs; Then the list shows the VM with the reason
    # that names the cluster, and the check stops its move with nothing changed; So that two VMs of one name never
    # meet in one cluster by a move; As measured by the lines and the changes (none).
    It 'S-ACROSS-14: a VM of the same name on another node of the cluster that takes the VMs stops the move' {
        $global:HVAcross.Clusters['AZL-NEW'] = New-HVAcrossCluster -Name 'AZL-NEW' -Nodes 'AZN-01', 'AZN-02'
        $global:HVAcross.Rows += (New-HVAcrossRow -Name 'APP-VM-01' -Id '33333333-3333-4333-8333-333333333333' -On 'AZN-02' -State 'Off')
        $run = Invoke-AcrossRun -Answers '1', 'y', 'y'
        $text = Get-AcrossText
        $text | Should -Match 'INFO APP-VM-01 on AZL-N1: a VM of the same name \(APP-VM-01\) is on AZL-NEW already'
        $text | Should -Match 'WARN Stops the move: a VM of the same name \(APP-VM-01\) is on AZL-NEW already'
        @($global:HVAcross.Calls).Count | Should -Be 0
        @(Get-HVAcrossRecord).Count | Should -Be 0
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'GAPS'
    }
}
