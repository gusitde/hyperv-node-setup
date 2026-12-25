# The catch-up (letter C): the conditions of its lines K-1 to K-5 and of its list, one test for each: what counts, what counts once, what does
# not count, and what is said when a part of it could not be read. The world is Helpers/Extra.CatchUp.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # What a run knows after its tasks CU.1 to CU.4 in the world as it is now.
    function script:Get-CuSeen {
        $ctx = New-HVCatchUpContext
        Set-HVCatchUpReadOld -Ctx $ctx
        Set-HVCatchUpReadHere -Ctx $ctx
        return $ctx
    }
    # One more server of the old cluster, with its state and its service tag.
    function script:Add-CuServer {
        param([string]$State, [string]$Tag)
        $of = $global:HVAcross.Clusters['AZL-OLD']
        $of.Nodes = @($of.Nodes) + @([pscustomobject]@{ Name = 'AZL-N3'; Fqdn = 'azl-n3.corp.example'; State = $State })
        $global:HVCatchUp.Old['AZL-N3'] = $Tag
    }
    function script:Get-CuRow { param([string]$Name) return @($global:HVAcross.Rows | Where-Object { $_.name -eq $Name })[0] }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVAcross, HVCatchUp -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The catch-up: the lines of the old cluster and of this server' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
    }

    # Given the VM in which Azure Local runs its own services, on the old cluster; When its VMs are read; Then that one is not among them; So
    # that nobody waits for a VM that nobody moves; As measured by the VMs and line K-2.
    It "S-CATCH-97: Azure Local's own VM on the old cluster is not counted" {
        $name = ('ab' * 20) + '-control-plane-0-1d5f7465'
        $global:HVAcross.Rows = @($global:HVAcross.Rows) + @(New-HVAcrossRow -Name $name -Id '88888888-8888-4888-8888-888888888888' -On 'AZL-N1')
        $ctx = Get-CuSeen
        @($ctx.CatchUp.Old.Rows | ForEach-Object { $_.name }) | Should -Be @('APP-VM-01', 'APP-VM-02')
        Get-HVCatchUpLine -Ctx $ctx -Id 'K-2' | Should -Match '^K-2 OK: 2 VM\(s\), '
    }

    # Given a stopped role that does not say which VM it keeps, and one on a server whose VMs could not be read; When the roles are compared
    # with the VMs that show; Then the first is named, and the second is not: its server is named itself; So that no VM is missed, and none
    # is called hidden that nobody looked for; As measured by the names.
    It 'S-CATCH-98: a role without the id of its VM is named, and one on a server that could not be read is not judged' {
        $roles = @(@{ Role = 'PAYROLL-01'; State = 'Offline'; Owner = 'AZL-N1'; Id = '' },
            @{ Role = 'PAYROLL-02'; State = 'Offline'; Owner = 'AZL-N2'; Id = '99999999-9999-4999-8999-999999999999' })
        $old = @{ Problems = @{ 'AZL-N2' = 'Access is denied' }; Inside = @{ Roles = $roles } }
        @(Get-CatchUpHidden -Old $old -All @()) | Should -Be @('PAYROLL-01 (Offline)')
    }

    # Given a server of the old cluster that is down, and a record of step 11 for a server of the same name in another cluster; When line K-1
    # is made; Then the record explains nothing, and the line reads MISSING; So that a broken server is not taken for one that was freed; As
    # measured by the line.
    It 'S-CATCH-99: a server that is down is not explained by the pause of its namesake in another cluster' {
        Add-CuServer -State 'Down' -Tag 'ABC1233'
        Set-HVNewPaused -Node 'AZL-N3' -Cluster 'AZL-SITE2'
        Get-HVCatchUpLine -Ctx (Get-CuSeen) -Id 'K-1' | Should -Match '^K-1 MISSING: .*; AZL-N3 is down$'
    }

    # Given an old cluster whose service tags cannot be read; When the list is made; Then the servers whose tag nobody knows stand in one
    # piece with the reason; So that the person can set it right; As measured by the piece.
    It 'S-CATCH-100: when the service tags of the old cluster could not be read, the list says why' {
        $global:HVCatchUp.OldFails = 'x'
        $piece = @(Get-CatchUpJoinPieces -Seen (Get-CuSeen).CatchUp -File (Read-ChapterTwoParameters))[0]
        "$($piece.State): $($piece.'How much')" |
            Should -Match '^NOT KNOWN: AZL-N1, AZL-N2: the service tag is not known \(Connecting to remote server AZL-N1 failed'
    }

    # Given the server that step 11 paused, still up and paused, whose VMs could not be read; When line K-1 is made; Then the pause does not
    # explain it, and the line reads MISSING; and with its VMs read, and none there, the line reads OK; So that VMs which are still on it are
    # not forgotten; As measured by the line.
    It 'S-CATCH-101: a paused server is explained by step 11 only when it was read that no VM is on it' {
        $global:HVAcross.Clusters['AZL-OLD'].Nodes[1].State = 'Paused'
        $global:HVCatchUp.Old['AZL-N2'] = 'ABC1233'
        $ctx = Get-CuSeen
        Get-HVCatchUpLine -Ctx $ctx -Id 'K-1' | Should -Match '^K-1 OK: AZL-N1 is up; AZL-N2 is paused: step 11 took it out on '
        $ctx.CatchUp.Old.Problems['AZL-N2'] = 'Access is denied'
        Get-HVCatchUpLine -Ctx $ctx -Id 'K-1' | Should -Be 'K-1 MISSING: AZL-N1 is up; AZL-N2 is paused, and its VMs could not be read'
    }

    # Given a VM of the old cluster and one of this server whose size on disk could not be read; When their lines are made; Then both lines
    # read NOT CHECKED and name the VM; So that a sum with a hole is not taken for the whole; As measured by the lines.
    It 'S-CATCH-102: a VM whose size could not be read makes its line NOT CHECKED, on the old cluster and on this server' {
        foreach ($name in 'APP-VM-01', 'APP-VM-03') { (Get-CuRow $name).usedGB = $null }
        $ctx = Get-CuSeen
        Get-HVCatchUpLine -Ctx $ctx -Id 'K-2' | Should -Match '^K-2 NOT CHECKED: 2 VM\(s\), .*; the size of APP-VM-01 could not be read$'
        Get-HVCatchUpLine -Ctx $ctx -Id 'K-3' | Should -Match '^K-3 NOT CHECKED: 1 came from a cluster .*; the size of APP-VM-03 could not be read$'
    }

    # Given a VM of this server with which step 5 proved its path, and which it moved in earnest afterwards; When this server is read; Then
    # the VM waits here for the new cluster; So that a workload is not left out as a test VM; As measured by the VMs that came.
    It 'S-CATCH-103: a VM that proved the path of step 5 and then moved in earnest counts as work' {
        $of = @{ Name = 'LOCAL-VM-1'; Id = '44444444-4444-4444-8444-444444444444' }
        Set-HVCatchUpMoves -More @((New-HVCatchUpMove @of -Test $true), (New-HVCatchUpMove @of))
        @((Get-CuSeen).CatchUp.Here.Came | ForEach-Object { $_.name }) | Should -Be @('APP-VM-03', 'LOCAL-VM-1')
    }
}

Describe 'The catch-up: the room for the VMs, and the order of the work' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
    }

    # Given two thin volumes in one storage pool, and a fixed one; When their room is added up; Then the room of the pool counts once, unless
    # the volumes have less, and the fixed volume counts beside it; So that the same drives are not promised twice; As measured by the sums.
    It 'S-CATCH-104: thin volumes share the storage pool under them, and its room counts once' {
        $thin = { param($free) @{ Thin = $true; FsFreeGB = $free; PoolRoomGB = 1200; Ratio = 2; FreeGB = [math]::Min($free, 600) } }
        Get-CatchUpVolumeRoom -Rooms @((& $thin 1000), (& $thin 1000)) | Should -Be 600
        Get-CatchUpVolumeRoom -Rooms @((& $thin 100), (& $thin 200)) | Should -Be 300
        Get-CatchUpVolumeRoom -Rooms @((& $thin 1000), @{ Thin = $false; FreeGB = 50 }) | Should -Be 650
    }

    # Given the volume that Azure Local keeps for itself beside the one for workloads, and a volume whose room could not be read; When the room
    # on the volumes is read; Then the first does not count, and the second makes line K-5 NOT CHECKED with its reason; So that no VM is
    # promised a place that it does not get; As measured by the room and the line.
    It "S-CATCH-105: Azure Local's own volume is no room for VMs, and a volume that could not be read is not left out in silence" {
        $volume = $global:HVAcross.Volumes[0]
        $own = $volume.Clone()
        $own.Infra = $true; $own.Path = 'C:\ClusterStorage\Infrastructure_1'; $own.FreeGB = 90000
        $global:HVAcross.Volumes = @($volume, $own)
        $ctx = Get-CuSeen
        (Get-CatchUpDiskRoom -New $ctx.CatchUp.New).GB | Should -Be $volume.FreeGB
        Mock Get-NodePoolRoom { @{ Known = $false; Why = 'the storage pool did not answer' } }
        Get-HVCatchUpLine -Ctx $ctx -Id 'K-5' |
            Should -Match '^K-5 NOT CHECKED: .*; its volumes could not be read \(C:\\ClusterStorage\\UserStorage_1: the storage pool did not answer\)$'
    }

    # Given a new cluster with a second server that is paused; When its memory is read; Then only that of the server that is up counts; So that
    # no VM is promised to a server that takes none; As measured by the memory.
    It 'S-CATCH-106: the memory of a server that is not up does not count' {
        $global:HVJoin.Base.Nodes = @($global:HVJoin.Base.Nodes) + @(@{ Name = 'REAL-02'; State = 'Paused'; Model = 'Server R1'; Serial = 'ABC1239' })
        (Get-CatchUpMemoryRoom -New (New-HVCatchUpContext).CatchUp.New).GB | Should -Be 56
    }

    # Given VMs of this server that could not be read, and then a stopped role of the old cluster whose VM no server shows; When the lines of
    # the room are made; Then both read NOT CHECKED and say what is missing in the sum; So that half a sum is never called enough; As measured
    # by the lines.
    It 'S-CATCH-107: the room is NOT CHECKED while the VMs of this server were not read, or a stopped role hides a VM' {
        $ctx = Get-CuSeen
        $ctx.CatchUp.Here.Why = 'Access is denied'
        foreach ($id in 'K-4', 'K-5') {
            Get-HVCatchUpLine -Ctx $ctx -Id $id | Should -Match "^$id NOT CHECKED: .*; but the VMs of this server could not be read \(Access is denied\)`$"
        }
        $ctx.CatchUp.Here.Why = ''
        $ctx.CatchUp.Old.Hidden = @('PAYROLL-01 (Offline)')
        foreach ($id in 'K-4', 'K-5') {
            Get-HVCatchUpLine -Ctx $ctx -Id $id | Should -Match "^$id NOT CHECKED: .*; but no server shows .* PAYROLL-01 \(Offline\)`$"
        }
    }

    # Given VMs on this server and a record of step 5 that is cut in the middle; When the lines of the room are made; Then both read NOT CHECKED and
    # say that nobody knows which VMs of this server wait here; So that room for a part of the VMs is never called enough; As measured by the
    # lines.
    It 'S-CATCH-121: the room is NOT CHECKED while the record of step 5 cannot be used' {
        [System.IO.File]::WriteAllText((Get-HVMoveRecordPath), '{ "Moves": ')
        $ctx = Get-CuSeen
        $but = 'but the record of the moves of step 5 cannot be used, so nobody knows which VMs of this server wait here'
        foreach ($id in 'K-4', 'K-5') { Get-HVCatchUpLine -Ctx $ctx -Id $id | Should -Match "^$id NOT CHECKED: .*; $but`$" }
    }

    # Given a VM of this server that step 5 did not bring, that runs and is larger than the whole new cluster; the same one switched off; and none
    # at all; When the lines of the room are made; Then K-4 says how many of them run, and K-5 how many there are, with their size and names, as
    # not counted, and the sums stay without them; a VM that is off is named by K-5 alone; and without one neither line has these words; So that
    # who wants to move them too knows that their room is in no sum; As measured by the lines.
    It 'S-CATCH-122: the VMs of this server that step 5 did not bring are named as not counted' {
        $none = 'not counted: 1 VM\(s\) of this server that step 5 did not bring here'
        (Get-CuRow 'LOCAL-VM-1').usedGB = 90000
        $ctx = Get-CuSeen
        Get-HVCatchUpLine -Ctx $ctx -Id 'K-4' | Should -Match "^K-4 OK: the VMs need 8 GB of memory .*; $none \(4 GB: LOCAL-VM-1\); AZL-REAL has"
        Get-HVCatchUpLine -Ctx $ctx -Id 'K-5' | Should -Match "^K-5 OK: the VMs need 80 GB of disk .*; $none \(87\.89 TB: LOCAL-VM-1\); AZL-REAL has"
        $row = Get-CuRow 'LOCAL-VM-1'
        $row.running = $false
        $row.state = 'Off'
        $ctx = Get-CuSeen
        Get-HVCatchUpLine -Ctx $ctx -Id 'K-4' | Should -Not -Match 'not counted'
        Get-HVCatchUpLine -Ctx $ctx -Id 'K-5' | Should -Match $none
        $global:HVAcross.Rows = @($global:HVAcross.Rows | Where-Object { $_.name -ne 'LOCAL-VM-1' })
        $ctx = Get-CuSeen
        foreach ($id in 'K-4', 'K-5') { Get-HVCatchUpLine -Ctx $ctx -Id $id | Should -Match "^$id OK: (?!.*not counted)" }
    }

    # Given a VM that stands on the old cluster and on this server; When the room is added up; Then its files count once; So that nobody frees
    # room that is not needed; As measured by the sum of line K-5.
    It 'S-CATCH-108: a VM that stands on both sides needs its room once' {
        $global:HVAcross.Rows = @($global:HVAcross.Rows) +
            @(New-HVAcrossRow -Name 'APP-VM-03' -Id '33333333-3333-4333-8333-333333333333' -On 'AZL-N1' -State 'Off' -UsedGB 40)
        Get-HVCatchUpLine -Ctx (Get-CuSeen) -Id 'K-5' | Should -Match ': the VMs need 80 GB of disk \(80 GB on the old cluster, 0 GB on this server\)'
    }

    # Given two servers of the old cluster that the plan has under other names; When the list is made; Then each joins with the name and the
    # address that the plan has for its own service tag; So that no server gets the name of another one; As measured by the pieces.
    It 'S-CATCH-109: a server of the old cluster joins with what the plan has for its own service tag' {
        Add-CuServer -State 'Up' -Tag 'ABC1233'
        $pieces = @(Get-CatchUpJoinPieces -Seen (Get-CuSeen).CatchUp -File (Read-ChapterTwoParameters) | ForEach-Object { "$($_.Work): $($_.'How much')" })
        $pieces | Should -Be @('AZL-N1 (service tag ABC1232) joins AZL-REAL: as AZN-02, 10.10.50.12',
            'AZL-N3 (service tag ABC1233) joins AZL-REAL: as AZN-03, 10.10.50.13')
    }

    # Given memory that reaches when a server joins first, and disks that do not reach even for the VMs of the old cluster; When the list is
    # made; Then the room comes first, and the order of the work is the usual one; So that no server joins to help where it cannot; As measured
    # by the steps of the pieces, and by the advice for the memory and for the disks.
    It 'S-CATCH-110: when one part of the room is short, the list begins with it, whatever the other part says' {
        $ctx = Get-CuSeen
        $file = Read-ChapterTwoParameters
        $ctx.CatchUp.Room = @{ 'K-4' = 'join first'; 'K-5' = 'short' }
        $steps = @(Get-CatchUpPieces -Seen $ctx.CatchUp -File $file | Select-Object -Skip 2 | ForEach-Object { "$($_.Step)" })
        ($steps | Select-Object -Unique) -join ' > ' | Should -Be ' > 16 > 5 > 17 > 13, 14, 18'
        $of = @{ Old = 100; Here = 10; Room = 50; Seen = $ctx.CatchUp }
        Get-CatchUpOrderText @of -What 'memory' | Should -Match '^60 GB of memory are missing, .*: switch off the VMs that are not needed now, or let VMs wait'
        Get-CatchUpOrderText @of -What 'disk' | Should -Match '^60 GB of disk are missing, .*: remove the VMs that nobody needs any more, or let VMs wait'
    }

    # Given a new cluster of two servers, of which the second one does not say its address; When the cluster is read; Then the table names
    # that server with the reason, and the file keeps its planned address next to the real one of the first server; So that nobody takes a
    # planned address for one that was read; As measured by the table and the servers for the file.
    It 'S-CATCH-116: a server whose address could not be read is named, and its planned address stays' {
        $new = (New-HVCatchUpContext).CatchUp.New
        $new.Base.Nodes = @($new.Base.Nodes) + @(@{ Name = 'REAL-02'; State = 'Up'; Model = 'Server R1'; Serial = 'ABC1232' })
        Mock Get-ChapterTwoClusterNetwork -ParameterFilter { "$Node" -eq 'REAL-02' } { throw 'Access is denied.' }
        Read-CatchUpExtra -Cluster $new -Choice @{ Name = 'AZL-REAL'; Place = '' }
        $rows = @(Get-CatchUpExtraRows -Cluster $new | ForEach-Object { "$($_.Read): $($_.Value)" }) -join '|'
        $rows | Should -Match '\|Address: not read: REAL-02 \(Access is denied'
        $rows | Should -Match 'Address of REAL-01: 10\.10\.50\.81\|'
        $servers = @(Get-CatchUpServers -File (Read-ChapterTwoParameters) -New $new | ForEach-Object { "$($_.name) $($_.address)" })
        $servers[0, 1] | Should -Be @('REAL-01 10.10.50.81', 'REAL-02 10.10.50.12')
    }

    # Given VMs on this server and a record of step 5 that is cut in the middle; When the list is made; Then the piece of those VMs is NOT
    # KNOWN and says how many they are; So that a VM of the old cluster is not called one that this wizard did not bring; As measured by the
    # piece.
    It 'S-CATCH-111: the VMs of this server are NOT KNOWN in the list while the record of step 5 cannot be read' {
        [System.IO.File]::WriteAllText((Get-HVMoveRecordPath), '{ "Moves": ')
        $piece = Get-CatchUpHerePiece -Seen (Get-CuSeen).CatchUp
        "$($piece.State): $($piece.'How much')" | Should -Be 'NOT KNOWN: 2 VM(s) are here, and nobody noted where they came from'
    }

    # Given the new cluster noted as formed, and a wizard that was started for the old one, or for the new one, or with a cluster that was
    # typed; When the advice for step 5 is made; Then it names the start that leads to the new cluster, or says that step 5 works with it, or
    # asks; So that nobody moves the VMs back into the old cluster; As measured by the words.
    It 'S-CATCH-112: the advice for step 5 goes by the cluster that the wizard was started for' {
        Save-ChapterTwoParameters -Sections ([ordered]@{ formed = [ordered]@{ cluster = 'AZL-REAL'; at = '2026-12-23 10:00 UTC'; by = 'the catch-up' } })
        $of = @{ Seen = (New-HVCatchUpContext).CatchUp; File = (Read-ChapterTwoParameters) }
        $typed = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
        $typed | Add-Member -NotePropertyName FromSaved -NotePropertyValue @('ClusterName') -Force
        Get-CatchUpFiveText @of -Cfg $typed | Should -Be 'Step 5 asks which cluster is meant: take AZL-REAL.'
        Get-CatchUpFiveText @of -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }) |
            Should -Be 'This wizard was started for AZL-OLD. Start the wizard with .\Setup-HyperVNode.ps1 -ClusterName AZL-REAL for the moves to AZL-REAL.'
        Get-CatchUpFiveText @of -Cfg (New-HVCfg -Extra @{ ClusterName = 'azl-real.corp.example' }) |
            Should -Be 'Step 5 works with AZL-REAL, the cluster of the settings.'
    }
}
