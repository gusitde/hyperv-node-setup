# The catch-up (letter C of the first page), its readings one by one: the files of this wizard (S-CATCH-3), the servers of the old
# cluster and its stopped roles (S-CATCH-5, 19), the VMs of this server (S-CATCH-7), the room for the VMs (S-CATCH-12), and the values
# that go into the parameters file (S-CATCH-20 to 23). Whole runs are in Chapter2.CatchUp.Tests.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # What a run knows after its task CU.1, and after CU.2 and CU.3 with the two clusters of the stand-in.
    function script:Get-CuOwn { param($Settings = @{ ClusterName = 'AZL-SET' }) return (Get-CatchUpOwn -Cfg (New-HVCfg -Extra $Settings)) }
    function script:New-CuContext {
        param($Own = (Get-CuOwn))
        $ctx = @{ Cfg = (New-HVCfg); CatchUp = @{ Own = $Own; New = $null; Old = $null; Here = $null; Room = @{}
                Changes = @(); Taken = $false; LeftOut = ''; Lines = @() } }
        $new = Get-ChapterTwoClusterFacts -Name 'AZL-REAL' -Node 'REAL-01'
        Read-CatchUpExtra -Cluster $new -Choice @{ Name = 'AZL-REAL'; Place = 'OU=AZL-REAL,OU=Clusters,DC=corp,DC=example' }
        $ctx.CatchUp.New = $new
        return $ctx
    }
    function script:Set-CuOld {
        param($Ctx)
        $Ctx.CatchUp.Old = Get-CatchUpOld -Seen $Ctx.CatchUp -Choice @{ Name = 'AZL-OLD'; Place = 'OU=Old,DC=corp,DC=example' }
    }
    function script:Set-CuHere { param($Ctx) $Ctx.CatchUp.Here = Get-CatchUpHere -Ctx $Ctx }
    # A line in short: its id, its result, and what it found.
    function script:Get-CuLine { param($Line) return "$($Line.Id) $($Line.Result): $($Line.Found)" }
    function script:Get-CuK1 { param($Ctx) return (Get-CuLine (Get-CatchUpServersLine -Seen $Ctx.CatchUp -Old $Ctx.CatchUp.Old)) }
    function script:Get-CuK3 { param($Ctx) return (Get-CuLine (Get-CatchUpHereLine -Here $Ctx.CatchUp.Here -Record $Ctx.CatchUp.Own.Moves)) }
    function script:Get-CuRoom { param($Ctx, [int]$K) return (Get-CuLine @(Get-CatchUpRoomLines -Seen $Ctx.CatchUp)[$K - 4]) }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVAcross, HVCatchUp -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'What the catch-up reads' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
    }

    # Given a record of step 11, a plan of three servers and two moves of step 5, one of them a test; When task CU.1 reads the files; Then
    # it names the old cluster, the server that was taken out, the plan and the one move, and asks no computer; So that nothing is asked
    # twice; As measured by its rows and the reads of the stand-ins.
    It 'S-CATCH-3: the files name the old cluster, the server that was taken out, the plan and the moves, and no computer is asked' {
        Set-HVCatchUpMoves -More @(New-HVCatchUpMove -Name 'PATH-TEST' -Id '66666666-6666-4666-8666-666666666666' -Test $true)
        $rows = @(Get-CatchUpOwnRows -Own (Get-CuOwn) | ForEach-Object { "$($_.Read)=$($_.Value)" })
        $rows[0] | Should -Be 'Old cluster=AZL-OLD (from the record of step 11)'
        $rows[1] | Should -Match '^Server taken out of it=AZL-N2 of AZL-OLD, paused by step 11 on \d{4}-'
        $rows[2] | Should -Be 'New cluster, as planned=AZL-NEW, 1 server(s) at the start and 3 in the end: AZN-01, AZN-02, AZN-03'
        $rows[4] | Should -Be 'VMs that step 5 moved=1'
        $global:HVCatchUp.Reads.Count + $global:HVJoin.Reads.Count + $global:HVJoin.Asked.Count | Should -Be 0
    }

    # Given each file that can name the old cluster, one after the other; When the name is worked out; Then the record of step 11 goes
    # before the parameters file, that one before the settings, which only guess, and the cluster that is noted as formed is never the
    # old one; So that the right cluster is proposed; As measured by the name, where it comes from, and whether it is sure.
    It 'S-CATCH-3: the old cluster is named by the record of step 11, else by the parameters, else by the settings, and never the new one' {
        $of = {
            param($paused, $file, $set)
            $own = @{ Pauses = @($paused); Drains = @{ All = @{} }; Across = @{ Moves = @() }; Sections = $file }
            $r = Select-CatchUpOld -Names @(Get-CatchUpOldNames -Own $own -Cfg @{ ClusterName = $set })
            "$($r.Name) $($r.Sure) $($r.From)"
        }
        $file = [pscustomobject]@{ formed = [pscustomobject]@{ cluster = 'AZL-REAL' }; oldCluster = [pscustomobject]@{ name = 'AZL-OLD2' } }
        & $of @{ Cluster = 'AZL-OLD/2026-12-20' } $file 'AZL-SET' | Should -Be 'AZL-OLD True the record of step 11'
        & $of $null $file 'AZL-SET' | Should -Be 'AZL-OLD2 True the parameters file'
        & $of $null ([pscustomobject]@{}) 'azl-set.corp.example' | Should -Be 'azl-set False the settings'
        & $of $null ([pscustomobject]@{ formed = $file.formed }) 'azl-real' | Should -Be ' False '
        & $of @{ Cluster = 'AZL-REAL' } $file '' | Should -Be 'AZL-OLD2 True the parameters file'
    }

    # Given a record of step 5 that is cut off, and one of another server; When task CU.1 reads it; Then it is named as a doubt, and task
    # CU.4 says of the VMs that nobody knows where they came from; So that a broken file is never taken for an empty one; As measured by
    # the sentence and the line.
    It 'S-CATCH-3: a file that cannot be used is named, and never taken for empty' {
        $path = Get-HVMoveRecordPath
        $good = [System.IO.File]::ReadAllText($path)
        foreach ($case in @(@('{ "Moves": ', 'cannot be read'), @($good.Replace('HV-NODE-01', 'HV-NODE-09'), 'was written by another server'))) {
            [System.IO.File]::WriteAllText($path, $case[0])
            $own = Get-CuOwn
            @($own.Doubts).Count | Should -Be 1
            $own.Doubts[0] | Should -Match "the record of step 5 .* $($case[1])"
            $ctx = @{ Cfg = (New-HVCfg); CatchUp = @{ Own = $own } }
            Set-CuHere -Ctx $ctx
            Get-CuK3 -Ctx $ctx | Should -Match '^K-3 NOT CHECKED: 2 VM\(s\) are here, and the record of step 5 cannot be used'
        }
    }

    # Given a server of the old cluster that is down, which is a server of the new cluster by its service tag, or which step 11 took out,
    # or of which nobody knows anything; When task CU.3 reads the cluster; Then line K-1 says why in the first two cases and reads OK,
    # and MISSING in the third; So that no VM is forgotten on a server that is only broken; As measured by the line.
    It 'S-CATCH-5: a server that is down is explained, or named as missing' {
        $ctx = New-CuContext
        Set-CuOld -Ctx $ctx
        Get-CuK1 -Ctx $ctx | Should -Be 'K-1 OK: AZL-N1 is up; AZL-N2 is down: it is the server REAL-01 of AZL-REAL now'
        $ctx.CatchUp.New.Base.Nodes[0].Serial = 'ABC9999'
        Get-CuK1 -Ctx $ctx | Should -Match '^K-1 OK: .*AZL-N2 is down: step 11 took it out on '
        $ctx.CatchUp.Own.Pauses = @()
        Get-CuK1 -Ctx $ctx | Should -Be 'K-1 MISSING: AZL-N1 is up; AZL-N2 is down'
        (Get-CatchUpServersLine -Seen $ctx.CatchUp -Old $ctx.CatchUp.Old).Do | Should -Match 'Bring AZL-N2 up again, or find out why it is not'
    }

    # Given a stopped role on the old cluster whose VM no server shows, and one whose VM is shown; When task CU.3 reads the VMs; Then line
    # K-2 names the hidden one and reads MISSING, and the list of what is left names it too; So that a VM that is switched off is not
    # left behind; As measured by the line and the piece of the list.
    It 'S-CATCH-19: a VM that is hidden by a stopped role is named' {
        $global:HVCatchUp.Roles = @(@{ Name = 'APP-VM-01'; Kind = 'VirtualMachine'; Owner = 'AZL-N1'; State = 'Offline' },
            @{ Name = 'APP-VM-09'; Kind = 'VirtualMachine'; Owner = 'AZL-N1'; State = 'Offline' },
            @{ Name = 'Files'; Kind = 'FileServer'; Owner = 'AZL-N1'; State = 'Offline' })
        $ctx = New-CuContext
        Set-CuOld -Ctx $ctx
        $line = Get-CatchUpVmsLine -Old $ctx.CatchUp.Old
        Get-CuLine $line | Should -Match '^K-2 MISSING: 2 VM\(s\), .*; no server shows the VM of 1 role\(s\) of AZL-OLD: APP-VM-09 \(Offline\)$'
        $line.Do | Should -Match 'Start each of these roles on AZL-OLD'
        (Get-CatchUpOldPiece -Seen $ctx.CatchUp).'How much' | Should -Match '; no server shows the VM of 1 role\(s\) of AZL-OLD: APP-VM-09 \(Offline\)$'
        $ctx.CatchUp.Old.Rows = @()
        (Get-CatchUpOldPiece -Seen $ctx.CatchUp).State | Should -Be 'NOT KNOWN'
    }

    # Given one VM that step 5 brought from a cluster, one of the person's own, the test VM of step 1 and a VM of the test of step 5; When
    # task CU.4 reads this server; Then the first waits for the new cluster, the second is named, and the two test VMs are not counted; So
    # that the list holds the real work; As measured by the line, also when Hyper-V does not answer or is not there.
    It 'S-CATCH-7: a VM that came from a cluster waits here, another one is named, a test VM is not counted' {
        Set-HVCatchUpMoves -More @(New-HVCatchUpMove -Name 'PATH-TEST' -Id '66666666-6666-4666-8666-666666666666' -Test $true)
        $global:HVAcross.Rows += New-HVAcrossRow -Name 'PATH-TEST' -Id '66666666-6666-4666-8666-666666666666' -On 'HV-NODE-01' -UsedGB 1 -Clustered $false
        $ctx = New-CuContext
        Set-CuHere -Ctx $ctx
        Get-CuK3 -Ctx $ctx | Should -Be 'K-3 OK: 1 came from a cluster and wait here: APP-VM-03. Not brought by this wizard, and yours to decide: LOCAL-VM-1'
        Mock Get-MoveRows { throw 'The Hyper-V service does not answer.' }
        Set-CuHere -Ctx $ctx
        Get-CuK3 -Ctx $ctx | Should -Be 'K-3 NOT CHECKED: they could not be read: The Hyper-V service does not answer'
        (Get-CatchUpHerePiece -Seen $ctx.CatchUp).State | Should -Be 'NOT KNOWN'
        Mock Get-Command { $null } -ParameterFilter { $Name -eq 'Get-VM' }
        Set-CuHere -Ctx $ctx
        Get-CuK3 -Ctx $ctx | Should -Be 'K-3 NOT CHECKED: they could not be read: the commands of Hyper-V are not on this server (step 1 installs them)'
    }

    # Given VMs that need more memory than the new cluster has free, first so that those of the old cluster fit alone, then so that not
    # even they fit; and a disk with too little room; When task CU.6 adds up; Then the lines read MISSING with the figures and the order
    # that helps; So that the first move does not start into a full cluster; As measured by the lines.
    It 'S-CATCH-12: too little memory or room is named with its figures and with the order that helps' {
        $ctx = New-CuContext
        Set-CuOld -Ctx $ctx
        Set-CuHere -Ctx $ctx
        Get-CuRoom -Ctx $ctx -K 4 |
            Should -Be ('K-4 OK: the VMs need 8 GB of memory (4 GB on the old cluster, 4 GB on this server); the 1 VM(s) that are off need 4 GB more ' +
                'once they are started; AZL-REAL has 56 GB for them')
        Get-CuRoom -Ctx $ctx -K 5 | Should -Match '^K-5 OK: '
        $global:HVCatchUp.Memory = 14
        $line = @(Get-CatchUpRoomLines -Seen $ctx.CatchUp)[0]
        Get-CuLine $line | Should -Match '^K-4 MISSING: the VMs need 8 GB .*; AZL-REAL has 6 GB for them$'
        $line.Do | Should -Match '^The VMs of the old cluster fit alone \(4 GB of memory\)\. Move them first \(step 16\), take the old cluster down'
        $global:HVCatchUp.Memory = 10
        @(Get-CatchUpRoomLines -Seen $ctx.CatchUp)[0].Do | Should -Match '^6 GB of memory are missing, and the VMs of the old cluster alone do not fit either'
        foreach ($row in $ctx.CatchUp.Old.Rows) { $row.usedGB = 5000 }
        Get-CuRoom -Ctx $ctx -K 5 | Should -Match '^K-5 MISSING: the VMs need .* of disk '
    }

    # Given a server of the new cluster whose memory cannot be read, volumes that do not answer, and VMs that could not be read; When task
    # CU.6 adds up; Then the lines read NOT CHECKED with the reason, never OK; So that nobody relies on half a sum; As measured by the lines.
    It 'S-CATCH-12: what could not be read makes a line NOT CHECKED, never OK' {
        $ctx = New-CuContext
        Set-CuOld -Ctx $ctx
        Set-CuHere -Ctx $ctx
        $ctx.CatchUp.Old.Problems['AZL-N1'] = 'Access is denied'
        Get-CuRoom -Ctx $ctx -K 4 | Should -Match '^K-4 NOT CHECKED: .*; but the VMs of AZL-N1 could not be read \(Access is denied\)$'
        $global:HVCatchUp.MemoryFails = 'Access is denied'
        Get-CuRoom -Ctx $ctx -K 4 | Should -Match 'K-4 NOT CHECKED: .*; the free memory of REAL-01 could not be read \(Access is denied\)$'
        Mock Get-ClusterVolumes { throw 'The cluster service is not running.' }
        Get-CuRoom -Ctx $ctx -K 5 | Should -Match 'K-5 NOT CHECKED: .*; its volumes could not be read \(The cluster service is not running\)$'
        Mock Test-ClusterTools { $false }
        Get-CuRoom -Ctx $ctx -K 5 | Should -Match 'the cluster commands are not on this server \(task 16\.1 installs them\)$'
    }
}
