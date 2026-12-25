# Step 16 of chapter 2 for real, part 19 (S-ACROSS-90, -93 to -95): what was read before a question is read again after its answer,
# from the fifth review of 23 December 2026. A question waits for as long as nobody answers it, and both clusters go on: a VM can
# take the old disk file in that time, or the VM itself can move. The stand-ins: Helpers/Extra.Across.ps1 and Extra.AcrossCut.ps1.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Nine = '99999999-9999-4999-8999-999999999999'
    $script:Disk = 'C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
    function script:Reset-Across { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks }
    # What happens in the two clusters while a question waits ($global:HVAcross.Then).
    function global:Invoke-HVAcrossThen {
        $then = "$($global:HVAcross.Then)"
        $global:HVAcross.Then = ''
        $one = '11111111-1111-4111-8111-111111111111'
        if ($then -eq 'taken') {
            $new = New-HVAcrossRow -Name 'APP-VM-09' -Id '99999999-9999-4999-8999-999999999999' -On 'AZL-N2' -State 'Off' -Clustered $false
            $new.files = @(@{ Path = 'C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'; Parents = @() })
            $global:HVAcross.Rows += $new
        }
        if ($then -like 'twin on *') { $global:HVAcross.Rows += (New-HVAcrossRow -Name 'APP-VM-01' -Id $one -On $then.Substring(8) -State 'Off') }
        if ($then -like 'moved to *') { @($global:HVAcross.Rows | Where-Object { $_.id -eq $one })[0].computer = $then.Substring(9) }
        if ($then -eq 'silent') { $global:HVAcross.Mute = @('AZL-N2') }
        if ($then -eq 'hidden') { $global:HVAcross.Roles['AZL-OLD']['99999999-9999-4999-8999-999999999999'] = 'APP-VM-09' }
        if ($then -eq 'role') { $global:HVAcross.Roles['AZL-OLD'][$one] = 'APP-VM-01' }
        if ($then -eq 'drained') { $global:HVAcross.Drained = 'AZN-01 is being drained now' }
    }
}
AfterAll {
    Remove-Item -LiteralPath 'Function:\Invoke-HVAcrossThen' -ErrorAction SilentlyContinue
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: the last look before something is changed' {
    BeforeEach { Reset-Across }

    # Given APP-VM-01 has moved, and its old disk file is free when task V.7 asks; When, before the word yes is typed, another VM
    # takes that file, a node of the old cluster falls silent, a role of that cluster hides its VM, or APP-VM-01 is registered on
    # AZL-N1 again; Then the task fails with that reason and deletes nothing; and When APP-VM-01 has only gone to another node of
    # the new cluster; Then the file is deleted; So that an answer that comes late deletes nothing that is needed by then; As
    # measured by the line and the changes.
    It 'S-ACROSS-90: who uses the old disk files is asked once more right before they are deleted' {
        $cases = @{ taken = 'APP-VM-09 on AZL-N2 still uses one of them'; silent = 'AZL-N2 did not say which VMs it has \(no answer\)'
            hidden = 'AZL-OLD has 1 role\(s\) whose VM none of its nodes shows: ''APP-VM-09'' \(a role that is stopped hides its VM\)'
            'twin on AZL-N1' = 'APP-VM-01 is on AZN-01 and on AZL-N1, not on one node of AZL-NEW alone: these files may be its only other copy'
            'moved to AZN-02' = '' }
        foreach ($case in $cases.Keys) {
            Reset-Across
            $global:HVAcross.Clusters['AZL-NEW'] = New-HVAcrossCluster -Name 'AZL-NEW' -Nodes 'AZN-01', 'AZN-02'
            Mock Read-TypedYes { $global:HVAcross.Then = $global:HVAcross.Late; Invoke-HVAcrossThen; $true }
            $global:HVAcross.Late = $case
            $null = Invoke-HVAcrossRun -Answers '1', 'y', 'y', 'y', 'y', 'y'
            $said = "FAIL Task V\.7 The old disk files failed: looked at again right before the delete: $($cases[$case])\. Nothing was deleted\."
            if ($cases[$case]) { Get-HVAcrossText | Should -Match $said -Because $case }
            @($global:HVAcross.Calls | Where-Object { $_ -like 'delete *' }).Count | Should -Be ([int](-not $cases[$case])) -Because $case
            # where the VM is known at the end, the entry is closed and names the files that stay; else it stays open
            $end = '^started$'
            if ('taken', 'hidden' -contains $case) { $end = "^moved by copy.*its old disk files stay on AZL-N1: $([regex]::Escape($script:Disk))" }
            if ($cases[$case]) { Get-HVAcrossResults | Should -Match $end -Because $case }
        }
    }

    # Given nothing stopped the move of APP-VM-01 when task V.1 looked; When, before the yes of task V.3, the node that takes it is
    # drained, the VM goes to another node of its cluster, a VM of its id is there on a second node, a node falls silent, or it has
    # a cluster role again; Then task V.3 fails with that reason, the VM is not shut down and no file is copied; So that a move
    # goes by what is true when it begins; As measured by the line and the changes.
    It 'S-ACROSS-93: both nodes and the VM are looked at once more right before it is shut down' {
        $cases = @{ drained = 'AZN-01 is being drained now'; 'moved to AZL-N2' = 'APP-VM-01 is on AZL-N2 now'
            'twin on AZN-01' = 'APP-VM-01 is on AZL-N1 and on AZN-01 now'; silent = 'APP-VM-01 is on AZL-N1 now.*AZL-N2.*'
            role = 'APP-VM-01 has a cluster role again' }
        foreach ($case in $cases.Keys) {
            Reset-Across
            $global:HVAcross.Late = $case
            $global:HVAcross.Drained = ''
            Mock Get-ClusterNodeNow { if ($Name -eq 'AZN-01') { "$($global:HVAcross.Drained)" } else { '' } }
            Mock Get-MoveCopyReady { $global:HVAcross.Then = $global:HVAcross.Late; Invoke-HVAcrossThen; @(@{ Kind = 'disk'; Leaf = 'x.vhdx' }) }
            $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', '', '', ''
            Get-HVAcrossText | Should -Match "FAIL Task V\.3 Move by copy failed: $($cases[$case])\. Nothing was moved\." -Because $case
            @($global:HVAcross.Calls | Where-Object { $_ -like 'copy *' -or $_ -like 'start *' }).Count | Should -Be 0 -Because $case
            Get-HVAcrossText | Should -Not -Match 'If this window closes during the copy' -Because $case
        }
    }

    # Given a move was cut off and a part of its copy was left, and somebody deletes that part while the page of the scan is read;
    # When task 16.4 comes; Then what it says right before the marking is what is left now, without that part; So that nobody looks
    # for files that are gone, or misses what came in the meantime; As measured by the last of these lines.
    It 'S-ACROSS-95: what an earlier run left is read again right before the VMs are marked' {
        Set-HVAcrossCutOff
        $global:HVAcross.Mark = @()
        Mock Show-ReportPages { $global:HVAcross.Folders.Clear() }
        $null = Invoke-HVAcrossRun -Answers '', 'y'
        $text = Get-HVAcrossText
        $last = $text.Substring($text.LastIndexOf('WARN An earlier run began to move APP-VM-01'))
        $text | Should -Match 'It is on AZL-N1 now: .*a part of its copy lies in '
        $last | Should -Match ('It is on AZL-N1 now: it is off \(it ran before\); its cluster role in AZL-OLD is gone \(that run removed it\)\. ' +
            'INFO To move it now: mark it in the list')
        $last | Should -Not -Match 'part of its copy'
    }
}

Describe 'Step 16: the record' {
    BeforeEach { Reset-Across }

    # Given a record with more than 500 entries, whose oldest three are a move that did not end, one that did not end and that a
    # later run settled, and one that ended; When it is written; Then the first of the three is kept beside the last 500, and the
    # two others are not; So that a VM whose move was cut off long ago is still looked for; As measured by the entries of the file.
    It 'S-ACROSS-94: an entry of a move that did not end is never dropped from the record' {
        $entry = { param($id, $at, $result) $new = New-HVAcrossStarted -StartedAt $at -Result $result -EndedAt $at; $new.id = $id; $new }
        $two = '22222222-2222-4222-8222-222222222222'
        $moves = @((& $entry $script:One '2026-10-01T10:00:00Z' 'started'), (& $entry $two '2026-10-02T10:00:00Z' 'started'),
            (& $entry $script:Nine '2026-10-03T10:00:00Z' 'moved by copy'))
        $moves += @(1..500 | ForEach-Object { & $entry $two "2026-11-01T10:00:00Z" 'moved by copy' })
        Save-AcrossRecord -Record @{ Path = (Get-AcrossRecordPath); Doubt = ''; Moves = $moves }
        $kept = @((Read-AcrossRecord).Moves)
        $kept.Count | Should -Be 501
        "$($kept[0].id) $($kept[0].result) $($kept[0].startedAt)" | Should -BeExactly "$script:One started 2026-10-01T10:00:00Z"
        @($kept | Where-Object { "$($_.startedAt)" -like '2026-10-*' }).Count | Should -Be 1
    }
}
