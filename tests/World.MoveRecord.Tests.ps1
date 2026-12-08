# The stand-in world of phase 5 (Move VMs), part 7: the record file (a proof, entries, any text, a file that cannot be written, replaced
# or read) and the signed-in account (the token groups and the flag). The product's own readers (Read-MoveRecord, Save-MoveRecord,
# Save-MoveIntent, Get-MoveLeft, Get-MoveAccountBlock) read what the world wrote, to show that the shapes fit.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'the record the world writes' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
    }
    It 'no file: the product reads an empty record; the path is in the folder of the test' {
        (Get-HVMoveRecordPath) | Should -Be (Join-Path (Get-HVFolder) 'HyperV-Node.moves.json')
        (Read-MoveRecord).State | Should -Be 'none'
    }
    It 'a proof with care, why and the answer of Hyper-V for the clustered test VM is read back as written' {
        $answer = @{ ids = @(25005, 33012); error = '' }
        $null = Set-HVMoveProof -Care 'failed' -CareWhy 'the cluster stopped it' -Clustered $answer
        $r = Read-MoveRecord
        $r.State | Should -Be 'ok'
        $r.Proof.cluster | Should -Be 'AZL-OLD'
        $r.Proof.node | Should -Be $script:N1
        $r.Proof.care | Should -Be 'failed'
        $r.Proof.careWhy | Should -Be 'the cluster stopped it'
        @($r.Proof.clustered.ids) | Should -Be @(25005, 33012)
        (Test-MoveProof -Record $r -Cluster 'azl-old') | Should -BeTrue
    }
    It 'the default care is proven; -NoProof writes a record without a proof; -Repair writes the note of an unsafe repair' {
        $null = Set-HVMoveProof
        (Read-MoveRecord).Proof.care | Should -Be 'proven'
        $null = Set-HVMoveProof -NoProof -Repair @{ cluster = 'AZL-OLD'; node = $script:N1; at = '2026-12-08 11:00' }
        $r = Read-MoveRecord
        $r.Proof | Should -BeNullOrEmpty
        $r.Repair.node | Should -Be $script:N1
    }
    It 'a record of another computer is read as another computer''s file' {
        $null = Set-HVMoveProof -Computer 'OTHER-PC'
        $r = Read-MoveRecord
        $r.State | Should -Be 'other'
        $r.Computer | Should -Be 'OTHER-PC'
    }
    It 'Set-HVMoveRecord writes any text: a text that is no JSON is a broken record' {
        $path = Set-HVMoveRecord -Text '{ "proof": [ not json'
        $path | Should -Be (Get-HVMoveRecordPath)
        $r = Read-MoveRecord
        $r.State | Should -Be 'broken'
        $r.Why | Should -Not -BeNullOrEmpty
    }
    It 'Set-HVMoveLeft writes a record with one open entry: the VM, the way, the result, the role facts and the cards' {
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        $null = Set-HVMoveLeft -Vm $script:Web
        $r = Read-MoveRecord
        $r.State | Should -Be 'ok'
        @($r.Moves).Count | Should -Be 1
        $e = $r.Moves[0]
        $e.vm | Should -Be 'APP-WEB01'
        $e.id | Should -Be "$($script:Web.VMId)"
        $e.way | Should -Be 'to this server'
        $e.result | Should -Be 'role removed'
        $e.from | Should -Be $script:N1
        $e.to | Should -Be 'HV-NODE-01'
        $e.group.name | Should -Be 'APP-WEB01'
        $e.state | Should -Be 'Running'
        $e.startAction | Should -Be 'StartIfRunning'
        @($e.cards).Count | Should -Be 1
        $e.cards[0].mac | Should -Be $script:Web.TestNics[0].MacAddress
        @(Get-MoveLeft -Record $r).Count | Should -Be 1
    }
    It 'a way to the cluster has no role facts; -Result and -Group change the entry' {
        $null = Set-HVMoveLeft -Vm $script:Web -Way 'to the cluster' -Result 'moved'
        $e = (Read-MoveRecord).Moves[0]
        $e.way | Should -Be 'to the cluster'
        $e.group | Should -BeNullOrEmpty
        $e.to | Should -Be $script:N1
        $group = New-HVMoveGroupEntry -Name 'Old name' -Priority 3000 -Preferred @($script:N1) -AntiAffinity @('WEB')
        $group.autoFailback = 'Allow'
        $null = Set-HVMoveLeft -Vm $script:Web -Result 'removing role' -Group $group
        $g = (Read-MoveRecord).Moves[0].group
        $g.name | Should -Be 'Old name'
        $g.priority | Should -Be 3000
        @($g.antiAffinity) | Should -Be @('WEB')
        $g.autoFailback | Should -Be 'Allow'
    }
    It 'New-HVMoveEntry fills every field; entries go into a proof record with -Moves' {
        $entry = New-HVMoveEntry -Vm $script:Web -Way 'test to the cluster' -Result 'moved' -Care 'proven' -Clustered @{ ids = @(); error = 'threw' }
        @('at', 'vm', 'id', 'way', 'from', 'to', 'folder', 'fromFolder', 'state', 'startAction', 'live', 'group', 'cards', 'result', 'note',
            'seconds', 'net', 'care', 'careWhy', 'clustered') | ForEach-Object { $entry.Contains($_) | Should -BeTrue -Because $_ }
        $null = Set-HVMoveProof -Moves @($entry)
        (Read-MoveRecord).Moves[0].clustered.error | Should -Be 'threw'
    }
}

Describe 'a record that cannot be written, replaced or read' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:Web = Get-HVMoveVmOn -W $script:W -Where 'azl-n1.corp.example' -Name 'APP-WEB01'
    }
    AfterEach { Set-HVMoveRecordBlock -Part 'none' }
    It 'write: nothing can be saved; the product says so in a WARN line and the record is not there' {
        Set-HVMoveRecordBlock -Part 'write'
        $r = Read-MoveRecord
        (Save-MoveRecord -Record $r) | Should -BeFalse
        Get-HVLineMatch '^WARN The record of the moves could not be saved' | Should -Not -BeNullOrEmpty
        [System.IO.File]::Exists((Get-HVMoveRecordPath)) | Should -BeFalse
    }
    It 'write: an entry that must be saved first (Save-MoveIntent) throws that nothing is changed' {
        Set-HVMoveRecordBlock -Part 'write'
        $entry = New-HVMoveEntry -Vm $script:Web -Result 'removing role'
        $record = Read-MoveRecord
        $entry = ConvertTo-MoveEntry -Entry ([pscustomobject]$entry)
        { Save-MoveIntent -Record $record -Entry $entry } | Should -Throw '*nothing is changed*'
    }
    It 'replace: the temp file is written, the record cannot be replaced, the old record stays as it was' {
        $null = Set-HVMoveProof
        $before = [System.IO.File]::ReadAllText((Get-HVMoveRecordPath))
        Set-HVMoveRecordBlock -Part 'replace'
        $r = Read-MoveRecord
        (Save-MoveRecord -Record $r) | Should -BeFalse
        [System.IO.File]::ReadAllText((Get-HVMoveRecordPath)) | Should -Be $before
        (Read-MoveRecord).State | Should -Be 'ok'
    }
    It 'read: the record is there and cannot be read; the product calls it broken and never writes over it' {
        $null = Set-HVMoveProof
        Set-HVMoveRecordBlock -Part 'read'
        $r = Read-MoveRecord
        $r.State | Should -Be 'broken'
        $r.Why | Should -Not -BeNullOrEmpty
        (Save-MoveRecord -Record $r) | Should -BeFalse
    }
    It 'none: everything works again; a second save leaves the record before as .bak' {
        $null = Set-HVMoveProof
        Set-HVMoveRecordBlock -Part 'write'
        Set-HVMoveRecordBlock -Part 'none'
        $r = Read-MoveRecord
        (Save-MoveRecord -Record $r) | Should -BeTrue
        (Save-MoveRecord -Record (Read-MoveRecord)) | Should -BeTrue
        [System.IO.File]::Exists("$(Get-HVMoveRecordPath).bak") | Should -BeTrue
        (Read-MoveRecord).State | Should -Be 'ok'
    }
    It 'read needs a record to be there' {
        { Set-HVMoveRecordBlock -Part 'read' } | Should -Throw '*must exist*'
    }
}

Describe 'the signed-in account' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'by default the account is in no Protected Users group and not marked sensitive' {
        $b = Get-MoveAccountBlock
        $b.Why | Should -Be ''
        $b.Unread | Should -Be ''
    }
    It 'ProtectedUsers puts the group with the SID ending in -525 into the token' {
        Set-HVMoveAccount -W $script:W -ProtectedUsers
        @(Get-MoveTokenSids) | Should -Contain 'S-1-5-21-111-222-333-525'
        (Get-MoveAccountBlock).Why | Should -Be 'is a member of the group Protected Users'
    }
    It 'Sensitive sets the flag "sensitive and cannot be delegated"' {
        Set-HVMoveAccount -W $script:W -Sensitive
        (Get-MoveAccountFlag) | Should -BeTrue
        (Get-MoveAccountBlock).Why | Should -Match 'sensitive and cannot be delegated'
    }
    It 'the token that cannot be read, or the flag that cannot be read, leaves Unread with the first line, and the other check still runs' {
        Set-HVMoveAccount -W $script:W -TokenFails 'the token is not available'
        $b = Get-MoveAccountBlock
        $b.Why | Should -Be ''
        $b.Unread | Should -Match 'token is not available'
        Set-HVMoveAccount -W $script:W -FlagFails 'the directory does not answer'
        (Get-MoveAccountBlock).Unread | Should -Match 'directory does not answer'
        Set-HVMoveAccount -W $script:W -TokenFails 'no token' -Sensitive
        (Get-MoveAccountBlock).Why | Should -Match 'sensitive'
    }
}

Describe 'the product functions of the account (-RealAccount)' {
    It 'Install-HVMocksMove -RealAccount leaves Get-MoveTokenSids as the product wrote it' {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Add-HVCluster -W $global:HVWorld
        Add-HVMoveWorld -W $global:HVWorld
        Install-HVMocksMove -RealAccount
        $global:HVWorld.TokenSids = @('S-1-5-21-1-2-3-525')
        (& $global:RealGetCommand -Name Get-MoveTokenSids -CommandType Function).Definition | Should -Match 'WindowsIdentity'
        (& $global:RealGetCommand -Name Get-MoveAccountFlag -CommandType Function).Definition | Should -Match 'DirectorySearcher'
    }
    It 'without the switch the same key is what the token says' {
        Initialize-HVMoveTest
        $global:HVWorld.TokenSids = @('S-1-5-21-1-2-3-525')
        @(Get-MoveTokenSids) | Should -Contain 'S-1-5-21-1-2-3-525'
    }
}
