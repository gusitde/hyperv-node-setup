# The end of the pause of step 11 (Drain/Record.ps1) and of the old cluster in the list of step 17 (Down/ListFile.ps1): who closes them, and
# what every reader of an open pause says after it (S-CATCH-24, S-DOWN-57), and which old cluster the guard of steps 13 and 14 still counts
# (S-DOWN-58). The stand-ins are Helpers/Extra.CatchUp.ps1, Extra.Guard.ps1 and Extra.DownList.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # What the guard says of the server with that service tag: why it is refused, or 'taken'.
    function script:Get-PeGuard {
        param([string]$Tag)
        $stop = (Get-ServerGuard -Tag $Tag -Name "AZN-0$($Tag[-1])").Stop
        if ($stop) { return $stop }
        return 'taken'
    }
    # A record of step 11. $With: the fields that differ from an open pause.
    function script:Set-PeRecord {
        param([string]$Cluster = 'AZL-OLD', [string]$Node = 'OLD-N1', [hashtable]$With = @{})
        $record = @{ Cluster = $Cluster; Node = $Node; RecordedAt = '2026-12-20T09:00:00Z'; PausedAt = '2026-12-20T09:05:00Z'; ResumedAt = ''
            InPlacement = $false; Vms = @(@{ Name = 'APP-VM-03'; Id = '11'; State = 'Running'; MemoryGB = 4 }); Roles = @(); Found = $false }
        foreach ($field in $With.Keys) { $record[$field] = $With[$field] }
        Save-ChapterTwoDrainRecord -Record $record
    }
    function script:Get-PeList { return (Read-GuardFile -Kind 'takedown')['cluster'] }
    # Everything that the console said, the questions with it, as one text.
    function script:Get-PeSaid { return (((@($global:HVConsole) + @($global:HVPrompts)) -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    $names = 'HVWho', 'HVJoin', 'HVAcross', 'HVCatchUp', 'HVGuard', 'HVServers', 'HVServerReads', 'HVIdrac', 'HVInstall', 'HVNew', 'HVPeAsked'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The catch-up closes the old cluster' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
        Install-HVGuardMocks
        $global:HVJoin.Of.Remove('AZL-N1')
        $global:HVAcross.Clusters.Remove('AZL-OLD')
        Set-HVDownFile -Nodes @('AZL-N1 ABC1232', 'AZL-N2 ABC1231')
    }

    # Given an open record of the pause of step 11 for the old cluster, and a list of step 17 that names it; When "there is no old cluster any
    # more" was said and yes given; Then the record and the list are closed with the time, the pause itself stays readable, the files as they
    # were lie beside them, and the guard does not count that cluster any more; after a no every file is as it was and the guard still
    # refuses its server; So that its servers can be used again, and only by a yes; As measured by the two files, their copies, the question,
    # and the guard's answer.
    It 'S-CATCH-24: after "no old cluster any more" and a yes its pause and its list are closed; a no leaves both as they were' {
        $before = Get-HVDownFiles
        Invoke-HVCatchUp -Answers @('1', '3', 'n') | Should -Be 0
        $after = Get-HVDownFiles
        foreach ($name in $before.Keys) { $after[$name] | Should -BeExactly $before[$name] -Because $name }
        Get-PeGuard 'ABC1232' | Should -Match 'is the node AZL-N1 of the old cluster AZL-OLD, and has no release'

        Invoke-HVCatchUp -Answers @('1', '3', 'y') | Should -Be 0
        Get-PeSaid | Should -Match 'Write what was read into the parameters file, and note that AZL-OLD is taken down\?'
        Get-HVCatchUpText | Should -Match 'WARN You said that there is no old cluster any more, and no server of AZL-OLD answers\. After a yes this end'
        Get-HVCatchUpText | Should -Match 'Noted that AZL-OLD is taken down: the record of step 11 \(AZL-N2\) and the list of step 17\.'
        $record = Read-ChapterTwoDrainRecord -Cluster 'AZL-OLD'
        $record.TakenDownAt | Should -Match '\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ\z'
        "$($record.Node) $($record.PausedAt) $($record.ResumedAt)" | Should -Be 'AZL-N2 2026-12-20T09:05:00Z '
        ConvertTo-DrainTime (Get-PeList).takenDownAt | Should -Match '\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ\z'
        "$((Get-PeList).takenDownBy) $((Get-PeList).kind)" | Should -Be 'the catch-up 22H2'
        foreach ($name in 'drain', 'takedown') {
            $copies = @([System.IO.Directory]::GetFiles((Get-HVFolder), "HyperV-Node.$name.before-catchup-*.json"))
            $copies.Count | Should -Be 1 -Because $name
            [System.IO.File]::ReadAllText($copies[0]) | Should -BeExactly $before["$name.json"]
        }
        Get-PeGuard 'ABC1232' | Should -Be 'taken'
        Get-PeGuard 'ABC1231' | Should -Match 'is a node of the new cluster AZL-REAL'
    }

    # Given the same answer, first while a server of the old cluster begins to answer after the question, then while the directory cannot be
    # asked for its servers, then while the list of step 17 cannot be read; When yes is given; Then nothing is written in the first case, and
    # in the others the answer is refused before the question, with the reason; So that a cluster of which not every server was asked is
    # never closed; As measured by the files and the lines.
    It 'S-CATCH-24: a cluster that answers again, or of which not every server could be asked, is not closed' {
        $before = Get-HVDownFiles
        $null = Invoke-HVCatchUp -Answers @('1', '3', 'n')
        $global:HVPeAsked = @($global:HVJoin.Asked | Where-Object { $_ -eq 'AZL-N1' }).Count
        $global:HVPeAsked | Should -BeGreaterThan 0
        $global:HVJoin.Asked.Clear()
        Mock Get-ChapterTwoClusterOf {
            $global:HVJoin.Asked.Add("$Server")
            if (@($global:HVJoin.Asked | Where-Object { $_ -eq 'AZL-N1' }).Count -gt $global:HVPeAsked -and $Server -eq 'AZL-N1') { return 'AZL-OLD' }
            return "$($global:HVJoin.Of[$Server])"
        }
        Invoke-HVCatchUp -Answers @('1', '3', 'y', '') | Should -Be 3
        Get-HVCatchUpText | Should -Match 'AZL-OLD still answers, through its server AZL-N1: it is not gone.* Nothing was written: choose C again'
        $after = Get-HVDownFiles
        foreach ($name in $before.Keys) { $after[$name] | Should -BeExactly $before[$name] -Because $name }

        Install-HVCatchUpMocks
        Mock Get-ChapterTwoClusterNodeGuesses { if ("$Place" -like 'OU=Old*') { throw 'The server is not operational.' }; @($global:HVJoin.Guesses) }
        Invoke-HVCatchUp -Answers @('1', '3', '') | Should -Be 3
        Get-HVCatchUpText | Should -Match 'The server is not operational'
        (Read-ChapterTwoDrainRecord -Cluster 'AZL-OLD').TakenDownAt | Should -Be ''
        Get-PeGuard 'ABC1232' | Should -Match 'is the node AZL-N1 of the old cluster AZL-OLD, and has no release'

        Install-HVCatchUpMocks
        [System.IO.File]::WriteAllText((Get-GuardFilePath -Kind 'takedown'), '{ "cluster": ')
        Invoke-HVCatchUp -Answers @('1', '3', '') | Should -Be 3
        Get-HVCatchUpText | Should -Match 'It can name an old cluster, so nobody knows that there is none'
        (Read-ChapterTwoDrainRecord -Cluster 'AZL-OLD').TakenDownAt | Should -Be ''
        [System.IO.File]::ReadAllText((Get-GuardFilePath -Kind 'takedown')) | Should -BeExactly '{ "cluster": '
    }

    # Given an old cluster that only the parameters name, or only the list of step 17, and one that was closed already; When the same answer and
    # yes are given; Then what counts it is closed, and a run after it asks nothing about it; So that no file goes on naming a cluster that is
    # gone; As measured by the questions and the files.
    It 'S-CATCH-24: the list of step 17 alone is closed as well, and a second run has nothing more to close' {
        [System.IO.File]::Delete((Get-ChapterTwoDrainRecordPath))
        Invoke-HVCatchUp -Answers @('1', '3', 'y') | Should -Be 0
        "$((Get-PeList).takenDownBy)" | Should -Be 'the catch-up'
        [System.IO.File]::Exists((Get-ChapterTwoDrainRecordPath)) | Should -BeFalse
        $closed = Get-HVDownFiles
        Invoke-HVCatchUp -Answers @('1', '3') | Should -Be 0
        Get-PeSaid | Should -Not -Match 'taken down\?'
        $after = Get-HVDownFiles
        foreach ($name in $closed.Keys) { $after[$name] | Should -BeExactly $closed[$name] -Because $name }

        Set-HVDownFile -Nodes @('AZL-N1 ABC1232', 'AZL-N2 ABC1231')
        Invoke-HVCatchUp -Answers @('1', '3', 'y') | Should -Be 0
        Get-PeSaid | Should -Match 'Note that AZL-OLD is taken down\?'
        "$((Get-PeList).takenDownBy)" | Should -Be 'the catch-up'
    }
}

Describe 'What a closed pause means for its readers' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Set-HVPlanFile -Servers 3
    }

    # Given a record of an open pause, one that was set aside with an open return into the VM placement, and one of another cluster; When the
    # old cluster is closed; Then its two records get the time and nothing else changes, every reader of an open pause takes them as over and
    # still sees the other cluster, a second closing changes nothing, and a new pause of a node opens its record again; So that no server is held
    # for a cluster that is gone, and none is let go for one that is not; As measured by the answers of each reader and the file.
    It 'S-DOWN-57: a closed record is no open pause for any reader, and the record of another cluster stays open' {
        Set-PeRecord -With @{ InPlacement = $true }
        Set-PeRecord -Cluster 'AZL-OLD/OLD-N2' -Node 'OLD-N2' -With @{ ResumedAt = '2026-12-19T10:00:00Z'; PlacementPending = $true; InPlacement = $true }
        Set-PeRecord -Cluster 'AZL-OTHER' -Node 'OTHER-N1'
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-OLD'; node = 'OLD-N2' } })
        $cluster = @{ Name = 'AZL-OLD'; Nodes = @(@{ Name = 'OLD-N1'; State = 'Paused' }, @{ Name = 'OLD-N2'; State = 'Up' }) }
        Get-DrainStanding -Cluster $cluster -Record (Read-ChapterTwoDrainRecord -Cluster 'AZL-OLD') | Should -Be 'OLD-N1'
        @(Get-DrainPlacementOpen -Cluster $cluster).Count | Should -Be 1
        Test-DrainOfPlacement -Drain @{ Node = 'OLD-N1'; Cluster = $cluster; Placement = @{ Nodes = @() } } | Should -BeTrue
        (Get-HandNode).Node | Should -Be 'OLD-N1'

        @(Close-DrainRecordsOf -Cluster 'azl-old') | Should -Be @('OLD-N1', 'OLD-N2')
        $first = Read-ChapterTwoDrainRecord -Cluster 'AZL-OLD'
        "$($first.PausedAt) $(@($first.Vms).Count) $($first.Vms[0].Name)" | Should -Be '2026-12-20T09:05:00Z 1 APP-VM-03'
        $first.TakenDownAt | Should -Match '\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ\z'
        Get-DrainStanding -Cluster $cluster -Record $first | Should -Be ''
        @(Get-DrainPlacementOpen -Cluster $cluster).Count | Should -Be 0
        Test-DrainOfPlacement -Drain @{ Node = 'OLD-N1'; Cluster = $cluster; Placement = @{ Nodes = @() } } | Should -BeFalse
        Get-HandNode | Should -Match 'this wizard paused no node of AZL-OLD that is still paused .*OTHER-N1 of AZL-OTHER'
        @(Get-NewDrivesPauses -Index '1' | ForEach-Object { $_.Node }) | Should -Be @('OTHER-N1')
        Get-ServerPauseRecord -Facts @{ Name = 'OLD-N1' } | Should -BeNullOrEmpty
        (Get-ServerPauseRecord -Facts @{ Name = 'OTHER-N1' }).Cluster | Should -Be 'AZL-OTHER'
        @(Get-CatchUpPauses -Drains (Get-CatchUpDrains) | ForEach-Object { $_.Node }) | Should -Be @('OTHER-N1')
        @(Get-GuardOldClusters | ForEach-Object { "$($_.Name): $($_.Paused -join ',')" }) | Should -Be @('AZL-OTHER: OTHER-N1')

        $file = [System.IO.File]::ReadAllText((Get-ChapterTwoDrainRecordPath))
        @(Close-DrainRecordsOf -Cluster 'AZL-OLD') | Should -BeNullOrEmpty
        [System.IO.File]::ReadAllText((Get-ChapterTwoDrainRecordPath)) | Should -BeExactly $file
        $drain = @{ Cluster = $cluster; Node = 'OLD-N1'; Record = $first; Problems = @{} }
        Set-DrainRecordPaused -Drain $drain
        Test-DrainRecordOpen -Record (Read-ChapterTwoDrainRecord -Cluster 'AZL-OLD') | Should -BeTrue
    }

    # Given a file of the records that cannot be read, and none at all; When the old cluster is closed; Then the first throws and stays as it is,
    # and the second is not made; So that a record nobody could read is never written over; As measured by the error and the files.
    It 'S-DOWN-57: a file of the records that cannot be read is not closed, and no file is made for a cluster without a record' {
        @(Close-DrainRecordsOf -Cluster 'AZL-OLD') | Should -BeNullOrEmpty
        $path = Get-ChapterTwoDrainRecordPath
        [System.IO.File]::Exists($path) | Should -BeFalse
        [System.IO.File]::WriteAllText($path, '{ "records": ')
        { Close-DrainRecordsOf -Cluster 'AZL-OLD' } | Should -Throw '*cannot be read as the records of this wizard*'
        [System.IO.File]::ReadAllText($path) | Should -BeExactly '{ "records": '
    }
}

Describe 'Which old cluster the guard still counts' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVGuard
        Set-HVGuardServer -Number 2
        Install-HVServerMocks
        Install-HVGuardWorld
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-OLD'; node = 'OLD-N2' } })
        # The names of the old clusters that the guard counts while the new cluster is formed.
        function script:Get-PeCounted { return (@(Get-GuardOldClusters -Formed -NewTags @('ABC1231') | ForEach-Object { $_.Name }) -join ',') }
    }

    # Given the list of an old cluster with one server in the new cluster and two others, whose releases say nothing, released, or cleared; When
    # the guard asks which old clusters count; Then the cluster counts until every one of them is cleared or runs the new cluster, also when
    # the record of step 11 and the parameters still name it; a server without a service tag is never proven; So that no server of a cluster that
    # still stands is erased, and one that is gone holds nobody back; As measured by the names and the guard's answer.
    It 'S-DOWN-58: an old cluster counts until every server of its list is cleared or runs the new cluster' {
        Set-HVDownFile
        Get-PeCounted | Should -Be 'AZL-OLD'
        Get-PeGuard 'ABC1232' | Should -Match 'is the node OLD-N2 of the old cluster AZL-OLD, and has no release'
        Set-HVDownFile -More @{ released = (New-HVDownReleases @{ ABC1232 = 'cleared'; ABC1233 = 'install begun' }) }
        Get-PeCounted | Should -Be 'AZL-OLD'
        Set-HVDownFile -More @{ released = (New-HVDownReleases @{ ABC1232 = 'cleared'; ABC1233 = 'cleared' }) }
        Get-PeCounted | Should -Be ''
        $why = 'nobody read that OLD-N1 runs the new cluster'
        @(Get-GuardOldClusters -Formed -NewTags @() | ForEach-Object { $_.Name }) | Should -Be @('AZL-OLD') -Because $why
        Set-HVDownFile -Nodes @('OLD-N1 ABC1231', 'OLD-N2 ABC1232', 'OLD-N3') -More @{ released = (New-HVDownReleases @{ ABC1232 = 'cleared' }) }
        Get-PeCounted | Should -Be 'AZL-OLD'
    }

    # Given an old cluster that task 17.9 closed, one that a person closed in the catch-up, one that was named again after that, and one that task
    # 17.3 read again after its end; When the guard asks; Then the first two do not count, a cluster that a person closed counts again
    # when the parameters name it, and one that was read again counts in any case; and a release of a cluster that was closed by word is worth
    # nothing; So that a cluster that still lives gets its protection back; As measured by the names and by what the guard says of a server.
    It 'S-DOWN-58: a cluster that was closed does not count, unless somebody names it again or it was read again' {
        $end = @{ takenDownAt = '2026-12-23T08:00:00Z'; takenDownBy = 'task 17.9' }
        Set-HVDownFile -Cluster $end
        $null = Close-DrainRecordsOf -Cluster 'AZL-OLD'
        Get-PeCounted | Should -Be '' -Because 'every server was cleared when task 17.9 closed it'
        $end.takenDownBy = 'the catch-up'
        Set-HVDownFile -Cluster $end
        Get-PeCounted | Should -Be 'AZL-OLD' -Because 'the parameters name it again after a person closed it'
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = ''; node = '' } })
        Get-PeCounted | Should -Be ''
        Get-PeGuard 'ABC1232' | Should -Be 'taken'
        Set-HVDownFile -Cluster ($end + @{ readAt = '2026-12-23T09:00:00Z' })
        Get-PeCounted | Should -Be 'AZL-OLD' -Because 'task 17.3 read it again after its end: it answered'

        Set-HVDownFile -Cluster $end -More @{ released = (New-HVDownReleases @{ ABC1232 = 'released' }) }
        $global:HVServers['OLD-N2'].Facts.VMs = 2
        (Get-ServerGuard -Tag 'ABC1232' -Name 'AZN-02').Released | Should -BeFalse -Because 'the release of a cluster that is gone is none any more'
    }

    # Given no list, a list of another cluster, and the list of the old cluster; When its end is noted, twice; Then only the list of that
    # cluster gets the time, once, with who said so, and everything else in it stays; So that no other cluster is closed by it; As measured by the
    # answers and the file.
    It 'S-DOWN-58: the end is noted once, only in the list of that cluster, with who said so' {
        Close-DownList -Cluster 'AZL-OLD' -By 'task 17.9' | Should -BeFalse
        [System.IO.File]::Exists((Get-GuardFilePath -Kind 'takedown')) | Should -BeFalse
        Set-HVDownFile -More @{ list = @(New-HVDownEntry 'account:OLD-N2'); released = (New-HVDownReleases @{ ABC1232 = 'cleared' }) }
        $was = Get-HVDownFiles
        Close-DownList -Cluster 'AZL-OTHER' -By 'task 17.9' | Should -BeFalse
        (Get-HVDownFiles)['takedown.json'] | Should -BeExactly $was['takedown.json']
        Close-DownList -Cluster 'AZL-OLD' -By 'task 17.9' | Should -BeTrue
        $list = Read-GuardFile -Kind 'takedown'
        "$($list['cluster'].takenDownBy) $($list['cluster'].domain) $($list['cluster'].node)" | Should -Be 'task 17.9 corp.example OLD-N2'
        "$(@($list['nodes']).Count) $(@($list['list']).Count) $($list['released'].ABC1232.state)" | Should -Be '3 1 cleared'
        Close-DownList -Cluster 'AZL-OLD' -By 'the catch-up' | Should -BeFalse
        "$((Get-PeList).takenDownBy)" | Should -Be 'task 17.9'
    }
}
