# Phase 5, the record of the moves (Move/Record.ps1, Move/RecordUse.ps1): every field is checked when it is read, a forged
# entry is left out, a record that cannot be read is never taken for an empty one and never written over, a save replaces the
# record and keeps the one before as .bak, and a save before a change is read back. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b'
    $script:Id2 = '0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d'
    function script:New-TestEntry {
        param([string]$Id = $script:Id, [string]$Way = 'to this server', [string]$Result = 'moved', [hashtable]$More = @{})
        $e = [ordered]@{ at = '2026-12-08 10:00'; vm = 'APP-WEB01'; id = $Id; way = $Way; from = 'AZL-N1'; to = 'HV-NODE-01'; result = $Result; cards = @() }
        foreach ($k in $More.Keys) { $e[$k] = $More[$k] }
        return $e
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Reading the fields of an entry' {
    It 'a text of the record: only a text, at most Max characters, control characters shown as question marks' {
        Get-RecordText -Value 'abc' | Should -BeExactly 'abc'
        Get-RecordText -Value ('x' * 201) | Should -BeExactly ''
        Get-RecordText -Value 5 | Should -BeExactly ''
        Get-RecordText -Value @('a') | Should -BeExactly ''
        Get-RecordText -Value ('a' + [char]0x1B + 'b') | Should -BeExactly 'a?b'
    }
    It 'a computer name, a folder and a time of the record are taken only when they fit' {
        Get-RecordComputer 'AZL-N1' | Should -BeExactly 'AZL-N1'
        Get-RecordComputer 'AZL N1' | Should -BeExactly ''
        Get-RecordFolder 'C:\ClusterStorage\Volume1\APP' | Should -BeExactly 'C:\ClusterStorage\Volume1\APP'
        Get-RecordFolder 'C:\ClusterStorage\..\Windows' | Should -BeExactly ''
        Get-RecordStamp '2026-12-08 10:00' | Should -BeExactly '2026-12-08 10:00'
        Get-RecordStamp 'yesterday' | Should -BeExactly ''
    }
    It 'a card: its MAC in the one form, dynamic only when it is the value true, a VLAN only in the known words' {
        $c = ConvertTo-MoveCard -Card ([pscustomobject]@{ name = 'NIC'; mac = '00-15-5d-0a-0b-0c'; was = 'SW1'; now = ''; dynamic = 'yes'; vlan = 'VLAN 20' })
        $c.mac | Should -BeExactly '00155D0A0B0C'
        $c.dynamic | Should -BeFalse
        $c.vlan | Should -BeExactly 'VLAN 20'
        (ConvertTo-MoveCard -Card ([pscustomobject]@{ mac = '00155D0A0B0C'; vlan = 'VLAN x; calc'; dynamic = $true })).vlan | Should -BeExactly ''
        ConvertTo-MoveCard -Card ([pscustomobject]@{ mac = 'nope' }) | Should -BeNullOrEmpty
    }
    It 'a role: its name at most 200 characters, preferred owners only computer names, the rest of its facts kept as text' {
        $g = ConvertTo-MoveGroup -Group ([pscustomobject]@{ name = 'APP-WEB01'; priority = 3000; preferred = @('AZL-N1', 'bad name'); antiAffinity = @('web')
                failoverThreshold = '4294967295'; failoverPeriod = '6'; autoFailback = 'Prevent' })
        $g.name | Should -BeExactly 'APP-WEB01'
        $g.priority | Should -Be 3000
        @($g.preferred) | Should -Be @('AZL-N1')
        @($g.antiAffinity) | Should -Be @('web')
        $g.failoverPeriod | Should -BeExactly '6'
        ConvertTo-MoveGroup -Group ([pscustomobject]@{ name = ('r' * 300) }) | Should -BeNullOrEmpty
    }
    It "Hyper-V's answer and the repair note: numbers only, computer names only" {
        $a = ConvertTo-MoveClustered -Value ([pscustomobject]@{ ids = @(21026, '33012', 'x', $true); error = '' })
        @($a.ids) | Should -Be @(21026, 33012)
        ConvertTo-MoveClustered -Value 'text' | Should -BeNullOrEmpty
        (ConvertTo-MoveRepair -Value ([pscustomobject]@{ cluster = 'AZL-OLD'; node = 'AZL-N1'; at = '2026-12-08 10:00' })).cluster | Should -BeExactly 'AZL-OLD'
        ConvertTo-MoveRepair -Value ([pscustomobject]@{ cluster = 'A B' }) | Should -BeNullOrEmpty
    }
}

Describe 'A forged entry' {
    It 'an id that is no GUID, or a way that is none of the four, leaves the entry out' {
        ConvertTo-MoveEntry -Entry ([pscustomobject](New-TestEntry -Id 'not-a-guid')) | Should -BeNullOrEmpty
        ConvertTo-MoveEntry -Entry ([pscustomobject](New-TestEntry -Way 'to anywhere')) | Should -BeNullOrEmpty
    }
    It 'a node name with a space, a folder with a parent part and an unknown care are left empty; the entry stays' {
        $more = @{ from = 'AZL N1'; fromFolder = 'C:\ClusterStorage\..\x'; care = 'kept'; net = 'fine'; state = 'Run ning'; seconds = '12'; live = 'now' }
        $e = ConvertTo-MoveEntry -Entry ([pscustomobject](New-TestEntry -More $more))
        $e.id | Should -BeExactly $script:Id
        $e.from | Should -BeExactly ''
        $e.fromFolder | Should -BeExactly ''
        $e.care | Should -BeExactly ''
        $e.net | Should -BeExactly ''
        $e.state | Should -BeExactly ''
        $e.seconds | Should -Be 12
        $e.live | Should -BeExactly ''
    }
    It 'a folder of the record that lies outside its place is not used: here under the Hyper-V folder, on the cluster under a workload volume' {
        $row = [pscustomobject]@{ name = 'APP-WEB01'; id = $script:Id }
        Get-HostMoveFolder -Cfg @{ Root = 'V:\Hyper-V' } -Row $row -Wish 'C:\Windows\System32' | Should -BeExactly 'V:\Hyper-V\APP-WEB01'
        Get-HostMoveFolder -Cfg @{ Root = 'V:\Hyper-V' } -Row $row -Wish 'V:\Hyper-V\old' | Should -BeExactly 'V:\Hyper-V\old'
        $vol = @{ Path = 'C:\ClusterStorage\UserStorage_1'; State = 'Online'; Infra = $false }
        $infra = @{ Path = 'C:\ClusterStorage\Infrastructure_1'; State = 'Online'; Infra = $true }
        $spot = Get-MoveFolder -Volume $vol -Volumes @($vol, $infra) -Row $row -Origin @{ fromFolder = 'C:\Windows\System32' } -Fqdn 'azl-n1.corp.example'
        $spot.Folder | Should -BeExactly 'C:\ClusterStorage\UserStorage_1\APP-WEB01'
        $spot = Get-MoveFolder -Volume $vol -Volumes @($vol, $infra) -Row $row -Origin @{ fromFolder = 'C:\ClusterStorage\Infrastructure_1\APP' } -Fqdn 'x'
        $spot.Folder | Should -BeExactly 'C:\ClusterStorage\UserStorage_1\APP-WEB01'
    }
    It 'a proof: computer names only; a care that the record does not name counts as skipped' {
        (ConvertTo-MoveProof -Proof ([pscustomobject]@{ cluster = 'AZL-OLD'; node = 'AZL-N1'; care = $true })).care | Should -BeExactly 'skipped'
        $failed = [pscustomobject]@{ cluster = 'AZL-OLD'; node = 'AZL-N1'; care = 'failed'; careWhy = 'x' }
        (ConvertTo-MoveProof -Proof $failed).care | Should -BeExactly 'failed'
        ConvertTo-MoveProof -Proof ([pscustomobject]@{ cluster = 'AZL OLD'; node = 'AZL-N1' }) | Should -BeNullOrEmpty
    }
}

Describe 'Read-MoveRecord and Save-MoveRecord' {
    BeforeEach {
        $script:Path = Join-Path $TestDrive 'HyperV-Node.moves.json'
        Remove-Item -LiteralPath $script:Path, "$($script:Path).bak" -Force -ErrorAction SilentlyContinue
        Mock Get-MoveRecordPath { $script:Path }
        Mock Write-Line { }
        $env:COMPUTERNAME = 'HV-NODE-01'
    }
    It 'no file: an empty record, state none' {
        $r = Read-MoveRecord
        $r.State | Should -BeExactly 'none'
        @($r.Moves).Count | Should -Be 0
    }
    It 'a file that cannot be read is broken, never empty, and it is not written over: <Label>' -ForEach @(
        @{ Label = 'no JSON'; Text = '{ broken' }, @{ Label = 'a list'; Text = '[1, 2]' }, @{ Label = 'a text'; Text = '"x"' }
    ) {
        [System.IO.File]::WriteAllText($script:Path, $Text)
        $r = Read-MoveRecord
        $r.State | Should -BeExactly 'broken'
        $r.Why | Should -Not -BeNullOrEmpty
        Save-MoveRecord -Record $r | Should -BeFalse
        [System.IO.File]::ReadAllText($script:Path) | Should -BeExactly $Text
    }
    It "another computer's file: an empty record, state other, the computer named" {
        [System.IO.File]::WriteAllText($script:Path, '{ "_computer": "OTHER-SRV", "moves": [] }')
        $r = Read-MoveRecord
        $r.State | Should -BeExactly 'other'
        $r.Computer | Should -BeExactly 'OTHER-SRV'
    }
    It 'a save and a read give the entries back; a second save keeps the first as .bak and leaves no temp file' {
        $r = Read-MoveRecord
        $card = [ordered]@{ name = 'NIC'; mac = '00155D0A0B0C'; was = 'SW'; now = 'SW'; dynamic = $true; vlan = 'untagged' }
        Add-MoveEntry -Record $r -Entry (New-TestEntry -More @{ cards = @($card) })
        Set-MoveProof -Record $r -Cluster 'AZL-OLD' -Node 'AZL-N1' -Care 'proven' -Clustered @{ ids = @(21026); error = '' }
        Save-MoveRecord -Record $r | Should -BeTrue
        Test-Path -LiteralPath "$($script:Path).bak" | Should -BeFalse
        Save-MoveRecord -Record $r | Should -BeTrue
        Test-Path -LiteralPath "$($script:Path).bak" | Should -BeTrue
        Test-Path -LiteralPath "$($script:Path).tmp" | Should -BeFalse
        $back = Read-MoveRecord
        $back.State | Should -BeExactly 'ok'
        @($back.Moves).Count | Should -Be 1
        @($back.Moves)[0].cards[0].dynamic | Should -BeTrue
        $back.Proof.care | Should -BeExactly 'proven'
        @($back.Proof.clustered.ids) | Should -Be @(21026)
    }
    It 'Save-MoveIntent reads the entry back; when the record cannot be written it throws, and the step that called it changes nothing' {
        $r = Read-MoveRecord
        $e = New-TestEntry -Result 'removing role'
        Save-MoveIntent -Record $r -Entry $e
        @((Read-MoveRecord).Moves | Where-Object { $_.result -eq 'removing role' }).Count | Should -Be 1
        @($r.Moves).Count | Should -Be 1
        Mock Write-MoveRecordFile { throw 'disk full' }
        $next = New-TestEntry -Result 'moving' -Way 'to the cluster'
        { Save-MoveIntent -Record $r -Entry $next } | Should -Throw '*the record could not be saved in*nothing is changed*'
        @($r.Moves).Count | Should -Be 1
    }
}

Describe 'What the flows ask of the record' {
    It 'Add-MoveEntry keeps the last 400 entries' {
        $r = @{ Moves = @() }
        foreach ($i in 1..402) { Add-MoveEntry -Record $r -Entry @{ n = $i } }
        @($r.Moves).Count | Should -Be 400
        $r.Moves[0].n | Should -Be 3
    }
    It 'the latest entry of an id, where a VM came from, where it was here before, and whether the path is proven for a cluster' {
        $moves = @((New-TestEntry), (New-TestEntry -Way 'to the cluster' -Result 'role made'))
        $r = @{ Proof = [ordered]@{ cluster = 'AZL-OLD'; node = 'AZL-N1' }; Moves = $moves }
        (Get-MoveLast -Record $r -Id $script:Id).way | Should -BeExactly 'to the cluster'
        (Get-MoveOrigin -Record $r -Id $script:Id.ToUpper()).way | Should -BeExactly 'to this server'
        (Get-MoveHomeEntry -Record $r -Id $script:Id).result | Should -BeExactly 'role made'
        Get-MoveOrigin -Record $r -Id $script:Id2 | Should -BeNullOrEmpty
        Test-MoveProof -Record $r -Cluster 'azl-old' | Should -BeTrue
        Test-MoveProof -Record $r -Cluster 'AZL-NEW' | Should -BeFalse
    }
    It 'what was left half done: the latest entry of an id in an open state; the trip of the test VM is not counted' {
        $trip = New-TestEntry -Id '11111111-2222-4333-8444-555555555555' -Way 'test to the cluster' -Result 'moving'
        $moves = @((New-TestEntry -Result 'role removed'), (New-TestEntry -Id $script:Id2 -Way 'to the cluster' -Result 'moving'),
            (New-TestEntry -Id $script:Id2 -Way 'to the cluster' -Result 'role made'), $trip)
        $left = @(Get-MoveLeft -Record @{ Moves = $moves })
        $left.Count | Should -Be 1
        $left[0].id | Should -BeExactly $script:Id
    }
    It 'the open trip of the test VM: the latest one without a later way back that moved' {
        $out = New-TestEntry -Way 'test to the cluster' -Result 'moved'
        (Get-MoveTestTrip -Record @{ Moves = @($out) }).way | Should -BeExactly 'test to the cluster'
        Get-MoveTestTrip -Record @{ Moves = @($out, (New-TestEntry -Way 'test back' -Result 'moved')) } | Should -BeNullOrEmpty
        (Get-MoveTestTrip -Record @{ Moves = @($out, (New-TestEntry -Way 'test back' -Result 'not moved: x')) }).way | Should -BeExactly 'test to the cluster'
    }
    It 'the nodes that carried the test VM, and the VLANs that carried a VM here with a ping answered' {
        $back = New-TestEntry -Way 'test back' -More @{ from = 'AZL-N2' }
        $in = New-TestEntry -More @{ net = 'answered'; cards = @(@{ vlan = 'VLAN 20' }) }
        $quiet = New-TestEntry -Id $script:Id2 -More @{ net = 'not checked'; cards = @(@{ vlan = 'VLAN 30' }) }
        $r = @{ Proof = @{ node = 'AZL-N1' }; Moves = @($back, $in, $quiet) }
        @(Get-MoveCarriedNodes -Record $r) | Should -Be @('AZL-N1', 'AZL-N2')
        @(Get-MoveCarriedVlans -Record $r) | Should -Be @('VLAN 20')
    }
    It 'a new entry: no live time for a VM that is off, the role with all its facts, the card as the plan sends it' {
        $row = [pscustomobject]@{ name = 'APP-DB02'; id = $script:Id.ToUpper(); state = 'Off'; running = $false; path = 'C:\ClusterStorage\Volume1\APP-DB02'
            startAction = 'Nothing'; cards = @(@{ Name = 'NIC'; Switch = 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'; Mac = '00155D0A0B0C'; Vlan = 'untagged' }) }
        $plan = New-MovePlan -Row $row -Vm $null -From 'azl-n1.corp.example' -FromLabel 'AZL-N1' -To 'hv' -ToLabel 'HV-NODE-01' -Folder 'V:\Hyper-V\APP-DB02'
        $group = @{ Name = 'APP-DB02'; Priority = 1000; Preferred = @('AZL-N2'); AntiAffinity = @('db'); FailoverThreshold = '3'; FailoverPeriod = '6'
            AutoFailback = 'Allow' }
        $e = New-MoveEntry -Plan $plan -Way 'to this server' -Group $group -Live '2026-12-08 10:00'
        $e.id | Should -BeExactly $script:Id
        $e.live | Should -BeExactly ''
        $e.startAction | Should -BeExactly 'Nothing'
        $e.group.antiAffinity | Should -Be @('db')
        $e.cards[0].now | Should -BeExactly ''
        $e.cards[0].was | Should -BeExactly 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'
    }
}
