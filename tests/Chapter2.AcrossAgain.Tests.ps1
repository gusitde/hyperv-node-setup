# Step 16 of chapter 2 for real, part 11 (S-ACROSS-45 to S-ACROSS-50): the run after a run that was cut off, from the review
# of 23 December 2026. A second try that failed made the wizard forget that a VM was off and without its cluster role, and
# nothing was said at all when no VM was left to mark. The stand-ins: Helpers/Extra.Across.ps1 and Extra.AcrossCut.ps1.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Folder = 'C:\ClusterStorage\UserStorage_1\APP-VM-01'
    $script:Began = 'An earlier run began to move APP-VM-01 from AZL-N1 to AZN-01 on 2026-12-20T10:00:00Z and did not end\.'
    $script:Off = 'it is off \(it ran before\); its cluster role in AZL-OLD is gone \(that run removed it\)'
    function script:Invoke-AcrossRun {
        param([string[]]$Answers = @())
        $global:HVLines.Clear(); $global:HVAcross.Asked = 0
        return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.3', '16.4' -Answers $Answers)
    }
    function script:Get-AcrossText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { $_.Id -eq $Id })[0] }
    function script:Reset-Across { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks }
}
AfterAll {
    Remove-Variable -Name HVAcross, HVMoved -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: the run after a run that was cut off' {
    BeforeEach { Reset-Across }

    # Given a VM that a cut-off run left off and without its role; When a second run tries to move it and its copy fails,
    # and its role is not put back; Then a third run still says that the VM is off and has no role, the first page still
    # names the move, and the new entry of the record holds the state and the role of before; So that a failed second try
    # never hides a VM that is down; As measured by the lines, the line of the first page, and the record.
    It 'S-ACROSS-45: a second try that fails does not hide that the VM is off and without its role' {
        Set-HVAcrossCutOff -NoFiles
        $global:HVAcross.CopyFails = 'the disk is full'
        $null = Invoke-AcrossRun -Answers '', 'y', 'y', 'n', 'n'
        Get-AcrossText | Should -Match ('APP-VM-01 \(now on AZL-N1\): not moved: task V\.3 failed: .*WITHOUT the care of AZL-OLD; it is still off: ' +
            'it ran until the run of 2026-12-20T10:00:00Z was cut off')
        $second = @(Get-HVAcrossRecord)[1]
        "$($second.state) $($second.role) $($second.group.priority)" | Should -Be 'Running APP-VM-01 3000'
        $global:HVAcross.Mark = @()
        $null = Invoke-AcrossRun -Answers '', 'y'
        Get-AcrossText | Should -Match "WARN $script:Began It is on AZL-N1 now: $script:Off\."
        @(Get-ChapterTwoPageEntries -State @{} | Where-Object { $_.Key -eq 16 })[0].Text | Should -Match 'broken off: the move of APP-VM-01 did not end'
    }

    # Given such a VM; When its check stops the move, for its folder there holds files; Then the wizard offers to put it back
    # under the care of its cluster under its old name, says what that role carried and what the new one lacks; and after a
    # no the VMs after it are moved all the same; So that a VM never waits without care for its next move; As measured by
    # the calls, the lines and the results.
    It 'S-ACROSS-46: a VM without its role is offered back to the care of its cluster when it is not moved' {
        Set-HVAcrossCutOff
        $null = Invoke-AcrossRun -Answers '', 'y', 'y'
        $text = Get-AcrossText
        $text | Should -Match ('it has no cluster role in AZL-OLD: its role was removed by the run of 2026-12-20T10:00:00Z, which was cut off\. ' +
            'INFO That role carried: priority High \(3000\), preferred owners: AZL-N2,')
        $text | Should -Match 'WARN APP-VM-01 is on AZL-N1 WITHOUT the care of AZL-OLD: its role was removed by the run of 2026-12-20T10:00:00Z'
        @($global:HVAcross.Calls) | Should -Be @('role-on AZL-OLD APP-VM-01')
        $text | Should -Match 'it is back under the care of AZL-OLD; to be set again on its role by hand: priority High \(3000\), preferred owners AZL-N2'
        Reset-Across
        Set-HVAcrossCutOff
        $global:HVAcross.Mark = @('APP-VM-01', 'APP-VM-02')
        $null = Invoke-AcrossRun -Answers '', 'y', 'n', 'y', 'y', '', ''
        Get-AcrossText | Should -Match 'INFO APP-VM-02 \(now on AZN-01\): moved by copy'
    }

    # Given such a VM; When the second run moves it; Then its new role has the old name, and what it lacks of the role that
    # the first run removed is named at the end; So that the settings of a role are not lost with a window; As measured by
    # the calls and the line of the VM.
    It 'S-ACROSS-47: the role of the VM on the new cluster is compared with the one that the cut-off run removed' {
        Set-HVAcrossCutOff -NoFiles
        $null = Invoke-AcrossRun -Answers '', 'y', 'y', 'y', 'y', 'yes'
        @($global:HVAcross.Calls) | Should -Contain 'role-on AZL-NEW APP-VM-01'
        Get-AcrossText | Should -Match ('APP-VM-01 \(now on AZN-01\): moved by copy .*to be set again on its role by hand: ' +
            'priority High \(3000\), preferred owners AZL-N2')
    }
}

Describe 'Step 16: a move that was cut off is said wherever somebody may look' {
    BeforeEach { Reset-Across }

    # Given a run that was cut off after the VM had reached the new cluster, off and without a role, and no VM that can be
    # marked, or a scan that ends before the lists; When the step runs; Then task 16.2 says what is left with the commands,
    # its row reads GAPS and names the VM, and the page shows it first; So that the VM is found although it is in no list;
    # As measured by the lines, the row and the page.
    It 'S-ACROSS-48: task 16.2 and the page say it when no VM is left to mark' {
        Set-HVAcrossCutOff -NoFiles
        $vm = @($global:HVAcross.Rows | Where-Object { $_.name -eq 'APP-VM-01' })[0]
        $vm.computer = 'AZN-01'
        $global:HVAcross.Rows = @($vm)
        $run = Invoke-AcrossRun
        (Get-AcrossRow $run '16.4').Detail | Should -Match 'no VM can move'
        $text = Get-AcrossText
        $text | Should -Match "WARN $script:Began It is on AZN-01 now: it is off \(it ran before\); it has no cluster role in AZL-NEW\."
        $text | Should -Match "To leave it on AZN-01: Start-VM .*Add-ClusterVirtualMachineRole -Cluster 'AZL-NEW'"
        $row = Get-AcrossRow $run '16.2'
        $row.Result | Should -Be 'GAPS'
        $row.Detail | Should -Match 'an earlier move did not end, and something is left of it: APP-VM-01\z'
        $page = [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.cluster-move.html'))
        $page | Should -Match '(?s)<h2>Moves that did not end</h2>.*L-1.*it has no cluster role in AZL-NEW.*<h2>The two systems and the place</h2>'
        $global:HVAcross.Volumes = @()
        $null = Invoke-AcrossRun
        Get-AcrossText | Should -Match "WARN $script:Began It is on AZN-01 now"
    }

    # Given such a VM that somebody moved to this server, where it is off; When the step runs; Then it says that the VM is
    # off, with the command for this server, says nothing of a cluster role, and keeps the entry; So that a VM that is down
    # is never taken for settled; As measured by the line and the record.
    It 'S-ACROSS-49: a VM that is on this server now is judged too' {
        Set-HVAcrossCutOff -NoFiles
        $global:HVAcross.Mark = @()
        Mock Find-MoveVM -ParameterFilter { $Id -like '1111*' } { @{ Here = $true; Nodes = @(); Unread = @(); Planned = @() } }
        Mock Get-MoveVM -ParameterFilter { -not $Fqdn } { [pscustomobject]@{ Name = 'APP-VM-01'; State = 'Off'; IsClustered = $false; Path = 'D:\VMs' } }
        $null = Invoke-AcrossRun -Answers '', 'y'
        $text = Get-AcrossText
        $text | Should -Match "WARN $script:Began It is on [^:]+ now: it is off \(it ran before\)\. INFO To leave it on this server: "
        $text | Should -Match "Start-VM -VM \(Get-VM -Id '11111111-1111-4111-8111-111111111111'\)"
        "$(@(Get-HVAcrossRecord)[0].result)" | Should -BeExactly 'started'
    }

    # Given files in the folder of the VM on the new cluster, and a record that knows such files in a folder of the same name
    # on another cluster; When the check runs; Then it names the files and does not say that they may be deleted; So that no
    # file is deleted on the word of a record that means another cluster; As measured by the reason.
    It 'S-ACROSS-50: a record that means another cluster gives no advice to delete files' {
        $path = "$script:Folder\Virtual Hard Disks\APP-VM-01.vhdx"
        $kept = New-HVAcrossStarted -Result 'moved by copy' -EndedAt '2026-12-20T10:20:00Z' -Kept $path
        $kept.toCluster = 'AZL-OLD'; $kept.toNode = 'AZL-N1'
        foreach ($case in @(@{ From = 'AZL-NEW'; Says = $true }, @{ From = 'AZL-THIRD'; Says = $false })) {
            Reset-Across
            $kept.fromCluster = $case.From
            Save-HVAcrossMoves -Moves @($kept)
            $global:HVAcross.Folders["AZN-01 $script:Folder"] = @('APP-VM-01.vhdx')
            $null = Invoke-AcrossRun -Answers 'y', 'y'
            $text = Get-AcrossText
            $text | Should -Match 'Stops the move: the folder for it on AZN-01 is there already and holds files: APP-VM-01\.vhdx'
            ($text -match 'delete them there') | Should -Be $case.Says
        }
        # a move the other way round that was cut off: its copy went to AZL-N1, not into this folder. Enter: it is not settled
        Reset-Across
        Set-HVAcrossCutOff
        $cut = New-HVAcrossStarted
        $cut.fromCluster = 'AZL-NEW'; $cut.fromNode = 'AZN-01'; $cut.toCluster = 'AZL-OLD'; $cut.toNode = 'AZL-N1'
        Save-HVAcrossMoves -Moves @($cut)
        $null = Invoke-AcrossRun -Answers '', 'y', 'y'
        Get-AcrossText | Should -Match 'Stops the move: the folder for it on AZN-01 is there already and holds files: APP-VM-01\.vhdx'
        Get-AcrossText | Should -Not -Match 'delete them there'
        # the record of step 5 knows the node that a VM left, not its cluster: that is the one that its proof of the path names
        foreach ($case in @(@{ From = 'azn-01.corp.example'; Says = $true }, @{ From = 'azt-01.corp.example'; Says = $false })) {
            Reset-Across
            $global:HVMoved = @([ordered]@{ id = '11111111-1111-4111-8111-111111111111'; from = $case.From; at = '2026-12-20 11:00'; kept = @($path) })
            Mock Read-MoveRecord { @{ State = 'ok'; Moves = @($global:HVMoved); Proof = @{ cluster = 'AZL-NEW'; at = '2026-12-20 10:00' } } }
            $global:HVAcross.Folders["AZN-01 $script:Folder"] = @('APP-VM-01.vhdx')
            $null = Invoke-AcrossRun -Answers 'y', 'y'
            ((Get-AcrossText) -match 'delete them there') | Should -Be $case.Says
        }
    }
}

Describe 'A line that ends with a command' {
    BeforeEach { Reset-HV; Install-HVMocks }

    # Given a window that is narrower than a line with a command; When the line is written; Then the text ends at its colon
    # and the command stands below it in one piece; and in a window that is wide enough it is one line; and the step writes
    # its commands that way; So that the command can be copied from the window; As measured by what the window shows.
    It 'S-ACROSS-51: a command stands in one piece on a line of its own when the window is narrow' {
        $command = "Start-VM -VM (Get-VM -Id '11111111-1111-4111-8111-111111111111' -ComputerName 'azl-n1.corp.example')"
        Mock Get-ConsoleWidth { 79 }
        Write-LineCommand 'INFO' "To leave it on AZL-N1: $command"
        @($global:HVLines) | Should -Be @('INFO To leave it on AZL-N1:')
        @($global:HVConsole | Where-Object { "$_".Trim() -eq $command }).Count | Should -Be 1
        Reset-HV; Install-HVMocks
        Mock Get-ConsoleWidth { 200 }
        Write-LineCommand 'INFO' "To leave it on AZL-N1: $command"
        @($global:HVLines) | Should -Be @("INFO To leave it on AZL-N1: $command")
        Reset-Across
        Mock Get-ConsoleWidth { 79 }
        Set-HVAcrossCutOff -NoFiles
        $global:HVAcross.Mark = @()
        $null = Invoke-AcrossRun -Answers '', 'y'
        @($global:HVConsole | Where-Object { "$_".Trim() -like "$command; Add-ClusterVirtualMachineRole -Cluster 'AZL-OLD' -VMId '1111*" }).Count | Should -Be 2
    }
}
