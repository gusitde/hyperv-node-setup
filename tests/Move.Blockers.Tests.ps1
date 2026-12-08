# Phase 5, what stops a move (Move/Blockers.ps1): one sentence each, all of them collected. The rows and the destinations are
# built by hand here (no stand-in cluster): a fact that a blocker needs and that could not be read stops the move as the
# blocker would. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b'
    function script:New-TestRow {
        param([hashtable]$More = @{})
        $row = [ordered]@{ name = 'APP-WEB01'; id = $script:Id; computer = 'AZL-N1'; state = 'Running'; running = $true; version = '10.0'; usedGB = 100.0
            memNeedGB = 8.0; passThrough = 0; devices = 0; sharedDisk = $false; tpm = $false; iso = 0; replication = ''; platform = $false; compat = $false
            compatMode = ''; statusOk = $true; status = 'Operating normally'; path = 'C:\ClusterStorage\Volume1\APP-WEB01'; factsWhy = @(); clustered = $false
            files = @(@{ Path = 'C:\ClusterStorage\Volume1\APP-WEB01\disk.vhdx'; Parents = @() })
            cards = @(@{ Name = 'NIC'; Switch = 'ExtSwitch'; Mac = '00155D0A0B0C'; DynamicMac = $false; Vlan = 'untagged'; Profile = '' }) }
        foreach ($k in $More.Keys) { $row[$k] = $More[$k] }
        return [pscustomobject]$row
    }
    function script:New-TestTarget {
        param([string]$Side = 'host', [hashtable]$More = @{})
        $t = New-MoveTarget -Side $Side -Label 'AZL-N2' -Fqdn '' -Versions @('9.0', '10.0') -FreeGB 1000 -FreeMemoryGB 64 -Rows @()
        $t.Switches = @('ExtSwitch')
        foreach ($k in $More.Keys) { $t[$k] = $More[$k] }
        return $t
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Get-MoveVMBlockers: the VM itself' {
    It 'a VM that is fine has none' {
        @(Get-MoveVMBlockers -Row (New-TestRow) -Target (New-TestTarget)).Count | Should -Be 0
    }
    It '<Label>' -ForEach @(
        @{ Label = 'a saved VM'; More = @{ state = 'Saved'; running = $false }; Want = 'its state is Saved: only a VM that is running or off is moved' }
        @{ Label = 'Hyper-V reports something'; More = @{ statusOk = $false; status = 'Merging disks' }; Want = "Hyper-V reports 'Merging disks' for it*" }
        @{ Label = 'a platform name'; More = @{ platform = $true }; Want = 'it is treated as a VM of Azure Local itself (by its name)*' }
        @{ Label = 'a newer version'; More = @{ version = '12.0' }
            Want = 'its configuration version 12.0 does not run on this server (which runs 9.0, 10.0)*not even shut down' }
        @{ Label = 'a pass-through disk'; More = @{ passThrough = 1 }; Want = 'it has a pass-through disk*' }
        @{ Label = 'a TPM'; More = @{ tpm = $true }; Want = 'it has a virtual TPM*' }
        @{ Label = 'an ISO'; More = @{ iso = 1 }; Want = '*0xC03A0014*' }
        @{ Label = 'Hyper-V Replica'; More = @{ replication = 'Replicating' }; Want = 'Hyper-V Replica is set up for it (Replicating)*' }
        @{ Label = 'a size not read'; More = @{ usedGB = $null }; Want = 'the size of its disks could not be read' }
        @{ Label = 'cards not read'; More = @{ factsWhy = @('the cards of it could not be read on AZL-N1: denied') }
            Want = 'the cards of it could not be read on AZL-N1: denied' }
    ) {
        $found = @(Get-MoveVMBlockers -Row (New-TestRow -More $More) -Target (New-TestTarget))
        $found.Count | Should -Be 1
        $found[0] | Should -BeLike $Want
    }
    It 'files on Azure Local own volume, two disks of one file name, and a card of the network controller are each a reason' {
        $files = @(@{ Path = 'C:\ClusterStorage\Volume1\a\disk.vhdx'; Parents = @('C:\ClusterStorage\Infrastructure_1\base\Disk.VHDX') })
        $card = @{ Name = 'SDN'; Switch = 'ExtSwitch'; Mac = '00155D0A0B0D'; Profile = '0b1c2d3e-4f50-4a6b-8c7d-9e0f1a2b3c4d' }
        $found = @(Get-MoveVMBlockers -Row (New-TestRow -More @{ files = $files; cards = @($card) }) -Target (New-TestTarget))
        $found.Count | Should -Be 3
        $found[0] | Should -BeLike "its files lie on C:\ClusterStorage\Infrastructure_1\base\Disk.VHDX, Azure Local's own volume*"
        $found[1] | Should -BeExactly 'two of its disks have the same file name (disk.vhdx): one folder cannot hold both'
        $found[2] | Should -BeLike "its card 'SDN' is managed by the cluster's network controller (SDN)*"
    }
}

Describe 'Get-MoveCpuBlockers: the processors of both sides' {
    BeforeAll {
        $script:A = @{ Vendor = 'GenuineIntel'; Id = 'Intel64 Family 6 Model 106'; Why = ''; Name = 'AZL-N1' }
        $script:B = @{ Vendor = 'GenuineIntel'; Id = 'Intel64 Family 6 Model 143'; Why = ''; Name = 'this server' }
    }
    It 'other makers stop a running VM; a VM that is off moves without that check' {
        $amd = @{ Vendor = 'AuthenticAMD'; Id = 'AMD64 Family 25'; Why = ''; Name = 'this server' }
        $want = 'AZL-N1 and this server have processors of different makers (GenuineIntel, AuthenticAMD)*'
        @(Get-MoveCpuBlockers -Row (New-TestRow) -From $script:A -To $amd)[0] | Should -BeLike $want
        @(Get-MoveCpuBlockers -Row (New-TestRow -More @{ state = 'Off'; running = $false }) -From $script:A -To $amd).Count | Should -Be 0
    }
    It 'compatibility off and different processors stop a running VM with the command to turn it on; on, they do not' {
        $want = '*compatibility is off*Set-VMProcessor -CompatibilityForMigrationEnabled $true*'
        @(Get-MoveCpuBlockers -Row (New-TestRow) -From $script:A -To $script:B)[0] | Should -BeLike $want
        @(Get-MoveCpuBlockers -Row (New-TestRow -More @{ compat = $true }) -From $script:A -To $script:B).Count | Should -Be 0
        @(Get-MoveCpuBlockers -Row (New-TestRow -More @{ compat = $null }) -From $script:A -To $script:B).Count | Should -Be 1
    }
    It 'processors that could not be read stop a running VM' {
        $unread = @{ Vendor = ''; Id = ''; Why = 'RPC unavailable'; Name = 'AZL-N1' }
        $found = @(Get-MoveCpuBlockers -Row (New-TestRow) -From $unread -To $script:B)
        $found | Should -Be @('the processors could not be read on AZL-N1: RPC unavailable')
    }
}

Describe 'Get-MoveRoomBlockers: the room at the destination' {
    It 'too little space on the volume, and a pool that has less room than the volume shows' {
        $want = 'too little free space on this server: its disks need 115.0 GB; 100.0 GB are free on the volume'
        @(Get-MoveRoomBlockers -Row (New-TestRow) -Target (New-TestTarget -More @{ FreeGB = 100 })) | Should -Be @($want)
        $pool = New-TestTarget -Side 'cluster' -More @{ FreeGB = 50; Limit = 'pool' }
        $want = '*the storage pool that all volumes of the cluster share has room for 50.0 GB'
        @(Get-MoveRoomBlockers -Row (New-TestRow) -Target $pool)[0] | Should -BeLike $want
    }
    It 'memory counts for a running VM only; an unread memory stops only a running VM; every other unread fact stops any VM' {
        $low = New-TestTarget -More @{ FreeMemoryGB = 5 }
        $want = 'too little free memory on this server for a running VM: it needs 10.0 GB, 5.0 GB are free'
        @(Get-MoveRoomBlockers -Row (New-TestRow) -Target $low) | Should -Be @($want)
        @(Get-MoveRoomBlockers -Row (New-TestRow -More @{ state = 'Off'; running = $false }) -Target $low).Count | Should -Be 0
        $t = New-TestTarget -More @{ FreeMemoryGB = $null }
        Add-MoveUnread -Target $t -What 'the free memory' -Why 'denied' -Only 'running'
        Add-MoveUnread -Target $t -What 'the list of its VMs' -Why 'timeout'
        $memory = 'the free memory could not be read on this server: denied'
        $list = 'the list of its VMs could not be read on this server: timeout'
        @(Get-MoveRoomBlockers -Row (New-TestRow) -Target $t) | Should -Be @($memory, $list)
        @(Get-MoveRoomBlockers -Row (New-TestRow -More @{ running = $false }) -Target $t) | Should -Be @($list)
    }
    It 'a virtual disk of the cluster that is not healthy stops every move onto the cluster' {
        $t = New-TestTarget -Side 'cluster' -More @{ Unhealthy = @('UserStorage_2') }
        @(Get-MoveRoomBlockers -Row (New-TestRow) -Target $t)[0] | Should -BeLike '*not healthy (UserStorage_2)*'
    }
}

Describe 'Get-MoveTwinBlockers: twins, names and fixed MAC addresses' {
    It 'the id on two servers names both; a server not asked is named; a VM of the same name and a fixed MAC there are reasons' {
        $where = @{ Here = $true; Nodes = @('AZL-N1'); Unread = @('AZL-N3') }
        $other = [pscustomobject]@{ id = '0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d'; name = 'app-web01'; macs = @('00155D0A0B0C') }
        $found = @(Get-MoveTwinBlockers -Row (New-TestRow) -Target (New-TestTarget -More @{ Rows = @($other) }) -Where $where)
        $found.Count | Should -Be 4
        $found[0] | Should -BeLike 'its id is found on this server and AZL-N1*'
        $found[1] | Should -BeLike 'AZL-N3 could not be asked whether a VM with this id is there*'
        $found[2] | Should -BeExactly 'a VM of the same name (APP-WEB01) is on this server already'
        $found[3] | Should -BeExactly "its card 'NIC' has the fixed MAC address 00155D0A0B0C, and app-web01 on this server has it too"
    }
    It 'a dynamic MAC is no reason; the same id at the destination alone is a twin' {
        $same = [pscustomobject]@{ id = $script:Id.ToUpper(); name = 'APP-WEB01'; macs = @('00155D0A0B0C') }
        $row = New-TestRow -More @{ cards = @(@{ Name = 'NIC'; Switch = 'ExtSwitch'; Mac = '00155D0A0B0C'; DynamicMac = $true }) }
        $want = 'a VM with the same id is on this server already (a twin: two copies of one VM must never run)'
        @(Get-MoveTwinBlockers -Row $row -Target (New-TestTarget -More @{ Rows = @($same) }) -Where $null) | Should -Be @($want)
    }
}

Describe 'Get-MoveFolderBlockers, Get-MoveCardSwitch and Get-MoveCardBlockers' {
    It 'a folder with files names up to five of them; one that could not be looked at is a reason too' {
        $files = @('a.vhdx', 'b.vhdx', 'c', 'd', 'e', 'f')
        $want = 'the folder for it on this server is there already and holds files: a.vhdx, b.vhdx, c, d, e'
        @(Get-MoveFolderBlockers -Target (New-TestTarget) -FolderState 'files' -FolderFiles $files) | Should -Be @($want)
        @(Get-MoveFolderBlockers -Target (New-TestTarget) -FolderState 'unread')[0] | Should -BeLike '*could not be looked at*'
        @(Get-MoveFolderBlockers -Target (New-TestTarget) -FolderState 'empty').Count | Should -Be 0
    }
    It 'the switch of a card: the same name, the wish of the record, the choice for the wish or for its switch, unconnected on a platform switch' {
        $card = @{ Switch = 'SW-A'; Mac = '00-15-5D-0A-0B-0C' }
        Get-MoveCardSwitch -Card $card -Have @('SW-A', 'SW-B') -Wishes @{} -Chosen @{} | Should -BeExactly 'SW-A'
        Get-MoveCardSwitch -Card $card -Have @('SW-B') -Wishes @{ '00155D0A0B0C' = 'SW-B' } -Chosen @{} | Should -BeExactly 'SW-B'
        Get-MoveCardSwitch -Card $card -Have @('SW-C') -Wishes @{ '00155D0A0B0C' = 'SW-B' } -Chosen @{ 'SW-B' = 'SW-C' } | Should -BeExactly 'SW-C'
        Get-MoveCardSwitch -Card $card -Have @('SW-C') -Wishes @{} -Chosen @{ 'SW-A' = 'SW-C' } | Should -BeExactly 'SW-C'
        Get-MoveCardSwitch -Card $card -Have @('SW-C') -Wishes @{} -Chosen @{ 'SW-A' = 'SW-X' } | Should -BeNullOrEmpty
        Get-MoveCardSwitch -Card @{ Switch = 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY' } -Have @('SW-C') -Wishes @{} -Chosen @{} | Should -BeExactly ''
        Get-MoveCardSwitch -Card @{ Switch = '' } -Have @('SW-C') -Wishes @{} -Chosen @{} | Should -BeExactly ''
    }
    It 'a card without a switch there is a reason; after an unsafe repair on this cluster every card that changes is' {
        $row = New-TestRow -More @{ cards = @(@{ Name = 'NIC'; Switch = 'Other'; Mac = '00155D0A0B0C' }) }
        $want = "a card needs a switch on this server and none is chosen: 'NIC' (on 'Other' now)"
        @(Get-MoveCardBlockers -Row $row -Target (New-TestTarget)) | Should -Be @($want)
        $t = New-TestTarget -More @{ Chosen = @{ 'Other' = 'ExtSwitch' }; NoRepair = '2026-12-08 10:00' }
        @(Get-MoveCardBlockers -Row $row -Target $t)[0] | Should -BeLike '*changed a running VM on this cluster before (2026-12-08 10:00)*'
        @(Get-MoveCardBlockers -Row $row -Target (New-TestTarget -More @{ Chosen = @{ 'Other' = 'ExtSwitch' } })).Count | Should -Be 0
        @(Get-MoveCardBlockers -Row $row -Target (New-TestTarget -More @{ Switches = $null })).Count | Should -Be 0
    }
}

Describe 'Get-MoveRoleBlockers and Get-MoveCareBlockers' {
    BeforeAll { $script:Group = @{ Name = 'APP-WEB01'; State = 'Online'; Types = @('Virtual Machine', 'Virtual Machine Configuration') } }
    It 'a role that holds more, a role whose resources cannot be told, and a role whose state does not fit the VM' {
        @(Get-MoveRoleBlockers -Group $script:Group -Row (New-TestRow)).Count | Should -Be 0
        $more = @{ Name = 'APP-WEB01'; State = 'Online'; Types = @('Virtual Machine', 'IP Address') }
        @(Get-MoveRoleBlockers -Group $more -Row (New-TestRow))[0] | Should -BeLike '*holds more than the VM itself (IP Address)*'
        @(Get-MoveRoleBlockers -Group @{ Name = 'x'; Types = @() } -Row (New-TestRow))[0] | Should -BeLike '*could not be told*'
        $off = New-TestRow -More @{ state = 'Off'; running = $false }
        @(Get-MoveRoleBlockers -Group $script:Group -Row $off)[0] | Should -BeLike '*is Online, which does not fit a VM that is Off*'
    }
    It 'a care that failed in the proof, and an older Windows without the care proven, stop a VM with a role; the command is shown' {
        $failed = @{ care = 'failed'; careWhy = 'the cluster stopped the test VM' }
        $want = '*care failed in the path proof (the cluster stopped the test VM)*'
        @(Get-MoveCareBlockers -Group $script:Group -Proof $failed -Gap $null -Id $script:Id)[0] | Should -BeLike $want
        $gap = @{ Here = '20348'; Node = 'AZL-N1'; Build = '26100' }
        $said = @(Get-MoveCareBlockers -Group $script:Group -Proof @{ care = 'skipped' } -Gap $gap -Id $script:Id)[0]
        $said | Should -BeLike "*build 20348) is older than AZL-N1's (build 26100)*Remove-ClusterGroup -VMId '$($script:Id)' -RemoveResources -Force*"
        @(Get-MoveCareBlockers -Group $script:Group -Proof @{ care = 'proven' } -Gap $gap -Id $script:Id).Count | Should -Be 0
        @(Get-MoveCareBlockers -Group $null -Proof $failed -Gap $gap -Id $script:Id).Count | Should -Be 0
    }
}

Describe 'Get-MoveBlockers: all of them, and the live rule' {
    It 'a VM that runs while the run has no yes to move running VMs is stopped; with the yes, or off, it is not' {
        $want = 'it was off when you marked it and runs now: this run has no yes to move running VMs'
        @(Get-MoveBlockers -Row (New-TestRow) -Target (New-TestTarget) -Where $null -FolderState 'none' -Live '') | Should -Be @($want)
        @(Get-MoveBlockers -Row (New-TestRow) -Target (New-TestTarget) -Where $null -FolderState 'none' -Live 'yes').Count | Should -Be 0
        $off = New-TestRow -More @{ running = $false; state = 'Off' }
        @(Get-MoveBlockers -Row $off -Target (New-TestTarget) -Where $null -FolderState '' -Live 'no').Count | Should -Be 0
    }
    It 'every reason is collected at once' {
        $row = New-TestRow -More @{ iso = 1; version = '12.0' }
        $found = @(Get-MoveBlockers -Row $row -Target (New-TestTarget -More @{ FreeGB = 10 }) -Where $null -FolderState 'unread' -Live 'yes')
        $found.Count | Should -Be 4
    }
}
