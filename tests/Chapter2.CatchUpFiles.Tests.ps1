# The catch-up (letter C): files and answers of every kind: a file that cannot be read, a server without Hyper-V, a list of one. Each test
# says what must hold. The world is Helpers/Extra.CatchUp.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll { Restore-HVEnvironment }

Describe 'The catch-up: files and answers of the catch-up' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
    }

    # Given the file with the marks of the steps, cut in the middle; When the catch-up reads the files of the wizard; Then it names that file,
    # as every other one that cannot be read, and does not show its steps as none.
    It 'S-CATCH-74: a file of marks that cannot be read is named, and is not taken for empty' {
        $cut = '{ "_computer": "HV-NODE-01", "1": { "code": 0, "at": "2026-'
        [System.IO.File]::WriteAllText((Get-PhaseStatePath), $cut)
        $null = Invoke-HVCatchUp
        [System.IO.File]::ReadAllText((Get-PhaseStatePath)) | Should -BeExactly $cut -Because 'a person may still read in it what was done'
        $left = @((Read-PhaseState).Keys | Sort-Object { [int]$_ }) -join ','
        $row = [regex]::Match((Get-HVCatchUpConsole), 'Steps that are done .{0,20}').Value
        $named = ((Get-HVCatchUpText) -replace 'Kept as it was: \S+', '') -match 'HyperV-Node\.phases\.json'
        $named | Should -BeTrue -Because "the table says '$row'; the file holds the steps $left afterwards"
        Get-HVCatchUpText | Should -Match 'No step is marked as done: '
    }

    # Given a new cluster whose version of Azure Local could not be read; When C runs and every question is answered yes; Then task CU.5 is
    # left out and names line C-1, and neither the parameters nor the marks are written; So that no cluster is taken over that may be none
    # of Azure Local; As measured by the bytes of the parameters, the marks and the row.
    It 'S-CATCH-113: a new cluster whose version could not be read is not written into the files' {
        $global:HVJoin.Fails['System'] = 'Access is denied.'
        $was = [System.IO.File]::ReadAllText((Get-ChapterTwoParametersPath))
        $null = Invoke-HVCatchUp
        [System.IO.File]::ReadAllText((Get-ChapterTwoParametersPath)) | Should -BeExactly $was
        @((Read-PhaseState).Keys).Count | Should -Be 0 -Because 'no step is done without this wizard on a cluster that nobody knows'
        (Get-HVConsoleMatch '^  CU\.5  .* SKIP ').Count | Should -Be 1
        "$(Get-HVCatchUpConsole) $(Get-HVCatchUpText)" | Should -Match 'it was not read that the new cluster is an Azure Local system \(line C-1\)'
    }

    # Given marks of the steps that this server does not let the wizard write; When a yes was given; Then the parameters are taken over, the
    # task has gaps and names the steps whose marks are missing; So that nobody waits for a first page that says done; As measured by the
    # words and the row.
    It 'S-CATCH-114: marks that could not be written are named, and the task has gaps' {
        Mock Save-PhaseResult { }
        $null = Invoke-HVCatchUp
        Get-HVCatchUpText | Should -Match 'holds what was read of AZL-REAL; the marks of the steps 7, 8, 10, 12, 13, 14, 15 could not be written'
        (Get-HVConsoleMatch '^  CU\.5  .* GAPS ').Count | Should -Be 1
    }

    # Given a parameters file that lacks nothing once the real values are in it, and no step run yet; When a yes was given; Then the steps 7
    # to 10 and 12 to 15 are marked as done without this wizard, and step 11, which pauses a node of the old cluster, is not; So that the
    # first page does not send anybody back to work that a cluster which stands has behind it; As measured by the marks of the first page.
    It 'S-CATCH-118: with a file that lacks nothing the steps 7 to 10 are marked too, and step 11 is not' {
        $global:HVCatchUp.More.Address = '10.10.50.60'
        $net = (Read-ChapterTwoParameters).network
        $net | Add-Member -NotePropertyName storageVlans -NotePropertyValue @(711, 712) -Force
        Save-ChapterTwoParameters -Sections ([ordered]@{ network = $net })
        $null = Invoke-HVCatchUp
        Get-HVCatchUpText | Should -Match 'After a yes the first page says of step 7, 8, 9, 10, 12, 13, 14, 15: done without this wizard\.'
        Get-HVCatchUpText | Should -Not -Match 'Step 9 is not marked'
        $lines = @(Get-FirstPageEntries -State (Read-PhaseState))
        @(7..15 | ForEach-Object { "$_ $($lines[$_ - 1].Mark)".Trim() }) |
            Should -Be @('7 done', '8 done', '9 done', '10 done', '11', '12 done', '13 done', '14 done', '15 done')
    }

    # Given a parameters file that still lacks values once the real ones are in it, and a step 9 that ended with gaps; When a yes was given;
    # Then step 9 keeps its own note, and the task names what is missing, the task that asks for it and which step needs it; So that a green
    # mark never stands for a file with holes; As measured by the note of step 9 and the words.
    It 'S-CATCH-119: step 9 is not marked while the file lacks something, and what is missing is named' {
        Save-PhaseResult -Phase 9 -Code 1
        $was = (Read-PhaseState)['9']
        $null = Invoke-HVCatchUp
        $now = (Read-PhaseState)['9']
        "$($now.code) $($now.at) $($now.outside)" | Should -Be "$($was.code) $($was.at) $($was.outside)"
        Get-HVCatchUpText | Should -Match ('Step 9 is not marked as done, for the file lacks something: the first of the six addresses: it is not set; ' +
            'the VLAN of the first storage network: it is not set; the VLAN of the second storage network: it is not set\. Task 9\.2 asks for it\. ' +
            'Moving VMs \(step 16\) does not need it, a server that joins later \(step 18\) does\.')
    }

    # Given a cluster that the catch-up noted as formed and that has every server of the plan, and steps 9, 10 and 14 whose last run did not
    # go through; When C runs once more and is answered yes; Then these steps say done without this wizard, and a step that was done keeps
    # its own note; So that nobody is sent back to steps that a cluster which stands has behind it; As measured by the marks and the words.
    It 'S-CATCH-123: when no server of the plan joins later, an earlier run that did not go through gives way to the cluster that stands' {
        $global:HVCatchUp.More.Address = '10.10.50.60'
        $net = (Read-ChapterTwoParameters).network
        $net | Add-Member -NotePropertyName storageVlans -NotePropertyValue @(711, 712) -Force
        Save-ChapterTwoParameters -Sections ([ordered]@{ network = $net })
        $null = Invoke-HVCatchUp
        Save-ChapterTwoParameters -Sections ([ordered]@{ servers = @(@((Read-ChapterTwoParameters).servers)[0]) })
        foreach ($one in @(9, 1), @(10, 1), @(12, 0), @(14, 3)) { Save-PhaseResult -Phase $one[0] -Code $one[1] }
        $null = Invoke-HVCatchUp
        Get-HVCatchUpText | Should -Match 'After a yes the first page says of step 9, 10, 14: done without this wizard\.'
        $lines = @(Get-FirstPageEntries -State (Read-PhaseState))
        @(7..15 | ForEach-Object { "$_ $($lines[$_ - 1].Mark)".Trim() }) |
            Should -Be @('7 done', '8 done', '9 done', '10 done', '11', '12 done', '13 done', '14 done', '15 done')
        $lines[11].Text | Should -Match ' done \(step ended '
        $lines[13].Text | Should -Match ' done without this wizard \(seen '
    }

    # Given VMs on this server and Hyper-V's commands not on it; When the catch-up looks at this server; Then nothing says that no VM is here.
    It 'S-CATCH-75: without the commands of Hyper-V nobody says that no VM is here' {
        Mock Get-Command { $null } -ParameterFilter { "$Name" -eq 'Get-VM' }
        $null = Invoke-HVCatchUp
        $piece = @(Get-HVCatchUpPieces | Where-Object { $_ -match 'wait on this server' })[0]
        "$(Get-HVCatchUpSaid -Id 'K-3') / $piece" | Should -Not -Match 'no VM is here|done'
    }

    # Given a server of the new cluster with a service tag that the plan does not know, and the name of a planned server; When its values are
    # taken over; Then the iDRAC of the planned server, which is another machine, is not written to it.
    It 'S-CATCH-76: the iDRAC of a planned server does not end at another machine that has only its name' {
        $global:HVJoin.Base.Nodes = @(@{ Name = 'AZN-03'; State = 'Up'; Model = 'Server R1'; Serial = 'ABC9999' })
        $global:HVJoin.Of = @{ 'AZL-N1' = 'AZL-OLD'; 'AZN-03' = 'AZL-REAL' }
        $global:HVJoin.Guesses = @('AZL-N1', 'AZN-03')
        $global:HVCatchUp.Address = @{ 'AZN-03' = '10.10.50.81' }
        $before = @((Read-ChapterTwoParameters).servers | Where-Object { "$($_.name)" -eq 'AZN-03' })[0]
        $null = Invoke-HVCatchUp
        $after = @((Read-ChapterTwoParameters).servers | ForEach-Object { "$($_.name) $($_.serviceTag) $($_.idrac)" }) -join ', '
        $planned = "$($before.name) $($before.serviceTag) $($before.idrac)"
        $after | Should -Not -Match "ABC9999 $([regex]::Escape("$($before.idrac)"))" -Because "planned was $planned"
    }

    # Given a cluster of three servers that somebody built at once; When its values are taken over; Then the file keeps the rules of the
    # wizard: task 9.3, the check of the file, has no doubt about the count of the servers at the start.
    It 'S-CATCH-77: a cluster of three servers leaves a file that task 9.3 can check' {
        $global:HVJoin.Base.Nodes = @(foreach ($i in 1..3) { @{ Name = "REAL-0$i"; State = 'Up'; Model = 'Server R1'; Serial = "ABC123$i" } })
        $global:HVCatchUp.Address = @{ 'REAL-01' = '10.10.50.81'; 'REAL-02' = '10.10.50.82'; 'REAL-03' = '10.10.50.83' }
        $null = Invoke-HVCatchUp
        $file = Read-ChapterTwoParameters
        "$($file.cluster.serversAtStart) $($file.cluster.serversInTheEnd)" | Should -Be '3 3'
        Get-CheckStepLeftOut | Should -Match '^AZL-REAL is formed'
    }

    # Given two servers with 56 GB for VMs each, and one VM of the old cluster that runs with 100 GB; When the room is judged; Then K-4 is not
    # OK: no server of the new cluster can run that VM.
    It 'S-CATCH-78: a VM that no single server can hold does not read as one that has room' {
        $global:HVJoin.Base.Nodes = @(foreach ($i in 1..2) { @{ Name = "REAL-0$i"; State = 'Up'; Model = 'Server R1'; Serial = "ABC123$i" } })
        $global:HVCatchUp.Address = @{ 'REAL-01' = '10.10.50.81'; 'REAL-02' = '10.10.50.82' }
        $one = @($global:HVAcross.Rows | Where-Object { "$($_.computer)" -eq 'AZL-N1' })[0]
        $one.running = $true; $one.memNeedGB = 100
        foreach ($row in @($global:HVAcross.Rows | Where-Object { $_ -ne $one })) { $row.running = $false }
        $null = Invoke-HVCatchUp
        Get-HVCatchUpSaid -Id 'K-4' | Should -Not -Match '^OK ' -Because "$($one.name) needs 100 GB, and each server has 56 GB for VMs"
    }
}

Describe 'The catch-up: files and answers of every kind' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
    }

    # Three empty answers, a number that is not in the list, and a word: no cluster is chosen, the run ends, and no file changed.
    It 'S-CATCH-79: without a choice of the new cluster the run ends, and no file is written' {
        foreach ($answers in @('', '', ''), @('9', '0', 'x')) {
            $was = (Get-HVCatchUpFiles) | ConvertTo-Json -Depth 3
            Invoke-HVCatchUp -Answers $answers | Should -Not -Be 0
            ((Get-HVCatchUpFiles) | ConvertTo-Json -Depth 3) | Should -Be $was
        }
    }

    # The new cluster typed with its full name in small letters is the same cluster; the old one typed so in its place is refused, and so is
    # the new one typed as the old one; a cluster whose name begins with the name of the new one is another cluster.
    It 'S-CATCH-80: names are compared whole, without their case and without the domain' {
        $global:HVJoin.Known = @($global:HVJoin.Known) + @(@{ Name = 'AZL-REAL2'; Place = 'OU=X,DC=corp,DC=example' })
        $null = Invoke-HVCatchUp -Answers @('3', 'azl-real.corp.example', 'REAL-01', '', 'y')
        $file = Read-ChapterTwoParameters
        "$($file.formed.cluster)|$($file.cluster.name)|$($file.oldCluster.name)" | Should -Be 'AZL-REAL|AZL-REAL|AZL-OLD'
        $was = (Get-HVCatchUpFiles) | ConvertTo-Json -Depth 3
        Invoke-HVCatchUp -Answers @('3', 'azl-old.corp.example') | Should -Not -Be 0
        Invoke-HVCatchUp -Answers @('1', '3', 'azl-real.corp.example') | Should -Not -Be 0
        Get-HVCatchUpText | Should -Match 'AZL-REAL is the new cluster: the old one is asked here'
        ((Get-HVCatchUpFiles) | ConvertTo-Json -Depth 3) | Should -Be $was
    }

    # A second window that changes the parameters between the question and the yes: nothing is written.
    It 'S-CATCH-81: a file that another window changed during the question is not written over' {
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json'
        $other = [System.IO.File]::ReadAllText($path).Replace('"region":  "', '"region": "').Replace('AZN-03', 'AZN-77')
        Mock Read-YesNo { [System.IO.File]::WriteAllText($path, $other); return $true }
        Invoke-HVCatchUp -Answers @('1', '') | Should -Not -Be 0
        [System.IO.File]::ReadAllText($path) | Should -Be $other
        Get-HVCatchUpText | Should -Match 'was changed by somebody else since the question'
    }

    # Lists of one element stay lists in the file: one server, one DNS server, one time server.
    It 'S-CATCH-82: a list of one element is a list in the file, in both editions' {
        Set-HVPlanFile -Servers 1
        $global:HVJoin.Network.Dns = @('10.10.50.2')
        $global:HVCatchUp.More.TimeList = 'time.example,0x8'
        $null = Invoke-HVCatchUp
        $text = [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json')) -replace '\s+', ''
        $text | Should -Match '"dnsServers":\["10\.10\.50\.2"\]'
        $text | Should -Match '"timeServers":\["time\.example"\]'
        $text | Should -Match '"servers":\[\{'
    }

    # A wizard that never planned anything: no parameters file is there. The catch-up makes one with what it read, and says what is left.
    It 'S-CATCH-83: without a parameters file the catch-up writes one that holds the cluster, its server, and the old cluster' {
        [System.IO.File]::Delete((Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json'))
        Invoke-HVCatchUp | Should -Be 0
        $file = Read-ChapterTwoParameters
        $servers = @($file.servers | ForEach-Object { "$($_.name) $($_.serviceTag) $($_.address)" }) -join ', '
        "$($file.formed.cluster)|$($file.oldCluster.name)|$servers" | Should -Be 'AZL-REAL|AZL-OLD|REAL-01 ABC1231 10.10.50.81'
        @(Get-HVCatchUpPieces | Where-Object { $_ -match '^AZL-N1 .*joins' })[0] | Should -Match 'the plan has no name and no address for it'
    }

    # Given a planned server without a service tag, with a note under its number as a version before 2.7.0 wrote it; When the catch-up gives
    # its number to another server; Then that server does not get the note, and keeps its own; So that step 14 never takes one server for
    # another one, whose install it began; As measured by the notes of the first two servers afterwards.
    It 'S-CATCH-117: a note under the number of a server without a service tag does not end at another server' {
        $servers = @((Read-ChapterTwoParameters).servers)
        $servers[1].serviceTag = ''
        Save-ChapterTwoParameters -Sections ([ordered]@{ servers = $servers })
        Save-ChapterTwoParameters -Sections ([ordered]@{ install = [ordered]@{ bootDisks = [ordered]@{ '1' = 'DISK-A'; '2' = 'DISK-B'; '3' = 'DISK-C' } } })
        $global:HVJoin.Base.Nodes = @(@{ Name = 'REAL-01'; State = 'Up'; Model = 'Server R1'; Serial = "$($servers[2].serviceTag)" })
        $null = Invoke-HVCatchUp
        $file = Read-ChapterTwoParameters
        @($file.servers | ForEach-Object { "$($_.serviceTag)" }) | Should -Be @("$($servers[2].serviceTag)", "$($servers[0].serviceTag)", '')
        "$($file.install.bootDisks.'1') $($file.install.bootDisks.'2') $($file.install.bootDisks.'3')" | Should -Be 'DISK-C DISK-A '
    }

    # Given notes that stand at the number of a server: its name of today, and the boot disk that step 14 read of it; When the catch-up
    # changes the order of the servers; Then each note stands at the new number of its server; So that step 14 never takes one server for
    # another one, whose install it began; As measured by the notes of each service tag before and after.
    It 'S-CATCH-84: the note of a server follows its service tag to its new number' {
        $sections = [ordered]@{ prepare = [ordered]@{ namesToday = [ordered]@{ '1' = 'WIN-A'; '2' = 'AZL-N2.corp.example'; '3' = 'AZL-N1.corp.example' } }
            install = [ordered]@{ bootDisks = [ordered]@{ '1' = 'DISK-A'; '2' = 'DISK-B'; '3' = 'DISK-C' } } }
        $tags = @((Read-ChapterTwoParameters).servers | ForEach-Object { "$($_.serviceTag)" })
        Save-ChapterTwoParameters -Sections $sections
        $before = @{}
        foreach ($i in 1..3) { $before[$tags[$i - 1]] = "$($sections.prepare.namesToday["$i"]) $($sections.install.bootDisks["$i"])" }
        $global:HVJoin.Base.Nodes = @(@{ Name = 'REAL-01'; State = 'Up'; Model = 'Server R1'; Serial = $tags[2] })
        $null = Invoke-HVCatchUp
        $file = Read-ChapterTwoParameters
        "$(@($file.servers)[0].serviceTag)" | Should -Be $tags[2] -Because 'the order must change, or this test says nothing'
        for ($i = 0; $i -lt 3; $i++) {
            "$($file.prepare.namesToday."$($i + 1)") $($file.install.bootDisks."$($i + 1)")" | Should -Be $before["$(@($file.servers)[$i].serviceTag)"]
        }
    }
}
