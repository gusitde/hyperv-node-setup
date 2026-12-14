BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

# Phase 5, flow I: the two confirmations. The live question (once per run, before the first step that moves a running VM) and, on a cluster
# with Azure Local's cloud layer, the typed word yes for each VM that was not made in Azure.
# The list in these tests: 1 D (off), 2 W (running), 3 X (running), all on AZL-N1 (sorted by name). The last part reads back what the verify step
# shows after a move: the WARN lines for what Hyper-V does not carry over, the folder that was left, a parent disk, a VLAN, a node of the proof.

Describe 'Phase 5 flow I: the live question' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'D' -Vm @{ State = 'Off' }
        $null = Add-HVInVm -Name 'W' -Vm @{ Ip = '10.20.30.81' }
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.82' }
    }

    It 'is asked once for two running VMs and a yes is kept in the entry of each of them, with its time' {
        Invoke-HVIn -Marks @('2', '3') -Answers @('y', 'y', 'y', 'y', 'y') | Should -Be 0
        @($global:HVConsole | Where-Object { $_.Contains('Move running VMs although Microsoft does not support it?') }).Count | Should -Be 1
        $global:HVAnswers.Count | Should -Be 0
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 2; 'Move-VM' = 2 }
        foreach ($name in 'W', 'X') {
            @(Get-HVInEntries $name)[0].live | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d'
            Assert-HVInArrived -Name $name
        }
        @(Get-HVInEntries 'W')[0].live | Should -Be @(Get-HVInEntries 'X')[0].live
    }

    It 'a yes is written only into the entries of the VMs that run: the one that is off has none' {
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y', 'y', 'y', 'y') | Should -Be 0
        @(Get-HVInEntries 'W')[0].live | Should -Not -BeNullOrEmpty
        @(Get-HVInEntries 'D')[0].live | Should -Be ''
        Assert-HVInArrived -Name 'D' -State 'Off'
    }

    It 'is asked after the marking and before the first step, and it is not asked when only a VM that is off is marked' {
        Invoke-HVIn -Marks @('2') -Answers @('y', 'y', 'y') | Should -Be 0
        Test-HVInOrder @('Mark the VMs to move', 'Move running VMs although Microsoft does not support it?', 'STEP 1/5  I.1  Check') | Should -BeTrue
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y') | Should -Be 0
        Test-HVInAsked 'Move running VMs although' | Should -BeFalse
    }

    It 'a no leaves the running VMs where they are, moves the VM that is off, and the run ends with 2' {
        Invoke-HVIn -Marks @('1', '2', '3') -Answers @('n', 'y', 'y') | Should -Be 2
        $global:HVAnswers.Count | Should -Be 0
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Assert-HVInArrived -Name 'D' -State 'Off'
        foreach ($name in 'W', 'X') { Assert-HVInStays -Name $name }
        (Get-HVInEnd 'W').Result | Should -Be 'not moved: live moves declined'
        (Get-HVInEnd 'X').Result | Should -Be 'not moved: live moves declined'
        (Get-HVInEnd 'D').Result | Should -Be 'moved'
        @(Get-HVInEntries 'D')[0].live | Should -Be ''
    }

    It 'a no asks nothing more for the running VMs: no step of theirs is shown' {
        Invoke-HVIn -Marks @('2', '3') -Answers @('n') | Should -Be 2
        Assert-HVInNoChange
        Get-HVInAt 'Move W to this server' | Should -Be -1
        (Get-HVInEnd 'W').'Now on' | Should -Be 'AZL-N1'
    }

    It 'a VM that was off when it was marked and runs at its check is stopped: this run has no yes' {
        $global:HVInHook.StartAfterMarking = @('D')
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 1
        Get-HVInAt 'Move running VMs although' | Should -Be -1
        $text = 'it was off when you marked it and runs now: this run has no yes to move running VMs'
        Assert-HVInRefused -Text $text -Name 'D' -Check -State 'Running'
    }

    It 'a VM that was off and runs at its check moves when the run has a yes for another running VM' {
        $global:HVInHook.StartAfterMarking = @('D')
        Invoke-HVIn -Marks @('1', '3') -Answers @('y', 'y', 'y', 'y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'D'
        Assert-HVInArrived -Name 'X'
    }

    It 'a VM that was off and runs at its check is stopped also after a no to the live question: the run has no yes, exit 1' {
        $global:HVInHook.StartAfterMarking = @('D')
        Invoke-HVIn -Marks @('1', '3') -Answers @('n') | Should -Be 1
        (Get-HVInEnd 'X').Result | Should -Be 'not moved: live moves declined'
        (Get-HVInEnd 'D').Result | Should -BeLike 'not moved: it was off when you marked it and runs now: this run has no yes to move running VMs'
        Assert-HVInNoChange
        Assert-HVInStays -Name 'D' -State 'Running'
        Assert-HVInStays -Name 'X'
    }

    It 'says in the question what Microsoft does not support and what a no does' {
        Invoke-HVIn -Marks @('3') -Answers @('n') | Should -Be 2
        $asked = Get-HVInAt 'Move running VMs although Microsoft does not support it?'
        $both = 'Microsoft does not support live migration between Windows Server and Azure Local, in either direction.'
        Get-HVInAt $both -From $asked | Should -BeGreaterThan $asked
        Get-HVInAt 'A no leaves every running VM of this run where it is; a VM that is off is moved as it is.' | Should -BeGreaterThan 0
    }

    It 'says what Microsoft supports and says that no way away from Azure Local is supported' {
        Invoke-HVIn -Marks @('3') -Answers @('n') | Should -Be 2
        $sentence = 'Onto Azure Local it supports the move of a VM that is shut down; away from Azure Local it names no supported way at all.'
        $asked = Get-HVInAt 'Move running VMs although Microsoft does not support it?'
        Get-HVInAt $sentence -From $asked | Should -BeGreaterThan $asked
        (Get-HVInLines 'WARN' $sentence).Count | Should -Be 1
        (Get-HVInLines 'WARN' 'This wizard moves a running VM with Hyper-V''s own commands only after your yes.').Count | Should -Be 1
    }
}

Describe 'Phase 5 flow I: the cloud layer, each VM is confirmed on its own' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'D' -Vm @{ State = 'Off' }
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.83' }
        $global:HVWorld.Nodes['azl-n2.corp.example'].Wssd = $true
    }

    It 'tells on the page that the service is on a node, and says before the marking that each VM is confirmed on its own' {
        Invoke-HVIn -Marks @('1') -Answers @('yes', 'y', 'y') | Should -Be 0
        $text = "Azure Local's cloud layer (MOC) runs on this cluster (the service wssdagent is on AZL-N2). Microsoft does not support moving an Azure Local VM"
        (Get-HVInLines 'WARN' $text).Count | Should -Be 1
        (Get-HVInLines 'INFO' 'Each VM you mark is confirmed on its own: this server cannot see which VMs were made in Azure.').Count | Should -Be 1
        Test-HVInOrder @('Each VM you mark is confirmed on its own', 'Mark the VMs to move') | Should -BeTrue
    }

    It 'asks D (off) with the typed word, then its steps; the question names Microsoft''s words and no recovery is promised' {
        Invoke-HVIn -Marks @('1') -Answers @('yes', 'y', 'y') | Should -Be 0
        Test-HVInOrder @('D was NOT made in Azure: move it?', "Take D out of the cluster's care?", 'Move D now?') | Should -BeTrue
        $lists = "Microsoft lists as unsupported for Azure Local VMs (VMs made in Azure): 'Live migrate a VM from one cluster to another' and "
        Get-HVInAt ($lists + "'Storage live migration on a VM'.") | Should -BeGreaterThan 0
        $risk = "Microsoft: 'Performing these operations can lead to Azure Local VMs becoming unmanageable from the Azure portal.'"
        Get-HVInAt $risk | Should -BeGreaterThan 0
        Get-HVInAt 'Type yes only when you know that D was not.' | Should -BeGreaterThan 0
        Get-HVConsoleMatch '(?i)recover|restore|undo' | Should -HaveCount 0
        Assert-HVInArrived -Name 'D' -State 'Off'
    }

    It 'asks the running VM after the live question: marking, live question, confirmation, I.2, I.4' {
        Invoke-HVIn -Marks @('2') -Answers @('y', 'yes', 'y', 'y') | Should -Be 0
        Test-HVInOrder @('Mark the VMs to move', 'Move running VMs although', 'X was NOT made in Azure: move it?', "Take X out of the cluster's care?",
            'Move X now?') | Should -BeTrue
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
        Assert-HVInArrived -Name 'X'
    }

    It 'anything but the typed word yes is: not moved, not confirmed ("<Answer>")' -ForEach @(
        @{ Answer = 'y' }, @{ Answer = 'maybe' }, @{ Answer = 'no' }, @{ Answer = '' }, @{ Answer = 'yes please' }
    ) {
        Invoke-HVIn -Marks @('1') -Answers @($Answer) | Should -Be 2
        Assert-HVInNoChange
        (Get-HVInEnd 'D').Result | Should -Be 'not moved: not confirmed'
        Assert-HVInStays -Name 'D' -State 'Off'
        Get-HVInAt 'Take D out of the cluster' | Should -Be -1
    }

    It 'the list goes on after a VM that was not confirmed: the next one is asked and moves, the run ends with 2' {
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'maybe', 'yes', 'y', 'y') | Should -Be 2
        (Get-HVInEnd 'D').Result | Should -Be 'not moved: not confirmed'
        (Get-HVInEnd 'X').Result | Should -Be 'moved'
        Assert-HVInStays -Name 'D' -State 'Off'
        Assert-HVInArrived -Name 'X'
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
    }

    It 'a running VM after a no to the live question is not asked the confirmation: it is declined before' {
        Invoke-HVIn -Marks @('2') -Answers @('n') | Should -Be 2
        Get-HVInAt 'X was NOT made in Azure' | Should -Be -1
        (Get-HVInEnd 'X').Result | Should -Be 'not moved: live moves declined'
    }

    It 'a service list that cannot be read counts as the sign: it is said, and the VM is asked' {
        $global:HVWorld.Nodes['azl-n2.corp.example'].Wssd = $false
        $global:HVWorld.Nodes['azl-n2.corp.example'].CimFails = @{ Win32_Service = 'RPC server unavailable' }
        Invoke-HVIn -Marks @('1') -Answers @('yes', 'y', 'y') | Should -Be 0
        $text = "It could not be read whether Azure Local's cloud layer (MOC) runs on this cluster (AZL-N2: RPC server unavailable): it is taken as running."
        (Get-HVInLines 'WARN' $text).Count | Should -Be 1
        (Get-HVInLines 'INFO' 'Each VM you mark is confirmed on its own').Count | Should -Be 1
        Test-HVInAsked 'D was NOT made in Azure: move it?' | Should -BeTrue
        Assert-HVInArrived -Name 'D' -State 'Off'
    }

    It 'a VM of Azure Local itself stays blocked: it is in the list of the VMs that cannot move, never to be marked' {
        Invoke-HVIn -Marks @('1') -Answers @('yes', 'y', 'y') | Should -Be 0
        $cannot = @(Get-HVInTable -Column 'Why' | Where-Object { $_.VM -like '*arcbridge*' })
        $cannot.Count | Should -Be 1
        $cannot[0].Why | Should -BeLike 'it is treated as a VM of Azure Local itself*'
    }
}

Describe 'Phase 5 flow I: no sign of the cloud layer, no confirmation' {
    It 'asks no typed question when the service is on no node and every service list was read' {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.84' }
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 0
        Test-HVInAsked 'Type yes' | Should -BeFalse
        Test-HVInAsked 'was NOT made in Azure' | Should -BeFalse
        (Get-HVInLines 'INFO' 'Each VM you mark is confirmed on its own').Count | Should -Be 0
        (Get-HVInLines 'WARN' "Azure Local's cloud layer").Count | Should -Be 0
    }
}

Describe 'Phase 5 flow I: what is shown and read back after the move' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
    }

    It 'a start action Nothing of a VM with a cluster role is a WARN line and a question; Enter changes nothing and gives the command' {
        $null = Add-HVInVm -Name 'X' -Vm @{ StartAction = 'Nothing'; Ip = '10.20.30.65' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        $id = (Get-HVInVm 'X').VMId
        $warn = 'X does not start by itself when this server restarts. The cluster started it before. You are asked after this step.'
        (Get-HVInLines 'WARN' $warn).Count | Should -Be 1
        Get-HVInAt 'Shall X start by itself when this server restarts?' | Should -BeGreaterThan 0
        $keeps = "X keeps the automatic start action Nothing (it does not start by itself when this server restarts). To change it later: "
        (Get-HVInLines 'INFO' ($keeps + "Get-VM -Id '$id' | Set-VM -AutomaticStartAction StartIfRunning")).Count | Should -Be 1
        Get-HVCallCount 'Set-VM' | Should -Be 0
        (Get-HVInVm 'X').AutomaticStartAction | Should -Be 'Nothing'
        @(Get-HVInEntries 'X')[0].startAction | Should -Be 'Nothing'
    }

    It 'a dynamic MAC address is a WARN line with the command to keep it, nothing is changed by it' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Cards = @(New-HVMoveCard -Dynamic $true -Ips @('10.20.30.66')) }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        $mac = (Get-HVInVm 'X').TestNics[0].MacAddress
        $warn = "card 'Network Adapter' keeps the MAC $mac while X runs, but gets a new one from this server's range"
        (Get-HVInLines 'WARN' $warn).Count | Should -Be 1
        Get-HVInAt "Set-VMNetworkAdapter -StaticMacAddress '$mac'" | Should -BeGreaterThan 0
        (Get-HVInLines 'INFO' 'its MAC address is dynamic').Count | Should -Be 1
        @(Get-HVInEntries 'X')[0].cards[0].dynamic | Should -BeTrue
        Get-HVCallCount 'Set-VMNetworkAdapter' | Should -Be 0
    }

    It 'the folder that the VM left is named with its files, and the wizard deletes nothing' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.67' }
        $global:HVWorld.MoveLeftBehind = @{ X = @('a.vhdx', 'b.avhdx') }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        $left = 'left in C:\ClusterStorage\Volume1\X on AZL-N1: a.vhdx, b.avhdx (the wizard deletes nothing)'
        (Get-HVInLines 'INFO' $left).Count | Should -Be 1
        $left = Get-HVMoveFolders -Where 'azl-n1.corp.example'
        @($left['c:\clusterstorage\volume1\x']) | Should -Be @('a.vhdx', 'b.avhdx')
    }

    It 'a parent disk outside the VM folder is copied and stays on the node, and the plan says so' {
        $disks = @(@{ Path = 'C:\ClusterStorage\Volume1\X\d.vhdx'; Parent = 'C:\ClusterStorage\Volume1\Golden\base.vhdx' })
        $null = Add-HVInVm -Name 'X' -Vm @{ Disks = $disks; Ip = '10.20.30.68' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        $parent = 'the parent C:\ClusterStorage\Volume1\Golden\base.vhdx is copied and stays on AZL-N1'
        (Get-HVInLines 'INFO' $parent).Count | Should -Be 1
        $golden = Get-HVMoveFolders -Where 'azl-n1.corp.example'
        @($golden['c:\clusterstorage\volume1\golden']) | Should -Contain 'base.vhdx'
        Assert-HVInArrived -Name 'X'
    }

    It 'a VLAN that has not carried a VM to this server yet is a WARN line at I.1' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Vlan = 30; Ip = '10.20.30.69' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        (Get-HVInLines 'WARN' 'VLAN 30, on a card of X, has not carried a VM to this server yet').Count | Should -Be 1
    }

    It 'a VLAN that carried a VM here before (the record says it answered a ping) is no WARN line' {
        $old = New-HVMoveVm -Name 'OLD' -Vlan 30
        $entry = New-HVMoveEntry -Vm $old -Way 'to this server' -Result 'moved' -Net 'answered'
        $entry.cards[0].vlan = 'VLAN 30'
        $null = Set-HVMoveProof -Care 'proven' -Clustered @{ ids = @(); error = '' } -Moves @($entry)
        $null = Add-HVInVm -Name 'X' -Vm @{ Vlan = 30; Ip = '10.20.30.70' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        (Get-HVInLines 'WARN' 'has not carried a VM to this server yet').Count | Should -Be 0
    }

    It 'a node with which no test VM was moved is a WARN line, the node of the proof is none' {
        $null = Add-HVInVm -Name 'X' -Node 'azl-n1' -Vm @{ Ip = '10.20.30.71' }
        $null = Add-HVInVm -Name 'Y' -Node 'azl-n2' -Vm @{ Ip = '10.20.30.72' }
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y', 'y', 'y', 'y', 'y') | Should -Be 0
        (Get-HVInLines 'WARN' 'No test VM was moved between AZL-N2 and this server yet: the path with it is not proven').Count | Should -Be 1
        (Get-HVInLines 'WARN' 'No test VM was moved between AZL-N1 and this server').Count | Should -Be 0
    }
}
