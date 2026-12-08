BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

# Phase 5, flow I: what stops a move on the side of the destination (this server) and of the nodes: room, unread facts, twins, names, MAC
# addresses, the folder, the switches for the cards, and the nodes themselves. Every test is one blocker with its sentence and no change:
# none of the six changing commands ran, the VM is where it was with its role, and the record holds no entry for it.

BeforeDiscovery {
    $unread = @(
        @{ n = 'the free space of the data volume'; w = { Mock Get-Volume { throw 'volume gone' } -ParameterFilter { "$DriveLetter" -eq 'V' } }
            text = 'the free space of the data volume V: could not be read on this server: volume gone' }
        @{ n = 'the list of the VMs of this server'
            w = { Mock Get-VM { throw 'vmms stopped' } -ParameterFilter { -not $ComputerName -and $null -eq $Id } }
            text = 'the list of its VMs could not be read on this server: vmms stopped' }
        @{ n = 'the switches of this server'
            w = { Mock Get-VMSwitch { throw 'switch service' } -ParameterFilter { -not $ComputerName } }
            text = 'its virtual switches could not be read on this server: switch service' }
        @{ n = 'the configuration versions of this server'
            w = { Mock Get-VMHostSupportedVersion { throw 'no versions' } -ParameterFilter { -not $ComputerName } }
            text = 'the configuration versions it runs could not be read on this server: no versions' }
        @{ n = 'the free memory of this server, for a running VM'; w = { $global:HVWorld.HostCimFails = @{ Win32_OperatingSystem = 'WMI broken' } }
            text = 'the free memory could not be read on this server: WMI broken' }
    )
}

Describe 'Phase 5 flow I: the room and the facts of this server' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
    }

    It 'stops a VM whose disks need more than the data volume has: the sentence says need and free' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Extra = @{ UsedGB = 9000; DiskGB = 9500 } }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text 'too little free space on this server: its disks need 9,460.0 GB; '
        (Get-HVInTable -Column 'Why')[0].Why | Should -BeLike '*GB are free on the volume*'
    }

    It 'stops a running VM for the memory: it needs the memory it is given plus 2 GB, and says what is free' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Extra = @{ MemGB = 500 } }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text 'too little free memory on this server for a running VM: it needs 505.9 GB, 128.0 GB are free'
    }

    It 'does not look at the memory for a VM that is off: it moves' {
        $null = Add-HVInVm -Name 'D' -Vm @{ State = 'Off'; Extra = @{ MemGB = 500 } }
        Invoke-HVIn -Answers @('y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'D' -State 'Off'
    }

    It 'stops for a fact that could not be read: <n>' -ForEach $unread {
        $null = Add-HVInVm -Name 'X'
        & $w
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text $text
    }

    It 'does not need the free memory for a VM that is off: an unread memory does not stop it' {
        $global:HVWorld.HostCimFails = @{ Win32_OperatingSystem = 'WMI broken' }
        $null = Add-HVInVm -Name 'D' -Vm @{ State = 'Off' }
        Invoke-HVIn -Answers @('y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'D' -State 'Off'
    }
}

Describe 'Phase 5 flow I: twins, names and MAC addresses' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
    }

    It 'stops a VM whose id is on this server already: a twin' {
        $x = Add-HVInVm -Name 'X'
        $twin = New-HVMoveVm -Name 'X2'
        $twin.VMId = $x.VMId
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'host' -Vm $twin
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text 'a VM with the same id is on this server already (a twin: two copies of one VM must never run)'
        (Get-HVInWhere 'X2') | Should -Be 'host'
    }

    It 'stops a VM whose name is on this server already, with another id' {
        $null = Add-HVInVm -Name 'X'
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'host' -Vm (New-HVMoveVm -Name 'X' -Dir 'V:\Hyper-V')
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        $text = 'a VM of the same name (X) is on this server already'
        @(Get-HVInTable -Column 'Why' | Where-Object { $_.VM -eq 'X' -and $_.Why.Contains($text) }).Count | Should -Be 1
        Assert-HVInNoChange
        @(Get-HVMoveList -Where 'azl-n1.corp.example' | Where-Object { $_.Name -eq 'X' }).Count | Should -Be 1
        @($global:HVWorld.ClusterRoles.Values | Where-Object { $_.Name -eq 'X' }).Count | Should -Be 1
    }

    It 'stops a card with a fixed MAC address that a VM of this server has too, and names that VM' {
        $x = Add-HVInVm -Name 'X'
        $other = New-HVMoveVm -Name 'OTHER' -Dir 'V:\Hyper-V' -Cards @(New-HVMoveCard -Mac $x.TestNics[0].MacAddress)
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'host' -Vm $other
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        $mac = $x.TestNics[0].MacAddress
        Assert-HVInRefused -Text "its card 'Network Adapter' has the fixed MAC address $mac, and OTHER on this server has it too"
    }

    It 'does not stop a card with a dynamic MAC address for a MAC that another VM of this server has' {
        $x = Add-HVInVm -Name 'X' -Vm @{ Cards = @(New-HVMoveCard -Dynamic $true -Ips @('10.20.30.101')) }
        $other = New-HVMoveVm -Name 'OTHER' -Dir 'V:\Hyper-V' -Cards @(New-HVMoveCard -Mac $x.TestNics[0].MacAddress)
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'host' -Vm $other
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'X'
    }

    It 'stops a VM whose id is on two nodes: both are named, and nothing is moved' {
        $x = Add-HVInVm -Name 'X'
        $twin = New-HVMoveVm -Name 'X'
        $twin.VMId = $x.VMId
        $null = Add-HVMoveVm -W $global:HVWorld -Where 'azl-n2' -Vm $twin -NoRole
        # A twin that is found after its flow is always a failure of that VM's row, whether or not this run changed anything.
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 3
        $text = 'its id is found on AZL-N1 and AZL-N2: two copies of one VM must never run, so nothing is moved'
        $global:HVInExit | Should -Be 3
        (Get-HVInLines 'WARN' 'X is on AZL-N1 and on AZL-N2. Look for it before anything else is done with it.').Count | Should -Be 1
        (Get-HVInLines 'FAIL' $text).Count | Should -Be 1
        Assert-HVInNoChange
        (Get-HVInWhere 'X') | Should -Be 'azl-n1 azl-n2'
        (Get-HVInEnd 'X').Result | Should -BeLike 'not moved: its id is found on AZL-N1 and AZL-N2*'
    }

    It 'stops a VM when a usable node could not be asked whether its id is there: a twin cannot be ruled out' {
        $null = Add-HVInVm -Name 'X'
        $null = Add-HVInVm -Name 'Z' -Node 'azl-n2'
        $global:HVWorld.VmRowsFail = @('azl-n2.corp.example')
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text 'AZL-N2 could not be asked whether a VM with this id is there: a twin cannot be ruled out' -Check
        (Get-HVInLines 'WARN' 'The VMs of AZL-N2 could not be read').Count | Should -Be 1
    }
}

Describe 'Phase 5 flow I: the folder here and the switches' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
    }

    It 'stops a VM when its folder here holds files: up to five of them are named' {
        $null = Add-HVInVm -Name 'X'
        $global:HVWorld.HostFolders['v:\hyper-v\x'] = @('a.vhdx', 'b.vhdx', 'c.vhdx', 'd.vhdx', 'e.vhdx', 'f.vhdx', 'g.vhdx')
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        $five = 'the folder for it on this server is there already and holds files: a.vhdx, b.vhdx, c.vhdx, d.vhdx, e.vhdx'
        Assert-HVInRefused -Text $five -Check
        (Get-HVInLines 'FAIL' 'f.vhdx').Count | Should -Be 0
    }

    It 'does not stop a VM for a folder here that is there and empty: Hyper-V leaves empty folders behind' {
        $null = Add-HVInVm -Name 'X'
        $global:HVWorld.HostFolders['v:\hyper-v\x'] = @()
        Set-HVFixOwner -Path 'V:\Hyper-V\X' -Owner (New-HVFixOwner)
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'X'
    }

    It 'stops a VM when its folder here could not be looked at: no silent fallback' {
        $null = Add-HVInVm -Name 'X'
        $global:HVWorld.HostFolders['v:\hyper-v\x'] = @()
        Mock Get-ChildItem { throw 'Access is denied' } -ParameterFilter { "$LiteralPath" -like 'V:\Hyper-V\X*' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text 'the folder for it on this server could not be looked at: it is not known whether it holds files' -Check
    }

    It 'stops a card that needs a switch here when this server has no switch of that name and none is chosen' {
        $null = Add-HVInVm -Name 'X'
        $sw = @('Sw1', 'Sw2') | ForEach-Object { [pscustomobject]@{ Name = $_; SwitchType = 'External'; NetAdapterInterfaceDescriptions = @() } }
        $global:HVWorld.Switches = @($sw)
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text "a card needs a switch on this server and none is chosen: 'Network Adapter' (on 'ExtSwitch' now)"
    }

    It 'stops a card that needs another switch when a repair of the report changed a running VM before, and a VM without such a card moves' {
        $repair = @{ cluster = 'AZL-OLD'; node = 'azl-n1.corp.example'; at = '2026-12-01 10:00' }
        $null = Set-HVMoveProof -Care 'proven' -Clustered @{ ids = @(); error = '' } -Repair $repair
        $null = Add-HVInVm -Name 'X' -Vm @{ Cards = @(New-HVMoveCard -Switch 'ClusterSwitch') }
        $null = Add-HVInVm -Name 'Y' -Vm @{ Ip = '10.20.30.102' }
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 0
        $text = 'a card of it needs another switch, or must be disconnected, on this server, and repairing Hyper-V''s report changed a running VM '
        $why = (Get-HVInTable -Column 'Why' | Where-Object { $_.VM -eq 'X' })[0].Why
        $why | Should -BeLike "$text*(2026-12-01 10:00): the wizard does not repair cards here any more"
        $warn = 'On 2026-12-01 10:00, repairing Hyper-V''s report for a move with azl-n1.corp.example changed the running VM.'
        (Get-HVInLines 'WARN' $warn).Count | Should -Be 1
        Assert-HVInArrived -Name 'Y'
        Assert-HVInStays -Name 'X'
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
    }
}

Describe 'Phase 5 flow I: the nodes' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
    }

    It 'a node that signs in with CredSSP is not used: its reason is an INFO line, its VMs are not listed, the other node works' {
        $null = Add-HVInVm -Name 'X'
        $null = Add-HVInVm -Name 'Z' -Node 'azl-n2'
        $global:HVWorld.Nodes['azl-n2.corp.example'].Host.VirtualMachineMigrationAuthenticationType = 'CredSSP'
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        (Get-HVInLines 'INFO' 'AZL-N2 is not used by phase 5: it signs in to live migration with CredSSP, not with Kerberos').Count | Should -Be 1
        @(Get-HVInTable -Column 'Cluster role' | Where-Object { $_.VM -eq 'Z' }).Count | Should -Be 0
        Assert-HVInStays -Name 'Z' -On 'azl-n2'
        Assert-HVInArrived -Name 'X'
    }

    It 'a node with no sign-in value is not used either: an empty value is not Kerberos' {
        $null = Add-HVInVm -Name 'X'
        $null = Add-HVInVm -Name 'Z' -Node 'azl-n2'
        $global:HVWorld.Nodes['azl-n2.corp.example'].Host.VirtualMachineMigrationAuthenticationType = ''
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        $text = 'AZL-N2 is not used by phase 5: it signs in to live migration with no method that it names, not with Kerberos'
        (Get-HVInLines 'INFO' $text).Count | Should -Be 1
        Assert-HVInStays -Name 'Z' -On 'azl-n2'
    }

    It 'a node whose TCP 6600 and 445 do not answer is still a source for flow I: its VM moves' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.103' }
        $global:HVWorld.PortsClosed = @(6600, 445)
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'X'
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
    }

    It 'stops a VM whose node the cluster shows as <State> now, at its check' -ForEach @(
        @{ State = 'Paused'; Drain = 'NotInitiated'; text = 'AZL-N1 is Paused now' }
        @{ State = 'Up'; Drain = 'InProgress'; text = 'AZL-N1 is being drained now' }
    ) {
        $null = Add-HVInVm -Name 'X'
        $global:HVWorld.NodeNow = @{ 'azl-n1' = @{ State = $State; Drain = $Drain } }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text $text -Check
    }

    It 'stops a VM when the state of its node could not be read now: the check never passes on what it could not read' {
        $null = Add-HVInVm -Name 'X'
        $global:HVWorld.NodeNowFails = 'RPC unavailable'
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text 'the state of AZL-N1 could not be read now: RPC unavailable' -Check
    }

    It 'stops a VM that is gone from every usable node when the check reads it again by its id' {
        $null = Add-HVInVm -Name 'X'
        $global:HVInHook.GoneAfterMarking = @('X')
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        $text = 'it is not on AZL-N1 any more, and it is not on exactly one usable node: it is found neither on this server nor on a usable node'
        (Get-HVInLines 'FAIL' $text).Count | Should -Be 1
        Assert-HVInNoChange
        @(Get-HVInEntries 'X').Count | Should -Be 0
    }

    It 'follows a VM that the cluster moved to another usable node before the check: it moves from there' {
        $null = Add-HVInVm -Name 'X' -Vm @{ Ip = '10.20.30.104' }
        $global:HVInHook.MovesAfterMarking = @{ X = 'azl-n2.corp.example' }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'X'
        @(Get-HVInEntries 'X')[0].from | Should -Be 'AZL-N2'
        (Get-HVInLines 'INFO' 'X moves from AZL-N2 to this server').Count | Should -Be 1
        Assert-HVInCalls @{ 'Remove-ClusterGroup' = 1; 'Move-VM' = 1 }
    }
}
