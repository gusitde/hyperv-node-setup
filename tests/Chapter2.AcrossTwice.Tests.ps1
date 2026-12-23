# Step 16 of chapter 2 for real, part 13 (S-ACROSS-59 to -64, and -71): one VM never runs twice, from the third review of 23
# December 2026. Only the nodes that take part in a move were asked where a VM is: a VM that lay, and ran, on a paused node was
# offered again and started a second time. The stand-ins: Helpers/Extra.Across.ps1 and Extra.AcrossCut.ps1. Fictional names
# only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Two = '22222222-2222-4222-8222-222222222222'
    $script:Folder = 'C:\ClusterStorage\UserStorage_1\APP-VM-01'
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
    # AZL-NEW has two nodes: AZN-02 takes the VMs when AZN-01 takes no part.
    function script:Reset-Across {
        Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks
        $global:HVAcross.Clusters['AZL-NEW'] = New-HVAcrossCluster -Name 'AZL-NEW' -Nodes 'AZN-01', 'AZN-02'
        $global:HVAcross.Mark = @('APP-VM-01')
    }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: a VM of a move that was cut off is looked for on every node' {
    BeforeEach { Reset-Across }

    # Given a run was cut off once APP-VM-01 was registered on AZN-01 and before it was taken off AZL-N1, somebody started it on
    # AZN-01, and that node is paused now; When the step runs; Then it says that the VM is on both nodes and that the files on
    # AZN-01 are its own, prints no command that starts it, does not offer it, does not ask whether the move is settled, and
    # changes nothing; So that one VM never runs twice; As measured by the lines, the questions and the changes.
    It 'S-ACROSS-59: a VM that also runs on a paused node is found there, and is neither offered nor started' {
        Set-HVAcrossCutOff
        $global:HVAcross.Rows += (New-HVAcrossRow -Name 'APP-VM-01' -Id $script:One -On 'AZN-01')
        Set-HVAcrossState -Node 'AZN-01' -State 'Paused'
        $null = Invoke-AcrossRun -Answers 'y'
        $text = Get-AcrossText
        $text | Should -Match "WARN $script:Began It is on AZL-N1 and on AZN-01 now\. INFO Look at each of them before one is started"
        $own = "INFO The files in $([regex]::Escape($script:Folder)) belong to the VM that is registered in AZL-NEW: they are no part of a copy\."
        $text | Should -Match $own
        $text | Should -Match 'INFO APP-VM-01 on AZL-N1: a run of this step began to move it .*: it is on AZL-N1 and on AZN-01 now\. Look at it before'
        $text | Should -Not -Match 'Start-VM|a part of its copy|To move it now'
        Get-AcrossAsked | Should -Not -Match 'Is the move of APP-VM-01'
        @($global:HVAcross.Calls).Count | Should -Be 0
        Get-AcrossResults | Should -BeExactly 'started'
    }

    # Given such a move, and one of its two nodes is down, could not be read, or is paused and does not answer; When the step
    # runs; Then it says where the VM is and that nobody knows whether it is on that node, with the reason, prints no command
    # that starts it, does not offer it, and keeps the entry; a node that is down or could not be read is not asked at all; and
    # an answer that the move is settled goes into the record with these words; So that what is not known is never taken for
    # "not there"; As measured by the lines, the reads, the changes and the record.
    It 'S-ACROSS-60: a node that was not asked keeps such a move open, and is named with its reason' {
        $cases = @(@{ State = 'Down'; Why = 'its cluster shows it as down' }, @{ State = 'Up'; Why = 'it could not be read \(Access is denied\.\)' },
            @{ State = 'Paused'; Why = 'its cluster shows it as paused' })
        foreach ($case in $cases) {
            foreach ($node in 'AZN-01', 'AZL-N1') {
                Reset-Across
                Set-HVAcrossCutOff -NoFiles
                $at = 'AZL-N1'
                if ($node -eq 'AZL-N1') { $at = 'AZN-01'; @($global:HVAcross.Rows)[0].computer = $at }
                Set-HVAcrossState -Node $node -State $case.State
                if ($case.State -eq 'Up') { $global:HVAcross.Unknown = @($node) }
                $global:HVAcross.Mute = @($node)
                $null = Invoke-AcrossRun -Answers '', 'y'
                $because = "$node $($case.State)"
                $text = Get-AcrossText
                $dark = "whether it is on $node is not known \($($case.Why)\)"
                # the folder of the copy is on AZN-01: when that node was not asked, it was not looked at either
                $blind = ''
                if ($at -eq 'AZL-N1') { $blind = "; $([regex]::Escape($script:Folder)) on AZN-01 could not be looked at for a part of its copy" }
                $again = 'INFO Start this step again when every computer answers\.'
                $text | Should -Match "WARN $script:Began It is on $at now: .*$dark$blind\. $again" -Because $because
                $text | Should -Not -Match 'Start-VM|To move it now' -Because $because
                $kept = ($text -match "did not end: it is on AZL-N1 now; $dark\. Look at it before it is moved again")
                $kept | Should -Be ($at -eq 'AZL-N1') -Because $because
                @($global:HVAcross.Calls).Count | Should -Be 0 -Because $because
                Get-AcrossResults | Should -BeExactly 'started' -Because $because
                ($global:HVAcross.Searched -contains $node) | Should -Be ($case.State -eq 'Paused') -Because $because
                $null = Invoke-AcrossRun -Answers 'y', 'n'
                Get-AcrossResults | Should -Match "^cut off; settled by an answer: It is on $at now: .*$dark$blind$" -Because $because
            }
        }
    }

    # Given such a move, and APP-VM-01 lies off on AZL-N1, which is paused now; When the step runs; Then it finds the VM there,
    # says that it is off and without its role, with the commands, and that it can be moved once that node takes part again; and
    # it does not say that the VM was deleted, nor points to a list that does not hold it; So that a VM that is down is found
    # wherever it lies; As measured by the lines.
    It 'S-ACROSS-61: a VM that lies off on a paused node is found, with the way to move it' {
        Set-HVAcrossCutOff
        Set-HVAcrossState -Node 'AZL-N1' -State 'Paused'
        $null = Invoke-AcrossRun -Answers '', 'y'
        $text = Get-AcrossText
        $text | Should -Match "WARN $script:Began It is on AZL-N1 now: $script:Off; a part of its copy lies in "
        $text | Should -Match ('INFO To move it now: delete the part of its copy in .* first \(.*\), then start this step again once AZL-N1 takes part in it ' +
            '\(its cluster shows it as paused\)\.')
        $text | Should -Match 'INFO To leave it on AZL-N1: Start-VM '
        $text | Should -Not -Match 'It was deleted|mark it in the list'
    }

    # Given such a move, and AZN-01 is up and does not answer on TCP 445; When the step runs; Then that node is asked for the VM
    # all the same, the VM is said to be off on AZL-N1 with the commands, and the folder of the copy is said not to be looked at,
    # with no read of it; So that a closed port neither hides a VM nor holds the step; As measured by the lines and the reads.
    It 'S-ACROSS-71: a node whose files cannot be reached is asked for the VM, and its folder is not waited for' {
        Set-HVAcrossCutOff
        $global:HVAcross.Mark = @()
        $global:HVAcross.Closed445 = @('AZN-01')
        $null = Invoke-AcrossRun -Answers '', 'y'
        $text = Get-AcrossText
        $text | Should -Match ("WARN $script:Began It is on AZL-N1 now: $script:Off; $([regex]::Escape($script:Folder)) on AZN-01 could not be looked at " +
            'for a part of its copy\. INFO To move it now: mark it in the list\. INFO To leave it on AZL-N1: Start-VM ')
        $global:HVAcross.Searched | Should -Contain 'AZN-01'
        Should -Invoke Get-NodeFolderFiles -Times 0 -Exactly -ParameterFilter { $Fqdn -eq 'azn-01.corp.example' }
    }
}

Describe 'Step 16: the tasks of one VM say which nodes were not asked for it' {
    BeforeEach { Reset-Across; $global:HVAcross.Mark = @('APP-VM-02') }

    # Given AZL-N1 is down, or is paused and does not answer, and no move was cut off; When APP-VM-02 is moved; Then its check,
    # its move and task V.5 name the node that was not asked, no line says that the VM is on no node of AZL-OLD any more, and
    # the question that starts it carries that risk; and with every node answering, a paused one too, none of this is said; So
    # that "alone" is said only of what was looked at; As measured by the lines and the text of the question.
    It 'S-ACROSS-62: a node that was not asked is named by the check, the move, the last look and the start of the VM' {
        foreach ($case in @(@{ State = 'Down'; Mute = $false }, @{ State = 'Paused'; Mute = $true }, @{ State = 'Paused'; Mute = $false })) {
            Reset-Across
            $global:HVAcross.Mark = @('APP-VM-02')
            Set-HVAcrossState -Node 'AZL-N1' -State $case.State
            if ($case.Mute) { $global:HVAcross.Mute = @('AZL-N1') }
            $null = Invoke-AcrossRun -Answers '1', 'y', 'y', 'y', 'y', ''
            $text = Get-AcrossText
            $dark = ($case.State -eq 'Down' -or $case.Mute)
            $why = "\(its cluster shows it as $($case.State.ToLowerInvariant())\)"
            $named = "not looked at: AZL-N1 $why"
            ($text -match "OK checked: nothing stops the move of APP-VM-02 to AZN-01 of AZL-NEW: [^;]*; $named") | Should -Be $dark
            ($text -match "OK checked: APP-VM-02 is on AZN-01 alone, [^;]*; it was away for 01:35; $named") | Should -Be $dark
            ($text -match "OK checked: APP-VM-02 is on AZN-01 of AZL-NEW alone, .*; it is on no other node that was asked; $named") | Should -Be $dark
            ($text -match 'it is on no node of AZL-OLD any more') | Should -Be (-not $dark)
            ((Get-AcrossAsked) -match "whether it is on AZL-N1 is not known ${why}: one VM must never run twice\.") | Should -Be $dark
            $text | Should -Match 'INFO APP-VM-02 \(now on AZN-01\): moved by copy'
        }
    }

    # Given a VM with the id of APP-VM-02 lies on AZL-N1, which is paused, and AZN-02 is down; When APP-VM-02 is marked; Then its
    # check names both places and stops the move, nothing is changed, and the line of the VM names the node that was not asked;
    # So that a second copy is not overlooked for its node is paused; As measured by the reason, the line and the changes.
    It 'S-ACROSS-63: the check finds a second copy on a paused node' {
        $global:HVAcross.Rows += (New-HVAcrossRow -Name 'APP-VM-02' -Id $script:Two -On 'AZL-N1' -State 'Off' -Clustered $false)
        Set-HVAcrossState -Node 'AZL-N1' -State 'Paused'
        Set-HVAcrossState -Node 'AZN-02' -State 'Down'
        $null = Invoke-AcrossRun -Answers 'y'
        Get-AcrossText | Should -Match 'WARN Stops the move: its id is found on AZL-N2 and AZL-N1: two copies of one VM must never run, so nothing is moved'
        Get-AcrossText | Should -Match ('WARN APP-VM-02 is on AZL-N2 and on AZL-N1; not looked at: AZN-02 \(its cluster shows it as down\)\. Look for it ' +
            'before anything else is done with it\.')
        @($global:HVAcross.Calls).Count | Should -Be 0
    }

    # Given a move that was cut off, of which the scan found the VM on AZL-N1 alone; When a paused node does not answer any more,
    # or somebody registers the copy on AZN-01, before the check of the VM runs; Then the check stops the move with that reason,
    # and does not say that the files on AZN-01 may be deleted; So that a VM whose first move is not settled is never moved on a
    # guess; As measured by the reasons and the changes.
    It 'S-ACROSS-64: what changes between the scan and the check of such a VM stops its move' {
        foreach ($case in 'silent', 'registered') {
            Reset-Across
            Set-HVAcrossCutOff
            Set-HVAcrossState -Node 'AZL-N2' -State 'Paused'
            $global:HVAcross.Then = $case
            Mock Get-ClusterNodeNow {
                $twin = New-HVAcrossRow -Name 'APP-VM-01' -Id '11111111-1111-4111-8111-111111111111' -On 'AZN-01' -State 'Off'
                if ($global:HVAcross.Then -eq 'silent') { $global:HVAcross.Mute = @('AZL-N2') }
                if ($global:HVAcross.Then -eq 'registered') { $global:HVAcross.Rows += $twin }
                $global:HVAcross.Then = ''
                ''
            }
            $null = Invoke-AcrossRun -Answers '', '1', 'y', '', ''
            $text = Get-AcrossText
            $silent = ($case -eq 'silent')
            ($text -match ('WARN Stops the move: the run of 2026-12-20T10:00:00Z was cut off while it moved this VM, and whether it is on AZL-N2 is ' +
                'not known \(its cluster shows it as paused\)')) | Should -Be $silent -Because $case
            ($text -match 'WARN Stops the move: its id is found on AZL-N1 and AZN-01') | Should -Be (-not $silent) -Because $case
            $text | Should -Match 'WARN Stops the move: the folder for it on AZN-01 is there already and holds files: '
            ($text -match 'when it was cut off: delete them there') | Should -Be $silent -Because $case
            @($global:HVAcross.Calls | Where-Object { $_ -like 'copy *' }).Count | Should -Be 0 -Because $case
        }
    }
}
