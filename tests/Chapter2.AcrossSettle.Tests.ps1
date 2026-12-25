# Step 16 of chapter 2 for real, part 12 (S-ACROSS-52 to S-ACROSS-58): when a move that was cut off is settled, from the
# second review of 23 December 2026. A VM stood off with no word of it when a second computer had not answered, or after a
# second move that left it off; and the entry of a VM that was deleted could never be closed. The stand-ins:
# Helpers/Extra.Across.ps1 and Extra.AcrossCut.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Folder = 'C:\ClusterStorage\UserStorage_1\APP-VM-01'
    $script:Disk = "$script:Folder\Virtual Hard Disks\APP-VM-01.vhdx"
    $script:Began = 'An earlier run began to move APP-VM-01 from AZL-N1 to AZN-01 on 2026-12-20T10:00:00Z and did not end\.'
    $script:Off = 'it is off \(it ran before\); its cluster role in AZL-OLD is gone \(that run removed it\)'
    function script:Invoke-AcrossRun {
        param([string[]]$Answers = @())
        $global:HVLines.Clear(); $global:HVAcross.Asked = 0
        return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.3', '16.4' -Answers $Answers)
    }
    function script:Get-AcrossText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossAsked { return (($global:HVConsole -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossResults { return (@(Get-HVAcrossRecord | ForEach-Object { "$($_.result)" }) -join ' | ') }
    function script:Get-AcrossFirstPage { return "$(@(Get-ChapterTwoPageEntries -State @{} | Where-Object { $_.Key -eq 16 })[0].Text)" }
    function script:Reset-Across { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks; $global:HVAcross.Mark = @() }
    # APP-VM-01 as it is once it has reached AZN-01: it runs there with its role, and AZL-OLD has none for it any more.
    function script:Set-AcrossReached {
        @($global:HVAcross.Rows | Where-Object { $_.name -eq 'APP-VM-01' })[0].computer = 'AZN-01'
        $global:HVAcross.Roles['AZL-NEW'][$script:One] = 'APP-VM-01'
        $global:HVAcross.Roles['AZL-OLD'] = @{}
    }
}
AfterAll {
    Remove-Variable -Name HVAcross, HVMore -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: a VM that was cut off is judged wherever it is found' {
    BeforeEach { Reset-Across }

    # Given a VM that a cut-off run left off and without its role, and a planned VM of its id on the other cluster; When the
    # step runs; Then it says that the VM is off and without its role, how the planned VM is discarded and the commands for
    # the VM, does not offer it, and does not ask whether its move is settled; and Given a node that did not answer; Then it
    # names that node, and gives no command that starts the VM; So that a VM that is down is seen, and none is started twice;
    # As measured by the lines and the questions.
    It 'S-ACROSS-52: a VM is said to be off also when a planned VM is left, or a computer did not answer' {
        foreach ($more in 'Planned', 'Unread') {
            Reset-Across
            Set-HVAcrossCutOff -NoFiles
            $global:HVMore = $more
            Mock Find-MoveVM -ParameterFilter { $Id -like '1111*' } {
                $found = @{ Here = $false; Nodes = @('AZL-N1'); Unread = @(); Planned = @() }
                $found[$global:HVMore] = @('AZN-01')
                $found
            }
            $null = Invoke-AcrossRun -Answers 'y'
            Get-AcrossAsked | Should -Not -Match 'Is the move of APP-VM-01'
            $text = Get-AcrossText
            $text | Should -Match "WARN $script:Began It is on AZL-N1.* now: $script:Off"
            $text | Should -Match 'INFO APP-VM-01 on AZL-N1: a run of this step began to move it .* Look at it before it is moved again'
            $text | Should -Not -Match 'To move it now'
            Get-AcrossResults | Should -BeExactly 'started'
            $planned = ($more -eq 'Planned')
            ($text -match "To discard the planned VM on AZN-01: \`$s = Get-CimInstance -ComputerName 'azn-01\.corp\.example'") | Should -Be $planned
            ($text -match 'To leave it on AZL-N1: Start-VM') | Should -Be $planned
            ($text -match 'AZN-01 could not be asked whether it is there too') | Should -Be (-not $planned)
            ($text -match 'Do not start APP-VM-01 before: it may run on one that could not be asked') | Should -Be (-not $planned)
        }
    }

    # Given a move that was cut off from AZL-OLD to AZL-NEW; When the next run names the two clusters the other way round;
    # Then the way to move the VM names the cluster that it leaves, and not the list, which does not hold it; So that the
    # advice can be followed; As measured by the line.
    It 'S-ACROSS-53: when the clusters are named the other way round, the advice is not the list' {
        Set-HVAcrossCutOff -NoFiles
        $global:HVAcross.Ask = @('AZL-NEW', 'AZL-OLD')
        $null = Invoke-AcrossRun
        Get-AcrossText | Should -Match 'To move it now: start this step again, and name AZL-OLD as the cluster that the VMs leave\.'
        Get-AcrossText | Should -Not -Match 'mark it in the list'
    }
}

Describe 'Step 16: when a move that was cut off is settled' {
    BeforeEach { Reset-Across }

    # Given a VM that a cut-off run shut down; When a second run moves it and the start is answered no, or its new role is;
    # Then the end of that run says that it is still off (or without care) and its row reads GAPS, and the next scan and
    # the first page still name it; and Given the start is answered yes; Then nothing more is said; So that a VM that only
    # the wizard turned off is not forgotten on its new cluster; As measured by the lines, the row and the first page.
    It 'S-ACROSS-54: a VM that a second run moved and left off stays named until it runs' {
        $off = 'still off: it ran until the run of 2026-12-20T10:00:00Z was cut off'
        foreach ($case in @(@{ Answers = @('y', 'n', 'n'); End = $off; Left = 'it is off \(it ran before\)\.' },
                @{ Answers = @('n', 'y', 'n'); End = 'WITHOUT the care of AZL-NEW'; Left = 'it has no cluster role in AZL-NEW\.' })) {
            Reset-Across
            Set-HVAcrossCutOff -NoFiles
            $global:HVAcross.Mark = @('APP-VM-01')
            $run = Invoke-AcrossRun -Answers (@('', 'y', 'y') + $case.Answers)
            Get-AcrossText | Should -Match "APP-VM-01 \(now on AZN-01\): moved by copy \(it was off\).*; it is $($case.End)"
            @($run.Rows | Where-Object { $_.Id -eq '16.4' })[0].Result | Should -Be 'GAPS'
            Get-AcrossFirstPage | Should -Match 'broken off: the move of APP-VM-01 did not end'
            $global:HVAcross.Mark = @()
            $null = Invoke-AcrossRun -Answers '', 'y'
            Get-AcrossText | Should -Match "WARN $script:Began It is on AZN-01 now: $($case.Left)"
        }
        Reset-Across
        Set-HVAcrossCutOff -NoFiles
        $global:HVAcross.Mark = @('APP-VM-01')
        $null = Invoke-AcrossRun -Answers '', 'y', 'y', 'y', 'y', 'yes'
        Get-AcrossText | Should -Not -Match 'still off'
        Get-AcrossFirstPage | Should -Not -Match 'broken off'
    }

    # Given a VM that was deleted after its move was cut off; When the step runs; Then it says that the VM is found nowhere
    # and where its files may lie, and asks whether the move is settled; and after a yes its entry is closed, no run and no
    # first page names it again; and after Enter it stays open; So that a warning that is no longer needed can be ended, and
    # by nobody but a person; As measured by the question, the lines and the record.
    It 'S-ACROSS-55: a move of which only a person can say that it is settled is closed by an answer' {
        Set-HVAcrossCutOff -NoFiles
        $global:HVAcross.Rows = @($global:HVAcross.Rows | Where-Object { $_.name -ne 'APP-VM-01' })
        $null = Invoke-AcrossRun -Answers '', 'y'
        Get-AcrossText | Should -Match ("WARN $script:Began It is found neither on this server nor on a usable node now\. INFO It was deleted, or it was " +
            'moved to a place that this step does not ask\. Its files may lie in ')
        Get-AcrossAsked | Should -Match 'Is the move of APP-VM-01 that began on 2026-12-20T10:00:00Z settled as it is\?'
        Get-AcrossResults | Should -BeExactly 'started'
        $run = Invoke-AcrossRun -Answers 'y', 'y'
        Get-AcrossResults | Should -BeExactly 'cut off; settled by an answer: It is found neither on this server nor on a usable node now'
        $run.Rows[0].Detail | Should -Not -Match 'an earlier move did not end'
        Get-AcrossFirstPage | Should -Not -Match 'broken off'
        $null = Invoke-AcrossRun -Answers 'y'
        Get-AcrossText | Should -Not -Match 'earlier run began'
    }

    # Given a window that was closed at the question about the old disk files: the VM runs on the new cluster with its role;
    # When the step runs; Then the entry is closed and names the old disk files that are still on the old node, or says
    # where they may lie when the entry is one of version 2.7.0, which does not name them; and none when they are gone; So
    # that nobody is told that nothing is left while a whole copy lies there; As measured by the line and the record.
    It 'S-ACROSS-56: old disk files are named when the entry of a VM that has moved is closed' {
        foreach ($case in @(@{ Disks = @($script:Disk); There = $true }, @{ Disks = @($script:Disk); There = $false }, @{ Disks = @(); There = $true })) {
            Reset-Across
            Set-AcrossReached
            $entry = New-HVAcrossStarted
            $entry.disks = @($case.Disks)
            if ($case.Disks.Count -eq 0) { $entry.Remove('group') }
            Save-HVAcrossMoves -Moves @($entry)
            if ($case.There) { $global:HVAcross.Old[$script:Disk] = [int64]21474836480 }
            $null = Invoke-AcrossRun -Answers 'y'
            $text = Get-AcrossText
            $named = ($case.There -and $case.Disks.Count -gt 0)
            $text | Should -Match "WARN $script:Began It is on AZN-01 now, and nothing (else )?of that move is left: its entry in the record is closed\."
            $free = "Its old disk files are still on AZL-N1: $([regex]::Escape($script:Disk))\. No VM of AZL-OLD uses them\. Delete them once"
            ($text -match $free) | Should -Be $named
            ($text -match "Its old disk files may still lie in $([regex]::Escape($script:Folder)) on AZL-N1") | Should -Be ($case.Disks.Count -eq 0)
            @(@(Get-HVAcrossRecord)[0].kept).Count | Should -Be ([int]$named)
            $end = 'cut off; nothing of it is left: it is on AZN-01; to be set again on its role by hand: '
            if ($named) { $end = "cut off once it was moved: it is on AZN-01; its old disk files stay on AZL-N1: $script:Disk; to be set again on " }
            $old = "cut off once it was moved: it is on AZN-01; its old disk files may still lie in $script:Folder on AZL-N1; only "
            if ($case.Disks.Count -eq 0) { $end = $old }
            Get-AcrossResults | Should -Match "^$([regex]::Escape($end))"
        }
    }

    # Given the record cannot be written; When nothing is left of a move that was cut off; Then the line does not say that
    # its entry is closed; So that no line says what did not happen; As measured by the lines.
    It 'S-ACROSS-57: a record that cannot be written is not called closed' {
        Set-AcrossReached
        Save-HVAcrossMoves -Moves @(New-HVAcrossStarted)
        Mock Save-AcrossRecord { throw 'Access to the path is denied.' }
        $null = Invoke-AcrossRun -Answers '', 'y'
        Get-AcrossText | Should -Match "still says 'started'\. WARN $script:Began It is on AZN-01 now, .*: its entry in the record stays open\."
        Get-AcrossText | Should -Not -Match 'is closed'
    }
}

Describe 'Step 16: the role in an entry of version 2.7.0' {
    BeforeEach { Reset-Across }

    # Given an entry of version 2.7.0, which holds the name of the role and not what it carried; When the VM is not moved
    # and is put back, or is moved; Then its role gets that name, no line says what it carried as if that were known, and
    # the new entry holds the name; So that a role is not named after its VM by mistake, and nothing is made up; As
    # measured by the calls, the lines and the record.
    It 'S-ACROSS-58: a role of which only the name is known gets that name back, and nothing is made up' {
        foreach ($fails in 'the disk is full', '') {
            Reset-Across
            Set-HVAcrossCutOff -NoFiles
            $global:HVAcross.Mark = @('APP-VM-01')
            $global:HVAcross.CopyFails = $fails
            $entry = New-HVAcrossStarted
            $entry.Remove('group'); $entry.role = 'PAYROLL-ROLE'
            Save-HVAcrossMoves -Moves @($entry)
            $null = Invoke-AcrossRun -Answers '', 'y', 'y', 'y', 'y', 'yes'
            $on = 'AZL-NEW'
            if ($fails) { $on = 'AZL-OLD' }
            @($global:HVAcross.Calls) | Should -Contain "role-on $on PAYROLL-ROLE"
            $text = Get-AcrossText
            $text | Should -Match 'What its old role carried is not in the record: only its name was noted\.'
            $text | Should -Match 'to be set again on its role by hand: priority, preferred owners, anti-affinity and failover settings, when '
            $text | Should -Not -Match 'That role carried|priority [^,]*\(0\)'
            $second = @(Get-HVAcrossRecord)[1]
            "$($second.role)|$($second.group)|$(@($second.disks) -join ',')" | Should -BeExactly "PAYROLL-ROLE||$script:Disk"
        }
    }
}
