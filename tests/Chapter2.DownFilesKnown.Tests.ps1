# Step 17 of chapter 2, task 17.2: which old files the two records of moves explain (S-DOWN-43). A file that a move left behind, and that nobody
# wrote to since, is an old copy of a disk that lives elsewhere now. Every other file stands among those that nobody explains: it may be
# in use, or the only one. The stand-in: Helpers/Extra.DownFiles.ps1. No test reaches a server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Shared = 'C:\ClusterStorage\Volume1'
    # An entry of the record of step 5: the move of that VM from that server, which left this file behind.
    function script:New-KnownMove {
        param([string]$Name, [string]$Kept, [string]$From = 'AZL-N2', [string]$At = '2026-12-01 10:30 UTC+00:00', [string]$Gone = '')
        $script:Count++
        $entry = New-HVCatchUpMove -Name $Name -Id "11111111-2222-3333-4444-$($script:Count.ToString('000000000000'))" -From $From
        $entry.at = $At; $entry.method = 'copy'; $entry.kept = @($Kept); $entry.keptGone = $Gone
        return $entry
    }
    # An entry of the record of step 16: the move of that VM from AZL-N1 with this disk, and how it ended.
    function script:New-KnownAcross {
        param([string]$Name, [string]$Disk, [string]$Result, [string[]]$Kept = @(), [string]$Cluster = 'AZL-OLD')
        $script:Count++
        return [ordered]@{ id = "11111111-2222-3333-4444-$($script:Count.ToString('000000000000'))"; name = $Name; fromCluster = $Cluster; fromNode = 'AZL-N1'
            startedAt = '2026-12-02T08:00:00Z'; endedAt = '2026-12-02T09:00:00Z'; result = $Result; disks = @($Disk); kept = $Kept }
    }
    function script:Save-KnownAcross { param([object[]]$Moves) Save-AcrossRecord -Record @{ Path = (Get-AcrossRecordPath); Doubt = ''; Moves = $Moves } }
    # What a read of all volumes says: the old files that moves kept, those that were written later, and those that no record names, by their names.
    function script:Get-KnownSorted {
        $script:Found = Read-DownFiles -Ctx @{} -Yes $null
        $names = { param($list) (@($list | Where-Object { $_ } | ForEach-Object { ("$($_.Path)" -split '\\')[-1] } | Sort-Object) -join ' ') }
        return @{ Kept = (& $names @($script:Found.Places | ForEach-Object { $_.Kept })); Late = (& $names @($script:Found.Places | ForEach-Object { $_.Late }))
            Rest = (& $names @($script:Found.Places | ForEach-Object { $_.Seen.List })); Doubts = @($script:Found.Doubts) }
    }
}
AfterAll { Remove-Variable -Name 'HVOldFiles', 'HVOldVolume' -Scope Global -ErrorAction SilentlyContinue; Restore-HVEnvironment }

Describe 'Step 17, task 17.2: which old files a move explains' {
    BeforeEach {
        Reset-HV; Install-HVMocks; Set-HVOldWorld; Install-HVOldFilesMocks
        $script:Count = 0
        $disk = { param($name, $day) "VMs\$name.vhdx|1073741824|$day" }
        Set-HVOldFiles '*' "$script:Shared\" @((& $disk 'one' '2026-12-01'), (& $disk 'two' '2026-12-02'), (& $disk 'late' '2026-12-09'),
            (& $disk 'back' '2026-11-01'), (& $disk 'begun' '2026-11-02'), (& $disk 'strange' '2026-11-03'), (& $disk 'other' '2026-11-04'))
        $global:HVOldFiles.Files['AZL-N1|\\?\E:\'] = @()
        $global:HVOldFiles.Files['AZL-N2|\\?\C:\'] = @('Temp\left.vhdx|1073741824|2026-12-01')
        $global:HVOldFiles.Files['AZL-N1|\\?\C:\'] = @('Temp\left.vhdx|1073741824|2026-12-01')
    }

    # Given one kept file in each record, a file that a move left behind and that was written days later, one that was removed after its move and
    # is there again, one of a move that only began, one of a move from a server that nobody names, and one of a move from another cluster; When the
    # files are compared; Then the first two alone are old files of moves, the one that was written later is told in words, and the others stand among
    # the files that nobody explains; So that a disk that is in use, or the only one, never stands among old copies; As measured by the two
    # lists, the page and the sums in the list of step 17.
    It 'S-DOWN-43: only a file that a move left behind, and that nobody wrote to since, is an old file of a move' {
        $null = Set-HVMoveProof -NoProof -Moves @((New-KnownMove 'APP-VM-03' "$script:Shared\VMs\one.vhdx"),
            (New-KnownMove 'WEB-01' "$script:Shared\VMs\late.vhdx"),
            (New-KnownMove 'LAB-09' "$script:Shared\VMs\back.vhdx" -Gone '2026-12-03 08:00 UTC+00:00'),
            (New-KnownMove 'APP-VM-04' "$script:Shared\VMs\strange.vhdx" -From 'OLD-N1'))
        Save-KnownAcross -Moves @((New-KnownAcross 'PAYROLL-01' "$script:Shared\VMs\two.vhdx" 'moved by copy (it was off)' @()),
            (New-KnownAcross 'APP-VM-05' "$script:Shared\VMs\begun.vhdx" 'started'),
            (New-KnownAcross 'APP-VM-06' "$script:Shared\VMs\other.vhdx" 'moved by copy (it was off)' @() 'AZL-NEW'))
        $seen = Get-KnownSorted
        $seen.Kept | Should -Be 'one.vhdx two.vhdx'
        $seen.Late | Should -Be 'late.vhdx'
        $seen.Rest | Should -Be 'back.vhdx begun.vhdx left.vhdx left.vhdx other.vhdx strange.vhdx'
        $seen.Doubts | Should -Be @('the record of step 5 names old files of OLD-N1, which nothing names as a server of this cluster: ' +
            'they explain no file here')
        $global:HVLines.Clear(); $global:HVConsole.Clear()
        $null = Invoke-HVEntryRun -Key 17 -Ids '17.2' -Answers 'no'
        $page = ($global:HVConsole -join ' ') -replace '\s+', ' '
        $page | Should -Match ('WARN C:\\ClusterStorage\\Volume1\\VMs\\late\.vhdx was left behind by the move of WEB-01 \(2026-12-01 10:30 UTC\+00:00\), ' +
            'but was written to since: something may have used it\.')
        $page | Should -Match 'Mind: the record of step 5 names old files of OLD-N1'
        $files = (Read-GuardFile -Kind 'takedown')['files']
        "$($files.unexplained) $($files.kept)" | Should -Be '7 2'
    }

    # Given a move that left a file on the drive C: of AZL-N2 and one on its drive E:, while AZL-N1 has a file of the same name at the same place of each
    # drive, its E: being a cluster disk; When the files are compared; Then the one of AZL-N2 is explained and those of AZL-N1 are not; So that a
    # file of one server does not speak for that of another; As measured by the place of each.
    It 'S-DOWN-43: a file on the drive of one server is not explained by a move from another' {
        $global:HVOldFiles.Files['AZL-N1|\\?\E:\'] = @('Temp\left.vhdx|1073741824|2026-12-01')
        $null = Set-HVMoveProof -NoProof -Moves @((New-KnownMove 'APP-VM-03' 'C:\Temp\left.vhdx' -From 'azl-n2.corp.example'),
            (New-KnownMove 'WEB-01' 'E:\Temp\left.vhdx' -From 'azl-n2.corp.example'))
        $null = Get-KnownSorted
        $disk = @($script:Found.Places | Where-Object { $_.Place.Kind -eq 'disk' })[0]
        "$(@($disk.Kept).Count) $($disk.Seen.Files)" | Should -Be '0 1'
        $on = { param($key) @($script:Found.Places | Where-Object { $_.Place.Name -eq 'C:' -and $_.Place.On -eq $key })[0] }
        "$(@((& $on 'AZL-N2').Kept).Count) $((& $on 'AZL-N2').Seen.Files)" | Should -Be '1 0'
        "$(@((& $on 'AZL-N1').Kept).Count) $((& $on 'AZL-N1').Seen.Files)" | Should -Be '0 1'
    }

    # Given a move from a server that left the old cluster since, which the list of step 17, the record of step 11, the proof of step 5 or the parameters
    # still name; When the files are compared; Then each of these four alone is enough to explain its file, and the name of another cluster is not;
    # So that the files of the first server, which was taken out by hand, do not frighten anybody; As measured by the two lists.
    It 'S-DOWN-43: a server that left the old cluster is known from each of the four places that name it' {
        $entry = New-KnownMove 'APP-VM-03' "$script:Shared\VMs\one.vhdx" -From 'OLD-N3'
        $null = Set-HVMoveProof -NoProof -Moves @($entry)
        (Get-KnownSorted).Kept | Should -Be ''
        Save-DownSections -Sections ([ordered]@{ cluster = @{ name = 'AZL-NEW' }; nodes = @(@{ name = 'OLD-N3'; tag = 'ABC1233' }) })
        (Get-KnownSorted).Kept | Should -Be '' -Because 'that list is of another cluster'
        Save-DownSections -Sections ([ordered]@{ cluster = @{ name = 'AZL-OLD' }; nodes = @(@{ name = 'OLD-N3'; tag = 'ABC1233' }) })
        (Get-KnownSorted).Kept | Should -Be 'one.vhdx'
        [System.IO.File]::Delete((Get-GuardFilePath -Kind 'takedown'))
        [System.IO.File]::WriteAllText((Get-ChapterTwoDrainRecordPath), '{ "records": { "AZL-OLD": { "node": "OLD-N3" } } }')
        (Get-KnownSorted).Kept | Should -Be 'one.vhdx'
        [System.IO.File]::Delete((Get-ChapterTwoDrainRecordPath))
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = @{ name = 'AZL-OLD'; node = 'OLD-N3.corp.example' } })
        (Get-KnownSorted).Kept | Should -Be 'one.vhdx'
        Save-ChapterTwoParameters -Sections ([ordered]@{ oldCluster = @{ name = 'AZL-NEW'; node = 'OLD-N3.corp.example' } })
        (Get-KnownSorted).Kept | Should -Be ''
        $null = Set-HVMoveProof -Cluster 'AZL-OLD' -Node 'old-n3.corp.example' -Moves @($entry)
        (Get-KnownSorted).Kept | Should -Be 'one.vhdx'
    }

    # Given a record of step 5 that cannot be read, or that another server wrote, and a record of step 16 that cannot be read; When the files are compared;
    # Then nothing is explained, the page names each record with the reason, and the volumes are read all the same; So that a broken record makes no
    # file look like an old copy; As measured by the lists and the doubts.
    It 'S-DOWN-43: a record that cannot be read explains nothing, and that is said' {
        $null = Set-HVMoveRecord -Text '{ "moves": ['
        [System.IO.File]::WriteAllText((Get-AcrossRecordPath), 'no record')
        $seen = Get-KnownSorted
        "$($seen.Kept)|$($seen.Late)|$(@($script:Found.Unread).Count)" | Should -Be '||0'
        $seen.Doubts.Count | Should -Be 2
        $seen.Doubts[0] | Should -Match '\Athe record of step 5 cannot be read \(.+\), so it explains no file\z'
        $seen.Doubts[1] | Should -Match '\Athe record of step 16 explains no file: .+HyperV-Node\.cluster-moves\.json cannot be read'
        [System.IO.File]::Delete((Get-AcrossRecordPath))
        $null = Set-HVMoveProof -NoProof -Computer 'AZN-01' -Moves @(New-KnownMove 'APP-VM-03' "$script:Shared\VMs\one.vhdx")
        $seen = Get-KnownSorted
        "$($seen.Kept)|$($seen.Doubts)" | Should -Be '|the record of step 5 is that of AZN-01, so it explains no file'
    }

    # Given a kept file of a move without a time, one that was written 50 minutes after its move, one 70 minutes after it, and one that carries no date;
    # When they are compared; Then the second alone is an old file of its move; So that a file counts as an old copy only when its date says so; As
    # measured by the two lists.
    It 'S-DOWN-43: a kept file counts as an old one only when its date fits its move' {
        $place = Get-DownFilePlace -With @{ Kind = 'shared'; Prefix = "$script:Shared\"; On = 'shared' }
        $moved = '2026-12-01 10:30 UTC+00:00'
        $mine = @(@('none', ''), @('soon', $moved), @('later', $moved), @('bare', $moved) | ForEach-Object {
                @{ Short = "$($_[0]).vhdx"; File = (Get-DownFileNamed -Path "$script:Shared\$($_[0]).vhdx" -Server 'AZL-N1' -Vm 'APP-VM-03' -At $_[1]) } })
        $found = @(@('none', '2026-12-01T10:00:00Z'), @('soon', '2026-12-01T11:20:00Z'), @('later', '2026-12-01T11:40:00Z'), @('bare', '') | ForEach-Object {
                @{ Path = "$($_[0]).vhdx"; Bytes = 10; Written = $_[1] } })
        $sorted = Get-DownFileSorted -Place $place -Mine $mine -Found $found
        @($sorted.Kept | ForEach-Object { $_.Path }) | Should -Be @("$script:Shared\soon.vhdx")
        @($sorted.Late | ForEach-Object { ($_.Path -split '\\')[-1] }) | Should -Be @('none.vhdx', 'later.vhdx', 'bare.vhdx')
    }
}
