# The catch-up (letter C): which cluster is the old one, the answer "there is no old cluster any more", and what the guard of steps 13 and 14
# makes of it. Each test says what must hold. The world is Helpers/Extra.CatchUp.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The files without a record of step 11, and with one whose server was given back.
    function script:Clear-CuDrain { [System.IO.File]::Delete((Get-ChapterTwoDrainRecordPath)) }
    function script:Set-CuDrainResumed {
        $path = Get-ChapterTwoDrainRecordPath
        $text = [System.IO.File]::ReadAllText($path) -replace '"ResumedAt":\s*(""|null)', '"ResumedAt": "2026-12-21 08:00 UTC"'
        [System.IO.File]::WriteAllText($path, $text)
    }
}
AfterAll {
    $names = 'HVWho', 'HVJoin', 'HVAcross', 'HVCatchUp', 'HVGuard', 'HVServers', 'HVServerReads', 'HVIdrac', 'HVInstall', 'HVNew'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The catch-up: old cluster' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
    }

    # Given no record of step 11 (the server was emptied by hand), and settings that name AZL-OLD, which answers with two VMs; When "there is
    # no old cluster any more" is chosen; Then the answer is refused as it is for a record, and no VM is written off (S-CATCH-6).
    It 'S-CATCH-44: the cluster of the settings that still answers is not taken for gone' {
        Clear-CuDrain
        $code = Invoke-HVCatchUp -Answers @('2', '3', 'y')
        "code $code, $(@(Get-HVCatchUpPieces)[2]), $(@(Get-HVCatchUpPieces)[4])" | Should -Match '^code 3'
    }

    # The same with a record of step 11 whose server was given back: that record names the cluster, and it answers.
    It 'S-CATCH-45: the cluster of a record of step 11 whose server was given back is not taken for gone while it answers' {
        Set-CuDrainResumed
        $code = Invoke-HVCatchUp -Answers @('2', '3', 'y')
        "code $code, $(@(Get-HVCatchUpPieces)[2]), $(@(Get-HVCatchUpPieces)[4])" | Should -Match '^code 3'
    }

    # Given that record and no cluster in the settings; Then task CU.1 names the cluster, and never says that no file names one.
    It 'S-CATCH-46: the record of a server that was given back still names the old cluster' {
        Set-CuDrainResumed
        $own = Get-CatchUpOwn -Cfg (New-HVCfg -Extra @{ ClusterName = '' })
        @(Get-CatchUpOwnRows -Own $own)[0].Value | Should -Match 'AZL-OLD'
    }

    # Given a record of step 11 that cannot be read, so that nobody knows which cluster it names, and AZL-OLD, which answers; Then "there is
    # no old cluster any more" is not taken: what could not be read is never empty (rule 2).
    It 'S-CATCH-47: "none any more" is not taken while the record of step 11 cannot be read' {
        [System.IO.File]::WriteAllText((Get-ChapterTwoDrainRecordPath), '{ "_computer": "HV-NODE-01", "records": { "AZL-O')
        $code = Invoke-HVCatchUp -Answers @('2', '3', 'y') -Settings @{ ClusterName = '' }
        "code $code, $(@(Get-HVCatchUpPieces)[2]), $(@(Get-HVCatchUpPieces)[4])" | Should -Not -Match '\| done \| 16'
    }

    # Given a record of step 11, so that the old cluster is known for sure, and servers of it that lie in another unit than the name of the
    # cluster, so that the directory gives none of them; Then it still answers by its own name, and is not taken for gone.
    It 'S-CATCH-48: a known old cluster whose servers lie in another unit is not taken for gone while it answers' {
        $global:HVJoin.Guesses = @('REAL-01')
        $code = Invoke-HVCatchUp -Answers @('1', '3', 'y')
        "code $code, $(@(Get-HVCatchUpPieces)[2]), $(@(Get-HVCatchUpPieces)[4])" | Should -Match '^code 3'
    }

    # Given a directory that does not answer; Then nobody knows whether the known old cluster is gone, and it is not taken for gone.
    It 'S-CATCH-49: a known old cluster is not taken for gone when the directory could not be asked' {
        $global:HVJoin.KnownFails = 'The server is not operational.'
        $code = Invoke-HVCatchUp -Answers @('AZL-REAL', 'REAL-01', '2', 'y')
        "code $code, $(@(Get-HVCatchUpPieces)[2]), $(@(Get-HVCatchUpPieces)[4])" | Should -Match '^code 3'
    }

    # The whole way: the parameters name AZL-OLD, whose first server was emptied by hand (no record of step 11) and is REAL-01 now; the
    # directory does not answer while C runs, and "there is no old cluster any more" is chosen; When step 14 is asked for ABC1232, which is
    # AZL-N1 and runs both VMs; Then the guard still refuses it.
    It 'S-CATCH-50: after a wrong "none any more" the server that runs the VMs of the old cluster is still refused by the guard' {
        Clear-CuDrain
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-OLD'; node = 'AZL-N2' } })
        $global:HVJoin.KnownFails = 'The server is not operational.'
        $code = Invoke-HVCatchUp -Answers @('AZL-REAL', 'REAL-01', '2', 'y')
        $global:HVJoin.KnownFails = ''
        $runs = @($global:HVAcross.Rows | Where-Object { "$($_.computer)" -eq 'AZL-N1' }).Count
        $why = "code $code, the note reads '$((Read-ChapterTwoParameters).oldCluster.name)', and AZL-N1 (ABC1232) has $runs VMs"
        (Get-ServerGuard -Tag 'ABC1232' -Name 'AZN-02').Stop | Should -Not -BeNullOrEmpty -Because $why
    }

    # Given the old cluster of the settings, an Azure Local system of the version before, and no record of step 11; When it is chosen as the
    # new one by mistake; Then a word says that the settings name it as the cluster of the steps 2 to 5 before anything is written.
    It 'S-CATCH-51: the cluster of the settings is not taken over as the new one without a word' {
        Clear-CuDrain
        $global:HVJoin.System = @{ Version = '10.2411.3.2'; Switchless = '' }
        $null = Invoke-HVCatchUp -Answers @('1', '3', 'y')
        "$((Read-ChapterTwoParameters).formed.cluster): $(Get-HVCatchUpText)" | Should -Match '(settings name|cluster of the settings|steps 2 to 5)'
    }

    # Given parameters that name AZL-OLD as the old cluster, no record of step 11, and another cluster of the directory that is chosen as the
    # old one and cannot be read; Then the note of AZL-OLD does not go away without a word: the guard goes by it.
    It 'S-CATCH-52: the note of the known old cluster is not written over by one that could not be read' {
        Clear-CuDrain
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-OLD'; node = 'AZL-N1' } })
        $global:HVJoin.Known = @($global:HVJoin.Known) + @(@{ Name = 'AZL-SITE2'; Place = 'OU=Site2,DC=corp,DC=example' })
        $null = Invoke-HVCatchUp -Answers @('1', '2', 'AZL-M9', 'y')
        $note = (Read-ChapterTwoParameters).oldCluster
        "$($note.name) through '$($note.node)'" | Should -Match '^AZL-OLD through'
    }

    # Given another cluster that is chosen as the old one by mistake, and that does not answer; When the advice that is shown then is followed
    # (Enter until the read ends); Then r is offered, as the advice says, and the wrong cluster does not become the note of the old one.
    It 'S-CATCH-53: the advice for a cluster that was chosen as the old one by mistake can be followed' {
        Clear-CuDrain
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-OLD'; node = 'AZL-N1' } })
        $global:HVJoin.Known = @($global:HVJoin.Known) + @(@{ Name = 'AZL-SITE2'; Place = 'OU=Site2,DC=corp,DC=example' })
        $code = Invoke-HVCatchUp -Answers @('1', '2', '', '', '', 'y')
        $text = ((@($global:HVConsole) + @($global:HVPrompts)) -join ' ') -replace '\s+', ' '
        $text | Should -Match 'chosen by mistake\? Then press Enter until the scan ends: r starts it again'
        $why = "code $code, and the note of the old cluster reads $((Read-ChapterTwoParameters).oldCluster.name) now"
        ($text -match 'r = try this task again') | Should -BeTrue -Because $why
    }

    # Given two servers taken out by step 11, each of another cluster; Then both clusters are named, not the latest alone.
    It 'S-CATCH-54: a second old cluster with a server that step 11 took out is named' {
        $path = Get-ChapterTwoDrainRecordPath
        $file = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json
        $two = $file.records.'AZL-OLD' | ConvertTo-Json -Depth 6 | ConvertFrom-Json
        $two.node = 'AZL-M1'
        $two.pausedAt = '2026-12-01T09:05:00Z'
        $file.records | Add-Member -NotePropertyName 'AZL-OLDER' -NotePropertyValue $two
        [System.IO.File]::WriteAllText($path, (ConvertTo-Json -InputObject $file -Depth 8))
        $null = Invoke-HVCatchUp
        (@(Get-CatchUpOwnRows -Own (Get-CatchUpOwn -Cfg (New-HVCfg))) | ForEach-Object { "$($_.Read)=$($_.Value)" }) -join '; ' | Should -Match 'AZL-OLDER'
    }
}

Describe 'The catch-up: guard of steps 13 and 14 after the catch-up' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVGuard
        Set-HVGuardServer -Number 2
        Install-HVServerMocks
        Install-HVGuardWorld
        Clear-CuDrain
        function script:Get-GuardSays { param([int]$Number) return (Get-ServerGuard -Tag "ABC123$Number" -Name "AZN-0$Number").Stop }
        Save-ChapterTwoParameters -Sections ([ordered]@{ formed = [ordered]@{ cluster = 'AZL-NEW'; at = '2026-12-23 10:00 UTC'; by = 'the catch-up' } })
    }

    # Given a file that names no old cluster, as after a wrong "there is none any more", and OLD-N2, which runs with its VMs and which step 13
    # read under that name; When the guard is asked; Then the server is refused, because it says itself that it is a node of a cluster that
    # runs. (A server that nobody read: S-GRD-12. That the wrong answer is not taken in the first place: S-CATCH-50.)
    It 'S-CATCH-55: a server of the old cluster that answers is refused also when the parameters name no old cluster' {
        $null = Save-ChapterTwoNameToday -Tag 'ABC1232' -Node 'OLD-N2'
        $global:HVGuard.Nodes['OLD-N2'].On | Should -BeTrue
        Get-GuardSays 2 | Should -Not -BeNullOrEmpty
    }

    # Given a real server AZN-01 with the service tag that the plan has for AZN-02; When the catch-up puts the servers together; Then the
    # server ABC1231, which joins later, is not refused as a node of the new cluster: it is none.
    It 'S-CATCH-56: a planned server that joins later is not refused as a node because the real one took its name' {
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = [ordered]@{ name = 'AZL-OLD'; node = 'OLD-N3' } })
        $global:HVGuard.Nodes['AZN-01'].Tag = 'ABC1232'
        $new = @{ Name = 'AZL-NEW'; Address = @{ 'AZN-01' = '10.10.50.11' }; Base = @{ Nodes = @(@{ Name = 'AZN-01'; Serial = 'ABC1232'; State = 'Up' }) } }
        Save-ChapterTwoParameters -Sections ([ordered]@{ servers = @(Get-CatchUpServers -File (Read-ChapterTwoParameters) -New $new) })
        (Get-ServerGuard -Tag 'ABC1231' -Name 'AZN-01').Stop | Should -Not -Match 'is a node of the new cluster'
    }
}
