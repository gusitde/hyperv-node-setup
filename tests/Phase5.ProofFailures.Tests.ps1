# Phase 5, flow T (the path proof): refusals (not one changing command ran), a move that fails at T.2 and on the way back, and the repair of
# Hyper-V's report that changes the running VM. It covers what stops a move and the signed-in account.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'a refusal changes nothing: no changing command, no record, the test VM stays where it is' {
    BeforeEach { Initialize-HVProofTest; $script:W = $global:HVWorld }
    It 'a test VM that is <State> fails T.1 with the way to start it, and the live question is never asked' -ForEach @(
        @{ State = 'Off' }, @{ State = 'Paused' }) {
        (Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01').State = $State
        $run = Invoke-HVProof
        $run.Exit | Should -Be 3
        $said = "^FAIL VM01 is $State`: the proof is of a move while the VM runs\. Start it \(Start-VM -Name 'VM01'; it needs no operating system for this\)"
        (Get-HVLineMatch ($said + " and choose 'Prove the path' again\.$")).Count | Should -Be 1
        (Get-HVLineMatch '^FAIL Step T\.1 Check failed: .*Nothing was moved\.').Count | Should -Be 1
        Get-HVProofText | Should -Not -Match 'Move running VMs although'
        # The fourth question: the check only reads, so it can be tried again in place (the VM is started, then r).
        $global:HVPrompts.Count | Should -Be 4
        @($global:HVPrompts)[-1] | Should -Be '  > r = try this step again, Enter = stop here'
        $run.Calls.Count | Should -Be 0
        Get-HVProofRecord | Should -BeNullOrEmpty
        Get-HVProofPlaces | Should -Contain "VM01@host=$State"
    }
    It 'no VM of the name on this server: FAIL with 1, only the choice of the page was asked' {
        $script:W.HostVMs = @()
        $run = Invoke-HVProof
        $run.Exit | Should -Be 1
        (Get-HVLineMatch '^FAIL There is no VM named VM01 on this server: phase 1 builds it\. Nothing was moved\.').Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 1
        $run.Calls.Count | Should -Be 0
    }
    It 'two VMs of the name on this server: FAIL with 1, the proof needs exactly one' {
        $null = Add-HVMoveVm -W $script:W -Where 'host' -Vm (New-HVMoveVm -Name 'VM01' -Dir 'V:\Hyper-V2')
        $run = Invoke-HVProof
        $run.Exit | Should -Be 1
        (Get-HVLineMatch '^FAIL There are 2 VMs named VM01 on this server: the proof needs exactly one\. Nothing was moved\.').Count | Should -Be 1
        $run.Calls.Count | Should -Be 0
    }
    It 'an account that <Why> cannot be delegated: the page says so, the flow fails with 1 before any question' -ForEach @(
        @{ Why = 'is a member of the group Protected Users'; Set = { Set-HVMoveAccount -W $global:HVWorld -ProtectedUsers } }
        @{ Why = 'is marked ''sensitive and cannot be delegated'''; Set = { Set-HVMoveAccount -W $global:HVWorld -Sensitive } }) {
        & $Set
        $run = Invoke-HVProof
        $run.Exit | Should -Be 1
        (Get-HVLineMatch "^INFO Your account CORP\\hvadmin $Why`: Active Directory never lets a server act for it\.").Count | Should -Be 1
        $fail = "^FAIL Your account CORP\\hvadmin $Why\. A move that this server starts for a VM on a node needs the node to act for your account"
        (Get-HVLineMatch ($fail + ', and Active Directory never lets it\. Sign in with another administrator account.*Nothing was moved\.$')).Count |
            Should -Be 1
        $global:HVPrompts.Count | Should -Be 1
        $run.Calls.Count | Should -Be 0
        Get-HVProofRecord | Should -BeNullOrEmpty
    }
    It 'an account flag that cannot be read is a WARN, and the proof runs' {
        Set-HVMoveAccount -W $script:W -FlagFails 'LDAP down'
        $run = Invoke-HVProof
        $run.Exit | Should -Be 0
        (Get-HVLineMatch '^WARN It could not be read whether your account can be delegated \(LDAP down\)\. If a move fails with 0x8009030E').Count |
            Should -Be 1
        $run.Calls.Count | Should -Be 4
    }
    It 'a readiness row that matters with a FAIL (<Row>): the rows are shown, exit 1, only the page choice was asked' -ForEach @(
        @{ Row = 'Configuration version'; Set = { $global:HVWorld.HostVMs[0].Version = '12.0' } }
        @{ Row = 'No ISO attached'; Set = { $global:HVWorld.Dvds = @([pscustomobject]@{ Path = 'V:\ISO\W.iso'; ControllerNumber = 0 }) } }
        @{ Row = 'No pass-through devices'; Set = { $global:HVWorld.HardDisks = @([pscustomobject]@{ Path = 'V:\x.vhdx'; DiskNumber = 4 }) } }
        @{ Row = 'All files on V:\'; Set = { $global:HVWorld.HardDisks = @([pscustomobject]@{ Path = 'C:\VMs\x.vhdx'; DiskNumber = $null }) } }
        @{ Row = 'Live migration on'; Set = { $global:HVWorld.VMHost.VirtualMachineMigrationEnabled = $false } }) {
        & $Set
        $run = Invoke-HVProof
        $run.Exit | Should -Be 1
        Get-HVProofText | Should -Match 'READY TO MOVE\?'
        (Get-HVLineMatch "^FAIL +\d+\. $([regex]::Escape($Row)) ").Count | Should -Be 1
        (Get-HVLineMatch '^FAIL 1 FAIL, 0 WARN: fix the FAIL lines before the move\.').Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 1
        $run.Calls.Count | Should -Be 0
        Get-HVProofRecord | Should -BeNullOrEmpty
    }
    It 'a FAIL in the row Sign-in or in a row of a node does not stop the proof: an INFO line, the node is not used' {
        $ad = $script:W.AD['HV-NODE-01']
        $ad.Targets = @($ad.Targets | Where-Object { "$_" -notmatch 'azl-n2' })
        $script:W.Nodes['azl-n3.corp.example'].Host.VirtualMachineMigrationEnabled = $false
        $run = Invoke-HVProof
        $run.Exit | Should -Be 0
        (Get-HVLineMatch '^INFO Readiness row ''Sign-in'' says FAIL').Count | Should -Be 1
        (Get-HVLineMatch '^INFO Readiness row ''Node AZL-N3'' says FAIL \(live migration is off there\)').Count | Should -Be 1
        Get-HVProofText | Should -Not -Match '\d\) AZL-N2 \(azl'
        $run.Calls.Count | Should -Be 4
    }
    It 'a destination that cannot take the test VM stops T.1 with the reason: <Case>' -ForEach @(
        @{ Case = 'a virtual disk of the cluster is not healthy'
            Say = '^FAIL a virtual disk of the cluster is not healthy \(Vol1\): no VM is put on the cluster until its storage is healthy$'
            Set = { $global:HVWorld.VDisks = @([pscustomobject]@{ FriendlyName = 'Vol1'; HealthStatus = 1 }) } }
        @{ Case = 'a VM of the same name is there'; Say = '^FAIL a VM of the same name \(VM01\) is on AZL-N1 already$'
            Set = { $null = Add-HVMoveVm -W $global:HVWorld -Where 'azl-n1' -Vm (New-HVMoveVm -Name 'VM01' -Dir 'C:\ClusterStorage\Volume1\Other') } }
        @{ Case = 'the node is paused now'; Say = '^FAIL AZL-N1 is Paused now$'
            Set = { $global:HVWorld.NodeNow = @{ 'azl-n1.corp.example' = @{ State = 'Paused'; Drain = 'NotInitiated' } } } }
        @{ Case = 'the node is draining now'; Say = '^FAIL AZL-N1 is being drained now$'
            Set = { $global:HVWorld.NodeNow = @{ 'azl-n1.corp.example' = @{ State = 'Up'; Drain = 'InProgress' } } } }) {
        & $Set
        $run = Invoke-HVProof
        $run.Exit | Should -Be 3
        (Get-HVLineMatch $Say).Count | Should -Be 1
        (Get-HVLineMatch '^FAIL Step T\.1 Check failed: 1 reason\(s\) stop the proof \(the FAIL lines above\)\. Nothing was moved\.').Count | Should -Be 1
        $run.Calls.Count | Should -Be 0
        Get-HVProofRecord | Should -BeNullOrEmpty
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
    It 'an account that cannot be delegated stops the way back of an unfinished proof too, and nothing is moved' {
        $null = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'n', 'n')
        Set-HVMoveAccount -W $script:W -ProtectedUsers
        $run = Invoke-HVProof -Answers @('1', 'y', 'y')
        $run.Exit | Should -Be 1
        $run.Calls.Count | Should -Be 0
        (Get-HVLineMatch '^FAIL Your account CORP\\hvadmin is a member of the group Protected Users\.').Count | Should -Be 1
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
}

Describe 'a move that fails at T.2' {
    BeforeEach { Initialize-HVProofTest; $script:W = $global:HVWorld }
    It 'notes the error in the trip, counts the one try, and leaves the test VM running at home' {
        $script:W.MoveFails = 'The migration failed: 0x8009030E'
        $run = Invoke-HVProof
        $run.Exit | Should -Be 3
        $run.Calls | Should -Be @('Move-VM')
        (Get-HVLineMatch '^FAIL Step T\.2 To the node failed: The migration failed: 0x8009030E').Count | Should -Be 1
        $m = @((Get-HVProofRecord).moves)
        $m.Count | Should -Be 1
        $m[0].way | Should -Be 'test to the cluster'
        $m[0].result | Should -Be 'not moved: The migration failed: 0x8009030E'
        (Get-HVProofRecord).proof | Should -BeNullOrEmpty
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
        (Get-HVLineMatch '^WARN The test VM is still on').Count | Should -Be 0
    }
    It 'the next proof starts fresh and the old trip stays as it was written' {
        $script:W.MoveFails = 'disk full'
        $null = Invoke-HVProof
        $script:W.MoveFails = @{}
        $run = Invoke-HVProof
        $run.Exit | Should -Be 0
        $m = @((Get-HVProofRecord).moves)
        $m.Count | Should -Be 3
        $m[0].result | Should -Be 'not moved: disk full'
        $m[1].result | Should -Be 'moved'
        (Get-HVProofRecord).proof.node | Should -Be 'AZL-N1'
    }
    It 'files that the failed move left in the folder of the node stop the next proof at T.1 with their names' {
        $script:W.MoveFails = @{ VM01 = 'disk full' }
        $script:W.MoveLeavesFiles = @{ VM01 = @('a.vhdx') }
        $null = Invoke-HVProof
        $script:W.MoveFails = @{}
        $run = Invoke-HVProof
        $run.Exit | Should -Be 3
        (Get-HVLineMatch '^FAIL the folder for it on AZL-N1 is there already and holds files: a\.vhdx').Count | Should -Be 1
        $run.Calls.Count | Should -Be 0
    }
    It 'a twin that the move leaves behind fails the check of T.2 and names both servers' {
        $script:W.MoveLeavesTwin = @('VM01')
        $run = Invoke-HVProof
        $run.Exit | Should -Be 3
        (Get-HVLineMatch '^FAIL Step T\.2 .*VM01 is registered on this server and on AZL-N1: a twin\. Two copies of one VM must never run').Count |
            Should -Be 1
        $run.Calls | Should -Be @('Move-VM')
    }
    It 'a record that cannot be saved stops T.2 before anything is moved' {
        Set-HVMoveRecordBlock -Part write
        $run = Invoke-HVProof
        $run.Exit | Should -Be 3
        (Get-HVLineMatch '^FAIL Step T\.2 To the node failed: the record could not be saved in .*HyperV-Node\.moves\.json: nothing is changed').Count |
            Should -Be 1
        $run.Calls.Count | Should -Be 0
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
}

Describe 'a move that fails on the way back' {
    BeforeEach {
        Initialize-HVProofTest
        $script:W = $global:HVWorld
        $null = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'y', 'y', 'n')
    }
    It 'notes the way back as not moved with the error, leaves the VM on the node, writes no proof, and the next run can finish' {
        $script:W.MoveFails = 'The migration failed: 0x8009030E'
        $run = Invoke-HVProof -Answers @('1', 'y', 'y')
        $run.Exit | Should -Be 3
        $run.Calls | Should -Be @('Move-VM')
        (Get-HVLineMatch '^FAIL Step T\.6 Back to this server failed: The migration failed: 0x8009030E').Count | Should -Be 1
        $back = @((Get-HVProofRecord).moves)[-1]
        $back.way | Should -Be 'test back'
        $back.result | Should -Be 'not moved: The migration failed: 0x8009030E'
        (Get-HVProofRecord).proof | Should -BeNullOrEmpty
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
        (Get-HVLineMatch '^WARN The test VM is still on AZL-N1: choose ''Prove the path'' again to bring it back\.').Count | Should -Be 1
        $script:W.MoveFails = @{}
        (Invoke-HVProof -Answers @('1', 'y', 'y')).Exit | Should -Be 0
        (Get-HVProofRecord).proof.node | Should -Be 'AZL-N1'
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
    It 'a twin that the way back leaves behind fails T.6 and names both servers' {
        $script:W.MoveLeavesTwin = @('VM01')
        $run = Invoke-HVProof -Answers @('1', 'y', 'y')
        $run.Exit | Should -Be 3
        (Get-HVLineMatch '^FAIL Step T\.6 .*VM01 is registered on this server and on AZL-N1: a twin').Count | Should -Be 1
        (Get-HVProofRecord).proof | Should -BeNullOrEmpty
    }
    It 'a node that is draining on the way back fails T.6 in its Ready: nothing is counted, the test VM stays, no proof' {
        $script:W.NodeNow = @{ 'azl-n1.corp.example' = @{ State = 'Up'; Drain = 'InProgress' } }
        $run = Invoke-HVProof -Answers @('1', 'y', 'y')
        $run.Exit | Should -Be 3
        $run.Calls.Count | Should -Be 0
        (Get-HVLineMatch '^FAIL Step T\.6 .*the way back cannot be made now: AZL-N1 is being drained now').Count | Should -Be 1
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
        (Get-HVProofRecord).proof | Should -BeNullOrEmpty
    }
    It 'names what the node folder still holds after the way back, and deletes nothing' {
        $script:W.MoveLeftBehind = @{ VM01 = @('left.log', 'other.bin') }
        $run = Invoke-HVProof -Answers @('1', 'y', 'y')
        $run.Exit | Should -Be 0
        (Get-HVLineMatch 'left in C:\\ClusterStorage\\Volume1\\HVNode-PathTest\\VM01 on AZL-N1: left\.log, other\.bin \(the wizard deletes nothing\)').Count |
            Should -Be 1
    }
}

Describe 'the way back is refused by its own check' {
    It 'files in the folder here make T.6 fail in its Ready: the VM stays on the node and no way-back move is counted' {
        Initialize-HVProofTest
        $global:HVWorld.MoveLeftBehind = @{ VM01 = @('disk.avhdx', 'x.bin') }
        $run = Invoke-HVProof
        $run.Exit | Should -Be 3
        $run.Calls | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole', 'Remove-ClusterGroup')
        $said = '^FAIL Step T\.6 .*the way back cannot be made now: the folder for it on this server is there already and holds files'
        (Get-HVLineMatch ($said + ': disk\.avhdx, x\.bin')).Count | Should -Be 1
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
}

Describe 'the repair of Hyper-V''s report changes the running VM' {
    BeforeAll {
        Initialize-HVProofTest
        $script:W = $global:HVWorld
        $script:W.Nodes['azl-n1.corp.example'].Switches = @('NodeSw')
        $script:W.RepairTouchesSource = $true
        $script:Run = Invoke-HVProof
    }
    It 'puts the card back at once, fails T.2 with 3, moves nothing and says so' {
        $script:Run.Exit | Should -Be 3
        $script:Run.Calls | Should -Be @('Connect-VMNetworkAdapter', 'Connect-VMNetworkAdapter')
        $c = @(Get-HVMoveCalls 'Connect-VMNetworkAdapter')
        $c[0].Args.SwitchName | Should -Be 'NodeSw'
        $c[1].Args.SwitchName | Should -Be 'ExtSwitch'
        $said = '^FAIL Step T\.2 To the node failed: repairing Hyper-V''s report changed the running VM \(card Network Adapter\); '
        (Get-HVLineMatch ($said + 'it was put back at once\. Nothing was moved\.')).Count | Should -Be 1
        (Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01').TestNics[0].SwitchName | Should -Be 'ExtSwitch'
        @(Get-HVMoveCalls 'Move-VM').Count | Should -Be 0
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
    It 'notes it in the record for this cluster and in the trip' {
        $record = Get-HVProofRecord
        $record.repairUnsafe.cluster | Should -Be 'AZL-OLD'
        $record.repairUnsafe.node | Should -Be 'AZL-N1'
        $record.repairUnsafe.at | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d'
        @($record.moves)[0].result | Should -BeLike 'not moved: repairing Hyper-V''s report changed the running VM*'
    }
    It 'the page of the next start warns, and the next proof is refused at T.1 for the same card with no command at all' {
        $null = Invoke-HVProof -Answers @('4')
        $said = '^WARN On \d{4}-\d\d-\d\d .*, repairing Hyper-V''s report for a move with AZL-N1 changed the running VM\. '
        (Get-HVLineMatch ($said + 'The wizard does not repair cards')).Count | Should -Be 1
        $run = Invoke-HVProof
        $run.Exit | Should -Be 3
        $run.Calls.Count | Should -Be 0
        $said = '^FAIL a card of it needs another switch, or must be disconnected, on AZL-N1, and repairing Hyper-V''s report '
        (Get-HVLineMatch ($said + 'changed a running VM on this cluster before')).Count | Should -Be 1
    }
}

Describe 'a node that is draining when the unfinished proof starts at T.5' {
    It 'leaves T.5 and T.6 out, counts nothing, and T.7 does not claim a proof' {
        Initialize-HVProofTest
        $null = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'y', 'n')
        $global:HVWorld.NodeNow = @{ 'azl-n1.corp.example' = @{ State = 'Up'; Drain = 'InProgress' } }
        $run = Invoke-HVProof -Answers @('1', 'y', 'y', 'y')
        $run.Calls.Count | Should -Be 0
        $run.Exit | Should -Not -Be 0
        (Get-HVLineMatch '^INFO T\.5 Out of the cluster''s care: not done, AZL-N1 is being drained now\. Nothing was changed by this step\.').Count |
            Should -Be 1
        (Get-HVLineMatch '^INFO T\.6 Back to this server: not done, AZL-N1 is being drained now\. Nothing was changed by this step\.').Count |
            Should -Be 1
        (Get-HVProofRecord).proof | Should -BeNullOrEmpty
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
    }
}
