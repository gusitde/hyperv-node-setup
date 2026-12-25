# Step 16 of chapter 2 for real, when a server goes over from the cluster that the VMs leave to the one that takes them while a run waits, or
# went over before it: what is deleted, and what a person is told to do (S-ACROSS-125 to -129, -138, -139, -141). The stand-ins: Extra.Across.ps1,
# Extra.AcrossCut.ps1 and Extra.AcrossTwin.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Folder = 'C:\ClusterStorage\UserStorage_1\APP-VM-01'
    $script:Disk = "$($script:Folder)\Virtual Hard Disks\APP-VM-01.vhdx"
    $script:Look = 'once you have seen the VM work, through a node that AZL-OLD shows as up, and not through AZL-N3'
}
AfterAll {
    foreach ($name in 'HVAcross', 'HVTwinLook', 'HVTwinJoined', 'HVMuteCluster', 'HVGoneCase') {
        Remove-Variable -Name $name -Scope Global -ErrorAction SilentlyContinue
    }
    Restore-HVEnvironment
}

Describe 'Step 16: nothing is deleted on a server that went over to the other cluster' {
    # Given APP-VM-01, which is off, was moved from AZL-N3 of AZL-OLD to AZN-01, and task V.7 asks for the typed word; When AZL-N3 is installed
    # again and joins AZL-NEW under its old name before the word is typed, whether AZL-OLD lists it no more, lists it as down, or does not
    # answer any more, or When that server does not say whose node it is; Then nothing is deleted there, the task says why, and the
    # record names AZL-OLD as the place of the old files; and without any of that the old file is deleted; So that the path of an old file
    # never leads to the disk that the VM runs on; As measured by the deletes, the lines and the record.
    It 'S-ACROSS-125: an old disk file is deleted only on a server that says itself that it is a node of the old cluster' {
        $over = 'AZL-N3 is a node of AZL-NEW now, and not of AZL-OLD\. Nothing was deleted'
        $cases = @(@{ Name = 'none'; Then = { } }, @{ Name = 'left'; Then = { Move-HVTwinOver }; Say = $over },
            @{ Name = 'down'; Then = { Move-HVTwinOver -Listed }; Say = $over },
            @{ Name = 'cluster mute'; Then = { Move-HVTwinOver; $global:HVMuteCluster = 'AZL-OLD' }; Say = "before the delete: $over" },
            @{ Name = 'server mute'; Then = { $global:HVAcross.Refuse += 'AZL-N3.CORP.EXAMPLE' }
                Say = 'before the delete: AZL-N3 did not say which cluster it is a node of now \(.*0x80090322.*\)\. Nothing was deleted' })
        foreach ($case in $cases) {
            Reset-HVTwinSource -Off
            $global:HVMuteCluster = ''
            Mock Get-ClusterNode {
                if ("$Cluster" -eq $global:HVMuteCluster) { throw 'The RPC server is unavailable.' }
                Get-HVAcrossStates -Cluster "$Cluster"
            }
            Set-HVTwinFiles -At 2 -Then $case.Then
            $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'n', 'yes'
            $text = Get-HVAcrossText
            $because = "$($case.Name): $text"
            $deleted = @(@($global:HVAcross.Calls) -like 'delete *')
            if (-not $case.Say) { $deleted | Should -Be @("delete the disk of AZL-OLD at $($script:Disk)") -Because $because; continue }
            $deleted.Count | Should -Be 0 -Because $because
            $text | Should -Match $case.Say -Because $because
            Get-HVAcrossResults | Should -BeLike "*; its old disk files stay on AZL-OLD: $($script:Disk)*" -Because $because
        }
    }

    # Given APP-VM-01 was moved from AZL-N3 of AZL-OLD to AZN-01, and that server goes over to AZL-NEW before task V.7 begins; When task V.7 comes;
    # Then it is left out and says whose node the server is now, nobody is asked for a yes, and nothing is deleted; So that no question offers
    # to delete a file of the new cluster; As measured by the line, the questions and the deletes.
    It 'S-ACROSS-126: task V.7 does not ask for the files on a server that is a node of the new cluster by then' {
        Reset-HVTwinSource
        Set-HVTwinFiles
        Mock Add-ClusterVMRole {
            [void]$global:HVAcross.Calls.Add("role-on $Cluster $Name")
            $global:HVAcross.Roles['AZL-NEW'][$Id] = $Name
            Move-HVTwinOver
        }
        $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        $text = Get-HVAcrossText
        $text | Should -Match 'V\.7 The old disk files: not done, AZL-N3 is a node of AZL-NEW now, and not of AZL-OLD: nothing is deleted there'
        Get-HVAcrossAsked | Should -Not -Match 'Delete the old disk files of APP-VM-01'
        @(@($global:HVAcross.Calls) -like 'delete *').Count | Should -Be 0
        Get-HVAcrossResults | Should -BeLike "moved by copy*; its old disk files stay on AZL-OLD: $($script:Disk)*"
    }
}

Describe 'Step 16: nobody is sent for old files to a server that went over' {
    # Given a move from AZL-N3 of AZL-OLD, which is up, that was cut off once the VM had reached AZN-01; When AZL-N3 goes over to AZL-NEW between
    # the scan and task 16.4; Then the files are not named any more, and the step says that this server was not asked; and When it goes over while a
    # later open move is read, listed as down by AZL-OLD or not at all; Then the files are said to be on AZL-OLD, to be deleted through a node that is
    # up there, and not through that server; So that nobody deletes the disk that the VM runs on by hand; As measured by what is said after that.
    It 'S-ACROSS-127: task 16.4 does not offer the disk of the VM as an old one once its server went over' {
        Reset-HVTwin -New 'AZN-01'
        Set-HVAcrossState -Node 'AZL-N3' -State 'Up'
        Set-HVTwinReached -On 'AZN-01'
        $global:HVAcross.Roles['AZL-NEW'] = @{}
        Set-HVTwinFiles
        Mock Show-ReportPages { Move-HVTwinOver; Write-Line 'INFO' 'IT WENT OVER NOW' }
        $null = Invoke-HVAcrossRun -Answers 'n', 'y'
        $before, $after = (Get-HVAcrossText) -split 'IT WENT OVER NOW'
        $before | Should -Match 'Its old disk files are still on AZL-N3: .* No VM of AZL-OLD uses them\. Delete them once'
        $after | Should -Match 'An earlier run began to move APP-VM-01 from AZL-N3 of AZL-OLD to AZN-01'
        $after | Should -Not -Match 'Delete them once|are still on AZL-N3' -Because $after
        $after | Should -Match 'its cluster lists it no more' -Because $after
        foreach ($case in @{ Then = { Move-HVTwinOver }; Why = 'lists that server no more' },
            @{ Then = { Move-HVTwinOver -Listed }; Why = 'shows that server as down' }) {
            Reset-HVTwin -New 'AZN-01'
            Set-HVAcrossState -Node 'AZL-N3' -State 'Up'
            Set-HVTwinReached -On 'AZN-01'
            Set-HVTwinFiles
            $first, $second = (New-HVAcrossStarted), (New-HVAcrossStarted)
            $first.fromNode = 'AZL-N3'; $first.disks = @($script:Disk)
            $second.id = '22222222-2222-4222-8222-222222222222'; $second.name = 'APP-VM-02'
            Save-HVAcrossMoves -Moves @($first, $second)
            $global:HVTwinJoined = @{ From = Get-AcrossCluster -Name 'AZL-OLD'; To = Get-AcrossCluster -Name 'AZL-NEW'; Over = $case.Then }
            Set-AcrossNames -Scan $global:HVTwinJoined
            Mock Find-MoveVM {
                if ("$Id" -like '2222*') { & $global:HVTwinJoined.Over; Read-AcrossStates -Scan $global:HVTwinJoined }
                Find-HVAcrossVm -Id $Id -Nodes $Nodes
            }
            Get-AcrossOldSaid -Now @(Read-AcrossLeft -Scan $global:HVTwinJoined)[0] | Should -BeExactly ("Its old disk files are still on AZL-OLD: " +
                "$($script:Disk). No VM of AZL-OLD uses them. Delete them $($script:Look): AZL-OLD $($case.Why).")
        }
    }

    # Given a move from AZL-N3 of AZL-OLD that was cut off once the VM had reached AZL-NEW; When AZL-OLD shows that server as down, lists it no more,
    # or it is proven to be a server of AZL-NEW by now, under any name; Then the old files are said to be on AZL-OLD, to be looked at through a node that is
    # up there, and not through that server, with the reason; and a move whose record does not name the files says the same of their folder; So that
    # nobody looks at a path on a server where it is another file; As measured by the sentences and the record.
    It 'S-ACROSS-128: old files of a server that is gone are looked for on its cluster, not on that server' {
        $cases = @(@{ New = @('AZL-N3'); On = 'AZL-N3'; Say = @('y'); Known = $true; Why = 'that server is AZL-N3 of AZL-NEW by now' },
            @{ New = @('AZN-01', 'AZN-02'); On = 'AZN-01'; Say = @('1', 'y'); Known = $true; Why = 'that server is AZN-02 of AZL-NEW by now' },
            @{ New = @('AZL-N3'); On = 'AZL-N3'; Say = @('y'); Old = @('AZL-N1', 'AZL-N2'); Why = 'AZL-OLD lists that server no more' })
        foreach ($case in $cases) {
            $world = @{ New = $case.New }
            if ($case.Old) { $world.Old = $case.Old }
            if ($case.Known) { $world.OldTags = @{ 'AZL-N3' = 'ABC1233' }; $world.NewTags = @{ $case.New[-1] = 'ABC1233' } }
            Reset-HVTwin @world
            Set-HVTwinReached -On $case.On
            $null = Invoke-HVAcrossRun -Answers $case.Say
            $text = Get-HVAcrossText
            $text | Should -Match ([regex]::Escape("may still be on AZL-OLD: $($script:Disk). Look there $($script:Look): $($case.Why).")) -Because $case.Why
            Get-HVAcrossResults | Should -BeLike "*its old disk files stay on AZL-OLD: $($script:Disk)*" -Because $case.Why
        }
        $now = New-HVTwinOpen -At 'destination' -Nodes 'AZL-N3'
        $now.Lost = 'AZL-OLD shows that server as down'
        Get-AcrossOldSaid -Now $now | Should -BeExactly ("Its old disk files may still lie in $($script:Folder) on AZL-OLD: look there $($script:Look): " +
            'AZL-OLD shows that server as down.')
        Get-AcrossLeftResult -Now $now -Kept @() | Should -BeLike "*; its old disk files may still lie in $($script:Folder) on AZL-OLD"
    }

    # Given APP-VM-01 had lost its cluster role and was off on AZL-N3 of AZL-OLD when the run that moved it was cut off, and that server was installed
    # again since; When the step scans; Then it says that the list which named the VM is gone with the system of that server, where its files are,
    # and through which nodes, and not that it was deleted or moved; nobody is asked whether that move is settled while AZL-OLD still lists the
    # server, which is AZL-N3 of AZL-NEW by now; So that a VM that nobody names any more is not given up; As measured by the lines, the
    # questions and the record.
    It 'S-ACROSS-129: a VM that was lost with the system of a freed server is not called deleted' {
        foreach ($known in $true, $false) {
            if ($known) { Reset-HVTwinKnown } else { Reset-HVTwin -Old 'AZL-N1', 'AZL-N2' }
            $global:HVAcross.Rows = @($global:HVAcross.Rows[1])
            $global:HVAcross.Roles['AZL-OLD'] = @{}
            $global:HVAcross.Mark = @()
            $entry = New-HVAcrossStarted
            $entry.fromNode = 'AZL-N3'; $entry.toNode = 'AZL-N3'; $entry.disks = @($script:Disk)
            Save-HVAcrossMoves -Moves @($entry)
            $null = Invoke-HVAcrossRun -Answers 'n', 'y', 'y'
            $text = Get-HVAcrossText
            $why = 'AZL-OLD lists that server no more'
            if ($known) { $why = 'that server is AZL-N3 of AZL-NEW by now' }
            $text | Should -Match "It was on AZL-N3 of AZL-OLD when that run was cut off, and $why\. Unless somebody deleted or moved it" -Because $text
            $text | Should -Match "look in $([regex]::Escape($script:Folder)) on AZL-OLD, through a node that it shows as up, or in .* on AZL-N3 of AZL-NEW\."
            $text | Should -Not -Match 'It was deleted, or it was moved'
            ((Get-HVAcrossAsked) -match 'Is the move of APP-VM-01 that began on') | Should -Be (-not $known)
            Get-HVAcrossResults | Should -BeExactly 'started'
        }
    }

    # Given a run that stays open after its scan, and an open move whose VM is on AZN-01 and whose old disk file was on AZL-N3; When AZL-N3 goes
    # over to AZL-NEW before task 16.4 reads that move, whether AZL-OLD still says its nodes then or not; Then nobody is told to delete a
    # file there: while AZL-OLD does not answer, the files count as not looked at, and are named on AZL-OLD, through a node that it shows as
    # up; and When AZL-N3 stayed; Then the sentence with the delete stands; So that a person never deletes the disk that the VM runs on; As
    # measured by the lines.
    It 'S-ACROSS-138: the old files of an open move are offered for deletion only on a server that says itself whose node it is' {
        foreach ($case in @{ Over = $true; Mute = $true }, @{ Over = $true; Mute = $false }, @{ Over = $false; Mute = $true },
            @{ Over = $false; Mute = $false }) {
            Reset-HVTwin -New 'AZN-01'
            $global:HVMuteCluster = ''
            Mock Get-ClusterNode {
                if ("$Cluster" -eq $global:HVMuteCluster) { throw 'The RPC server is unavailable.' }
                Get-HVAcrossStates -Cluster "$Cluster"
            }
            Set-HVAcrossState -Node 'AZL-N3' -State 'Up'
            Set-HVTwinReached -On 'AZN-01'
            $global:HVAcross.Roles['AZL-NEW'] = @{}
            Set-HVTwinFiles
            $global:HVGoneCase = $case
            Mock Show-ReportPages {
                if ($global:HVGoneCase.Over) { Move-HVTwinOver }
                if ($global:HVGoneCase.Mute) { $global:HVMuteCluster = 'AZL-OLD' }
                Write-Line 'INFO' 'NOW'
            }
            $null = Invoke-HVAcrossRun -Answers 'n', 'y'
            $after = ((Get-HVAcrossText) -split 'INFO NOW')[1]
            $because = "over $($case.Over), mute $($case.Mute): $after"
            $still = 'are still on AZL-N3: .* No VM of AZL-OLD uses them\. Delete them once you have seen the VM work\.'
            if (-not $case.Over) { $after | Should -Match $still -Because $because; continue }
            $after | Should -Not -Match 'Delete them' -Because $because
            if (-not $case.Mute) { continue }
            $after | Should -Match "Its old disk files could not be looked at, and may still be on AZL-OLD: .*\. Look there $($script:Look): " -Because $because
        }
    }

    # Given the same, with the VM settled on AZN-01 in another folder, so that nothing lies under the path of the old file on AZL-N3 of AZL-NEW;
    # When task 16.4 reads that move while AZL-OLD does not answer; Then the old file still has its line, on AZL-OLD, and the entry of the move
    # stays open; So that files on the old cluster are not lost from sight because another server does not have them; As measured by the
    # lines and the record.
    It 'S-ACROSS-141: an old file is not called gone because the server that bears the old name does not have it' {
        Reset-HVTwin -New 'AZN-01'
        $global:HVMuteCluster = ''
        Mock Get-ClusterNode {
            if ("$Cluster" -eq $global:HVMuteCluster) { throw 'The RPC server is unavailable.' }
            Get-HVAcrossStates -Cluster "$Cluster"
        }
        Set-HVAcrossState -Node 'AZL-N3' -State 'Up'
        Set-HVTwinReached -On 'AZN-01'
        $global:HVAcross.Roles['AZL-NEW'] = @{}
        $global:HVGoneCase = 'there'
        Mock Get-MoveKeptFile { @{ Path = "$Path"; Open = "$Path"; State = $global:HVGoneCase; Bytes = [int64]21474836480 } }
        Mock Show-ReportPages {
            Move-HVTwinOver
            $global:HVMuteCluster = 'AZL-OLD'
            $global:HVGoneCase = 'gone'
            $global:HVAcross.Roles['AZL-NEW'] = @{ '11111111-1111-4111-8111-111111111111' = 'APP-VM-01' }
            Write-Line 'INFO' 'NOW'
        }
        $null = Invoke-HVAcrossRun -Answers 'n', 'y', 'y'
        $after = ((Get-HVAcrossText) -split 'INFO NOW')[1]
        $after | Should -Match "Its old disk files could not be looked at, and may still be on AZL-OLD: .*\. Look there $($script:Look): " -Because $after
        Get-HVAcrossResults | Should -Not -Match 'nothing of it is left'
    }

    # Given AZL-N3 was down when task V.7 asked for the typed word, and the question named it as a risk; When it is up right before the delete and
    # does not say what its VMs use; Then nothing is deleted, for that is another risk than the one that was answered; and When it is still
    # down, or AZL-OLD lists it no more; Then the old file is deleted; So that a yes counts for what it was given for; As measured by the deletes.
    It 'S-ACROSS-139: a server that was down at the question and is up and silent at the delete is a new risk' {
        $silent = { Set-HVAcrossState -Node 'AZL-N3' -State 'Up'; $global:HVAcross.Mute += 'AZL-N3' }
        foreach ($case in @{ Then = $silent; Deleted = 0 }, @{ Then = { Remove-HVTwinNode -Cluster 'AZL-OLD' -Name 'AZL-N3' }; Deleted = 1 },
            @{ Then = { }; Deleted = 1 }) {
            Reset-HVTwin -New 'AZN-01'
            Set-HVTwinFiles -At 2 -Then $case.Then
            $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
            @(@($global:HVAcross.Calls) -like 'delete *').Count | Should -Be $case.Deleted -Because "$($case.Then): $(Get-HVAcrossText)"
        }
    }
}
