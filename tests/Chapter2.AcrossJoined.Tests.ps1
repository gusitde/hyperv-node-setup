# Step 16 of chapter 2 for real, when a server joins the other cluster under the name of a node that is known while a run waits, and when two
# servers of one name are both up (S-ACROSS-130 to -136). The stand-ins: Helpers/Extra.Across.ps1, Extra.AcrossCut.ps1 and
# Extra.AcrossTwin.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Disk = 'C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
}
AfterAll {
    foreach ($name in 'HVAcross', 'HVTwinLook', 'HVTwinJoined', 'HVTwinAsked', 'HVMuteCluster') {
        Remove-Variable -Name $name -Scope Global -ErrorAction SilentlyContinue
    }
    Restore-HVEnvironment
}

Describe 'Step 16: a server that joins under the name of a node that is known' {
    # Given a move from AZL-N3 of AZL-OLD to AZN-01 of AZL-NEW that was cut off, and AZL-OLD lists AZL-N3 no more; When a server of that name joins
    # AZL-NEW after the scan, and task 16.4 says the open move again; Then the move is said to be from AZL-N3 of AZL-OLD this time; and with
    # two open moves, When it joins while the second one is read, Then the first is said so too, and nothing is said of the servers of a move
    # between other clusters; So that nobody takes the server of AZL-NEW for the one that the VM left; As measured by the lines.
    It 'S-ACROSS-130: the end of an open move is named with its cluster as soon as a namesake has joined' {
        Reset-HVTwin -New 'AZN-01' -Old 'AZL-N1', 'AZL-N2'
        Set-HVTwinReached -On 'AZN-01'
        $global:HVAcross.Roles['AZL-NEW'] = @{}
        Mock Show-ReportPages { Add-HVTwinNode -Cluster 'AZL-NEW' -Name 'AZL-N3' }
        $null = Invoke-HVAcrossRun -Answers 'n', 'y'
        $of = 'began to move APP-VM-01 from (AZL-N3(?: of AZL-OLD)?) to AZN-01'
        $said = @([regex]::Matches((Get-HVAcrossText), $of) | ForEach-Object { $_.Groups[1].Value })
        $said | Should -Be @('AZL-N3', 'AZL-N3 of AZL-OLD') -Because (Get-HVAcrossText)
        Reset-HVTwin -New 'AZN-01' -Old 'AZL-N1', 'AZL-N2'
        $first = New-HVAcrossStarted
        $first.fromNode = 'AZL-N3'
        $second = New-HVAcrossStarted
        $second.id = '22222222-2222-4222-8222-222222222222'; $second.name = 'APP-VM-02'
        $other = New-HVAcrossStarted
        $other.id = '33333333-3333-4333-8333-333333333333'; $other.name = 'APP-VM-03'; $other.fromNode = 'AZL-N3'; $other.fromCluster = 'AZL-THIRD'
        Save-HVAcrossMoves -Moves @($first, $second, $other)
        Mock Find-MoveVM {
            if ("$Id" -like '2222*') { Add-HVTwinNode -Cluster 'AZL-NEW' -Name 'AZL-N3'; Read-AcrossStates -Scan $global:HVTwinJoined }
            Find-HVAcrossVm -Id $Id -Nodes $Nodes
        }
        $global:HVTwinJoined = @{ From = Get-AcrossCluster -Name 'AZL-OLD'; To = Get-AcrossCluster -Name 'AZL-NEW' }
        Set-AcrossNames -Scan $global:HVTwinJoined
        @(Read-AcrossLeft -Scan $global:HVTwinJoined | ForEach-Object { "$($_.Entry.name) $(Get-AcrossEnd -Now $_ -End 'From') $($_.Lost)" }) | Should -Be @(
            'APP-VM-01 AZL-N3 of AZL-OLD AZL-OLD lists that server no more', 'APP-VM-02 AZL-N1 ', 'APP-VM-03 AZL-N3 ')
    }

    # Given AZL-N3 of AZL-OLD is down since before the scan, and the question of task V.7 named as a risk that nobody knows what its VMs use; When a
    # server of that name joins AZL-NEW, or AZL-OLD lists its AZL-N3 no more, while that question waits; Then that risk is no new one: the old file is
    # deleted after the yes, and the VM after it is moved; and When another node goes down meanwhile, Then nothing is deleted; So that
    # a run of many VMs does not stop for what was known, and stops for what was not; As measured by the copies and the deletes.
    It 'S-ACROSS-131: a risk that the question named is no new one when its node has a namesake or is listed no more' {
        $cases = @(@{ Name = 'none'; Then = { } }, @{ Name = 'joined'; Then = { Add-HVTwinNode -Cluster 'AZL-NEW' -Name 'AZL-N3' } },
            @{ Name = 'listed no more'; Then = { Remove-HVTwinNode -Cluster 'AZL-OLD' -Name 'AZL-N3' } },
            @{ Name = 'both'; Then = { Move-HVTwinOver } }, @{ Name = 'another'; Then = { Set-HVAcrossState -Node 'AZL-N2' -State 'Down' }; Stops = $true })
        foreach ($case in $cases) {
            Reset-HVTwin -New 'AZN-01'
            $global:HVAcross.Mark = @('APP-VM-01', 'APP-VM-02')
            Set-HVTwinFiles -At 2 -Then $case.Then
            $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes', 'y', 'y', 'n', 'yes'
            $because = "$($case.Name): $(Get-HVAcrossText)"
            $calls = @($global:HVAcross.Calls)
            if ($case.Stops) {
                @($calls -like 'delete *').Count | Should -Be 0 -Because $because
                Get-HVAcrossText | Should -Match 'right before the delete: AZL-N2 did not say which VMs it has \(its cluster shows it as down\)\. Nothing'
                continue
            }
            @($calls -like 'copy *').Count | Should -Be 2 -Because $because
            @($calls -like 'delete *')[0] | Should -BeExactly "delete the disk of AZL-OLD at $($script:Disk)" -Because $because
        }
    }
}

Describe 'Step 16: the nodes as their clusters show them while the step runs' {
    # Given AZL-OLD showed AZL-N3 as down at the scan, and that server is proven to be AZN-01 of AZL-NEW by now, or is not; When AZL-OLD names no node at
    # all, lists AZL-N3 no more, or lists it as down again; Then a cluster that names none changes nothing, a node that is listed no more is said to
    # be so, and what is proven stays; So that the reason why a node was not asked is the one of now; As measured by the reasons and the nodes in use.
    It 'S-ACROSS-135: a node is what its cluster says of it now, and a cluster that names none changes nothing' {
        $down, $over = 'its cluster shows it as down', 'it is AZN-01 of AZL-NEW by now: both clusters name the service tag ABC1233 for it'
        foreach ($case in @{ Proven = $false; Why = $down; Then = 'its cluster lists it no more' }, @{ Proven = $true; Why = $over; Then = $over }) {
            Reset-HVTwinKnown -New 'AZN-01'
            Mock Get-ClusterNode { if ("$Cluster" -ne $global:HVMuteCluster) { Get-HVAcrossStates -Cluster "$Cluster" } }
            $global:HVMuteCluster = ''
            $scan = @{ From = Get-AcrossCluster -Name 'AZL-OLD'; To = Get-AcrossCluster -Name 'AZL-NEW' }
            if ($case.Proven) { Set-AcrossNow -Cluster $scan.From -Other $scan.To }
            $all = $global:HVAcross.Clusters['AZL-OLD']
            $nodes = @($all.Nodes)
            $steps = @(@{ Mute = 'AZL-OLD'; Nodes = $nodes; Why = $case.Why }, @{ Mute = ''; Nodes = $nodes[1, 2]; Why = $case.Then })
            if (-not $case.Proven) { $steps += @{ Mute = ''; Nodes = $nodes; Why = $down } }
            foreach ($step in $steps) {
                $global:HVMuteCluster = $step.Mute
                $all.Nodes = $step.Nodes
                Read-AcrossStates -Scan $scan
                "$($scan.From.Nodes[0].Own): $($scan.From.Nodes[0].Why)" | Should -BeExactly "AZL-N3: $($step.Why)"
                @(Get-AcrossUsable -Cluster $scan.From | ForEach-Object { $_.Name }) | Should -Be @('AZL-N1', 'AZL-N2') -Because $step.Why
            }
        }
    }

    # Given a server AZL-N5 joined one of the two clusters while the step ran, and is up or down since; When a server of that name joins the other
    # one too; Then the first goes on being called AZL-N5, and the one that joined last is called with its cluster; So that no node
    # changes its name while the step runs; As measured by the names.
    It 'S-ACROSS-136: a node that joined keeps its name when a namesake joins the other cluster later' {
        foreach ($order in @('AZL-NEW', 'AZL-OLD', 'Up'), @('AZL-NEW', 'AZL-OLD', 'Down'), @('AZL-OLD', 'AZL-NEW', 'Up'), @('AZL-OLD', 'AZL-NEW', 'Down')) {
            Reset-HVTwin -New 'AZN-01'
            $scan = @{ From = Get-AcrossCluster -Name 'AZL-OLD'; To = Get-AcrossCluster -Name 'AZL-NEW' }
            Set-AcrossNames -Scan $scan
            $of = @{ 'AZL-OLD' = $scan.From; 'AZL-NEW' = $scan.To }
            Add-HVTwinNode -Cluster $order[0] -Name 'AZL-N5'
            Read-AcrossStates -Scan $scan
            Set-HVAcrossState -Node 'AZL-N5' -State $order[2]
            Read-AcrossStates -Scan $scan
            Add-HVTwinNode -Cluster $order[1] -Name 'AZL-N5'
            Read-AcrossStates -Scan $scan
            "$($of[$order[0]].Nodes[-1].Name), $($of[$order[1]].Nodes[-1].Name)" | Should -BeExactly "AZL-N5, AZL-N5 of $($order[1])" -Because "$order"
        }
    }
}

Describe 'Step 17: a move of step 16 that did not end' {
    # Given an open move of step 16 from AZL-N3 of AZL-OLD to AZL-N3 of AZL-NEW, and one from AZL-N1 to AZN-01; When line T-6 of task 17.1 names them;
    # Then the first is said with both clusters, and the second as before; So that nobody reads it as a move of a server to itself; As
    # measured by the line.
    It 'S-ACROSS-132: line T-6 names the clusters of a move between two servers of one name' {
        Reset-HV; Install-HVMocks
        $twin = New-HVAcrossStarted
        $twin.fromNode = 'AZL-N3'; $twin.toNode = 'AZL-N3'
        $plain = New-HVAcrossStarted
        $plain.id = '22222222-2222-4222-8222-222222222222'; $plain.name = 'APP-VM-02'
        $files = @{ Moves = @{ Moves = @(); Copies = @() }; Across = @{ Moves = @($twin, $plain) }; MoveDoubts = @() }
        $line = Get-DownCheckMovesLine -Look @{ Files = $files }
        "$($line.Result)" | Should -BeExactly 'MISSING'
        $line.Found | Should -Match 'has not ended the move of APP-VM-01 from AZL-N3 of AZL-OLD to AZL-N3 of AZL-NEW, begun 2026-12-20T10:00:00Z'
        $line.Found | Should -Match 'has not ended the move of APP-VM-02 from AZL-N1 to AZN-01, begun'
    }
}

Describe 'Step 16: two servers of one name that are both up, each in a domain of its own' {
    # Given AZL-N3 of AZL-OLD (old.example) and AZL-N3 of AZL-NEW (corp.example), both up, and APP-VM-01 on the first; When it is moved to the
    # second; Then its role leaves AZL-OLD and is made in AZL-NEW, each cluster is asked for the state of 'AZL-N3', the name that it
    # knows, right before the move, the old file is looked at and deleted on the server of AZL-OLD, and the record holds that name for
    # both; So that a move between two namesakes is one like any other; As measured by the changes, the questions and the record.
    It 'S-ACROSS-133: a whole move between two servers of one name' {
        Reset-HVTwinUp
        $run = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        $text = Get-HVAcrossText
        @($global:HVAcross.Calls) | Should -Be @("role-off AZL-OLD $($script:One)", 'ready APP-VM-01',
            'copy APP-VM-01 AZL-N3 of AZL-OLD>AZL-N3 direct=True verify=hash', 'role-on AZL-NEW APP-VM-01', "delete $($script:Disk)") -Because $text
        @($global:HVTwinAsked.States | Select-Object -Unique) | Should -Be @('AZL-OLD AZL-N3', 'AZL-NEW AZL-N3')
        @($global:HVTwinAsked.Files | Select-Object -Unique) | Should -Be @('azl-n3.old.example')
        $entry = @(Get-HVAcrossRecord)[0]
        "$($entry.fromNode)>$($entry.toNode)" | Should -BeExactly 'AZL-N3>AZL-N3'
        $run.Exit | Should -Be 0 -Because $text
    }

    # Given APP-VM-01 on AZL-N1 of AZL-OLD (old.example), whose role task V.2 has just removed; When a server AZL-N1 (corp.example) joins AZL-NEW at that
    # moment, or the copy fails; Then the VM is known to be on its node all the same, and its role is given back or the move goes on; So that
    # no VM is left without the care of its cluster because its node has a namesake; As measured by the changes.
    It 'S-ACROSS-134: a VM is found on its node when a namesake of that node joins during its move' {
        foreach ($joins in $false, $true) {
            Reset-HVTwinUp -Join 'AZL-N1'
            $global:HVTwinJoined = $joins
            $global:HVAcross.CopyFails = 'the copy was stopped by the trial'
            Mock Wait-MoveUnclustered {
                if ($global:HVTwinJoined) { Add-HVTwinNode -Cluster 'AZL-NEW' -Name 'AZL-N1' }
                ''
            }
            $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
            $calls = @($global:HVAcross.Calls)
            $because = "$joins $(Get-HVAcrossText)"
            $calls[0] | Should -BeExactly "role-off AZL-OLD $($script:One)" -Because $because
            @($calls -like 'copy APP-VM-01 AZL-N1>*').Count | Should -Be 1 -Because $because
            $calls[-1] | Should -BeExactly 'role-on AZL-OLD APP-VM-01' -Because $because
        }
    }
}
