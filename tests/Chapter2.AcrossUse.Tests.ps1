# Step 16 of chapter 2 for real, part 18 (S-ACROSS-86 to -88, -98, -99): files that a VM uses are never called free to delete, from the
# fifth review of 23 December 2026. A role that is stopped hides its VM, and an old disk file can be the disk of another VM: the step
# told a person to delete both. The stand-ins: Helpers/Extra.Across.ps1 and Extra.AcrossCut.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Nine = '99999999-9999-4999-8999-999999999999'
    $script:Folder = 'C:\ClusterStorage\UserStorage_1\APP-VM-01'
    $script:In = [regex]::Escape($script:Folder)
    $script:Disk = "$script:Folder\Virtual Hard Disks\APP-VM-01.vhdx"
    $script:Lost = 'delete the part|delete them there|delete only|Delete them once'
    function script:Reset-Across { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks }
    # Another VM, off, with its configuration in a folder of its own, one disk, and what that stands on.
    function script:Add-AcrossOther {
        param([string]$On, [string]$Path = $script:Disk, [string[]]$Parents = @())
        $row = New-HVAcrossRow -Name 'APP-VM-09' -Id $script:Nine -On $On -State 'Off' -Clustered $false
        $row.path = 'C:\ClusterStorage\UserStorage_1\Configurations\APP-VM-09'
        $row.files = @(@{ Path = $Path; Parents = @($Parents) })
        $global:HVAcross.Rows += $row
    }
    # APP-VM-01 had reached AZN-01 when its run was cut off, and runs there with its role; its old disk file is still on AZL-N1.
    function script:Set-AcrossReached {
        $global:HVAcross.Mark = @()
        $row = $global:HVAcross.Rows[0]
        $row.computer = 'AZN-01'
        $global:HVAcross.Roles['AZL-OLD'] = @{}
        $global:HVAcross.Roles['AZL-NEW'][$script:One] = 'APP-VM-01'
        $global:HVAcross.Old[$script:Disk] = [int64]21474836480
        $entry = New-HVAcrossStarted
        $entry.disks = @($script:Disk)
        Save-HVAcrossMoves -Moves @($entry)
    }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: a VM that no node shows' {
    BeforeEach { Reset-Across }

    # Given files lie in the folder of a copy that was cut off, and AZL-NEW has a stopped role whose VM no node shows, or its roles
    # cannot be read; When the step scans, and When it checks APP-VM-01; Then both say that nobody knows whose these files are, with
    # that role by name or with the reason, and to delete nothing there; and Given that VM is on a node that did not answer; Then the
    # node is named, and its role is not named beside it; So that the disks of a VM that is stopped are not deleted; As measured by
    # the lines.
    It 'S-ACROSS-86: a role that hides its VM keeps the files in a folder from being called free' {
        foreach ($case in 'stopped', 'unread', 'silent') {
            Reset-Across
            Set-HVAcrossCutOff
            $hold = 'AZL-NEW has 1 role\(s\) whose VM none of its nodes shows: ''APP-VM-09'' \(a role that is stopped hides its VM\)'
            if ($case -ne 'unread') { $global:HVAcross.Roles['AZL-NEW'][$script:Nine] = 'APP-VM-09' }
            if ($case -eq 'unread') { $global:HVAcross.RolesFail = @('AZL-NEW'); $hold = 'the roles of AZL-NEW could not be read \(Access is denied\)' }
            if ($case -eq 'silent') {
                $global:HVAcross.Clusters['AZL-NEW'] = New-HVAcrossCluster -Name 'AZL-NEW' -Nodes 'AZN-01', 'AZN-02'
                Add-AcrossOther -On 'AZN-02'
                Set-HVAcrossState -Node 'AZN-02' -State 'Paused'
                $global:HVAcross.Mute = @('AZN-02')
                $hold = 'AZN-02 did not say which VMs it has \(its cluster shows it as paused\)'
            }
            $null = Invoke-HVAcrossRun -Answers '', 'y', 'n'
            $text = Get-HVAcrossText
            $text | Should -Match "files lie in $script:In on AZN-01, and whose they are is not known: $hold" -Because $case
            ($text -match "holds files: APP-VM-01\.vhdx, [^ ]*\.vmcx\. Whose they are is not known: $hold\. Delete nothing there") |
                Should -Be ($case -ne 'silent') -Because $case
            ($text -match 'APP-VM-09') | Should -Be ($case -eq 'stopped') -Because $case
            $text | Should -Not -Match $script:Lost -Because $case
        }
    }

    # Given the cluster that APP-VM-01 has left has a stopped role whose VM no node shows, or its roles cannot be read; When task
    # V.7 comes; Then it is left out and says why, and the old disk files stay; So that they are not deleted while that VM may use
    # them; As measured by the line and the changes.
    It 'S-ACROSS-98: the old disk files stay while a role of the old cluster hides its VM' {
        foreach ($case in 'stopped', 'unread') {
            Reset-Across
            $hold = 'AZL-OLD has 1 role\(s\) whose VM none of its nodes shows: ''APP-VM-09'' \(a role that is stopped hides its VM\)'
            if ($case -eq 'stopped') { $global:HVAcross.Roles['AZL-OLD'][$script:Nine] = 'APP-VM-09' }
            if ($case -eq 'unread') { $global:HVAcross.RolesFail = @('AZL-OLD'); $hold = 'the roles of AZL-OLD could not be read \(Access is denied\)' }
            $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
            Get-HVAcrossText | Should -Match "INFO V\.7 The old disk files: not done, ${hold}: the old disk files stay on AZL-N1" -Because $case
            @($global:HVAcross.Calls | Where-Object { $_ -like 'delete *' }).Count | Should -Be 0 -Because $case
            Get-HVAcrossResults | Should -Match "its old disk files stay on AZL-N1: $([regex]::Escape($script:Disk))" -Because $case
        }
    }
}

Describe 'Step 16: what may be done with old disk files that a person is told of' {
    BeforeEach { Reset-Across }

    # Given a move that was cut off after APP-VM-01 had reached AZN-01, with its old disk file still on AZL-N1; When the step runs,
    # and a VM of AZL-OLD has that file as its disk, or a disk of it stands on that file; Then the line names that VM and says to
    # delete none of them; When a role of AZL-OLD hides its VM; Then that is not known, and nothing is to be deleted before; When
    # the file could not be looked at; Then the line says to look there; and only When it is free are they to be deleted; So that no
    # VM loses its disk by the word of the wizard; As measured by the line.
    It 'S-ACROSS-87: old disk files are only said to be free when no VM of the old cluster uses them' {
        $still = "Its old disk files are still on AZL-N1: $([regex]::Escape($script:Disk))\."
        $cases = @{ disk = "$still APP-VM-09 on AZL-N2 still uses one of them: delete none of them\."
            parent = "$still APP-VM-09 on AZL-N2 still uses one of them: delete none of them\."
            hidden = ("$still Whether a VM still uses them is not known: AZL-OLD has 1 role\(s\) whose VM none of its nodes shows: 'APP-VM-09' " +
                '\(a role that is stopped hides its VM\)\. Delete none of them before you know\.')
            blind = 'Its old disk files could not be looked at, and may still be on AZL-N1: [^;]*\.vhdx\. Look there once you have seen the VM work\.'
            free = "$still No VM of AZL-OLD uses them\. Delete them once you have seen the VM work\." }
        foreach ($case in $cases.Keys) {
            Reset-Across
            Set-AcrossReached
            if ($case -eq 'disk') { Add-AcrossOther -On 'AZL-N2' }
            if ($case -eq 'parent') { Add-AcrossOther -On 'AZL-N2' -Path 'C:\ClusterStorage\UserStorage_1\child.vhdx' -Parents $script:Disk }
            if ($case -eq 'hidden') { $global:HVAcross.Roles['AZL-OLD'][$script:Nine] = 'APP-VM-09' }
            if ($case -eq 'blind') { $global:HVAcross.OldBlind = $true }
            $null = Invoke-HVAcrossRun -Answers '', 'y'
            Get-HVAcrossText | Should -Match $cases[$case] -Because $case
            ((Get-HVAcrossText) -match 'Delete them once') | Should -Be ($case -eq 'free') -Because $case
        }
    }
}

Describe 'Step 16: the scan and the check of a VM sort the files of a folder alike' {
    BeforeEach { Reset-Across }

    # Given the folder of a copy that was cut off holds a file of the copy and another one, or only another one, or old disk files
    # that a later move kept and another one; and the entry of that move names the disks, or is one of version 2.7.0, which does not;
    # When the step scans, and When it checks APP-VM-01; Then both say the same of these files: which are the part of the copy or
    # the kept ones, and which are not known; and nobody is told to delete the unknown ones; So that the advice of the one is not
    # taken back by the other; As measured by the lines.
    It 'S-ACROSS-88: a file that no record knows is named by the scan and by the check, and never said to be deleted' {
        $cases = @(
            @{ Files = 'APP-VM-01.vhdx', 'tools.iso'; Scan = "a part of its copy lies in $script:In on AZN-01 \(not known as a part of it: tools\.iso\)"
                Check = 'when it was cut off, but not tools\.iso: delete only what is no longer needed' },
            @{ Files = , 'tools.iso'; Scan = "INFO The files in $script:In are not known as a part of its copy: tools\.iso\."
                Check = 'holds files: tools\.iso STOP' },
            @{ Files = 'APP-VM-01.vhdx', 'tools.iso'; Kept = $true; Scan = 'and nothing of that move is left: its entry in the record is closed'
                Check = 'They are old disk files that an earlier move of it kept there, but not tools\.iso: delete only' })
        foreach ($case in $cases) {
            foreach ($old in $false, $true) {
                Reset-Across
                Set-HVAcrossCutOff
                $global:HVAcross.Folders["AZN-01 $script:Folder"] = @($case.Files)
                $entry = New-HVAcrossStarted
                if (-not $old) { $entry.disks = @($script:Disk) }
                $back = New-HVAcrossStarted -StartedAt '2026-12-21T10:00:00Z' -EndedAt '2026-12-21T11:00:00Z' -Kept $script:Disk -Result 'moved by copy'
                $back.fromCluster = 'AZL-NEW'; $back.fromNode = 'AZN-01'; $back.toCluster = 'AZL-OLD'; $back.toNode = 'AZL-N1'
                Save-HVAcrossMoves -Moves @(@($entry) + @(@($back) | Where-Object { $case.Kept }))
                # with old files that a later move kept, the entry is closed by the scan: nobody is asked about it first
                $null = Invoke-HVAcrossRun -Answers @(@('', 'y', 'n'), @('y', 'y', 'n'))[[int][bool]$case.Kept]
                $because = "$($case.Files -join ' '), kept: $([bool]$case.Kept), 2.7.0: $old"
                Get-HVAcrossText | Should -Match $case.Scan -Because $because
                Get-HVAcrossText | Should -Match $case.Check -Because $because
                Get-HVAcrossText | Should -Not -Match 'delete the part|delete them there' -Because $because
                ((Get-HVAcrossText) -match 'part of its copy lies') | Should -Be ($case.Scan -like 'a part*') -Because $because
            }
        }
    }

    # Given such files, how the disks of the VM are named is not known (an entry of version 2.7.0, and no node shows the VM), or more
    # than 200 files lie there; When they are sorted; Then their names are said and whose they are is not known; and the rest beyond
    # the first 200 is named as not known too; So that a list that is cut is never taken for the whole; As measured by the answer.
    It 'S-ACROSS-99: files are not sorted by what is not known' {
        Mock Get-AcrossKeptNames { @() }
        $entry = [pscustomobject](New-HVAcrossStarted)
        $now = @{ Entry = $entry; Vm = $null; Node = $null }
        $sorted = Get-AcrossLeftSorted -Now $now -Cluster @{ Name = 'AZL-NEW' } -Files 'APP-VM-01.vhdx', 'b.vhdx'
        $sorted.Of | Should -BeExactly 'unknown'
        $sorted.Say | Should -BeExactly 'how the disks of the VM are named is not known: APP-VM-01.vhdx; b.vhdx'
        (Get-AcrossLeftSorted -Now $now -Cluster @{ Name = 'AZL-NEW' } -Files @()).Say | Should -BeExactly 'their names could not be read'
        $many = @(1..200 | ForEach-Object { "$script:One.$_" })
        $sorted = Get-AcrossLeftSorted -Now $now -Cluster @{ Name = 'AZL-NEW' } -Files $many
        $sorted.Of | Should -BeExactly 'copy'
        $sorted.Say | Should -BeExactly 'whatever lies there beyond the first 200 files'
    }
}
