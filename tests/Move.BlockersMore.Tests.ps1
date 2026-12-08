# Phase 5, what stops a move (Move/Blockers.ps1) beyond Move.Blockers.Tests.ps1: the sentences of the design one by one, the edges of
# the space and the memory, every unread fact in its own words, twins by MAC address, the card rules after an unsafe repair, the
# role and care rules, and the processors. Rows and destinations are built by hand; nothing is read, nothing changed. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b'
    function script:New-Row {
        param([hashtable]$More = @{})
        $row = [ordered]@{ name = 'APP-WEB01'; id = $script:Id; computer = 'AZL-N1'; state = 'Running'; running = $true; version = '10.0'; usedGB = 100.0
            memNeedGB = 8.0; passThrough = 0; devices = 0; sharedDisk = $false; tpm = $false; iso = 0; replication = ''; platform = $false; compat = $false
            compatMode = ''; statusOk = $true; status = 'Operating normally'; path = 'C:\ClusterStorage\Volume1\APP-WEB01'; factsWhy = @(); clustered = $false
            files = @(@{ Path = 'C:\ClusterStorage\Volume1\APP-WEB01\disk.vhdx'; Parents = @() })
            cards = @(@{ Name = 'NIC'; Switch = 'ExtSwitch'; Mac = '00155D0A0B0C'; DynamicMac = $false; Vlan = 'untagged'; Profile = '' }) }
        foreach ($k in $More.Keys) { $row[$k] = $More[$k] }
        return [pscustomobject]$row
    }
    function script:New-Target {
        param([string]$Side = 'host', [hashtable]$More = @{}, [string]$Label = 'AZL-N2')
        $t = New-MoveTarget -Side $Side -Label $Label -Fqdn '' -Versions @('9.0', '10.0') -FreeGB 1000 -FreeMemoryGB 64 -Rows @()
        $t.Switches = @('ExtSwitch')
        foreach ($k in $More.Keys) { $t[$k] = $More[$k] }
        return $t
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'The words of a destination, the paths of a VM and the VM of Azure Local itself' {
    It 'Get-MoveTargetText: this server for the host, the label of the node for the cluster' {
        Get-MoveTargetText -Target (New-Target) | Should -Be 'this server'
        Get-MoveTargetText -Target (New-Target -Side 'cluster') | Should -Be 'AZL-N2'
    }
    It 'Get-MoveRowPaths: every disk file and every parent, each once, sorted; no file gives none' {
        $files = @(@{ Path = 'C:\b.vhdx'; Parents = @('C:\base.vhdx') }, @{ Path = 'C:\a.vhdx'; Parents = @('C:\base.vhdx') }, $null)
        Get-MoveRowPaths -Row (New-Row -More @{ files = $files }) | Should -Be @('C:\a.vhdx', 'C:\b.vhdx', 'C:\base.vhdx')
        @(Get-MoveRowPaths -Row (New-Row -More @{ files = @() })).Count | Should -Be 0
    }
    It 'Get-MovePlatformWhy: a VM known by its name, a folder on the volume of Azure Local itself, a disk or a parent there, and a VM that is neither' {
        Get-MovePlatformWhy -Row (New-Row) | Should -Be ''
        Get-MovePlatformWhy -Row (New-Row -More @{ platform = $true }) |
            Should -Be 'it is treated as a VM of Azure Local itself (by its name): such a VM is never moved or stopped by hand'
        $byPath = New-Row -More @{ path = 'C:\ClusterStorage\Infrastructure_2\arb' }
        $want = "its files lie on C:\ClusterStorage\Infrastructure_2\arb, Azure Local's own volume: it is treated as a VM of Azure Local itself*"
        Get-MovePlatformWhy -Row $byPath | Should -BeLike $want
        $disk = New-Row -More @{ files = @(@{ Path = 'C:\ClusterStorage\Infrastructure_1\x\d.vhdx'; Parents = @() }) }
        Get-MovePlatformWhy -Row $disk | Should -BeLike 'its files lie on C:\ClusterStorage\Infrastructure_1\x\d.vhdx*'
        $parent = New-Row -More @{ files = @(@{ Path = 'C:\ClusterStorage\Volume1\a.vhdx'; Parents = @('C:\ClusterStorage\Infrastructure_1\base.vhdx') }) }
        Get-MovePlatformWhy -Row $parent | Should -BeLike 'its files lie on C:\ClusterStorage\Infrastructure_1\base.vhdx*'
    }
    It 'Get-MoveSameFileName: the first file name that two disks share, in lower case, wherever the folders are; one parent of two disks is no clash' {
        $twice = @(@{ Path = 'C:\x\Disk.VHDX'; Parents = @() }, @{ Path = 'C:\y\disk.vhdx'; Parents = @() })
        Get-MoveSameFileName -Row (New-Row -More @{ files = $twice }) | Should -Be 'disk.vhdx'
        $shared = @(@{ Path = 'C:\x\a.avhdx'; Parents = @('C:\x\base.vhdx') }, @{ Path = 'C:\x\b.avhdx'; Parents = @('C:\x\base.vhdx') })
        Get-MoveSameFileName -Row (New-Row -More @{ files = $shared }) | Should -Be ''
        Get-MoveSameFileName -Row (New-Row -More @{ files = @() }) | Should -Be ''
    }
}

Describe 'Get-MoveVMBlockers: the sentences of the design' {
    It 'a state other than Running or Off is named; Running and Off are fine' {
        @(Get-MoveVMBlockers -Row (New-Row -More @{ state = 'Paused'; running = $false }) -Target (New-Target)) |
            Should -Be @('its state is Paused: only a VM that is running or off is moved')
        @(Get-MoveVMBlockers -Row (New-Row -More @{ state = 'Off'; running = $false }) -Target (New-Target)).Count | Should -Be 0
    }
    It 'a version that the destination does not run is named with the versions it runs, on a node by its label; no versions known: no such sentence' {
        $t = New-Target -Side 'cluster' -More @{ Versions = @('8.0', '9.0') }
        @(Get-MoveVMBlockers -Row (New-Row -More @{ version = '10.0' }) -Target $t)[0] |
            Should -Be ('its configuration version 10.0 does not run on AZL-N2 (which runs 8.0, 9.0): a VM cannot be taken to an older ' +
                'configuration version, not even shut down')
        @(Get-MoveVMBlockers -Row (New-Row) -Target (New-Target -More @{ Versions = @() })).Count | Should -Be 0
    }
    It 'the sentences of what does not travel, exactly' {
        $one = @(@{ More = @{ passThrough = 2 }; Want = 'it has a pass-through disk: a physical disk does not travel with a VM' }
            @{ More = @{ devices = 1 }; Want = 'it has an assigned device or a GPU partition: hardware of its server does not travel with a VM' }
            @{ More = @{ sharedDisk = $true }; Want = 'it has a shared virtual disk (a guest cluster): such a disk does not travel with one VM' }
            @{ More = @{ tpm = $true }; Want = 'it has a virtual TPM: its key protector must be at the destination first, and this wizard does not carry it' }
            @{ More = @{ iso = 1 }; Want = 'an ISO is attached: Hyper-V stops the move with error 0xC03A0014: eject it first' }
            @{ More = @{ replication = 'Replicating' }
                Want = 'Hyper-V Replica is set up for it (Replicating): the replication does not follow a move made here' })
        foreach ($case in $one) {
            @(Get-MoveVMBlockers -Row (New-Row -More $case.More) -Target (New-Target)) | Should -Be @($case.Want)
        }
    }
    It 'the status that Hyper-V reports, the first line of what could not be read, and the network controller card are named; each at once' {
        $row = New-Row -More @{ statusOk = $false; status = 'Backing up'; factsWhy = @('the files of its disks could not be read on AZL-N1: denied')
            cards = @(@{ Name = 'SDN'; Switch = 'ExtSwitch'; Mac = '00155D0A0B0C'; Profile = '0b1c2d3e-4f50-4a6b-8c7d-9e0f1a2b3c4d' }) }
        $found = @(Get-MoveVMBlockers -Row $row -Target (New-Target))
        $found.Count | Should -Be 3
        $found[0] | Should -Be "Hyper-V reports 'Backing up' for it, not 'Operating normally': a backup, a merge or a move may be running"
        $found[1] | Should -Be 'the files of its disks could not be read on AZL-N1: denied'
        $found[2] | Should -BeLike "its card 'SDN' is managed by the cluster's network controller (SDN)*"
    }
}

Describe 'Get-MoveRoomBlockers: the edges of the space and the memory, every unread fact in its words' {
    It 'the disks need what they hold plus 5 percent plus 10 GB: exactly that is enough, a tenth less is not' {
        @(Get-MoveRoomBlockers -Row (New-Row) -Target (New-Target -More @{ FreeGB = 115 })).Count | Should -Be 0
        @(Get-MoveRoomBlockers -Row (New-Row) -Target (New-Target -More @{ FreeGB = 114.9 })).Count | Should -Be 1
    }
    It 'a running VM needs what it needs plus 2 GB of free memory: exactly that is enough; the sentence says need and free' {
        @(Get-MoveRoomBlockers -Row (New-Row) -Target (New-Target -More @{ FreeMemoryGB = 10 })).Count | Should -Be 0
        $found = @(Get-MoveRoomBlockers -Row (New-Row) -Target (New-Target -Side 'cluster' -More @{ FreeMemoryGB = 9.9 }))
        $found | Should -Be @('too little free memory on AZL-N2 for a running VM: it needs 10.0 GB, 9.9 GB are free')
    }
    It 'a size or a free space that is not known gives no space sentence of its own (the unread fact says it)' {
        @(Get-MoveRoomBlockers -Row (New-Row -More @{ usedGB = $null }) -Target (New-Target -More @{ FreeGB = 1 })).Count | Should -Be 0
        @(Get-MoveRoomBlockers -Row (New-Row) -Target (New-Target -More @{ FreeGB = $null })).Count | Should -Be 0
    }
    It 'every fact of the destination that could not be read is a sentence: <What>' -ForEach @(
        @{ What = 'the free space of the data volume V:' }, @{ What = 'the free memory' }, @{ What = 'the list of its VMs' }
        @{ What = "the health of the cluster's storage" }, @{ What = 'the storage pool of C:\ClusterStorage\Volume1' }
        @{ What = 'the configuration versions it runs' }, @{ What = 'its virtual switches' }
    ) {
        $t = New-Target -Side 'cluster'
        Add-MoveUnread -Target $t -What $What -Why 'denied'
        @(Get-MoveRoomBlockers -Row (New-Row) -Target $t) | Should -Be @("$What could not be read on AZL-N2: denied")
    }
    It 'a virtual disk that is not healthy: all names; the stops of the destination follow the other sentences' {
        $t = New-Target -Side 'cluster' -More @{ Unhealthy = @('Vol1', 'Vol2'); Stops = @('the volume C:\x is Offline now, not Online') }
        $found = @(Get-MoveRoomBlockers -Row (New-Row) -Target $t)
        $found[0] | Should -Be 'a virtual disk of the cluster is not healthy (Vol1, Vol2): no VM is put on the cluster until its storage is healthy'
        $found[1] | Should -Be 'the volume C:\x is Offline now, not Online'
    }
}

Describe 'Twins, the folder and the cards' {
    It 'the id on this server alone, for a move to the cluster, is no twin: the places are the VM itself' {
        @(Get-MoveTwinBlockers -Row (New-Row) -Target (New-Target -Side 'cluster') -Where @{ Here = $true; Nodes = @(); Unread = @() }).Count | Should -Be 0
    }
    It 'a card whose fixed MAC address a VM at the destination has: named once per card; a card with a dynamic MAC or no MAC is left alone' {
        $other = [pscustomobject]@{ id = '0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d'; name = 'DB02'; macs = @('00155D000001', '00155D000002') }
        $cards = @(@{ Name = 'A'; Mac = '00-15-5d-00-00-01'; DynamicMac = $false }, @{ Name = 'B'; Mac = '00155D000002'; DynamicMac = $false }
            @{ Name = 'C'; Mac = '00155D000003'; DynamicMac = $false }, @{ Name = 'D'; Mac = '00155D000001'; DynamicMac = $true },
            @{ Name = 'E'; Mac = ''; DynamicMac = $false })
        $found = @(Get-MoveTwinBlockers -Row (New-Row -More @{ cards = $cards }) -Target (New-Target -Side 'cluster' -More @{ Rows = @($other) }) -Where $null)
        $found | Should -Be @("its card 'A' has the fixed MAC address 00155D000001, and DB02 on AZL-N2 has it too",
            "its card 'B' has the fixed MAC address 00155D000002, and DB02 on AZL-N2 has it too")
    }
    It 'the same id found on this server and on two nodes names all three' {
        $where = @{ Here = $true; Nodes = @('AZL-N1', 'AZL-N2'); Unread = @() }
        $want = 'its id is found on this server and AZL-N1 and AZL-N2: two copies of one VM must never run, so nothing is moved'
        @(Get-MoveTwinBlockers -Row (New-Row) -Target (New-Target) -Where $where)[0] | Should -Be $want
    }
    It 'a folder that holds files but no name was read: the sentence has no list; a state that is not known passes' {
        @(Get-MoveFolderBlockers -Target (New-Target -Side 'cluster') -FolderState 'files' -FolderFiles @('', $null)) |
            Should -Be @('the folder for it on AZL-N2 is there already and holds files')
        @(Get-MoveFolderBlockers -Target (New-Target) -FolderState '').Count | Should -Be 0
        @(Get-MoveFolderBlockers -Target (New-Target) -FolderState 'none').Count | Should -Be 0
    }
    It 'Get-MoveCardSwitch: a platform switch that the destination has is connected by its name; a wish or a choice that the destination lacks is not taken' {
        $imds = @{ Switch = 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'; Mac = '00155D0A0B0C' }
        Get-MoveCardSwitch -Card $imds -Have @('AZSHCI_HOST-IMDS_DO_NOT_MODIFY') -Wishes @{} -Chosen @{} | Should -BeExactly 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'
        $card = @{ Switch = 'SW-A'; Mac = '00155D0A0B0C' }
        Get-MoveCardSwitch -Card $card -Have @('SW-C') -Wishes @{ '00155D0A0B0C' = 'SW-GONE' } -Chosen @{ 'SW-GONE' = 'SW-X' } | Should -BeNullOrEmpty
        Get-MoveCardSwitch -Card $card -Have @('SW-C') -Wishes $null -Chosen $null | Should -BeNullOrEmpty
    }
    It 'after an unsafe repair on this cluster a card of Azure Local itself that would be disconnected is a blocker too; before it, no switch is asked for it' {
        $row = New-Row -More @{ cards = @(@{ Name = 'IMDS'; Switch = 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'; Mac = '00155D0A0B0C' }) }
        @(Get-MoveCardBlockers -Row $row -Target (New-Target)).Count | Should -Be 0
        @(Get-MoveCardBlockers -Row $row -Target (New-Target -More @{ NoRepair = '2026-12-08 10:00' }))[0] |
            Should -BeLike '*needs another switch, or must be disconnected, on this server, and repairing Hyper-V*(2026-12-08 10:00)*'
    }
    It 'a destination that shows no switch at all (the list is known and empty): a card that needs one is a blocker, a card not connected is not' {
        $row = New-Row -More @{ cards = @(@{ Name = 'NIC'; Switch = 'ExtSwitch'; Mac = '00155D0A0B0C' }, @{ Name = 'OFF'; Switch = ''; Mac = '00155D0A0B0D' }) }
        $found = @(Get-MoveCardBlockers -Row $row -Target (New-Target -More @{ Switches = @() }))
        $found | Should -Be @("a card needs a switch on this server and none is chosen: 'NIC' (on 'ExtSwitch' now)")
    }
}

Describe 'The role, the care and the processors' {
    BeforeAll { $script:Plain = @('Virtual Machine', 'Virtual Machine Configuration') }
    It 'a role whose types name no Virtual Machine at all could not be told; a role that is not there gives nothing' {
        @(Get-MoveRoleBlockers -Group @{ Name = 'x'; State = 'Online'; Types = @('IP Address') } -Row (New-Row))[0] |
            Should -Be "the resources of its cluster role 'x' could not be told: it is not known what removing the role would remove"
        @(Get-MoveRoleBlockers -Group $null -Row (New-Row)).Count | Should -Be 0
    }
    It 'the state of the role must fit the VM: Online for a running VM, Offline for one that is off; any other state does not fit' {
        $off = New-Row -More @{ state = 'Off'; running = $false }
        @(Get-MoveRoleBlockers -Group @{ Name = 'x'; State = 'Offline'; Types = $script:Plain } -Row $off).Count | Should -Be 0
        $online = @{ Name = 'x'; State = 'Online'; Types = $script:Plain }
        $failed = @{ Name = 'x'; State = 'Failed'; Types = $script:Plain }
        @(Get-MoveRoleBlockers -Group $online -Row $off)[0] | Should -BeLike '*is Online, which does not fit a VM that is Off*'
        @(Get-MoveRoleBlockers -Group $failed -Row (New-Row))[0] | Should -BeLike '*is Failed, which does not fit a VM that is Running*'
        @(Get-MoveRoleBlockers -Group @{ Name = 'x'; State = 'Online'; Types = $script:Plain } -Row (New-Row)).Count | Should -Be 0
    }
    It 'several foreign resource types are all named, each once' {
        $g = @{ Name = 'x'; State = 'Online'; Types = @('Virtual Machine', 'IP Address', 'Network Name', 'IP Address') }
        @(Get-MoveRoleBlockers -Group $g -Row (New-Row))[0] | Should -BeLike '*holds more than the VM itself (IP Address, Network Name)*'
    }
    It 'a proof that holds no care at all, with a build gap, stops a VM with a role; without a gap or without a role nothing does' {
        $gap = @{ Here = 'not read'; Node = 'AZL-N1'; Build = '26100' }
        $said = @(Get-MoveCareBlockers -Group @{ Name = 'x' } -Proof $null -Gap $gap -Id $script:Id)[0]
        $said | Should -BeLike "*(build not read) is older than AZL-N1's (build 26100)*"
        @(Get-MoveCareBlockers -Group @{ Name = 'x' } -Proof @{ care = 'proven' } -Gap $null -Id $script:Id).Count | Should -Be 0
        @(Get-MoveCareBlockers -Group @{ Name = 'x' } -Proof $null -Gap $null -Id $script:Id).Count | Should -Be 0
    }
    It 'an id with a quote goes into the command as a literal' {
        $gap = @{ Here = '1'; Node = 'N'; Build = '2' }
        $said = @(Get-MoveCareBlockers -Group @{ Name = 'x' } -Proof @{ care = 'skipped' } -Gap $gap -Id "x'; y")[0]
        $said | Should -BeLike "*Remove-ClusterGroup -VMId 'x''; y' -RemoveResources*"
    }
    It 'processors that are the same: no sentence; the same maker and another model with compatibility on: none; compatibility not readable: one' {
        $a = @{ Vendor = 'GenuineIntel'; Id = 'Model 85'; Why = ''; Name = 'AZL-N1' }
        $same = @{ Vendor = 'GenuineIntel'; Id = 'Model 85'; Why = ''; Name = 'this server' }
        $other = @{ Vendor = 'GenuineIntel'; Id = 'Model 143'; Why = ''; Name = 'this server' }
        @(Get-MoveCpuBlockers -Row (New-Row) -From $a -To $same).Count | Should -Be 0
        @(Get-MoveCpuBlockers -Row (New-Row -More @{ compat = $true }) -From $a -To $other).Count | Should -Be 0
        @(Get-MoveCpuBlockers -Row (New-Row -More @{ compat = $null }) -From $a -To $other)[0] |
            Should -Be 'its processor compatibility could not be read, and the processors of AZL-N1 and this server differ'
    }
    It 'Get-MoveBlockers: the processors are judged only when they were read, and for a running VM; an off VM goes on' {
        $a = @{ Vendor = 'GenuineIntel'; Id = 'Model 85'; Why = ''; Name = 'AZL-N1' }
        $amd = @{ Vendor = 'AuthenticAMD'; Id = 'Family 25'; Why = ''; Name = 'this server' }
        $cpu = @{ From = $a; To = $amd }
        $found = @(Get-MoveBlockers -Row (New-Row) -Target (New-Target) -Where $null -FolderState '' -Cpu $cpu -Live 'yes')
        $found.Count | Should -Be 1
        $found[0] | Should -BeLike 'AZL-N1 and this server have processors of different makers*'
        $off = New-Row -More @{ state = 'Off'; running = $false }
        @(Get-MoveBlockers -Row $off -Target (New-Target) -Where $null -FolderState '' -Cpu $cpu -Live '').Count | Should -Be 0
        @(Get-MoveBlockers -Row (New-Row) -Target (New-Target) -Where $null -FolderState '' -Live 'yes').Count | Should -Be 0
    }
}
