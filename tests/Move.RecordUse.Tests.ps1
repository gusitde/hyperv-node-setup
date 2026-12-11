# Phase 5, what the flows ask of the record (Move/RecordUse.ps1): the proof, the repair note, the entries, what a run left half done,
# the trip of the test VM, the nodes and the VLANs that carried a VM. Pure functions over the record in memory, except the entry
# of a plan, which is built from a VM of the stand-in world. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:New-Move {
        param([string]$Id, [string]$Way = 'to this server', [string]$Result = 'moved', [hashtable]$More = @{})
        $e = [ordered]@{ at = '2026-12-08 10:00'; vm = 'VM'; id = $Id; way = $Way; from = 'AZL-N1'; to = 'HV-NODE-01'; result = $Result; cards = @() }
        foreach ($k in $More.Keys) { $e[$k] = $More[$k] }
        return $e
    }
    $script:A = '6f1c2b3a-4d5e-4f60-8a7b-9c0d1e2f3a4b'
    $script:B = '0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d'
}
AfterAll { Restore-HVEnvironment }

Describe 'Set-MoveProof and Set-MoveRepairUnsafe' {
    BeforeEach { Initialize-HVMoveTest }
    It 'the proof: cluster, node, the time now, the care, why, and the answer of Hyper-V kept as numbers' {
        $r = @{ Proof = $null }
        Set-MoveProof -Record $r -Cluster 'AZL-OLD' -Node 'AZL-N1' -Care 'proven' -CareWhy '' -Clustered @{ ids = @(24777, '21026'); error = '' }
        $r.Proof.cluster | Should -Be 'AZL-OLD'
        $r.Proof.node | Should -Be 'AZL-N1'
        $r.Proof.at | Should -Match '\A\d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d\z'
        $r.Proof.care | Should -Be 'proven'
        @($r.Proof.clustered.ids) | Should -Be @(24777, 21026)
    }
    It 'a care that is none of the three counts as skipped; without an answer of Hyper-V the answer is $null' {
        $r = @{ Proof = $null }
        Set-MoveProof -Record $r -Cluster 'C' -Node 'N' -Care 'maybe'
        $r.Proof.care | Should -Be 'skipped'
        $r.Proof.clustered | Should -BeNullOrEmpty
        Set-MoveProof -Record $r -Cluster 'C' -Node 'N'
        $r.Proof.care | Should -Be 'skipped'
    }
    It 'Test-MoveProof: the cluster of the proof, any case; no proof and no cluster are false' {
        $r = @{ Proof = $null }
        Test-MoveProof -Record $r -Cluster 'AZL-OLD' | Should -BeFalse
        Set-MoveProof -Record $r -Cluster 'AZL-OLD' -Node 'AZL-N1'
        Test-MoveProof -Record $r -Cluster 'azl-old' | Should -BeTrue
        Test-MoveProof -Record $r -Cluster '' | Should -BeFalse
        Test-MoveProof -Record $null -Cluster 'AZL-OLD' | Should -BeFalse
    }
    It 'the repair note: cluster, node and the time now' {
        $r = @{ Repair = $null }
        Set-MoveRepairUnsafe -Record $r -Cluster 'AZL-OLD' -Node 'AZL-N2'
        $r.Repair.cluster | Should -Be 'AZL-OLD'
        $r.Repair.node | Should -Be 'AZL-N2'
        $r.Repair.at | Should -Match '\A\d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d\z'
    }
}

Describe 'Get-MoveLast, Get-MoveOrigin and Get-MoveHomeEntry' {
    It 'the latest entry of an id (any case of the id); an id that is none, and an id without entries, give $null' {
        $r = @{ Moves = @((New-Move -Id $script:A -Result 'moving'), (New-Move -Id $script:B), (New-Move -Id $script:A -Result 'moved')) }
        (Get-MoveLast -Record $r -Id $script:A.ToUpper()).result | Should -Be 'moved'
        Get-MoveLast -Record $r -Id 'nope' | Should -BeNullOrEmpty
        Get-MoveLast -Record $r -Id '11111111-2222-4333-8444-555555555555' | Should -BeNullOrEmpty
    }
    It 'the origin of a VM on this server: the latest entry to this server that moved; one that did not move is no origin' {
        $first = New-Move -Id $script:A -More @{ fromFolder = 'C:\ClusterStorage\Volume1\one' }
        $failed = New-Move -Id $script:A -Result 'not moved: x'
        $r = @{ Moves = @($first, $failed) }
        (Get-MoveOrigin -Record $r -Id $script:A).fromFolder | Should -Be 'C:\ClusterStorage\Volume1\one'
        $second = New-Move -Id $script:A -More @{ fromFolder = 'C:\ClusterStorage\Volume2\two' }
        (Get-MoveOrigin -Record @{ Moves = @($first, $second) } -Id $script:A).fromFolder | Should -Be 'C:\ClusterStorage\Volume2\two'
        Get-MoveOrigin -Record @{ Moves = @((New-Move -Id $script:A -Way 'to the cluster')) } -Id $script:A | Should -BeNullOrEmpty
    }
    It 'the home of a VM on the cluster: the latest entry to the cluster after which it was there (moved, role made, moved without the care)' {
        foreach ($result in 'moved', 'role made', "moved, without the cluster's care: the check failed") {
            $r = @{ Moves = @((New-Move -Id $script:A -Way 'to the cluster' -Result $result)) }
            (Get-MoveHomeEntry -Record $r -Id $script:A).result | Should -Be $result
        }
        foreach ($result in 'moving', 'not moved: x', 'role removed') {
            Get-MoveHomeEntry -Record @{ Moves = @((New-Move -Id $script:A -Way 'to the cluster' -Result $result)) } -Id $script:A | Should -BeNullOrEmpty
        }
    }
}

Describe 'Get-MoveLeft: what a run left half done' {
    It '<Label>' -ForEach @(
        @{ Label = 'a role removed and nothing after it is open'; Way = 'to this server'; Result = 'role removed'; Open = $true }
        @{ Label = 'a role being removed is open'; Way = 'to this server'; Result = 'removing role'; Open = $true }
        @{ Label = 'a move to this server that ended is not open'; Way = 'to this server'; Result = 'moved'; Open = $false }
        @{ Label = 'a role made again is not open'; Way = 'to this server'; Result = 'role made again'; Open = $false }
        @{ Label = 'a move to the cluster that ran up to its care step is open'; Way = 'to the cluster'; Result = 'moved'; Open = $true }
        @{ Label = 'a move to the cluster that started is open'; Way = 'to the cluster'; Result = 'moving'; Open = $true }
        @{ Label = 'a role made on the cluster is not open'; Way = 'to the cluster'; Result = 'role made'; Open = $false }
        @{ Label = 'a move to the cluster without its care, said so, is not open'; Way = 'to the cluster'; Open = $false
            Result = "moved, without the cluster's care: no" }
        @{ Label = 'a failed move is not open'; Way = 'to the cluster'; Result = 'not moved: x'; Open = $false }
        @{ Label = 'the trip of the test VM is not counted here'; Way = 'test to the cluster'; Result = 'moving'; Open = $false }
    ) {
        $left = @(Get-MoveLeft -Record @{ Moves = @((New-Move -Id $script:A -Way $Way -Result $Result)) })
        ($left.Count -eq 1) | Should -Be $Open
    }
    It 'only the latest entry of an id counts: a role removed and then made again is closed; a closed one and then a new one is open' {
        $closed = @((New-Move -Id $script:A -Result 'role removed'), (New-Move -Id $script:A -Result 'role made again'))
        @(Get-MoveLeft -Record @{ Moves = $closed }).Count | Should -Be 0
        $again = $closed + (New-Move -Id $script:A -Result 'removing role')
        @(Get-MoveLeft -Record @{ Moves = $again }).Count | Should -Be 1
    }
    It 'two VMs left half done are both listed, in the order of their ids in the record' {
        $moves = @((New-Move -Id $script:B -Result 'role removed'), (New-Move -Id $script:A -Way 'to the cluster' -Result 'moved'))
        @(Get-MoveLeft -Record @{ Moves = $moves }).id | Should -Be @($script:B, $script:A)
    }
}

Describe 'The trip of the test VM, the nodes and the VLANs that carried a VM' {
    It 'Get-MoveTestTrip: the latest trip without a later way back that moved; an older open trip is not looked at when the latest is closed' {
        $old = New-Move -Id $script:A -Way 'test to the cluster' -Result 'moved'
        $newer = New-Move -Id $script:B -Way 'test to the cluster' -Result 'moved'
        $back = New-Move -Id $script:B -Way 'test back' -Result 'moved'
        (Get-MoveTestTrip -Record @{ Moves = @($old, $newer) }).id | Should -Be $script:B
        Get-MoveTestTrip -Record @{ Moves = @($old, $newer, $back) } | Should -BeNullOrEmpty
        Get-MoveTestTrip -Record @{ Moves = @() } | Should -BeNullOrEmpty
    }
    It 'Get-MoveTestTrip: a way back for another id does not close the trip' {
        $trip = New-Move -Id $script:A -Way 'test to the cluster' -Result 'moved'
        $other = New-Move -Id $script:B -Way 'test back' -Result 'moved'
        (Get-MoveTestTrip -Record @{ Moves = @($trip, $other) }).id | Should -Be $script:A
    }
    It 'Get-MoveCarriedNodes: the node of the proof and the node of each way back that moved, each once; a way back that failed is not counted' {
        $n2 = New-Move -Id $script:A -Way 'test back' -More @{ from = 'AZL-N2' }
        $n1 = New-Move -Id $script:A -Way 'test back' -More @{ from = 'AZL-N1' }
        $n3 = New-Move -Id $script:A -Way 'test back' -Result 'not moved: x' -More @{ from = 'AZL-N3' }
        $r = @{ Proof = @{ node = 'AZL-N1' }; Moves = @($n2, $n1, $n3) }
        @(Get-MoveCarriedNodes -Record $r) | Should -Be @('AZL-N1', 'AZL-N2')
        @(Get-MoveCarriedNodes -Record @{ Proof = $null; Moves = @() }).Count | Should -Be 0
    }
    It 'Get-MoveCarriedVlans: the VLANs of VMs that moved here and answered a ping, each once, none for a VM that did not answer or did not move' {
        $c20 = @(@{ vlan = 'VLAN 20' }, @{ vlan = 'untagged' }, @{ vlan = '' })
        $one = New-Move -Id $script:A -More @{ net = 'answered'; cards = $c20 }
        $two = New-Move -Id $script:B -More @{ net = 'answered'; cards = @(@{ vlan = 'VLAN 20' }) }
        $quiet = New-Move -Id $script:A -More @{ net = 'no answer after the move'; cards = @(@{ vlan = 'VLAN 99' }) }
        $failed = New-Move -Id $script:A -Result 'not moved: x' -More @{ net = 'answered'; cards = @(@{ vlan = 'VLAN 98' }) }
        $r = @{ Moves = @($one, $two, $quiet, $failed) }
        @(Get-MoveCarriedVlans -Record $r) | Should -Be @('VLAN 20', 'untagged')
    }
}

Describe 'New-MoveEntry and New-MoveEntryCard: an entry made from a plan before the move' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:Imds = New-HVMoveCard -Name 'IMDS' -Switch 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY' -Mac '00155D000009' -Vlan 5
        $script:Dyn = New-HVMoveCard -Name 'DYN' -Switch 'ExtSwitch' -Mac '00155D00000A' -Dynamic $true
        $script:Off = New-HVMoveCard -Name 'OFF' -Switch '' -Mac '00155D00000B'
        $script:Vm = Add-HVEngVm -Name 'ENT' -Cards @($script:Imds, $script:Dyn, $script:Off)
        $script:Plan = New-HVEngPlan -Name 'ENT'
        Test-MovePlan -Plan $script:Plan
    }
    It 'who, from where to where, the folders, the state, the start action, no result yet, no live time for a VM that did not run' {
        $e = New-MoveEntry -Plan $script:Plan -Way 'to this server' -Group $null -Live '2026-12-08 10:00'
        $e.vm | Should -Be 'ENT'
        $e.id | Should -Be "$($script:Vm.VMId)"
        $e.way | Should -Be 'to this server'
        $e.from | Should -Be 'AZL-N1'
        $e.to | Should -Be 'HV-NODE-01'
        $e.folder | Should -Be 'V:\Hyper-V\ENT'
        $e.fromFolder | Should -Be 'C:\ClusterStorage\Volume1\ENT'
        $e.state | Should -Be 'Running'
        $e.startAction | Should -Be 'StartIfRunning'
        $e.result | Should -Be ''
        $e.live | Should -Be '2026-12-08 10:00'
        $e.group | Should -BeNullOrEmpty
        $e.at | Should -Match '\A\d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d\z'
    }
    It 'a VM that is off has no live time even when the run said yes' {
        $script:Plan.Row.running = $false
        (New-MoveEntry -Plan $script:Plan -Way 'to this server' -Group $null -Live '2026-12-08 10:00').live | Should -Be ''
    }
    It 'the cards: MAC, the switch it is on, what it gets (an unconnected card and a card of Azure Local itself get nothing), dynamic MAC, VLAN' {
        $e = New-MoveEntry -Plan $script:Plan -Way 'to this server' -Group $null
        $cards = @($e.cards)
        $cards.Count | Should -Be 3
        $cards[0].mac | Should -Be '00155D000009'
        $cards[0].was | Should -Be 'AZSHCI_HOST-IMDS_DO_NOT_MODIFY'
        $cards[0].now | Should -Be ''
        $cards[0].vlan | Should -Be 'VLAN 5'
        $cards[1].was | Should -Be 'ExtSwitch'
        $cards[1].now | Should -Be 'ExtSwitch'
        $cards[1].dynamic | Should -BeTrue
        $cards[2].was | Should -Be ''
        $cards[2].now | Should -Be ''
    }
    It 'the role with all its facts, as text' {
        $group = @{ Name = 'ENT role'; Priority = 3000; Preferred = @('AZL-N2'); AntiAffinity = @('db'); FailoverThreshold = 2; FailoverPeriod = 6
            AutoFailback = 'Allow' }
        $e = New-MoveEntry -Plan $script:Plan -Way 'to this server' -Group $group
        $e.group.name | Should -Be 'ENT role'
        $e.group.priority | Should -Be 3000
        $e.group.failoverThreshold | Should -Be '2'
        $e.group.autoFailback | Should -Be 'Allow'
        @($e.group.preferred) | Should -Be @('AZL-N2')
        ConvertTo-MoveGroupFacts -Group $null | Should -BeNullOrEmpty
    }
    It 'an entry made from a plan is kept by the record as it is: it is read back with every field it was made with' {
        $group = @{ Name = 'ENT role'; Priority = 1000; Preferred = @(); AntiAffinity = @(); FailoverThreshold = 1; FailoverPeriod = 6
            AutoFailback = 'Prevent' }
        $e = New-MoveEntry -Plan $script:Plan -Way 'to this server' -Group $group -Live '2026-12-08 10:00'
        $e.result = 'moved'
        $r = Read-MoveRecord
        Save-MoveIntent -Record $r -Entry $e
        $back = (Read-MoveRecord).Moves[0]
        $back.id | Should -Be "$($script:Vm.VMId)"
        $back.fromFolder | Should -Be 'C:\ClusterStorage\Volume1\ENT'
        $back.live | Should -Be '2026-12-08 10:00'
        @($back.cards).Count | Should -Be 3
        $back.group.name | Should -Be 'ENT role'
    }
}
