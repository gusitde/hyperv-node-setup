# Phase 5, flow T (the path proof): the plain run with all seven steps. Every test proves what was shown and asked, which changing
# commands ran with which values, and where every VM is afterwards on both sides with the record read back.
# The steps are T.1 to T.7 of flow T, "Prove the path".

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'flow T: the whole path, all seven steps' {
    BeforeAll {
        Initialize-HVProofTest
        $script:W = $global:HVWorld
        $script:Id = "$((Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01').VMId)"
        $script:Run = Invoke-HVProof
        $script:Text = Get-HVProofText
        $script:Record = Get-HVProofRecord
    }
    It 'ends with 0 and the table says OK for each of the seven steps, with the title of the flow' {
        $script:Run.Exit | Should -Be 0
        $script:Text | Should -Match 'Prove the path with the test VM'
        foreach ($n in 1..7) { (Get-HVConsoleMatch "^  T\.$n +.* +OK +\d\d:\d\d").Count | Should -Be 1 -Because "T.$n" }
        $script:Text | Should -Match 'totals: 7 done, 0 failed, 0 not done'
    }
    It 'asks eight questions in the order of the design and takes every scripted answer' {
        $global:HVPrompts.Count | Should -Be 8
        $global:HVAnswers.Count | Should -Be 0
        $asked = @('What would you like to do\?', 'Which node of the cluster\?', 'Which volume of the cluster\?',
            'Move running VMs although Microsoft does not support it\?', 'Move VM01 to AZL-N1 now\?',
            "Put VM01 under the cluster's care for this test\?", "Take VM01 out of the cluster's care again\?", 'Move VM01 back to this server now\?')
        $at = @($asked | ForEach-Object { $script:Text.IndexOf(($_ -replace '\\', '')) })
        @($at | Where-Object { $_ -lt 0 }).Count | Should -Be 0
        ($at -join ',') | Should -Be (($at | Sort-Object) -join ',')
    }
    It 'runs four changing commands in the order move, role made, role removed, move back and none else' {
        $script:Run.Calls | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole', 'Remove-ClusterGroup', 'Move-VM')
        Get-HVProofCount 'Connect-VMNetworkAdapter' | Should -Be 0
        Get-HVProofCount 'Disconnect-VMNetworkAdapter' | Should -Be 0
        Get-HVProofCount 'Install-WindowsFeature' | Should -Be 0
    }
    It 'moves to the node into HVNode-PathTest and back into the folder it came from, by its id, with its storage' {
        $to = @(Get-HVMoveCalls 'Move-VM')[0].Args
        $to.Id | Should -Be $script:Id
        $to.DestinationHost | Should -Be 'azl-n1.corp.example'
        $to.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume1\HVNode-PathTest\VM01'
        $to.IncludeStorage | Should -BeTrue
        $to.FromReport | Should -BeTrue
        $back = @(Get-HVMoveCalls 'Move-VM')[1].Args
        $back.Id | Should -Be $script:Id
        $back.DestinationHost | Should -Be 'hv-node-01.corp.example'
        $back.DestinationStoragePath | Should -Be 'V:\Hyper-V\VM01'
    }
    It 'makes and removes the role of the test VM with the cluster and the id as values of the parameters' {
        $add = @(Get-HVMoveCalls 'Add-ClusterVirtualMachineRole')
        $add.Count | Should -Be 1
        $add[0].Args.Cluster | Should -Be 'azl-old.corp.example'
        $add[0].Args.VMId | Should -Be $script:Id
        $add[0].Args.Name | Should -Be ''
        $rem = @(Get-HVMoveCalls 'Remove-ClusterGroup')
        $rem.Count | Should -Be 1
        $rem[0].Args.Cluster | Should -Be 'azl-old.corp.example'
        $rem[0].Args.VMId | Should -Be $script:Id
        $rem[0].Args.RemoveResources | Should -BeTrue
        $rem[0].Args.Force | Should -BeTrue
    }
    It 'asks Hyper-V under the cluster care with Compare-VM for this server, and the Compare-VM of T.4 is no move' {
        $dry = @(Get-HVMoveCalls 'Compare-VM' | Where-Object { -not $_.Args.FromReport -and $_.Args.DestinationHost -eq 'hv-node-01.corp.example' })
        $dry.Count | Should -BeGreaterThan 0
        $dry[-1].Args.DestinationStoragePath | Should -Be 'V:\Hyper-V\VM01'
        $dry[-1].Args.Id | Should -Be $script:Id
    }
    It 'leaves every VM where it was and the test VM running on this server, with no role and no twin' {
        Get-HVProofPlaces | Should -Be @('APP-DB02@azl-n2=Off', 'APP-SQL01@azl-n1=Running', 'APP-WEB01@azl-n1=Running',
            'azl-old-arcbridge-control-plane-0-7f3c@azl-n3=Running', 'VM01@host=Running')
        $script:W.ClusterRoles.ContainsKey($script:Id.ToLower()) | Should -BeFalse
    }
    It 'writes the record: the trip with its facts and its way back, and the proof with its node and the cluster care' {
        $m = @($script:Record.moves)
        $m.Count | Should -Be 2
        $m[0].way | Should -Be 'test to the cluster'
        $m[0].result | Should -Be 'moved'
        $m[0].id | Should -Be $script:Id
        $m[0].folder | Should -Be 'C:\ClusterStorage\Volume1\HVNode-PathTest\VM01'
        $m[0].fromFolder | Should -Be 'V:\Hyper-V\VM01'
        $m[0].state | Should -Be 'Running'
        $m[0].live | Should -Not -BeNullOrEmpty
        @($m[0].cards)[0].mac | Should -Be '00155D100001'
        $m[0].care | Should -Be 'proven'
        $m[1].way | Should -Be 'test back'
        $m[1].result | Should -Be 'moved'
        $m[1].folder | Should -Be 'V:\Hyper-V\VM01'
        $script:Record.proof.cluster | Should -Be 'AZL-OLD'
        $script:Record.proof.node | Should -Be 'AZL-N1'
        $script:Record.proof.care | Should -Be 'proven'
        @($script:Record.proof.clustered.ids).Count | Should -Be 0
        $script:Record.proof.clustered.error | Should -Be ''
    }
    It 'prints the plan at T.1 from the check: where from where to, the folder, that it keeps running, the card with its switch' {
        $folder = 'C:\\ClusterStorage\\Volume1\\HVNode-PathTest\\VM01'
        (Get-HVLineMatch "^INFO VM01 moves from this server to AZL-N1, into the folder $folder$").Count | Should -Be 1
        (Get-HVLineMatch '^INFO it is running, and it keeps running during the move$').Count | Should -Be 1
        $card = '^INFO card ''Network Adapter'' \(00155D\w{6}\): on the switch ''ExtSwitch'' now; '
        (Get-HVLineMatch ($card + 'it goes on the switch of that name on AZL-N1; untagged$')).Count | Should -Be 1
        (Get-HVLineMatch '^OK checked: nothing stops the move$').Count | Should -Be 1
    }
    It 'says in its checks what was read back, and ends with the proof sentence of the design' {
        $script:Text | Should -Match 'checked: VM01 is on AZL-N1, running as before'
        $script:Text | Should -Match "checked: the cluster cares for VM01 now: its role 'VM01' is Online, the VM is Running"
        $script:Text | Should -Match "checked: VM01 has no cluster role any more and is running on AZL-N1, as before"
        $script:Text | Should -Match 'checked: VM01 is on this server, running as before'
        $script:Text | Should -Match "checked: the path is proven both ways with AZL-N1 \(AZL-OLD\), and the cluster let the test VM go without stopping it"
    }
    It 'shows every step what, why and its command, and marks T.2 as a move that places a VM on the node' {
        $script:Text | Should -Match 'STEP 2/7  T\.2  To the node  \[MOVES A VM\]  \[PLACES A VM ON THE NODE AZL-N1\]'
        $script:Text | Should -Match 'Remove-ClusterGroup -Cluster ''azl-old\.corp\.example'' -VMId ''[0-9a-f-]{36}'' -RemoveResources -Force'
        $script:Text | Should -Match 'Add-ClusterVirtualMachineRole -Cluster ''azl-old\.corp\.example'' -VMId ''[0-9a-f-]{36}'''
        $script:Text | Should -Match 'Move-VM -CompatibilityReport \$r'
        $script:Text | Should -Match 'The VM keeps running during the move\.'
    }
    It 'reads only the names of the world: no remote session and no command that the design does not name' {
        $names = @($global:HVWorld.MoveCalls | ForEach-Object { $_.Name } | Select-Object -Unique)
        $allowed = 'Compare-VM', 'Move-VM', 'Add-ClusterVirtualMachineRole', 'Remove-ClusterGroup', 'Get-ClusterGroup', 'Get-ClusterSharedVolume',
        'Get-ClusterResource', 'Get-ClusterOwnerNode', 'Get-ClusterNode', 'Get-VMSwitchExtensionPortFeature'
        @($names | Where-Object { $allowed -notcontains $_ }).Count | Should -Be 0
    }
}

Describe 'flow T: the next start shows the proof, and the page has no more to prove' {
    BeforeAll {
        Initialize-HVProofTest
        $null = Invoke-HVProof
        $script:Back = Invoke-HVProof -Answers @('4')
    }
    It 'says on the page with which node and what the cluster care came to, and nothing is moved when the choice is Back' {
        $script:Back.Exit | Should -Be 2
        (Get-HVLineMatch '^INFO The path is proven with AZL-N1 \(AZL-OLD\) on \d{4}-\d\d-\d\d \d\d:\d\d.*the cluster let the test VM go').Count | Should -Be 1
        (Get-HVLineMatch '^INFO The test VM VM01 is on this server\.').Count | Should -Be 1
        $script:Back.Calls.Count | Should -Be 0
    }
}

Describe 'flow T: the live question, asked once before the first step when the test VM runs' {
    BeforeEach { Initialize-HVProofTest }
    It 'a no moves nothing: exit 2, "Nothing was moved.", four questions asked, no command ran, no record written' {
        $run = Invoke-HVProof -Answers @('1', '1', '1', 'n')
        $run.Exit | Should -Be 2
        (Get-HVLineMatch '^INFO Nothing was moved\.').Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 4
        $run.Calls.Count | Should -Be 0
        Get-HVProofRecord | Should -BeNullOrEmpty
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
        Get-HVProofText | Should -Not -Match 'STEP 1/7'
    }
    It 'a yes is kept with its time in both entries of the trip' {
        $null = Invoke-HVProof
        $m = @((Get-HVProofRecord).moves)
        $m[0].live | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d'
        $m[1].live | Should -Be $m[0].live
    }
    It 'asks the question once, and its Why says that a no leaves the running VM where it is' {
        $null = Invoke-HVProof
        @($global:HVConsole | Where-Object { $_ -match 'Move running VMs although Microsoft does not support it\?' }).Count | Should -Be 1
        Get-HVProofText | Should -Match 'A no leaves every running VM of this run where it is; a VM that is off is moved as it is\.'
        Get-HVProofText | Should -Match 'Microsoft does not support live migration between Windows Server and Azure Local, in either direction\.'
    }
    It 'the Why of the question says what Microsoft names for each direction' {
        $null = Invoke-HVProof -Answers @('1', '1', '1', 'n')
        $text = Get-HVProofText
        $text | Should -Match 'Onto Azure Local it supports the move of a VM that is shut down; away from Azure Local it names no supported way at all\.'
        $text | Should -Not -Match 'The way Microsoft supports is to move a VM that is shut down\.'
    }
    It 'the WARN line of the page says what Microsoft names for each direction, then that only the yes moves a running VM' {
        $null = Invoke-HVProof -Answers @('4')
        $line = @(Get-HVLineMatch '^WARN Microsoft does not support live migration')
        $line.Count | Should -Be 1
        $line[0] | Should -Match 'Onto Azure Local it supports the move of a VM that is shut down; away from Azure Local it names no supported way at all\.'
        $line[0] | Should -Match 'This wizard moves a running VM with Hyper-V''s own commands only after your yes\.$'
    }
}

Describe 'flow T: the choice of node, volume and switch' {
    BeforeEach { Initialize-HVProofTest; $script:W = $global:HVWorld }
    It 'offers destination nodes only: a node that does not answer on TCP 445 is named and not offered' {
        $script:W.Ports['azl-n1.corp.example:445'] = $false
        $run = Invoke-HVProof -Answers @('1', '2', '1', 'y', 'y', 'y', 'y', 'y')
        $run.Exit | Should -Be 0
        (Get-HVLineMatch 'AZL-N1 is not offered as the destination: it does not answer on TCP 445 from this server').Count | Should -Be 1
        Get-HVProofText | Should -Not -Match '1\) AZL-N1 \(azl-n1'
        Get-HVProofText | Should -Match '1\) AZL-N2 \(azl-n2\.corp\.example\)\s+2\) AZL-N3'
        @(Get-HVMoveCalls 'Move-VM')[0].Args.DestinationHost | Should -Be 'azl-n3.corp.example'
        (Get-HVProofRecord).proof.node | Should -Be 'AZL-N3'
    }
    It 'takes the volume the operator chose and the way back leaves the folder it came from' {
        $run = Invoke-HVProof -Answers @('1', '1', '2', 'y', 'y', 'y', 'y', 'y')
        $run.Exit | Should -Be 0
        @(Get-HVMoveCalls 'Move-VM')[0].Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume2\HVNode-PathTest\VM01'
        @(Get-HVMoveCalls 'Move-VM')[1].Args.DestinationStoragePath | Should -Be 'V:\Hyper-V\VM01'
        @((Get-HVProofRecord).moves)[0].folder | Should -Be 'C:\ClusterStorage\Volume2\HVNode-PathTest\VM01'
    }
    It 'never offers the volume of Azure Local itself, and takes the only workload volume without a question' {
        Clear-HVMoveVolumes -W $script:W
        Add-HVMoveInfraVolume -W $script:W
        Add-HVMoveVolume -W $script:W -Name 'Cluster Virtual Disk (UserStorage_1)' -Path 'C:\ClusterStorage\UserStorage_1' -FreeGB 2000 -SizeGB 4000
        $run = Invoke-HVProof -Answers @('1', '1', 'y', 'y', 'y', 'y', 'y')
        $run.Exit | Should -Be 0
        $global:HVPrompts.Count | Should -Be 7
        (Get-HVLineMatch 'The volume Cluster Virtual Disk \(Infrastructure_1\) is not offered: it is Azure Local''s own volume').Count | Should -Be 1
        (Get-HVLineMatch 'The volume: C:\\ClusterStorage\\UserStorage_1 .*the only one, so it is taken without a question').Count | Should -Be 1
        @(Get-HVMoveCalls 'Move-VM')[0].Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\UserStorage_1\HVNode-PathTest\VM01'
    }
    It 'with only the volume of Azure Local itself the proof fails with 1 and no command ran' {
        Clear-HVMoveVolumes -W $script:W
        Add-HVMoveInfraVolume -W $script:W
        $run = Invoke-HVProof -Answers @('1', '1')
        $run.Exit | Should -Be 1
        (Get-HVLineMatch '^FAIL The cluster has no workload volume: create one first .*Nothing was moved\.').Count | Should -Be 1
        $run.Calls.Count | Should -Be 0
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        Get-HVProofOthers | Should -Be $global:HVProofOthers0
        Get-HVProofRecord | Should -BeNullOrEmpty
    }
    It 'a card on a switch the node lacks gets the only switch there: Connect on the report, then back on the way home' {
        $script:W.Nodes['azl-n1.corp.example'].Switches = @('NodeSw')
        $run = Invoke-HVProof
        $run.Exit | Should -Be 0
        $run.Calls | Should -Be @('Connect-VMNetworkAdapter', 'Move-VM', 'Add-ClusterVirtualMachineRole', 'Remove-ClusterGroup',
            'Connect-VMNetworkAdapter', 'Move-VM')
        $c = @(Get-HVMoveCalls 'Connect-VMNetworkAdapter')
        $c[0].Args.SwitchName | Should -Be 'NodeSw'
        $c[0].Args.Was | Should -Be 'ExtSwitch'
        $c[1].Args.SwitchName | Should -Be 'ExtSwitch'
        $c[1].Args.Was | Should -Be 'NodeSw'
        (Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01').TestNics[0].SwitchName | Should -Be 'ExtSwitch'
        @((Get-HVProofRecord).moves)[0].cards[0].was | Should -Be 'ExtSwitch'
        @((Get-HVProofRecord).moves)[0].cards[0].now | Should -Be 'NodeSw'
    }
    It 'with two switches on the node it asks which one the card gets and uses the answer' {
        $script:W.Nodes['azl-n1.corp.example'].Switches = @('NodeSw', 'OtherSw')
        $run = Invoke-HVProof -Answers @('1', '1', '1', '2', 'y', 'y', 'y', 'y', 'y')
        $run.Exit | Should -Be 0
        $global:HVPrompts.Count | Should -Be 9
        @(Get-HVMoveCalls 'Connect-VMNetworkAdapter')[0].Args.SwitchName | Should -Be 'OtherSw'
        @((Get-HVProofRecord).moves)[0].cards[0].now | Should -Be 'OtherSw'
    }
    It 'a test VM named like a device of Windows gets its id as the folder, and the Command line holds literals' {
        $vm = (Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01')
        $vm.Name = 'CON'
        $global:HVProofCfg.VMName = 'CON'
        $run = Invoke-HVProof
        $run.Exit | Should -Be 0
        @(Get-HVMoveCalls 'Move-VM')[0].Args.DestinationStoragePath | Should -Be "C:\ClusterStorage\Volume1\HVNode-PathTest\$($vm.VMId)"
        Get-HVProofText | Should -Match 'Remove-ClusterGroup -Cluster ''azl-old\.corp\.example'' -VMId ''[0-9a-f-]{36}'''
    }
}
