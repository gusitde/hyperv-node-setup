# Phase 5, flow O: a step of the way onto the cluster that is declined or fails: a no at O.2 or O.3, a move that fails, an older server whose
# care was not proven, a repair that changes the running VM, and what the verify (O.4) finds. A role that cannot be made is in
# Phase5.OutFailuresCare.Tests.ps1. A VM that arrives on a node without the cluster's care is said so in a WARN line and in the table, and it
# ends the list. Every test says what was shown, which changing commands ran, where each VM is afterwards, and what the record file holds.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'flow O: a no of the operator' {
    BeforeEach { Initialize-HVOut }
    It 'a no at the move (O.2): exit 2, nothing changed, the VM stays here, no entry is written, the table says stopped by you' {
        $before = Get-HVOutRecordText
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'n')
        $code | Should -Be 2
        Get-HVOutSaid '^INFO O\.2 Move: not done, by your answer\. Nothing was changed by this step\.$' | Should -Be 1
        Get-HVOutSeen "Put APP-NEW01 under the cluster's care\?" | Should -Be 0
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        Get-HVOutRecordText | Should -Be $before
        $row = @(Get-HVOutEndRows)[0]
        $row.Result | Should -Be 'stopped by you'
        $row.'Now on' | Should -Be 'this server'
    }
    It 'a no at the care (O.3): the VM is on the node without the cluster''s care, said in a WARN line and in the table; exit 1' {
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'n')
        $code | Should -Be 1
        $warn = "^WARN APP-NEW01 is on AZL-N1 WITHOUT the cluster's care \(step O\.3 was declined\): the cluster does not restart it when its node fails, "
        Get-HVOutSaid ($warn + 'and an update run does not take it along$') | Should -Be 1
        Get-HVOutSaid '^INFO O\.3 Under the cluster''s care: not done, by your answer\. Nothing was changed by this step\.$' | Should -Be 1
        Get-HVOutSaid '^OK +checked: APP-NEW01 is on AZL-N1 and on no other server that was asked, with its MAC addresses' | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example'; 'APP-OFF01' = 'host' }
        $global:HVWorld.ClusterRoles.ContainsKey("$((Get-HVOutVm -Name 'APP-NEW01').VMId)".ToLower()) | Should -BeFalse
        @(Get-HVOutEntries -Name 'APP-NEW01')[-1].result | Should -Be "moved, without the cluster's care: step O.3 was declined"
        $row = @(Get-HVOutEndRows)[0]
        $row.Result | Should -Be "moved; left on AZL-N1 without the cluster's care"
        $row.'Now on' | Should -Be 'AZL-N1'
    }
    It 'a deliberate no does not lock the page: the next start offers the three flows, not only Finish what was left' {
        $null = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'n')
        $after = Get-HVOutRecordText
        Clear-HVOutRun
        $code = Invoke-HVOutRun -Pick '4' -Keys @()
        $code | Should -Be 2
        Get-HVOutSeen '^     1\) Prove the path: make a test VM in the cluster and move it to this server$' | Should -Be 1
        Get-HVOutSeen '^     2\) Move VMs from the cluster to this server$' | Should -Be 1
        Get-HVOutSeen '^     3\) Move VMs from this server to the cluster$' | Should -Be 1
        Get-HVOutSeen 'Finish what was left' | Should -Be 0
        Assert-HVOutChanges @{}
        Get-HVOutRecordText | Should -Be $after
    }
}

Describe 'flow O: a move that fails' {
    BeforeEach { Initialize-HVOut }
    It 'Move-VM refuses: the step fails with its error, exit 3, the VM stays here, no role is made, the entry says not moved' {
        $global:HVWorld.MoveFails = 'the move was refused by the node'
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 3
        Get-HVOutSaid '^FAIL Step O\.2 Move failed: the move was refused by the node$' | Should -Be 1
        Get-HVOutSeen "Put APP-NEW01 under the cluster's care\?" | Should -Be 0
        Assert-HVOutChanges @{ 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        @(Get-HVOutEntries -Name 'APP-NEW01')[-1].result | Should -Be 'not moved: failed at O.2: the move was refused by the node'
        $row = @(Get-HVOutEndRows)[0]
        $row.Result | Should -Be 'failed at O.2: the move was refused by the node'
        $row.'Now on' | Should -Be 'this server'
    }
    It 'a move that failed leaves files on the node; the next try is refused because the wizard deletes nothing' {
        $global:HVWorld.MoveLeavesFiles = @{ 'APP-NEW01' = @('partial.vhdx') }
        $global:HVWorld.MoveFails = 'the network broke'
        $null = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y')
        Clear-HVOutRun
        $global:HVWorld.MoveFails = @{}
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y')
        $code | Should -Be 1
        Get-HVOutSaid '^FAIL the folder for it on AZL-N1 is there already and holds files: partial\.vhdx$' | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
    }
    It 'the list ends at the VM that failed: the next one is not started, nothing is asked for it' {
        $global:HVWorld.MoveFails = @{ 'APP-NEW01' = 'refused' }
        $code = Invoke-HVOutRun -Keys @('1', '2', 'Enter') -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 3
        Assert-HVOutChanges @{ 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host'; 'APP-OFF01' = 'host' }
        $rows = Get-HVOutEndRows
        ($rows | Where-Object { $_.VM -eq 'APP-NEW01' }).Result | Should -Be 'failed at O.2: refused'
        ($rows | Where-Object { $_.VM -eq 'APP-OFF01' }).Result | Should -Be 'not started: APP-NEW01 failed first'
        Get-HVOutSeen 'Move APP-OFF01 to AZL-N1 now\?' | Should -Be 0
        @(Get-HVOutEntries -Name 'APP-OFF01').Count | Should -Be 0
    }
    It 'the record is written before the move and read back: when it cannot be saved, the step fails and nothing is moved' {
        $null = Set-HVMoveRecordBlock -Part 'write'
        $before = Get-HVOutRecordText
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 3
        Get-HVOutSaid '^FAIL Step O\.2 Move failed: the record could not be saved in .*HyperV-Node\.moves\.json: nothing is changed' | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        Get-HVOutRecordText | Should -Be $before
    }
}

Describe 'flow O: an older server whose care was not proven from here' {
    It 'step O.3 is not offered: a WARN before the marking, the command shown, the first VM moves, the list ends after it; exit 1' {
        Initialize-HVOut -Care 'skipped'
        $global:HVWorld.HostBuild = '20348'
        $id = "$((Get-HVOutVm -Name 'APP-NEW01').VMId)"
        $code = Invoke-HVOutRun -Keys @('1', '2', 'Enter') -Answers @('1', '1', 'y', 'y')
        $code | Should -Be 1
        Get-HVOutSaid '^WARN This server runs Windows build 20348, older than AZL-N1 \(build 25398\)\. ' | Should -Be 1
        Get-HVOutSaid '^WARN Step O\.3 is not offered: each VM arrives without the cluster''s care, and the list ends after the first one\. ' | Should -Be 1
        Test-HVOutOrder @('Step O\.3 is not offered', 'Mark the VMs to move') | Should -BeTrue
        $how = "this server's Windows is older than AZL-N1's, and the cluster's care was not proven from here: on AZL-N1, run "
        Get-HVOutSaid ('^INFO O\.3 Under the cluster''s care: not done, ' + $how + "Add-ClusterVirtualMachineRole -VMId '$id'\. ") | Should -Be 1
        Get-HVOutSeen "Put APP-NEW01 under the cluster's care\?" | Should -Be 0
        Assert-HVOutChanges @{ 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example'; 'APP-OFF01' = 'host' }
        $result = "^moved, without the cluster's care: step O\.3 was not offered: this server's Windows is older"
        @(Get-HVOutEntries -Name 'APP-NEW01')[-1].result | Should -Match $result
        $rows = Get-HVOutEndRows
        ($rows | Where-Object { $_.VM -eq 'APP-NEW01' }).Result | Should -Be "moved; left on AZL-N1 without the cluster's care"
        ($rows | Where-Object { $_.VM -eq 'APP-OFF01' }).Result | Should -Be "not started: APP-NEW01 was left without the cluster's care"
    }
    It 'with the care proven from here, the older server makes the roles: O.3 is offered and both VMs move' {
        Initialize-HVOut -Care 'proven'
        $global:HVWorld.HostBuild = '20348'
        $code = Invoke-HVOutRun -Keys @('1', '2', 'Enter') -Answers @('1', '1', 'y', 'y', 'y', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSaid 'Step O\.3 is not offered' | Should -Be 0
        Assert-HVOutChanges @{ 'Move-VM' = 2; 'Add-ClusterVirtualMachineRole' = 2 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example'; 'APP-OFF01' = 'azl-n1.corp.example' }
    }
}

Describe 'flow O: the care of the proof matters only on an older server' {
    It 'a proof whose care failed or was skipped does not leave out O.3 on a server that is not older: both VMs get their roles' -ForEach @(
        @{ Care = 'failed' }
        @{ Care = 'skipped' }
    ) {
        Initialize-HVOut -Care $Care
        $null = Set-HVMoveProof -Care $Care -CareWhy 'the cluster stopped it'
        $code = Invoke-HVOutRun -Keys @('1', '2', 'Enter') -Answers @('1', '1', 'y', 'y', 'y', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSaid 'Step O\.3 is not offered' | Should -Be 0
        Assert-HVOutChanges @{ 'Move-VM' = 2; 'Add-ClusterVirtualMachineRole' = 2 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example'; 'APP-OFF01' = 'azl-n1.corp.example' }
    }
}

Describe 'flow O: a repair of Hyper-V''s report that changes the running VM' {
    It 'the card is put back at once and nothing is moved; the record notes it; the next VM that needs a repair is refused' {
        Initialize-HVOut
        $global:HVWorld.Nodes['azl-n1.corp.example'].Switches = @('S1')
        $global:HVWorld.RepairTouchesSource = $true
        (Get-HVOutVm -Name 'APP-NEW01').TestNics = @((New-HVMoveCard -Name 'NicA' -Switch 'SwA' -Ips @('10.20.30.50')))
        $code = Invoke-HVOutRun -Answers @('1', '1', '1', 'y', 'y', 'y')
        $code | Should -Be 3
        $changed = 'repairing Hyper-V''s report changed the running VM \(card NicA\); it was put back at once\. Nothing was moved\.$'
        Get-HVOutSaid ('^FAIL Step O\.2 Move failed: ' + $changed) | Should -Be 1
        Assert-HVOutChanges @{ 'Connect-VMNetworkAdapter' = 2 }
        $switches = @(Get-HVMoveCalls -Name 'Connect-VMNetworkAdapter' | ForEach-Object { $_.Args.SwitchName })
        $switches | Should -Be @('S1', 'SwA') -Because 'the repair, then the card put back on its own switch'
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        $repair = (Read-HVOutRecord).repairUnsafe
        $repair.cluster | Should -Be 'AZL-OLD'
        $repair.node | Should -Be 'AZL-N1'
        Clear-HVOutRun
        $null = Invoke-HVOutRun -Answers @('1', '1', '1', 'y', 'y', 'y')
        $said = '^WARN On \d{4}-\d\d-\d\d \d\d:\d\d UTC[+-]\d\d:\d\d, repairing Hyper-V''s report for a move with AZL-N1 changed the running VM\.'
        Get-HVOutSaid $said | Should -Be 1
        Get-HVOutSaid '^FAIL a card of it needs another switch, or must be disconnected, on AZL-N1, and repairing Hyper-V''s report changed a running VM' |
            Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
    }
}

Describe 'flow O: what the verify finds after the move' {
    BeforeEach { Initialize-HVOut }
    It 'a twin: the verify names both servers, fails, and the entry keeps the sentence; no role is made; exit 3' {
        $global:HVWorld.MoveLeavesTwin = @('APP-NEW01')
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 3
        $twin = 'APP-NEW01 is registered on this server and on AZL-N1: a twin\. Two copies of one VM must never run'
        Get-HVOutSaid ('^FAIL Step O\.2 Move failed: .*' + $twin) | Should -Be 1
        Get-HVOutSaid '^WARN APP-NEW01 is on this server and on AZL-N1\. Look for it before anything else is done with it\.$' | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host+azl-n1.corp.example' }
        @(Get-HVOutEntries -Name 'APP-NEW01')[-1].note | Should -Be 'APP-NEW01 is on this server and on AZL-N1'
        (Get-HVOutEndRows)[0].Result | Should -Match '^failed at O\.2: .*a twin'
    }
    It 'a usable node that cannot be asked after the move: the check fails and names it, no role is made, the entry keeps a note; exit 3' {
        Set-HVOutAfterMove { $global:HVWorld.VmRowsFail = @('azl-n3.corp.example') }
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 3
        Get-HVOutSaid '^FAIL Step O\.2 Move failed: .*AZL-N3 could not be asked where APP-NEW01 is now$' | Should -Be 1
        Get-HVOutSaid '^WARN APP-NEW01 is on AZL-N1; not asked: AZL-N3\. Look for it before anything else is done with it\.$' | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
        $e = @(Get-HVOutEntries -Name 'APP-NEW01')[-1]
        $e.note | Should -Be 'APP-NEW01 is on AZL-N1; not asked: AZL-N3'
        (Get-HVOutEndRows)[0].'Now on' | Should -Be '?'
    }
    It 'a VM that answered a ping before and does not now: the VLAN sentence, the VM stays on the node under its role, the list ends' {
        $global:HVWorld.GuestLostAfterMove = @('APP-NEW01')
        $code = Invoke-HVOutRun -Keys @('1', '2', 'Enter') -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 3
        $lost = '^FAIL Step O\.4 Verify failed: APP-NEW01 answered a ping at 10\.20\.30\.\d+ before the move and does not now\. '
        $port = 'Most likely the switch ports of AZL-N1 do not carry its VLAN \(untagged\): the physical switch must allow it tagged\. '
        Get-HVOutSaid ($lost + $port + 'To move it back: choose ''Move VMs from the cluster to this server'' and mark it\.$') | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example'; 'APP-OFF01' = 'host' }
        $e = @(Get-HVOutEntries -Name 'APP-NEW01')[-1]
        $e.result | Should -Be 'role made'
        $e.net | Should -Be 'no answer after the move'
        ((Get-HVOutEndRows) | Where-Object { $_.VM -eq 'APP-OFF01' }).Result | Should -Be 'not started: APP-NEW01 failed first'
    }
    It 'what the VM left on this server is named; the wizard deletes nothing' {
        $global:HVWorld.MoveLeftBehind = @{ 'APP-NEW01' = @('old.vhdx', 'x.bin') }
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSaid '^INFO left in V:\\Hyper-V\\APP-NEW01 on this server: old\.vhdx, x\.bin \(the wizard deletes nothing\)$' | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
    It 'a dynamic MAC address: a WARN with the command that keeps it, never run' {
        (Get-HVOutVm -Name 'APP-NEW01').TestNics = @((New-HVMoveCard -Name 'Dyn' -Switch 'ExtSwitch' -Dynamic $true -Ips @('10.20.30.50')))
        $mac = "$((Get-HVOutVm -Name 'APP-NEW01').TestNics[0].MacAddress)"
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 0
        $warn = @(Get-HVLineMatch "^WARN card 'Dyn' keeps the MAC $mac while APP-NEW01 runs, but gets a new one from the range of AZL-N1 the next time ")
        $warn.Count | Should -Be 1
        $warn[0] | Should -Match "Set-VMNetworkAdapter -StaticMacAddress '$mac'$"
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
    It 'a VM that did not answer before: its network was not checked (WARN, entry); a start action Nothing gets no WARN on this way' {
        $null = Add-HVOutVm -Name 'APP-NOSTART' -State 'Off' -More @{ StartAction = 'Nothing' }
        $code = Invoke-HVOutRun -Keys @('2', 'Enter') -Answers @('1', '1', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSaid '^WARN APP-NOSTART did not answer a ping before the move: its network was not checked$' | Should -Be 1
        Get-HVOutSaid 'does not start by itself' | Should -Be 0
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NOSTART' = 'azl-n1.corp.example' }
        @(Get-HVOutEntries -Name 'APP-NOSTART')[-1].net | Should -Be 'not checked'
    }
}
