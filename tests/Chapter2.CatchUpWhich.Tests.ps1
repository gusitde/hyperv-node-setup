# The catch-up (letter C): which cluster is the old one, by the files of this wizard, and when nobody may say that there is none any more.
# Each test holds one condition of CatchUp/Records.ps1 and CatchUp/Gone.ps1. The world is Helpers/Extra.CatchUp.ps1. Fictional names only.
# ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # One record of step 11: the cluster, its server, when it was paused, and when it was given back ('' while it is out).
    function script:Save-CuPause {
        param([string]$Cluster, [string]$Node, [string]$At, [string]$Back = '')
        Save-ChapterTwoDrainRecord -Record @{ Cluster = $Cluster; Node = $Node; RecordedAt = $At; PausedAt = $At; ResumedAt = $Back
            InPlacement = $false; Vms = @(); Roles = @(); Found = $false }
    }
    function script:Clear-CuPauses { [System.IO.File]::Delete((Get-ChapterTwoDrainRecordPath)) }
    # The old cluster is gone: no server of it answers, and nothing answers under its name.
    function script:Stop-CuOld { $global:HVJoin.Of.Remove('AZL-N1'); $global:HVAcross.Clusters.Remove('AZL-OLD') }
    # The answer "there is no old cluster any more", with no cluster in the settings.
    function script:Test-CuGone { Assert-CatchUpOldGone -Own (Get-HVCatchUpOwn -Settings @{ ClusterName = '' }) -New 'AZL-REAL' }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVAcross, HVCatchUp -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The catch-up: which cluster the files name as the old one' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
    }

    # Given a record of step 11 with a server that is still out, one of another cluster that was taken out later, and a third that was given
    # back after that; When the files are read; Then the two that are out are named, the later one first, and its cluster is proposed; the
    # cluster of the third is known, but not for sure; So that the server that was freed last leads to the right cluster; As measured by the
    # servers, the names of the clusters, their order, and whether they are sure.
    It 'S-CATCH-91: the server that was taken out last comes first, and one that was given back is not out any more' {
        Clear-CuPauses
        Save-CuPause -Cluster 'AZL-A' -Node 'A-1' -At '2026-12-10T08:00:00Z'
        Save-CuPause -Cluster 'AZL-B' -Node 'B-1' -At '2026-12-20T08:00:00Z'
        Save-CuPause -Cluster 'AZL-C' -Node 'C-1' -At '2026-12-22T08:00:00Z' -Back '2026-12-22T10:00:00Z'
        $own = Get-HVCatchUpOwn -Settings @{ ClusterName = '' }
        @($own.Pauses | ForEach-Object { "$($_.Node)" }) | Should -Be @('B-1', 'A-1')
        @($own.Olds | ForEach-Object { "$($_.Name) $($_.Sure)" }) | Should -Be @('AZL-B True', 'AZL-A True', 'AZL-C False')
        $own.Old.Name | Should -Be 'AZL-B'
    }

    # Given no record of step 11, no old cluster in the parameters and none in the settings, and one VM that step 16 moved; When the files
    # are read; Then the cluster that the VM left is proposed, with its server, and not for sure; So that a cluster that was emptied by
    # hand is still found; As measured by the name, where it comes from, and the server.
    It 'S-CATCH-92: the cluster that a VM of step 16 left is proposed when no other file names one' {
        Clear-CuPauses
        Save-HVAcrossMoves -Moves @(New-HVAcrossStarted -Result 'moved by copy' -EndedAt '2026-12-20T10:10:00Z')
        $old = (Get-HVCatchUpOwn -Settings @{ ClusterName = '' }).Old
        "$($old.Name) $($old.Sure), $($old.From), $($old.Node)" | Should -Be 'AZL-OLD False, the record of step 16, AZL-N1'
    }
}

Describe 'The catch-up: when nobody may say that there is no old cluster any more' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
    }

    # Given an old cluster that is gone, and one file that can name one more and that is cut in the middle; When "there is no old cluster any
    # more" is chosen; Then the answer is refused, and the file is named; with every file whole it is taken; So that a server of a cluster
    # that nobody remembers is not freed; As measured by the refusal.
    It 'S-CATCH-93: "none any more" is refused while <File> cannot be read, and taken when every file is whole' -ForEach @(
        @{ File = 'HyperV-Node.drain.json' }, @{ File = 'HyperV-Node.newcluster.json' }, @{ File = 'HyperV-Node.cluster-moves.json' }
    ) {
        Stop-CuOld
        { Test-CuGone } | Should -Not -Throw
        [System.IO.File]::WriteAllText((Join-Path (Get-HVFolder) $File), '{ "_computer": "HV-NODE-01", "cu')
        { Test-CuGone } | Should -Throw "*$File*so nobody knows that there is none*"
    }

    # Given an old cluster whose servers do not answer, and whose own name refuses the account of this window; When "none any more" is chosen;
    # Then the answer is refused: something is there; So that a cluster is not taken for gone because it does not talk to this account; As
    # measured by the refusal.
    It 'S-CATCH-94: an old cluster that refuses the account under its own name is not gone' {
        Stop-CuOld
        $global:HVAcross.Refuse = @('AZL-OLD')
        { Test-CuGone } | Should -Throw 'AZL-OLD still answers, under its own name: it is not gone*'
    }

    # Given a directory that knows no cluster and no server any more, and parameters that name the old cluster with a server of it that
    # answers; When "none any more" is chosen; Then the server is asked, and the answer is refused; So that a tidy directory does not free a
    # server that runs; As measured by the refusal.
    It 'S-CATCH-95: the server that the files name is asked, also when the directory knows no server of the old cluster' {
        Clear-CuPauses
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-OLD'; node = 'AZL-N1' } })
        $global:HVJoin.Known = @()
        $global:HVJoin.Guesses = @()
        $global:HVAcross.Clusters.Remove('AZL-OLD')
        { Test-CuGone } | Should -Throw 'AZL-OLD still answers, through its server AZL-N1: it is not gone*'
    }

    # Given an old cluster that nothing answers for, and a directory that does not answer, so that nobody knows its servers; When "none any
    # more" is chosen; Then the answer is refused with the reason; So that a failure of the directory is not taken for its word; As measured
    # by the refusal.
    It 'S-CATCH-96: nobody says that the old cluster is gone while the directory cannot be asked for its servers' {
        Stop-CuOld
        $global:HVJoin.KnownFails = 'The server is not operational.'
        { Test-CuGone } | Should -Throw 'the directory could not be asked for the servers of AZL-OLD (The server is not operational)*'
    }

    # Given a wizard whose settings name a cluster that no file calls old or planned; When that cluster is chosen as the new one; Then the
    # wizard says what the settings use it for and asks, a no refuses it and a yes takes it, and a cluster that the settings do not name, or
    # that is the planned one, is taken without the question; So that nobody takes the old cluster for the new one by a mere key; As
    # measured by the question, the refusal and the console.
    It 'S-CATCH-115: the cluster of the settings is the new one only after a yes' {
        $own = Get-HVCatchUpOwn -Settings @{ ClusterName = 'AZL-SET' }
        $cfg = New-HVCfg -Extra @{ ClusterName = 'azl-set.corp.example' }
        $asks = { @($global:HVConsole | Where-Object { "$_" -match 'the new cluster, to which the VMs move\?' }).Count }
        Assert-CatchUpNewChoice -Own $own -Cfg $cfg -Name 'AZL-OTHER'
        Assert-CatchUpNewChoice -Own $own -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-NEW' }) -Name 'AZL-NEW'
        & $asks | Should -Be 0
        Set-HVAnswers @('n')
        { Assert-CatchUpNewChoice -Own $own -Cfg $cfg -Name 'AZL-SET' } | Should -Throw 'AZL-SET was not taken*'
        & $asks | Should -Be 1
        Get-HVCatchUpText | Should -Match 'The settings name AZL-SET as the cluster of the steps 2 to 5\. Most often that is the old cluster'
        Set-HVAnswers @('y')
        { Assert-CatchUpNewChoice -Own $own -Cfg $cfg -Name 'AZL-SET' } | Should -Not -Throw
    }
}
