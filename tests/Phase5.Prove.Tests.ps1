# Phase 5, flow T (HyperVNode/Phases/MoveProve.ps1): the proof of the path. It proves one thing: that a VM can be moved from the
# cluster to this server. The wizard makes a test VM in the cluster and moves it to this server with the steps of flow I. The
# scenarios S-PROVE-1 to S-PROVE-13, one case each, named after its id. Given is the set-up, When the action, Then and As measured
# by the assertions. The world is the stand-in world of the moves; New-VM adds its VM to the node it names. Fictional names only.
# ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The start of a test: the world of flow I without a proof, and a New-VM that makes its VM on the node it names.
    function global:Initialize-HVProve {
        $null = Initialize-HVIn -NoProof
        Install-HVProveWorld
    }
    # Runs phase 5 and chooses "Prove the path" (1 on the page); -Answers follow in their order. Returns the exit code.
    function global:Invoke-HVProve {
        param([string[]]$Answers = @('1', '1', 'y', 'y', 'y'))
        Clear-HVRun
        $global:HVWorld.MoveCalls.Clear()
        Set-HVAnswers (@('1') + @($Answers))
        return (Get-HVExit (Invoke-PhaseMove -Cfg $global:HVInCfg))
    }
    # The proof in the record file, or $null.
    function global:Get-HVProveProof {
        $record = Get-HVProofRecord
        if ($record) { return $record.proof }
        return $null
    }
}
AfterAll {
    Remove-Item -Path function:global:Initialize-HVProve, function:global:Invoke-HVProve, function:global:Get-HVProveProof -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Phase 5: the proof of the path, from the cluster to this server' {
    BeforeEach { Initialize-HVProve }

    It 'S-PROVE-1: the wizard makes the test VM on the chosen node and volume, moves it here by the steps of flow I, and writes the proof' {
        Invoke-HVProve | Should -Be 0
        $made = @(Get-HVInCalls 'New-VM')
        $made.Count | Should -Be 1
        $made[0].Args.ComputerName | Should -Be 'azl-n1.corp.example'
        $made[0].Args.Name | Should -Be 'VM01-path'
        $made[0].Args.Path | Should -Be 'C:\ClusterStorage\Volume1\HVNode-PathTest'
        $made[0].Args.NewVHDPath | Should -Be 'C:\ClusterStorage\Volume1\HVNode-PathTest\VM01-path\Virtual Hard Disks\VM01-path.vhdx'
        Assert-HVInCalls @{ 'Add-ClusterVirtualMachineRole' = 1; 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Assert-HVInArrived -Name 'VM01-path' -State 'Off'
        $proof = Get-HVProveProof
        "$($proof.cluster)" | Should -Be 'AZL-OLD'
        "$($proof.node)" | Should -Be 'AZL-N1'
        "$($proof.care)" | Should -Be 'proven'
        "$($proof.method)" | Should -Be 'live'
        @((Get-HVProofRecord).moves)[-1].vm | Should -Be 'VM01-path'
        @((Get-HVProofRecord).moves)[-1].test | Should -BeTrue
        $proven = '^OK The path is proven for AZL-OLD: the test VM VM01-path was made on AZL-N1 and moved to this server, directly\.$'
        @(Get-HVLineMatch $proven).Count | Should -Be 1
        @(Get-HVLineMatch '^INFO The test VM VM01-path stays on this server, off\. It holds nothing: ').Count | Should -Be 1
        (Test-HVInOrder @('T.1  Make the test VM in the cluster', 'I.1  Check', "I.2  Out of the cluster's care", 'I.4  Move', 'I.5  Verify')) | Should -BeTrue
        Clear-HVRun
        Write-MoveVMsState -Run @{ Record = (Read-MoveRecord); Cluster = 'AZL-OLD'; Cfg = $global:HVInCfg; Nodes = @() }
        @($global:HVLines | Where-Object { $_ -like '*VM01-path*' }).Count | Should -Be 0 -Because 'the test VM of the proof is no VM from the cluster'
    }

    It 'S-PROVE-2: the proof asks nothing about a missing proof and nothing about Azure, and its role step says that it is the test VM' {
        Invoke-HVProve | Should -Be 0
        @(Get-HVConsoleMatch 'Move VMs although the path is not proven\?').Count | Should -Be 0
        @(Get-HVConsoleMatch 'was NOT made in Azure').Count | Should -Be 0
        @(Get-HVConsoleMatch 'start by itself when this server restarts\?').Count | Should -Be 0
        @(Get-HVConsoleMatch 'This is the test VM of the proof: whether this cluster lets a VM go is what this step shows\.').Count | Should -Be 1
        @(Get-HVLineMatch '^WARN .*the path with it is not proven').Count | Should -Be 0
        @(Get-HVConsoleMatch 'Prove the path: make a test VM in the cluster and move it to this server').Count | Should -Be 1
        $state = "^INFO The path is not proven yet for AZL-OLD: 'Prove the path' makes a test VM in the cluster and moves it to this server\.$"
        @(Get-HVLineMatch $state).Count | Should -Be 1
    }

    It 'S-PROVE-3: a no to making the test VM: nothing is made, nothing is moved, no proof' {
        Invoke-HVProve -Answers @('1', '1', 'n') | Should -Be 2
        @(Get-HVInCalls 'New-VM').Count | Should -Be 0
        Assert-HVInCalls @{}
        @(Get-HVLineMatch '^INFO No test VM was made\. The path is not proven\.$').Count | Should -Be 1
        Get-HVProveProof | Should -BeNullOrEmpty
    }

    It 'S-PROVE-4: the cluster role cannot be made: the step fails, the line says where the test VM is, no proof' {
        Mock Add-ClusterVirtualMachineRole { Add-HVMoveCall 'Add-ClusterVirtualMachineRole' @{ VMId = "$VMId" }; throw 'The cluster refused the role.' }
        Invoke-HVProve | Should -Be 3
        @(Get-HVInCalls 'New-VM').Count | Should -Be 1
        @(Get-HVInCalls 'Move-VM').Count | Should -Be 0
        $failed = '^FAIL Step T\.1 Make the test VM in the cluster failed: the VM was made, but its cluster role was not: The cluster refused the role\.'
        @(Get-HVLineMatch $failed).Count | Should -Be 1
        $left = "^WARN The path is not proven\. The test VM VM01-path is on AZL-N1\. It holds nothing: move it with 'Move VMs from the cluster to this server'"
        @(Get-HVLineMatch $left).Count | Should -Be 1
        Get-HVProveProof | Should -BeNullOrEmpty
    }

    It 'S-PROVE-5: a no to the move: the test VM stays on its node, and the path is not proven' {
        Invoke-HVProve -Answers @('1', '1', 'y', 'y', 'n', 'y') | Should -Not -Be 0
        @(Get-HVInCalls 'Move-VM').Count | Should -Be 0
        (Get-HVInWhere 'VM01-path') | Should -Match '^azl-n1'
        @(Get-HVLineMatch '^WARN The path is not proven\. The test VM VM01-path is on AZL-N1\.').Count | Should -Be 1
        Get-HVProveProof | Should -BeNullOrEmpty
    }

    It 'S-PROVE-6: a VM of the name is on this server already: the test VM gets a number' {
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'host' -Vm (New-HVMoveVm -Name 'VM01-path' -State 'Off' -Dir 'V:\Hyper-V') -NoRole
        Invoke-HVProve | Should -Be 0
        @(Get-HVInCalls 'New-VM')[0].Args.Name | Should -Be 'VM01-path-2'
        Get-MoveProveName -Base 'VM01' -Taken @('vm01-path', 'VM01-path-2', 'other') | Should -Be 'VM01-path-3'
    }

    It 'S-PROVE-7: an account that Active Directory never delegates: the proof does not start, as flow I does not' {
        $global:HVWorld.AccountSensitive = $true
        Invoke-HVProve | Should -Be 1
        @(Get-HVInCalls 'New-VM').Count | Should -Be 0
        @($global:HVLines | Where-Object { $_.StartsWith('FAIL ') }).Count | Should -Be 1
    }

    It 'S-PROVE-9: a right is not found: the proof says which and asks once; a no makes nothing; no domain administrator is asked for' {
        Mock Get-RightsMoveRows {
            $do = 'Have the cluster''s administrator grant it full control.'
            @((New-RightsRow -Key 'Admin' -Result 'PASS' -Found 'this session runs as an administrator'),
                (New-RightsRow -Key 'Cluster' -Result 'FAIL' -Found "the cluster's access list gives it: read" -Do $do),
                (New-RightsRow -Key 'HyperV' -Result 'NOT KNOWN' -Found 'AZL-N2 is Down' -Do 'Validate again when it is up.'))
        }
        Invoke-HVProve -Answers @('n') | Should -Be 2
        @(Get-HVInCalls 'New-VM').Count | Should -Be 0
        $said = "^WARN MISSING\. On the cluster: Full control of the cluster\. The cluster's access list gives it: read\. Needed: the account has " +
            "full control in the access list of the cluster \(Grant-ClusterAccess -User <account> -Full\)\. Have the cluster's administrator " +
            "grant it full control\.$"
        @(Get-HVLineMatch $said).Count | Should -Be 1
        $untested = '^WARN NOT TESTED\. On the cluster: May read Hyper-V on every node\. AZL-N2 is Down\. Validate again when it is up\.$'
        @(Get-HVLineMatch $untested).Count | Should -Be 1
        $end = '^WARN The scan did not find 1 of the 3 rights that the proof of the path needs for your account .+\. Nothing was changed\. ' +
            'A domain administrator is not needed'
        @(Get-HVLineMatch $end).Count | Should -Be 1
        @(Get-HVConsoleMatch 'Go on with the proof of the path although the scan did not find these rights\?').Count | Should -Be 1
        @(Get-HVLineMatch '^INFO You said no: the proof of the path does not start\. Nothing was changed\.$').Count | Should -Be 1
        (Test-HVInOrder @('THE RIGHTS THIS NEEDS', 'WHAT YOUR ACCOUNT HAS')) | Should -BeTrue
    }

    It 'S-PROVE-10: the node refuses the account when the VM is made: the step says that the rights are not enough, and what is needed' {
        Mock New-VM { throw 'Access is denied. (0x80070005)' }
        Invoke-HVProve | Should -Be 3
        $said = '^FAIL Step T\.1 Make the test VM in the cluster failed: Access is denied\. \(0x80070005\)\. The rights of your account .+ are not ' +
            'enough for this: to make a VM on AZL-N1 the account must be an administrator of AZL-N1'
        @(Get-HVLineMatch $said).Count | Should -Be 1
        @(Get-HVLineMatch '^INFO No test VM was made\. The path is not proven\.$').Count | Should -Be 1
        $other = [System.Management.Automation.ErrorRecord]::new([Exception]::new('The disk is full.'), 'x', 'NotSpecified', $null)
        Get-MoveProveRightsHint -Problem $other -Needs 'n' | Should -Be ''
    }

    It 'S-PROVE-11: the test VM gets a configuration version that its node can make and this server can take' {
        Select-MoveProveVersion -Wanted '10.0' -Here @('9.0', '10.0', '12.0') -There @('9.0', '10.0', '11.0') | Should -Be '10.0'
        Select-MoveProveVersion -Wanted '12.0' -Here @('9.0', '10.0', '12.0') -There @('9.0', '10.0', '11.0') | Should -Be '10.0'
        Select-MoveProveVersion -Wanted '12.0' -Here @('10.0', '11.0', '12.0') -There @('10.0', '10.5', '11.0') | Should -Be '11.0'
        Select-MoveProveVersion -Wanted '10.0' -Here @('10.0') -There @() | Should -Be '10.0'
        Mock Get-MoveProveNodeVersions { @('9.0', '10.0') }
        Mock Get-HostVMVersions { @{ Versions = @('9.0', '10.0', '12.0'); How = 'test' } }
        $global:HVInCfg.TargetVersion = '12.0'
        Invoke-HVProve | Should -Be 0
        @(Get-HVInCalls 'New-VM')[0].Args.Version | Should -Be '10.0'
        @(Get-HVConsoleMatch 'configuration version 10\.0 \(the node and this server both run it\)').Count | Should -Be 1
    }

    # S-PROVE-12 After the proof of this version, Hyper-V's word about a VM under the cluster's care does not stop that VM.
    #   Given   the path is proven for this cluster by the move of a test VM (such a proof holds no answer of Hyper-V for a VM
    #           under the cluster's care), and Hyper-V objects to a VM that still has its cluster role,
    #   When    that VM is moved from the cluster to this server,
    #   Then    nothing is asked about a missing proof, the plan shows the objection as a line, step I.3 asks Hyper-V again
    #           once the role is gone, and the VM arrives,
    #   So that a proof made by this version does not stop the VMs of the cluster,
    #   As measured by the plan line, no question about the proof, one Remove-ClusterGroup, one Move-VM, and the VM here.
    It 'S-PROVE-12: after this proof, what Hyper-V says about a VM under the care of the cluster is asked again at step I.3' {
        $null = Initialize-HVIn
        $null = Set-HVMoveProof -Care 'proven'
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.161' }
        $global:HVWorld.MoveClusteredRefusal = @(@{ Message = 'The VM is clustered.'; MessageId = 21026 })
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        $line = "Hyper-V says The VM is clustered (message 21026) while the cluster cares for it; it is not known whether that " +
            "only means 'clustered': checked again at step I.3 once the role is gone"
        (Get-HVInLines 'INFO' $line).Count | Should -Be 1
        (Test-HVInAsked 'Move VMs although the path is not proven?') | Should -BeFalse
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Assert-HVInArrived -Name 'X'
        @((Get-HVProofRecord).moves)[-1].test | Should -BeFalse
        (Get-MoveRoleProof -Run @{ Cluster = 'AZL-OLD'; Record = (Read-MoveRecord); Method = ''; Unproven = '' }).Unproven | Should -BeTrue
    }

    It 'S-PROVE-8: a proof of an earlier version that did not end is finished its own way first, or that flow says why it cannot be' {
        Mock Get-MoveTestTrip { @{ id = '11111111-2222-3333-4444-555555555555'; at = '2026-01-31 10:00'; to = 'AZL-N1'; result = 'moved' } }
        Mock Invoke-MoveTest { 7 }
        $run = @{ Record = @{}; Nodes = @(); Others = @() }
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N1'); Unread = @(); Planned = @() } }
        Get-MoveProveOldTrip -Run $run | Should -Be 'old'
        Invoke-MoveProve -Run $run | Should -Be 7
        @(Get-HVLineMatch '^INFO A proof of an earlier version did not end\. It is finished first, the way that version does it\.$').Count | Should -Be 1
        Mock Find-MoveVM { @{ Here = $false; Nodes = @(); Unread = @('AZL-N2'); Planned = @() } }
        Get-MoveProveOldTrip -Run $run | Should -Be 'old' -Because 'a node that could not be asked may hold the test VM'
        Mock Find-MoveVM { @{ Here = $true; Nodes = @('AZL-N1'); Unread = @(); Planned = @() } }
        Get-MoveProveOldTrip -Run $run | Should -Be 'old' -Because 'a twin is for the flow of that version to say'
        Mock Find-MoveVM { @{ Here = $false; Nodes = @(); Unread = @(); Planned = @() } }
        $unused = @{ Record = @{}; Nodes = @(); Others = @(@{ Name = 'AZL-N3'; Why = 'the cluster shows it as Down' }) }
        Get-MoveProveOldTrip -Run $unused | Should -Be 'old' -Because 'a node that is not used may hold the test VM'
        Get-MoveProveOldTrip -Run $run | Should -Be 'gone'
        Mock Find-MoveVM { @{ Here = $true; Nodes = @(); Unread = @(); Planned = @() } }
        Get-MoveProveOldTrip -Run $run | Should -Be 'none'
    }

    # S-PROVE-13 A trip of an earlier version that can never be finished does not stop the proof of this version.
    #   Given   the record holds a trip of an earlier version that did not end, every node of the cluster is used and answers, and
    #           the test VM of that trip is neither on this server nor on a node (it was removed),
    #   When    "Prove the path" is chosen,
    #   Then    one INFO line says that the trip cannot be finished, and the proof of this version is made and written,
    #   So that a site whose earlier proof broke has a way on,
    #   As measured by the INFO line, exit 0, and the proof in the record.
    It 'S-PROVE-13: a trip of an earlier version whose test VM is nowhere cannot be finished: it is said, and the new proof is made' {
        $lost = New-HVMoveVm -Name 'VM01' -Dir 'V:\Hyper-V' -StartAction 'Nothing'
        $trip = New-HVMoveEntry -Vm $lost -Way 'test to the cluster' -Result 'moved' -From "$env:COMPUTERNAME" -To 'AZL-N1'
        $null = Set-HVMoveProof -NoProof -Moves @($trip)
        Invoke-HVProve | Should -Be 0
        $said = '^INFO The test VM of a proof of an earlier version that did not end is on no node and not on this server, and every node ' +
            'was asked: that trip cannot be finished\. A new proof is made\.$'
        @(Get-HVLineMatch $said).Count | Should -Be 1
        "$((Get-HVProveProof).care)" | Should -Be 'proven'
    }
}
