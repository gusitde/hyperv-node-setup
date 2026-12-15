BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

# Phase 5, flow I: the gates before the list, the two lists, the marking, and several VMs in one run with mixed results.
# The end table has one row for every marked VM; the exit code of the flow is 3 when a step failed for any VM, else 1 when a VM was not moved
# because something stopped it or is left without the cluster's care, else 2 when the operator said no, else 0.

Describe 'Phase 5 flow I: no proof and no account, no list' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X'
    }

    It 'without the proof of the path: the WARN line and one question; a no is exit 2, no list, nothing changed' {
        [System.IO.File]::Delete((Get-HVMoveRecordPath))
        Invoke-HVIn -Answers @('n') | Should -Be 2
        $warn = 'The path is not proven for AZL-OLD: no test VM was moved from it to this server. '
        (Get-HVInLines 'WARN' ($warn + 'The move of a test VM is a rehearsal, not a condition: VMs can be moved without it.')).Count | Should -Be 1
        (Test-HVInAsked 'Move VMs although the path is not proven?') | Should -BeTrue
        (Get-HVInLines 'INFO' 'You said no: nothing is moved over a path that is not proven.').Count | Should -Be 1
        @($global:HVLines | Where-Object { $_.StartsWith('FAIL ') }).Count | Should -Be 0
        Get-HVInAt 'VMS THAT CAN MOVE' | Should -Be -1
        @($global:HVInTables | Where-Object { @($_).Count -gt 0 -and $null -ne @($_)[0].PSObject.Properties['Cluster role'] }).Count | Should -Be 0
        $global:HVKeys.Count | Should -BeGreaterThan 0
        Assert-HVInNoChange
        Assert-HVInStays -Name 'X'
    }

    It 'a proof for another cluster is no proof for this one' {
        $null = Set-HVMoveProof -Cluster 'OTHER' -Care 'proven' -Clustered @{ ids = @(); error = '' }
        Invoke-HVIn -Answers @('n') | Should -Be 2
        $warn = 'The path is not proven for AZL-OLD: no test VM was moved from it to this server. '
        (Get-HVInLines 'WARN' ($warn + 'The move of a test VM is a rehearsal, not a condition: VMs can be moved without it.')).Count | Should -Be 1
        (Get-HVInLines 'INFO' 'You said no: nothing is moved over a path that is not proven.').Count | Should -Be 1
        Get-HVInAt 'VMS THAT CAN MOVE' | Should -Be -1
        Assert-HVInNoChange
    }

    It 'an account in Protected Users is a FAIL line and exit 1, before the list, and the page said so' {
        Set-HVMoveAccount -W $global:HVWorld -ProtectedUsers
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        $fail = 'Your account CORP\hvadmin is a member of the group Protected Users. '
        $fail += 'A move that this server starts for a VM on a node needs the node to act for your account'
        (Get-HVInLines 'FAIL' $fail).Count | Should -Be 1
        (Get-HVInLines 'FAIL' 'Sign in with another administrator account, or take this one out of Protected Users or clear').Count | Should -Be 1
        (Get-HVInLines 'FAIL' 'Nothing was moved.').Count | Should -Be 1
        $info = 'Your account CORP\hvadmin is a member of the group Protected Users: Active Directory never lets a server act for it.'
        (Get-HVInLines 'INFO' $info).Count | Should -Be 1
        Get-HVInAt 'VMS THAT CAN MOVE' | Should -Be -1
        Assert-HVInNoChange
    }

    It 'an account that is sensitive and cannot be delegated is the same FAIL line with its own reason' {
        Set-HVMoveAccount -W $global:HVWorld -Sensitive
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        $text = "Your account CORP\hvadmin is marked 'sensitive and cannot be delegated'. A move that this server starts"
        (Get-HVInLines 'FAIL' $text).Count | Should -Be 1
        Assert-HVInNoChange
    }

    It 'an account that could not be read is a WARN line, and the flow runs' {
        Set-HVMoveAccount -W $global:HVWorld -FlagFails 'directory down'
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        $warn = 'It could not be read whether your account can be delegated (directory down). If a move fails with 0x8009030E, that is the likely cause.'
        (Get-HVInLines 'WARN' $warn).Count | Should -Be 1
        Assert-HVInArrived -Name 'X'
    }
}

Describe 'Phase 5 flow I: the two lists' {
    BeforeAll {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X' -Vm @{ Extra = @{ UsedGB = 96; DiskGB = 200 } }
        $null = Add-HVInVm -Name 'D' -Node 'azl-n2' -Vm @{ State = 'Off' }
        $bad = @{ Extra = @{ Tpm = $true }; Iso = 'C:\iso\a.iso' }
        $null = Add-HVInVm -Name 'B' -Node 'azl-n1' -Vm $bad
        $script:Code = Invoke-HVIn -Marks @('Esc')
    }

    It 'shows the VMs that can move with their node, state, disks and role, in the order of the nodes and names' {
        $can = @(Get-HVInTable -Column 'Cluster role')
        @($can | ForEach-Object { $_.VM }) | Should -Be @('B', 'X', 'D') -Because 'B has warnings only (a TPM, an ISO): a warning keeps no VM out'
        $x = $can[1]
        $x.On | Should -Be 'AZL-N1'
        $x.State | Should -Be 'Running'
        $x.Disks | Should -Be '96 GB'
        $x.'Cluster role' | Should -Be 'yes'
        $x.Switch | Should -Be 'ExtSwitch'
        $can[2].State | Should -Be 'Off'
        $can[2].On | Should -Be 'AZL-N2'
    }

    It 'shows the VMs that cannot move with every reason in one row, the VM of Azure Local itself among them' {
        $cannot = @(Get-HVInTable -Column 'Why')
        @($cannot | ForEach-Object { $_.VM }) | Should -Contain 'B'
        @($cannot | ForEach-Object { $_.VM }) | Should -Contain 'azl-old-arcbridge-control-plane-0-7f3c'
        @($cannot).Count | Should -Be 2
        $b = $cannot | Where-Object { $_.VM -eq 'B' }
        $b.On | Should -Be 'AZL-N1'
        $b.Why | Should -BeLike '*it has a virtual TPM: its key protector must be at the destination first*'
        $b.Why | Should -BeLike '*; an ISO is attached: Hyper-V stops the move with error 0xC03A0014: eject it first*'
    }

    It 'does not list the test VM of this server: it is no VM of the cluster' {
        @(Get-HVInTable -Column 'Cluster role' | Where-Object { $_.VM -eq 'VM01' }).Count | Should -Be 0
        @(Get-HVInTable -Column 'Why' | Where-Object { $_.VM -eq 'VM01' }).Count | Should -Be 0
        @($global:HVLines | Where-Object { $_ -like '*is not listed*' }).Count | Should -Be 0
    }

    It 'says that the list is read now, shows it before the marking, and the cannot list after the can list' {
        (Get-HVInLines 'INFO' 'The list is read now from the cluster: it is the list of the report as it is at this moment.').Count | Should -Be 1
        Test-HVInOrder @('VMS THAT CAN MOVE', 'CANNOT MOVE AS THEY ARE', 'The list is read now from the cluster', 'Mark the VMs to move') | Should -BeTrue
    }

    It 'changes nothing and asks nothing when the marking is cancelled' {
        $script:Code | Should -Be 2
        Assert-HVInNoChange
        $global:HVPrompts.Count | Should -Be 1
    }
}

Describe 'Phase 5 flow I: a node that is not up is not read' {
    It 'a node that the cluster shows as Down is an INFO line, its VMs are not listed' {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X'
        $null = Add-HVInVm -Name 'D' -Node 'azl-n2' -Vm @{ State = 'Off' }
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Down'
        Invoke-HVIn -Marks @('Esc') | Should -Be 2
        (Get-HVInLines 'INFO' 'AZL-N2 is not used by phase 5: the cluster shows it as Down').Count | Should -Be 1
        @(Get-HVInTable -Column 'Cluster role' | ForEach-Object { $_.VM }) | Should -Be @('X')
    }
}

Describe 'Phase 5 flow I: the marking' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.121' }
        $null = Add-HVInVm -Name 'Y' -Vm @{ Ip = '10.20.30.122' }
    }

    It 'moves the marked VMs one at a time in the order of the list, whatever the order of the marks' {
        Invoke-HVIn -Marks @('2', '1') -Answers @('y', 'y', 'y', 'y', 'y') | Should -Be 0
        $moves = @(Get-HVInCalls 'Move-VM')
        @($moves | ForEach-Object { $_.Args.VM }) | Should -Be @('X', 'Y')
        @(Get-HVInTable -Column 'Now on' | ForEach-Object { $_.VM }) | Should -Be @('X', 'Y')
        Assert-HVInArrived -Name 'X'
        Assert-HVInArrived -Name 'Y'
    }

    It 'moves only what is marked: a VM that is not marked is not asked and not touched' {
        Invoke-HVIn -Marks @('2') -Answers @('y', 'y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'Y'
        Assert-HVInStays -Name 'X'
        @(Get-HVInTable -Column 'Now on').Count | Should -Be 1
    }

    It 'a mark that is taken back again is not moved' {
        Invoke-HVIn -Marks @('1', '1', '2') -Answers @('y', 'y', 'y') | Should -Be 0
        Assert-HVInStays -Name 'X'
        Assert-HVInArrived -Name 'Y'
    }

    It 'takes nothing when Enter is pressed with no mark: WARN line, the list stays, the next marks are taken' {
        Invoke-HVIn -Marks @('Enter', '1') -Answers @('y', 'y', 'y') | Should -Be 0
        (Get-HVInLines 'WARN' 'Mark at least one line.').Count | Should -Be 1
        Assert-HVInArrived -Name 'X'
        Assert-HVInStays -Name 'Y'
    }

    It 'a cancelled marking ends with 2: no VM was marked, nothing is moved, nothing is asked after it' {
        Invoke-HVIn -Marks @('1', 'Esc') -Answers @('y', 'y', 'y') | Should -Be 2
        (Get-HVInLines 'INFO' 'No VM was marked. Nothing was moved.').Count | Should -Be 1
        Assert-HVInNoChange
        Test-HVInAsked 'Move running VMs although' | Should -BeFalse
    }

    It 'a session that can read no keys and shows no window cannot mark: FAIL line, exit 1, nothing is moved' {
        $global:HVCanReadKey = $false
        Invoke-HVIn -Marks @() -Answers @('y', 'y', 'y') | Should -Be 1
        (Get-HVInLines 'FAIL' 'The VMs are marked in a list, never typed, and this session can show neither a window nor a list that reads keys.').Count |
            Should -Be 1
        Assert-HVInNoChange
    }

    It 'with nothing that can move there is nothing to mark: FAIL line, exit 1' {
        Clear-HVInVms
        $null = Add-HVInVm -Name 'P' -Vm @{ Extra = @{ Pass = 1 } }
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 1
        (Get-HVInLines 'FAIL' 'There is no VM to mark. Nothing was moved.').Count | Should -Be 1
        (Get-HVInLines 'INFO' 'None.').Count | Should -Be 1
        Assert-HVInNoChange
    }
}

Describe 'Phase 5 flow I: more than 30 VMs are marked in pages, and the marks stay from page to page' {
    It 'marks line 1 on page 1 and line 31 on page 2: both are taken, in the order of the list' {
        $null = Initialize-HVIn
        Clear-HVInVms
        foreach ($i in 1..35) { $null = Add-HVInVm -Name ('V{0:D2}' -f $i) }
        Invoke-HVIn -Marks @('1', '>', '1') -Answers @('n') | Should -Be 2
        Get-HVInAt 'Page 1 of 2: lines 1 to 30 of 36.' | Should -BeGreaterThan 0 -Because 'the list holds every VM: 35 and the one of Azure Local itself'
        Get-HVInAt 'Page 2 of 2: lines 31 to 36 of 36.' | Should -BeGreaterThan 0
        Get-HVInAt 'Marked on all pages: 2.' | Should -BeGreaterThan 0
        @(Get-HVInTable -Column 'Now on' | ForEach-Object { $_.VM }) | Should -Be @('V01', 'V31')
        Assert-HVInNoChange
    }
}

Describe 'Phase 5 flow I: several VMs in one run, the end table and the exit code' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
    }

    It 'a no to one VM ends only that VM: the next one moves, the table has both, exit 2' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.123' }
        $null = Add-HVInVm -Name 'Y' -Vm @{ Ip = '10.20.30.124' }
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'n', 'y', 'y') | Should -Be 2
        (Get-HVInEnd 'X').Result | Should -Be 'stopped by you'
        (Get-HVInEnd 'Y').Result | Should -Be 'moved'
        Assert-HVInStays -Name 'X'
        Assert-HVInArrived -Name 'Y'
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
    }

    It 'a no at I.4 and a yes to R.1 for the first VM: the list goes on, the second moves, exit 2' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.125' }
        $null = Add-HVInVm -Name 'Y' -Vm @{ Ip = '10.20.30.126' }
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y', 'n', 'y', 'y', 'y') | Should -Be 2
        (Get-HVInEnd 'X').Result | Should -Be 'stopped by you; its role was made again'
        (Get-HVInEnd 'Y').Result | Should -Be 'moved'
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 2; 'Add-ClusterVirtualMachineRole' = 1; 'Move-VM' = 1 }
        Assert-HVInStays -Name 'X' -Entries 1
    }

    It 'a VM that something stops at its check does not end the list: the next one moves, exit 1' {
        $null = Add-HVInVm -Name 'A' -Role @{ State = 'Offline' }
        $null = Add-HVInVm -Name 'B' -Vm @{ Ip = '10.20.30.127' }
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y', 'y') | Should -Be 1
        (Get-HVInEnd 'A').Result | Should -BeLike "not moved: its cluster role 'A' is Offline*"
        (Get-HVInEnd 'B').Result | Should -Be 'moved'
        Assert-HVInStays -Name 'A'
        Assert-HVInArrived -Name 'B'
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
    }

    It 'three VMs: the first moves, the second fails at I.4 and is left, the third is not started: exit 3 and the table says each' {
        $null = Add-HVInVm -Name 'A' -Vm @{ Ip = '10.20.30.128' }
        $null = Add-HVInVm -Name 'B' -Vm @{ Ip = '10.20.30.129' }
        $null = Add-HVInVm -Name 'C' -Vm @{ Ip = '10.20.30.130' }
        $global:HVWorld.MoveFails = @{ B = 'network dropped' }
        Invoke-HVIn -Marks @('1', '2', '3') -Answers @('y', 'y', 'y', 'y', 'y', 'n') | Should -Be 3
        @(Get-HVInTable -Column 'Now on' | ForEach-Object { $_.VM }) | Should -Be @('A', 'B', 'C')
        (Get-HVInEnd 'A').Result | Should -Be 'moved'
        (Get-HVInEnd 'A').'Now on' | Should -Be 'this server'
        (Get-HVInEnd 'B').Result | Should -Be "failed at I.4: network dropped; left on AZL-N1 without the cluster's care"
        (Get-HVInEnd 'C').Result | Should -Be 'not started: B failed first'
        (Get-HVInEnd 'C').'Now on' | Should -Be 'AZL-N1'
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 2; 'Move-VM' = 2 }
        Assert-HVInArrived -Name 'A'
        Assert-HVInStays -Name 'C'
    }

    It 'a step that failed wins over a VM that was stopped by a reason: exit 3, not 1' {
        $null = Add-HVInVm -Name 'A' -Role @{ State = 'Offline' }
        $null = Add-HVInVm -Name 'B' -Vm @{ Ip = '10.20.30.131' }
        $global:HVWorld.MoveFails = @{ B = 'network dropped' }
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y', 'y', 'y') | Should -Be 3
        (Get-HVInEnd 'A').Result | Should -BeLike 'not moved: its cluster role*'
        (Get-HVInEnd 'B').Result | Should -Be 'failed at I.4: network dropped; its role was made again'
    }

    It 'a VM that was stopped by a reason wins over a no of the operator: exit 1, not 2' {
        $null = Add-HVInVm -Name 'A' -Role @{ State = 'Offline' }
        $null = Add-HVInVm -Name 'B' -Vm @{ Ip = '10.20.30.132' }
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'n') | Should -Be 1
        (Get-HVInEnd 'A').Result | Should -BeLike 'not moved: its cluster role*'
        (Get-HVInEnd 'B').Result | Should -Be 'stopped by you'
    }

    It 'a VM left on a node without the cluster''s care because R.1 could not run ends the list with exit 1' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.133' }
        $null = Add-HVInVm -Name 'Y' -Vm @{ Ip = '10.20.30.134' }
        $global:HVWorld.RoleAddStops = $true
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y', 'n', 'y') | Should -Be 3
        (Get-HVInLines 'FAIL' 'is Off now: Start-ClusterGroup -Cluster ''azl-old.corp.example'' -Name ''X'' starts it (the wizard does not run it)').Count |
            Should -Be 1
        (Get-HVInEnd 'Y').Result | Should -Be 'not started: X failed first'
    }
}
