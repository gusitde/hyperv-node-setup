# Phase 5, the record file (Move/Record.ps1) beyond Move.Record.Tests.ps1: how it looks on disk (the lists are lists, with one entry too),
# everything a save keeps (the role with its facts, the cards, the answer of Hyper-V), the .bak, a save that cannot be made (the
# record on disk is not touched), and Save-MoveIntent before a change. The file is the real one in the temp folder of the test. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:New-Entry {
        param([string]$Name = 'APP-WEB01', [string]$Way = 'to this server', [string]$Result = 'moved', [string]$At = '2026-12-08 10:00', $More = @{})
        $e = [ordered]@{ at = $At; vm = $Name; id = [guid]::NewGuid().ToString(); way = $Way; from = 'AZL-N1'; to = 'HV-NODE-01'; result = $Result
            cards = @() }
        foreach ($k in $More.Keys) { $e[$k] = $More[$k] }
        return $e
    }
    function script:Get-Json { return ([System.IO.File]::ReadAllText((Get-MoveRecordPath)) | ConvertFrom-Json) }
}
AfterAll { Restore-HVEnvironment }

Describe 'What a saved record looks like on disk' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:Path = Get-MoveRecordPath
    }
    It 'the record sits next to the other files of the run and is named HyperV-Node.moves.json' {
        $script:Path | Should -Be (Join-Path (Get-HVFolder) 'HyperV-Node.moves.json')
    }
    It 'an empty record: the note, this computer, no proof, no repair note, and a list of moves that is a list' {
        $r = Read-MoveRecord
        Save-MoveRecord -Record $r | Should -BeTrue
        $text = [System.IO.File]::ReadAllText($script:Path)
        $text | Should -Match '"moves":\s*\[\s*\]'
        $j = Get-Json
        $j._computer | Should -Be 'HV-NODE-01'
        $j._note | Should -BeLike 'The moves that phase 5 of Setup-HyperVNode made*'
        $j.proof | Should -BeNullOrEmpty
        $j.repairUnsafe | Should -BeNullOrEmpty
    }
    It 'one entry is still a list of one (Windows PowerShell 5.1 writes a single item as an object): moves reads back as a list' {
        $r = Read-MoveRecord
        Add-MoveEntry -Record $r -Entry (New-Entry)
        Save-MoveRecord -Record $r | Should -BeTrue
        [System.IO.File]::ReadAllText($script:Path) | Should -Match '"moves":\s*\[\s*\{'
        @((Read-MoveRecord).Moves).Count | Should -Be 1
    }
    It 'a card list and a role with one item each are lists too' {
        $r = Read-MoveRecord
        $card = [ordered]@{ name = 'NIC'; mac = '00155D0A0B0C'; was = 'SW'; now = 'SW'; dynamic = $false; vlan = 'VLAN 7' }
        $group = [ordered]@{ name = 'APP'; priority = 2000; preferred = @('AZL-N1'); antiAffinity = @('web'); failoverThreshold = '1'; failoverPeriod = '6'
            autoFailback = 'Prevent' }
        Add-MoveEntry -Record $r -Entry (New-Entry -More @{ cards = @($card); group = $group })
        $null = Save-MoveRecord -Record $r
        $text = [System.IO.File]::ReadAllText($script:Path)
        $text | Should -Match '"cards":\s*\[\s*\{'
        $text | Should -Match '"preferred":\s*\[\s*"AZL-N1"\s*\]'
        $text | Should -Match '"antiAffinity":\s*\[\s*"web"\s*\]'
    }
    It 'everything is kept and read back: the role with its facts, the cards, the proof with the answer of Hyper-V, and the repair note' {
        $r = Read-MoveRecord
        $cards = @([ordered]@{ name = 'A'; mac = '00155D000001'; was = 'SwA'; now = 'SwB'; dynamic = $true; vlan = 'untagged' },
            [ordered]@{ name = 'B'; mac = '00155D000002'; was = 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'; now = ''; dynamic = $false; vlan = 'trunk' })
        $group = [ordered]@{ name = 'Old role'; priority = 3000; preferred = @('AZL-N1', 'AZL-N2'); antiAffinity = @('a', 'b'); failoverThreshold = '4'
            failoverPeriod = '12'; autoFailback = 'Allow' }
        $more = @{ cards = $cards; group = $group; startAction = 'Nothing'; state = 'Running'; live = '2026-12-08 09:59'; net = 'answered'; seconds = 77
            note = 'a note'; fromFolder = 'C:\ClusterStorage\Volume1\APP'; folder = 'V:\Hyper-V\APP' }
        Add-MoveEntry -Record $r -Entry (New-Entry -More $more)
        $answer = @{ ids = @(21026, 33012); error = 'boom' }
        Set-MoveProof -Record $r -Cluster 'AZL-OLD' -Node 'AZL-N1' -Care 'failed' -CareWhy 'it stopped the VM' -Clustered $answer
        Set-MoveRepairUnsafe -Record $r -Cluster 'AZL-OLD' -Node 'AZL-N2'
        Save-MoveRecord -Record $r | Should -BeTrue
        $b = Read-MoveRecord
        $b.State | Should -Be 'ok'
        $e = $b.Moves[0]
        $e.group.name | Should -Be 'Old role'
        $e.group.priority | Should -Be 3000
        @($e.group.preferred) | Should -Be @('AZL-N1', 'AZL-N2')
        @($e.group.antiAffinity) | Should -Be @('a', 'b')
        $e.group.failoverThreshold | Should -Be '4'
        $e.group.autoFailback | Should -Be 'Allow'
        @($e.cards).Count | Should -Be 2
        $e.cards[1].now | Should -Be ''
        $e.cards[1].vlan | Should -Be 'trunk'
        $e.cards[0].dynamic | Should -BeTrue
        $e.startAction | Should -Be 'Nothing'
        $e.live | Should -Be '2026-12-08 09:59'
        $e.net | Should -Be 'answered'
        $e.seconds | Should -Be 77
        $e.fromFolder | Should -Be 'C:\ClusterStorage\Volume1\APP'
        $b.Proof.care | Should -Be 'failed'
        $b.Proof.careWhy | Should -Be 'it stopped the VM'
        @($b.Proof.clustered.ids) | Should -Be @(21026, 33012)
        $b.Proof.clustered.error | Should -Be 'boom'
        $b.Repair.cluster | Should -Be 'AZL-OLD'
        $b.Repair.node | Should -Be 'AZL-N2'
    }
    It 'the entries keep the order they were written in, and a forged one between them is left out' {
        $a = New-Entry -Name 'FIRST'
        $forged = New-Entry -Name 'FORGED' -Way 'to anywhere'
        $z = New-Entry -Name 'LAST'
        $null = Set-HVMoveProof -Moves @($a, $forged, $z)
        @((Read-MoveRecord).Moves).vm | Should -Be @('FIRST', 'LAST')
    }
}

Describe 'Saving: the .bak, and a save that cannot be made' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:Path = Get-MoveRecordPath
    }
    It 'the second save keeps the record before it as .bak; the first save leaves none; no temp file is left' {
        $r = Read-MoveRecord
        Add-MoveEntry -Record $r -Entry (New-Entry -Name 'ONE')
        $null = Save-MoveRecord -Record $r
        Test-Path -LiteralPath "$($script:Path).bak" | Should -BeFalse
        Add-MoveEntry -Record $r -Entry (New-Entry -Name 'TWO')
        $null = Save-MoveRecord -Record $r
        @(([System.IO.File]::ReadAllText("$($script:Path).bak") | ConvertFrom-Json).moves).Count | Should -Be 1
        @((Get-Json).moves).Count | Should -Be 2
        Test-Path -LiteralPath "$($script:Path).tmp" | Should -BeFalse
    }
    It "another computer's record is not used, and a save replaces it, with the other record kept as .bak" {
        $null = Set-HVMoveProof -Computer 'OTHER-SRV'
        $r = Read-MoveRecord
        $r.State | Should -Be 'other'
        $r.Computer | Should -Be 'OTHER-SRV'
        $r.Proof | Should -BeNullOrEmpty
        Save-MoveRecord -Record $r | Should -BeTrue
        (Get-Json)._computer | Should -Be 'HV-NODE-01'
        (([System.IO.File]::ReadAllText("$($script:Path).bak") | ConvertFrom-Json)._computer) | Should -Be 'OTHER-SRV'
    }
    It 'a temp file that cannot be written: the save says so in a WARN line, the record on disk is the one it was' {
        $null = Set-HVMoveProof
        $before = [System.IO.File]::ReadAllText($script:Path)
        $r = Read-MoveRecord
        Add-MoveEntry -Record $r -Entry (New-Entry)
        Set-HVMoveRecordBlock -Part 'write'
        Save-MoveRecord -Record $r | Should -BeFalse
        @(Get-HVLineMatch '^WARN The record of the moves could not be saved in .*HyperV-Node\.moves\.json \(').Count | Should -Be 1
        @(Get-HVLineMatch 'The move itself is not touched by that').Count | Should -Be 1
        [System.IO.File]::ReadAllText($script:Path) | Should -Be $before
    }
    It 'a record that cannot be replaced: the save fails with a WARN line and the record on disk is whole and unchanged' {
        $null = Set-HVMoveProof
        $before = [System.IO.File]::ReadAllText($script:Path)
        $r = Read-MoveRecord
        Add-MoveEntry -Record $r -Entry (New-Entry)
        Set-HVMoveRecordBlock -Part 'replace'
        Save-MoveRecord -Record $r | Should -BeFalse
        @(Get-HVLineMatch '^WARN The record of the moves could not be saved').Count | Should -Be 1
        [System.IO.File]::ReadAllText($script:Path) | Should -Be $before
        (Read-MoveRecord).State | Should -Be 'ok'
    }
    It 'a record that is broken is not saved over; the file is the one it was, byte for byte' {
        $null = Set-HVMoveRecord -Text '{ "_computer": "HV-NODE-01", "moves": [ '
        $r = Read-MoveRecord
        $r.State | Should -Be 'broken'
        Save-MoveRecord -Record $r | Should -BeFalse
        [System.IO.File]::ReadAllText($script:Path) | Should -Be '{ "_computer": "HV-NODE-01", "moves": [ '
        Test-Path -LiteralPath "$($script:Path).bak" | Should -BeFalse
    }
    It 'a record that cannot be opened (no permission) is broken, never empty' -Skip:($IsWindows) {
        $null = Set-HVMoveProof
        Set-HVMoveRecordBlock -Part 'read'
        $r = Read-MoveRecord
        Set-HVMoveRecordBlock -Part 'none'
        $r.State | Should -Be 'broken'
        $r.Why | Should -Not -BeNullOrEmpty
    }
}

Describe 'Save-MoveIntent: the entry is saved and read back before anything is changed' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:Path = Get-MoveRecordPath
    }
    It 'the entry is added to the record in memory, written, and found in the file again' {
        $r = Read-MoveRecord
        $e = New-Entry -Result 'removing role'
        Save-MoveIntent -Record $r -Entry $e
        @($r.Moves).Count | Should -Be 1
        $back = Read-MoveRecord
        @($back.Moves).Count | Should -Be 1
        $back.Moves[0].result | Should -Be 'removing role'
        $back.Moves[0].id | Should -Be $e.id
    }
    It 'an entry that is in the record already is kept, not added twice' {
        $r = Read-MoveRecord
        $e = New-Entry -Result 'removing role'
        Save-MoveIntent -Record $r -Entry $e
        Save-MoveIntent -Record $r -Entry $e
        @($r.Moves).Count | Should -Be 1
        @((Read-MoveRecord).Moves).Count | Should -Be 1
    }
    It 'the temp file cannot be written: it throws the sentence of the step, the entry leaves the record in memory again, the file is as it was' {
        $r = Read-MoveRecord
        Set-HVMoveRecordBlock -Part 'write'
        { Save-MoveIntent -Record $r -Entry (New-Entry) } | Should -Throw "the record could not be saved in $($script:Path): nothing is changed*"
        @($r.Moves).Count | Should -Be 0
        Test-Path -LiteralPath $script:Path | Should -BeFalse
    }
    It 'a record on disk that is broken: it throws, nothing is written over it, and the entry is not kept in memory' {
        $null = Set-HVMoveRecord -Text 'not json'
        $r = Read-MoveRecord
        { Save-MoveIntent -Record $r -Entry (New-Entry) } | Should -Throw '*nothing is changed*cannot be read*'
        [System.IO.File]::ReadAllText($script:Path) | Should -Be 'not json'
        @($r.Moves).Count | Should -Be 0
    }
    It 'a failed save of a second entry leaves the first one in memory and on disk' {
        $r = Read-MoveRecord
        Save-MoveIntent -Record $r -Entry (New-Entry -Name 'FIRST')
        Set-HVMoveRecordBlock -Part 'write'
        { Save-MoveIntent -Record $r -Entry (New-Entry -Name 'SECOND') } | Should -Throw '*nothing is changed*'
        @($r.Moves).vm | Should -Be @('FIRST')
        Set-HVMoveRecordBlock -Part 'none'
        @((Read-MoveRecord).Moves).vm | Should -Be @('FIRST')
    }
    It 'the file is read back: an entry that the record would not keep (a way that is none of the four) is not "saved"' {
        $r = Read-MoveRecord
        { Save-MoveIntent -Record $r -Entry (New-Entry -Way 'to anywhere') } | Should -Throw '*could not be saved*'
        @($r.Moves).Count | Should -Be 0
    }
}
