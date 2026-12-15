# Phase 5, flow O (from this server to the cluster): the proof, the list, and the happy paths. A run is driven through the first
# choice of phase 5 ("Move VMs from this server to the cluster"). Every test says what was shown and asked, which changing commands ran
# and with which values, where every VM is afterwards, and what the record holds when it is read back from its file.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'flow O asks before it moves without the proof of the path' {
    It 'no proof: the WARN line and one question; a no is exit 2, nothing listed, nothing changed, no record written' {
        Initialize-HVOut -NoProof
        $code = Invoke-HVOutRun -Answers @('n')
        $code | Should -Be 2
        @(Get-HVLineMatch '^WARN The path is not proven for AZL-OLD: no test VM was moved from it to this server\. The move of').Count | Should -Be 1
        @(Get-HVLineMatch '^INFO You said no: nothing is moved over a path that is not proven\.$').Count | Should -Be 1
        @(Get-HVLineMatch '^FAIL ').Count | Should -Be 0
        @(Get-HVConsoleMatch 'VMS THAT CAN MOVE').Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 2 -Because 'the choice of the flow and the one question were asked'
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host'; 'APP-OFF01' = 'host' }
        Read-HVOutRecord | Should -BeNullOrEmpty
    }
    It 'a proof for another cluster is no proof: the question; a no is exit 2, the record stays as it was' {
        Initialize-HVOut
        $null = Set-HVMoveProof -Cluster 'OTHER-CLUSTER'
        $before = Get-HVOutRecordText
        $code = Invoke-HVOutRun -Answers @('n')
        $code | Should -Be 2
        @(Get-HVLineMatch '^WARN The path is not proven for AZL-OLD: ').Count | Should -Be 1
        @(Get-HVLineMatch '^INFO The path is not proven yet for AZL-OLD .*the record proves it for OTHER-CLUSTER').Count | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host'; 'APP-OFF01' = 'host' }
        Get-HVOutRecordText | Should -Be $before
    }
    It 'the name of the cluster is compared without regard to case: a proof for azl-old lets flow O run' {
        Initialize-HVOut
        $null = Set-HVMoveProof -Cluster 'azl-old'
        $code = Invoke-HVOutRun -Keys @('Esc')
        $code | Should -Be 2
        @(Get-HVLineMatch '^FAIL').Count | Should -Be 0
        @(Get-HVConsoleMatch 'VMS THAT CAN MOVE').Count | Should -Be 1
        Assert-HVOutChanges @{}
    }
}

Describe 'flow O: the list' {
    BeforeAll {
        Initialize-HVOut
        $null = Add-HVOutVm -Name 'APP-ISO01' -State 'Off' -More @{ Iso = 'V:\ISO\setup.iso' }
        $group = New-HVMoveGroupEntry -Name 'ROLE-NEW01'
        $null = Set-HVOutOrigins -Entries @((New-HVOutOrigin -Name 'APP-NEW01' -From 'AZL-N2' -Group $group))
        $script:Code = Invoke-HVOutRun -Keys @('Esc')
        $script:Can = @($global:HVOutTables[0])
        $script:Cannot = @($global:HVOutTables[1])
    }
    It 'lists the VMs of this server that can move, not the test VM, and says so' {
        @($script:Can | ForEach-Object { $_.VM }) | Should -Be @('APP-ISO01', 'APP-NEW01', 'APP-OFF01') -Because 'an ISO is a warning: it keeps no VM out'
        @(Get-HVLineMatch '^INFO The test VM VM01 of this server is not listed: it is no VM of the cluster\.$').Count | Should -Be 1
        ($script:Can | Where-Object { $_.VM -eq 'APP-NEW01' }).State | Should -Be 'Running'
        ($script:Can | Where-Object { $_.VM -eq 'APP-OFF01' }).State | Should -Be 'Off'
    }
    It 'says for each VM where it came from by the record' {
        ($script:Can | Where-Object { $_.VM -eq 'APP-NEW01' }).Note | Should -Be 'came from AZL-N2, C:\ClusterStorage\Volume1\APP-NEW01'
        ($script:Can | Where-Object { $_.VM -eq 'APP-OFF01' }).Note | Should -BeNullOrEmpty
    }
    It 'shows a VM that cannot move as it is in its own table with its reason, and does not offer it for marking' {
        @($script:Cannot | ForEach-Object { $_.VM }) | Should -Be @('APP-ISO01')
        $script:Cannot[0].Why | Should -Match 'an ISO is attached: Hyper-V stops the move with error 0xC03A0014: eject it first'
        @(Get-HVConsoleMatch '^\s+\[.\] \d+\s+APP-ISO01').Count | Should -Be 0
        @(Get-HVConsoleMatch '^\s+\[.\] \d+\s+APP-NEW01').Count | Should -BeGreaterThan 0
    }
    It 'a cancelled marking ends the flow with 2: nothing asked after it, nothing changed, nothing moved' {
        $script:Code | Should -Be 2
        @(Get-HVLineMatch '^INFO No VM was marked\. Nothing was moved\.$').Count | Should -Be 1
        @(Get-HVConsoleMatch 'Which node of the cluster').Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host'; 'APP-OFF01' = 'host'; 'APP-ISO01' = 'host' }
    }
}

Describe 'flow O: a server with no VM of its own to move' {
    It 'with only the test VM there is nothing to mark: FAIL, exit 1, nothing changed' {
        Initialize-HVOut -NoVms
        $code = Invoke-HVOutRun
        $code | Should -Be 1
        @(Get-HVLineMatch '^FAIL There is no VM to mark\. Nothing was moved\.$').Count | Should -Be 1
        @(Get-HVLineMatch '^INFO None\.$').Count | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'VM01' = 'host' }
    }
}

Describe 'flow O: a running VM that came from the cluster goes back under the role it had' {
    BeforeAll {
        Initialize-HVOut
        $group = New-HVMoveGroupEntry -Name 'ROLE-NEW01' -Priority 3000 -Preferred @('AZL-N2') -AntiAffinity @('class1') `
            -Threshold '2' -Period '4' -Failback 'Allow'
        $null = Set-HVOutOrigins -Entries @((New-HVOutOrigin -Name 'APP-NEW01' -Group $group))
        $script:Id = "$((Get-HVOutVm -Name 'APP-NEW01').VMId)"
        $script:Code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
    }
    It 'asks in the order of the design: node, volume, the live question, the move, the care; and nothing else' {
        Test-HVOutOrder @('Which node of the cluster\?', 'Which volume of the cluster\?', 'Move running VMs although Microsoft does not support it\?',
            'Move APP-NEW01 to AZL-N1 now\?', "Put APP-NEW01 under the cluster's care\?") | Should -BeTrue
        Get-HVCallCount 'Read-Answer' | Should -Be 6 -Because 'the choice of the flow, node, volume, live, O.2 and O.3'
        $global:HVAnswers.Count | Should -Be 0
        $script:Code | Should -Be 0
    }
    It 'moves once with the values of the plan, then makes the role with its old name, and runs no other changing command' {
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        $move = (Get-HVMoveCalls -Name 'Move-VM')[0].Args
        $move.Id | Should -Be $script:Id
        $move.DestinationHost | Should -Be 'azl-n1.corp.example'
        $move.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume1\APP-NEW01'
        $move.IncludeStorage | Should -BeTrue
        $move.FromReport | Should -BeTrue
        $add = (Get-HVMoveCalls -Name 'Add-ClusterVirtualMachineRole')[0].Args
        $add.VMId | Should -Be $script:Id
        $add.Name | Should -Be 'ROLE-NEW01'
        $add.Cluster | Should -Be 'azl-old.corp.example'
        Test-HVCallOrder @('Move-VM', 'Add-ClusterVirtualMachineRole') | Should -BeTrue
    }
    It 'shows what it does before it asks: the move, with the command, the old role name, and the marks' {
        @(Get-HVConsoleMatch '^  STEP 2/4  O\.2  Move  \[MOVES A VM\]  \[PLACES A VM ON THE NODE AZL-N1\]$').Count | Should -Be 1
        $what = '^\s+What: moves APP-NEW01 with its disks \(20 GB\) from this server to the node AZL-N1, '
        Get-HVOutSeen ($what + 'into C:\\ClusterStorage\\Volume1\\APP-NEW01\.$') | Should -Be 1
        @(Get-HVConsoleMatch '^\s+It keeps running\.$').Count | Should -Be 1
        @(Get-HVConsoleMatch "^\s+Hyper-V removes the VM's own files on this server when the move is done\.$").Count | Should -Be 1
        $cmd = "Command: .*Compare-VM -VM .* -DestinationHost 'azl-n1\.corp\.example' -IncludeStorage "
        Get-HVOutSeen ($cmd + "-DestinationStoragePath 'C:\\ClusterStorage\\Volume1\\APP-NEW01'; Move-VM -CompatibilityReport") | Should -Be 1
        @(Get-HVConsoleMatch "named 'ROLE-NEW01' as before").Count | Should -Be 1
        $add = "Command: Add-ClusterVirtualMachineRole -Cluster 'azl-old\.corp\.example' -VMId '$($script:Id)' -Name 'ROLE-NEW01'$"
        Get-HVOutSeen $add | Should -Be 1
    }
    It 'says after the role what the wizard does not set again' {
        $set = '^INFO The wizard does not set again: priority High \(3000\), preferred owners AZL-N2, anti-affinity classes class1, '
        Get-HVOutSaid ($set + 'failover threshold and period 2 in 4 hours, failback Allow\. ' +
            'The cluster''s administrator sets them in Failover Cluster Manager\.$') | Should -Be 1
        Get-HVOutSaid '^OK +checked: the cluster cares for APP-NEW01 now: its role ''ROLE-NEW01'' is Online, the VM is Running$' | Should -Be 1
        Get-HVOutSaid 'Its start action is' | Should -Be 0 -Because 'it is what it was when it left the cluster'
    }
    It 'leaves the VM on the node, running, under its role; the other VM stays here' {
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example'; 'APP-OFF01' = 'host'; 'VM01' = 'host' }
        (Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1' -Name 'APP-NEW01').State | Should -Be 'Running'
        $global:HVWorld.ClusterRoles["$($script:Id)".ToLower()].Name | Should -Be 'ROLE-NEW01'
        $global:HVWorld.ClusterRoles["$($script:Id)".ToLower()].Owner | Should -Be 'AZL-N1'
    }
    It 'writes the entry first and ends it as role made: way, from, to, folders, state, start action, live time, role facts, cards' {
        $entries = @(Get-HVOutEntries -Name 'APP-NEW01')
        $entries.Count | Should -Be 2 -Because 'the entry of the way here, and the new one'
        $entries[0].way | Should -Be 'to this server'
        $e = $entries[1]
        $e.way | Should -Be 'to the cluster'
        $e.result | Should -Be 'role made'
        $e.from | Should -Be 'HV-NODE-01'
        $e.to | Should -Be 'AZL-N1'
        $e.folder | Should -Be 'C:\ClusterStorage\Volume1\APP-NEW01'
        $e.fromFolder | Should -Be 'V:\Hyper-V\APP-NEW01'
        $e.state | Should -Be 'Running'
        $e.startAction | Should -Be 'StartIfRunning'
        $e.live | Should -Match '^\d{4}-\d\d-\d\d \d\d:\d\d'
        $e.id | Should -Be $script:Id
        $e.group.name | Should -Be 'ROLE-NEW01'
        $e.group.priority | Should -Be 3000
        @($e.cards)[0].was | Should -Be 'ExtSwitch'
        $e.net | Should -Be 'answered'
        (Read-HVOutRecord).proof.cluster | Should -Be 'AZL-OLD'
    }
    It 'ends with the table: moved, now on AZL-N1; exit 0' {
        $rows = Get-HVOutEndRows
        $rows.Count | Should -Be 1
        $rows[0].VM | Should -Be 'APP-NEW01'
        $rows[0].Result | Should -Be 'moved'
        $rows[0].'Now on' | Should -Be 'AZL-N1'
        $script:Code | Should -Be 0
    }
}

Describe 'flow O: the live question' {
    It 'is asked once for two running VMs, and its time goes into the entry of each' {
        Initialize-HVOut
        $null = Add-HVOutVm -Name 'APP-RUN2' -State 'Running'
        $code = Invoke-HVOutRun -Keys @('1', '3', 'Enter') -Answers @('1', '1', 'y', 'y', 'y', 'y', 'y')
        $code | Should -Be 0
        @(Get-HVConsoleMatch '^  Move running VMs although Microsoft does not support it\?$').Count | Should -Be 1
        Get-HVCallCount 'Read-Answer' | Should -Be 8 -Because 'choice, node, volume, one live question, two times O.2 and O.3'
        Assert-HVOutChanges @{ 'Move-VM' = 2; 'Add-ClusterVirtualMachineRole' = 2 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example'; 'APP-RUN2' = 'azl-n1.corp.example'; 'APP-OFF01' = 'host' }
        $a = @(Get-HVOutEntries -Name 'APP-NEW01')[-1]
        $b = @(Get-HVOutEntries -Name 'APP-RUN2')[-1]
        $a.live | Should -Match '^\d{4}-'
        $b.live | Should -Be $a.live
    }
    It 'is not asked when only a VM that is off is marked: it is moved as it is, and its entry holds no live time' {
        Initialize-HVOut
        $code = Invoke-HVOutRun -Keys @('2', 'Enter') -Answers @('1', '1', 'y', 'y')
        $code | Should -Be 0
        @(Get-HVConsoleMatch 'Move running VMs although').Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 5
        @(Get-HVConsoleMatch '^\s+It is off and is moved as it is\.$').Count | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-OFF01' = 'azl-n1.corp.example'; 'APP-NEW01' = 'host' }
        $e = @(Get-HVOutEntries -Name 'APP-OFF01')[-1]
        $e.live | Should -BeNullOrEmpty
        $e.state | Should -Be 'Off'
        $e.result | Should -Be 'role made'
    }
    It 'a no leaves the running VM where it is and moves the VM that is off; exit 2, the table says why' {
        Initialize-HVOut
        $code = Invoke-HVOutRun -Keys @('1', '2', 'Enter') -Answers @('1', '1', 'n', 'y', 'y')
        $code | Should -Be 2
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host'; 'APP-OFF01' = 'azl-n1.corp.example' }
        @(Get-HVOutEntries -Name 'APP-NEW01').Count | Should -Be 0
        $rows = Get-HVOutEndRows
        ($rows | Where-Object { $_.VM -eq 'APP-NEW01' }).Result | Should -Be 'not moved: live moves declined'
        ($rows | Where-Object { $_.VM -eq 'APP-NEW01' }).'Now on' | Should -Be 'this server'
        ($rows | Where-Object { $_.VM -eq 'APP-OFF01' }).Result | Should -Be 'moved'
    }
    It 'asks with the sentence of the page: no live move in either direction; a shut-down VM is supported onto Azure Local, no way away from it' {
        Initialize-HVOut
        $null = Invoke-HVOutRun -Answers @('1', '1', 'n')
        $i = [array]::IndexOf(@($global:HVConsole), '  Move running VMs although Microsoft does not support it?')
        $i | Should -BeGreaterThan -1
        $why = (@($global:HVConsole)[($i + 1)..($i + 3)]) -join ' '
        $why | Should -Match 'Microsoft does not support live migration between Windows Server and Azure Local, in either direction\.'
        $why | Should -Match ('Onto Azure Local it supports the move of a VM that is shut down; ' +
            'away from Azure Local it names no supported way at all\.')
        $why | Should -Match 'A no leaves every running VM of this run where it is; a VM that is off is moved as it is\.'
    }
}

Describe 'flow O: a VM that was never on the cluster' {
    BeforeAll {
        Initialize-HVOut
        $script:Id = "$((Get-HVOutVm -Name 'APP-NEW01').VMId)"
        $script:Code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
    }
    It 'moves it into a folder named after it on the chosen volume; the cluster names its role; no old facts are claimed' {
        $script:Code | Should -Be 0
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        (Get-HVMoveCalls -Name 'Move-VM')[0].Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume1\APP-NEW01'
        (Get-HVMoveCalls -Name 'Add-ClusterVirtualMachineRole')[0].Args.Name | Should -BeNullOrEmpty
        @(Get-HVConsoleMatch "Command: Add-ClusterVirtualMachineRole -Cluster 'azl-old\.corp\.example' -VMId '$($script:Id)'$").Count | Should -Be 1
        @(Get-HVConsoleMatch 'the cluster makes a role for it \(the cluster names it\)').Count | Should -Be 1
        @(Get-HVLineMatch 'The wizard does not set again').Count | Should -Be 0
        @(Get-HVLineMatch '^INFO Its start action is').Count | Should -Be 0
        Get-HVOutSaid 'plain Hyper-V VM for Azure' | Should -Be 0 -Because 'the cluster runs no cloud layer'
    }
    It 'leaves it on the node and writes its entry as role made, with no role facts' {
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example'; 'APP-OFF01' = 'host' }
        $entries = @(Get-HVOutEntries -Name 'APP-NEW01')
        $entries.Count | Should -Be 1
        $entries[0].way | Should -Be 'to the cluster'
        $entries[0].result | Should -Be 'role made'
        $entries[0].group | Should -BeNullOrEmpty
        $entries[0].fromFolder | Should -Be 'V:\Hyper-V\APP-NEW01'
        (Get-HVOutEndRows)[0].Result | Should -Be 'moved'
    }
}

Describe 'flow O: the start action' {
    It 'names the start action it had when it left the cluster, when it differs now' {
        Initialize-HVOut
        $group = New-HVMoveGroupEntry -Name 'ROLE-NEW01'
        $null = Set-HVOutOrigins -Entries @((New-HVOutOrigin -Name 'APP-NEW01' -Group $group -StartAction 'Nothing'))
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 0
        Get-HVOutSaid '^INFO Its start action is StartIfRunning; it was Nothing when it left the cluster\.$' | Should -Be 1
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
        @(Get-HVOutEntries -Name 'APP-NEW01')[-1].result | Should -Be 'role made'
    }
}

Describe 'flow O: the account and the cloud layer' {
    It 'an account that Active Directory never delegates is an INFO line here: the flow runs and moves' {
        Initialize-HVOut
        Set-HVMoveAccount -W $global:HVWorld -ProtectedUsers
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 0
        @(Get-HVLineMatch '^INFO Your account CORP\\hvadmin is a member of the group Protected Users\..*this flow runs\.$').Count | Should -Be 1
        @(Get-HVLineMatch '^FAIL').Count | Should -Be 0
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
    It 'with the cloud layer on the cluster: the INFO line that Azure does not show the VM, and no question for the VM itself' {
        Initialize-HVOut
        $global:HVWorld.Nodes['azl-n1.corp.example'].Wssd = $true
        $code = Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y')
        $code | Should -Be 0
        @(Get-HVLineMatch '^INFO A VM that arrives on this cluster is a plain Hyper-V VM for Azure: Azure does not show it\.$').Count | Should -Be 1
        @(Get-HVConsoleMatch 'was NOT made in Azure').Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 6
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
}
