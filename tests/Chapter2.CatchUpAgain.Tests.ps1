# The catch-up (letter C): the list when task CU.5 wrote nothing, a page that cannot be written, a second run that names another cluster,
# and an old cluster that runs Windows Server. Each test says what must hold. The world is Helpers/Extra.CatchUp.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # A second new cluster in the same domain, AZL-SITE2 with one server; the servers of AZL-REAL go on answering as they are.
    function script:Set-CuOtherNew {
        $global:HVCatchUpFirst = $global:HVJoin.Base
        $global:HVJoin.Known = @($global:HVJoin.Known) + @(@{ Name = 'AZL-SITE2'; Place = 'OU=Site2,DC=corp,DC=example' })
        $global:HVJoin.Of['SITE2-01'] = 'AZL-SITE2'
        $global:HVJoin.Guesses = @('SITE2-01')
        $global:HVJoin.Base = @{ Name = 'AZL-SITE2'; Domain = 'corp.example'; Witness = @{ Kind = ''; State = '' }; Windows = 'Azure Stack HCI 24H2'
            Build = '26100.1000'; Nodes = @(@{ Name = 'SITE2-01'; State = 'Up'; Model = 'Server R1'; Serial = 'ABC1239' }) }
        $global:HVCatchUp.Address['SITE2-01'] = '10.10.50.71'
        Mock Get-ChapterTwoClusterBase -ParameterFilter { "$Node" -like 'REAL-0*' } { $global:HVCatchUpFirst }
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVAcross, HVCatchUp, HVCatchUpFirst -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The catch-up: list when nothing was taken over, and a second catch-up' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
    }

    # Given a parameters file that is cut in the middle, so that nobody knows what it holds; When the list comes; Then it does not say what
    # the file has or does not have.
    It 'S-CATCH-65: the list says nothing about what a parameters file holds that cannot be read' {
        $path = Get-ChapterTwoParametersPath
        $text = [System.IO.File]::ReadAllText($path)
        [System.IO.File]::WriteAllText($path, $text.Substring(0, [int]($text.Length / 2)))
        $null = Invoke-HVCatchUp -Answers @('1', '')
        $said = @(Get-HVCatchUpPieces | Where-Object { $_ -match 'This wizard knows| joins ' }) -join ' // '
        $said | Should -Not -Match 'still has the planned ones|the plan has no name and no address for it'
    }

    # Given the values that a first run took over, and a second run in which the system of the new cluster does not answer; Then the list
    # does not say that the file still has the planned names: it has the real ones.
    It 'S-CATCH-66: a file that has the real names is not said to have the planned ones' {
        $null = Invoke-HVCatchUp
        $name = @((Read-ChapterTwoParameters).servers)[0].name
        $global:HVJoin.Fails['System'] = 'Access is denied.'
        $null = Invoke-HVCatchUp -Answers @('1', '')
        @(Get-HVCatchUpPieces)[1] | Should -Not -Match 'still has the planned ones' -Because "the first server in the file is $name"
    }

    # Given a page of an earlier run that another program holds open; When C runs; Then the lines of the room and the list are shown on the
    # console all the same: the list always comes (S-CATCH-9). The task then ends with gaps, also when nothing else is left.
    It 'S-CATCH-67: a page that cannot be written does not take the list with it' {
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.catchup.html'
        $held = [System.IO.File]::Open($path, 'Create', 'ReadWrite', 'None')
        try { $code = Invoke-HVCatchUp } finally { $held.Dispose() }
        $said = "$(Get-HVCatchUpConsole) $(Get-HVCatchUpText)"
        $end = $said.Substring([Math]::Max(0, $said.Length - 300))
        [bool]($said -match 'K-4' -and $said -match 'What comes next') | Should -BeTrue -Because "code $code; the last words: $end"
        Mock Write-CatchUpPage { throw 'the file is in use' }
        $step = @{ Data = @{ Gaps = $false } }
        Show-CatchUpPage -Step $step -Page @{}
        $step.Data.Gaps | Should -BeTrue -Because 'a page of an earlier run stands there and looks like the one of today'
    }

    # Given AZL-REAL with two servers, taken over and noted as formed, no old cluster, and no record of step 11; When C is chosen again and
    # another Azure Local cluster is named as the new one; Then the second server of AZL-REAL, which runs, is still refused by the guard.
    It 'S-CATCH-68: a second catch-up that names another cluster does not free a server of the first one' {
        [System.IO.File]::Delete((Get-ChapterTwoDrainRecordPath))
        $global:HVJoin.Known = @($global:HVJoin.Known | Where-Object { $_.Name -eq 'AZL-REAL' })
        $global:HVJoin.Of['REAL-02'] = 'AZL-REAL'
        $global:HVJoin.Base.Nodes = @($global:HVJoin.Base.Nodes) + @(@{ Name = 'REAL-02'; State = 'Up'; Model = 'Server R1'; Serial = 'ABC1232' })
        $global:HVCatchUp.Address['REAL-02'] = '10.10.50.82'
        $null = Invoke-HVCatchUp -Answers @('1', '2', 'y') -Settings @{ ClusterName = '' }
        (Get-ServerGuard -Tag 'ABC1232' -Name 'REAL-02').Stop | Should -Match 'is a node of the new cluster AZL-REAL' -Because 'it is so before'
        Set-CuOtherNew
        $code = Invoke-HVCatchUp -Answers @('2', '3', 'y') -Settings @{ ClusterName = '' }
        $row = @(Get-HVCatchUpPieces | Where-Object { $_ -match 'REAL-02' }) -join ' // '
        $why = "code $code, noted as formed: $((Read-ChapterTwoParameters).formed.cluster); the list says: $row"
        (Get-ServerGuard -Tag 'ABC1232' -Name 'REAL-02').Stop | Should -Not -BeNullOrEmpty -Because $why
    }

    # Given an old cluster of Windows Server (New.ps1 names this case); Then the list does not send its VMs to a step that refuses them: line
    # X-1 of step 16 reads MISSING for such a cluster, and names step 5.
    It 'S-CATCH-69: the VMs of an old cluster of Windows Server are not sent to step 16, which refuses them' {
        foreach ($node in 'AZL-N1', 'AZL-N2') { $global:HVAcross.Sku[$node] = '8' }
        $null = Invoke-HVCatchUp
        $line = Get-AcrossSystemLine -Id 'X-1' -Cluster (Get-AcrossCluster -Name 'AZL-OLD' -Place 'OU=Old,DC=corp,DC=example')
        $line.Result | Should -Be 'MISSING' -Because 'step 16 moves between two Azure Local systems only'
        @(Get-HVCatchUpPieces)[2] | Should -Not -Match '\| 16$' -Because "step 16 says: $($line.Do)"
    }

    # Given one file of the wizard that is cut in the middle; Then the row of the table that comes from it does not read as if the file held
    # nothing (S-CATCH-3: nothing is taken for empty, as measured by the rows).
    It 'S-CATCH-70: with <File> cut, the row "<Row>" does not say <Said>' -ForEach @(
        @{ File = 'HyperV-Node.newcluster.json'; Row = 'New cluster, as planned'; Said = 'none: step 9 has not written the parameters' }
        @{ File = 'HyperV-Node.drain.json'; Row = 'Server taken out of it'; Said = 'none is noted' }
        @{ File = 'HyperV-Node.moves.json'; Row = 'VMs that step 5 moved'; Said = '0' }
        @{ File = 'HyperV-Node.cluster-moves.json'; Row = 'VMs that step 16 moved'; Said = '0' }
        @{ File = 'HyperV-Node.phases.json'; Row = 'Steps that are done'; Said = 'none' }
    ) {
        [System.IO.File]::WriteAllText((Join-Path (Get-HVFolder) $File), '{ "_computer": "HV-NODE-01", "cu')
        $own = Get-CatchUpOwn -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' })
        @($own.Doubts).Count | Should -Be 1 -Because 'the file is named as one that could not be read'
        @(Get-CatchUpOwnRows -Own $own | Where-Object { $_.Read -eq $Row })[0].Value | Should -Not -Be $Said
    }

    # Given a no at task CU.5; Then what comes next is said as work to do, and not as something that holds already.
    It 'S-CATCH-71: after a no, what comes next does not read as if the wizard knew the new cluster' {
        $null = Invoke-HVCatchUp -Answers @('1', '', 'n')
        Get-HVCatchUpText | Should -Not -Match 'What comes next: This wizard knows AZL-REAL as it is'
    }

    # Given a no at task CU.5, so that no new cluster is noted, and settings that name the old one; Then the page does not promise that step 5
    # asks which cluster is meant: it asks nothing then, and works with the old cluster.
    It 'S-CATCH-72: the page promises a question of step 5 only when step 5 asks it' {
        $null = Invoke-HVCatchUp -Answers @('1', '', 'n')
        $page = [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.catchup.html'))
        $row = @(Get-HVCatchUpPieces | Where-Object { $_ -match '\| 5$' })[0]
        $global:HVConsole.Clear()
        $run = @{ Cfg = (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) }
        $null = Select-MoveCluster -Run $run
        $asked = (@($global:HVConsole) -join ' ') -match 'Which cluster do the VMs move to or from'
        $why = "the list says '$row'; step 5 asked: $asked, and works with $($run.Cfg.ClusterName)"
        ($asked -or $page -notmatch 'Step 5 asks which cluster is meant') | Should -BeTrue -Because $why
    }

    # Given a no at task CU.5, after C has read ABC1231 as the only node of AZL-REAL; When step 14 is asked for the server with that service
    # tag, which the plan still names as the first server of the new cluster; Then the guard refuses it, or the run has warned of it.
    It 'S-CATCH-73: after a no, a server that C has just read as a node of a running cluster is refused, or the run has warned of it' {
        Mock Test-ChapterTwoAzureWindow { $false }
        Mock Test-GuardInDirectory { @($global:HVJoin.Known | Where-Object { $_.Name -eq $Cluster }).Count -gt 0 }
        $null = Invoke-HVCatchUp -Answers @('1', '', 'n')
        $warned = (Get-HVCatchUpText) -match '(WARN|INFO) [^.]*(step 14|steps 13 and 14|installed again|erase)'
        $first = @((Read-ChapterTwoParameters).servers)[0]
        $stop = "$((Get-ServerGuard -Tag 'ABC1231' -Name 'AZN-01').Stop)"
        $why = "the plan names $($first.name) ($($first.serviceTag)) first, AZL-REAL runs on that server; the guard says '$stop', the run warned: $warned"
        ($warned -or $stop) | Should -BeTrue -Because $why
    }
}
