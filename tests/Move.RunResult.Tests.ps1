# Phase 5, how the result of a move is read back (Move/Run.ps1: Test-VMMoved, Get-MovePlacesText, Get-MoveOthersText) and the ping of
# the guest (Test-MoveIpv4, Test-MoveGuest, Get-MoveGuestAnswer). Move-VM can end without an error and not have moved: the result
# is judged by where the VM is afterwards, on this server and on every usable node. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-MovePlacesText and Get-MoveOthersText' {
    It 'places: on this server, on a node, on both, or not found' {
        Get-MovePlacesText -Places @('this server') | Should -Be 'on this server'
        Get-MovePlacesText -Places @('AZL-N1') | Should -Be 'on AZL-N1'
        Get-MovePlacesText -Places @('this server', 'AZL-N1') | Should -Be 'on this server and on AZL-N1'
        Get-MovePlacesText -Places @() | Should -Be 'found neither on this server nor on a usable node'
    }
    It 'the nodes that were not asked end a good text: nothing when there are none' {
        Get-MoveOthersText -Others @() | Should -Be ''
        Get-MoveOthersText -Others @(@{ Name = 'AZL-N3'; Why = 'the cluster shows it as Down' }, @{ Name = 'AZL-N2'; Why = 'no Kerberos' }) |
            Should -Be '; not looked at: AZL-N3 (the cluster shows it as Down), AZL-N2 (no Kerberos)'
    }
}

Describe 'Test-VMMoved: the result judged by where the VM is afterwards' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:Vm = Add-HVEngVm -Name 'PLAIN' -NoRole
        $script:Nodes = @((Get-HVEngNodes).Usable)
        $script:Plan = New-HVEngPlan -Name 'PLAIN'
    }
    It 'moved to this server: the VM is here, as before, and on no node: good, with the three of its words' {
        Test-MovePlan -Plan $script:Plan
        $null = Invoke-VMMove -Plan $script:Plan
        $r = Test-VMMoved -Plan $script:Plan -Nodes $script:Nodes -State 'Running'
        $r.Ok | Should -BeTrue
        $r.Text | Should -Be 'PLAIN is on this server, running as before, and on no other server that was asked'
    }
    It 'moved to a node: the node is named by its label' {
        $plan = New-HVEngPlan -Name 'VM01' -From 'host' -To 'azl-n2'
        Test-MovePlan -Plan $plan
        $null = Invoke-VMMove -Plan $plan
        $r = Test-VMMoved -Plan $plan -Nodes $script:Nodes -State 'Running'
        $r.Ok | Should -BeTrue
        $r.Text | Should -Be 'VM01 is on AZL-N2, running as before, and on no other server that was asked'
    }
    It 'nodes that were not asked are named at the end of the good text' {
        Test-MovePlan -Plan $script:Plan
        $null = Invoke-VMMove -Plan $script:Plan
        $others = @(@{ Name = 'AZL-N3'; Why = 'the cluster shows it as Down' })
        $r = Test-VMMoved -Plan $script:Plan -Nodes $script:Nodes -State 'Running' -Others $others
        $r.Ok | Should -BeTrue
        $r.Text | Should -BeLike '*on no other server that was asked; not looked at: AZL-N3 (the cluster shows it as Down)'
    }
    It 'Move-VM that ended without an error and did not move: the check fails and says where the VM is' {
        $r = Test-VMMoved -Plan $script:Plan -Nodes $script:Nodes -State 'Running'
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'PLAIN is not on this server: it is on AZL-N1'
    }
    It 'a VM that is nowhere: found neither on this server nor on a usable node' {
        $script:W.Nodes['azl-n1.corp.example'].VMs = @()
        $r = Test-VMMoved -Plan $script:Plan -Nodes $script:Nodes -State 'Running'
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'PLAIN is not on this server: it is found neither on this server nor on a usable node'
    }
    It 'a copy that stays behind is a twin: both places are named' {
        $script:W.MoveLeavesTwin = @('PLAIN')
        Test-MovePlan -Plan $script:Plan
        $null = Invoke-VMMove -Plan $script:Plan
        $r = Test-VMMoved -Plan $script:Plan -Nodes $script:Nodes -State 'Running'
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'PLAIN is registered on this server and on AZL-N1: a twin. Two copies of one VM must never run'
    }
    It 'the VM arrived but is in another state than right before the move: the check fails with both states' {
        Test-MovePlan -Plan $script:Plan
        $null = Invoke-VMMove -Plan $script:Plan
        $r = Test-VMMoved -Plan $script:Plan -Nodes $script:Nodes -State 'Off'
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'PLAIN is on this server, but it is Running now and it was Off right before the move'
    }
    It 'a usable node that cannot be asked fails the check: it is named, and a twin cannot be ruled out there' {
        Test-MovePlan -Plan $script:Plan
        $null = Invoke-VMMove -Plan $script:Plan
        $script:W.VmRowsFail = @('azl-n2.corp.example')
        $r = Test-VMMoved -Plan $script:Plan -Nodes $script:Nodes -State 'Running'
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'AZL-N2 could not be asked where PLAIN is now'
    }
    It 'a move to a node that leaves a copy on this server: a twin, both places named, here first' {
        $script:W.MoveLeavesTwin = @('VM01')
        $plan = New-HVEngPlan -Name 'VM01' -From 'host' -To 'azl-n2'
        Test-MovePlan -Plan $plan
        $null = Invoke-VMMove -Plan $plan
        $r = Test-VMMoved -Plan $plan -Nodes $script:Nodes -State 'Running'
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'VM01 is registered on this server and on AZL-N2: a twin. Two copies of one VM must never run'
    }
    It 'a move to a node whose list cannot be read afterwards: the check fails and names the node, it never says the VM is there' {
        $plan = New-HVEngPlan -Name 'VM01' -From 'host' -To 'azl-n2'
        Test-MovePlan -Plan $plan
        $null = Invoke-VMMove -Plan $plan
        $script:W.VmRowsFail = @('azl-n2.corp.example')
        $r = Test-VMMoved -Plan $plan -Nodes $script:Nodes -State 'Running'
        $r.Ok | Should -BeFalse
        $r.Text | Should -Be 'AZL-N2 could not be asked where VM01 is now'
    }
    It 'reads only; no changing command' {
        $null = Test-VMMoved -Plan $script:Plan -Nodes $script:Nodes -State 'Running'
        Get-HVChangeCalls | Should -HaveCount 0
    }
}

Describe 'The ping of the guest after a move' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'Test-MoveIpv4: <Ip> is <Want>' -ForEach @(
        @{ Ip = '10.20.30.40'; Want = $true }, @{ Ip = '192.168.1.1'; Want = $true }, @{ Ip = '0.0.0.0'; Want = $false }
        @{ Ip = '169.254.12.7'; Want = $false }, @{ Ip = '256.1.1.1'; Want = $false }, @{ Ip = 'fe80::1'; Want = $false }
        @{ Ip = ''; Want = $false }, @{ Ip = '10.20.30'; Want = $false }, @{ Ip = '10.20.30.4 '; Want = $false }, @{ Ip = '1.2.3.4.5'; Want = $false }
    ) {
        Test-MoveIpv4 -Ip $Ip | Should -Be $Want
    }
    It 'Test-MoveGuest: a ping that answers is true, one that does not is false, an address that cannot be pinged is false without a ping' {
        $script:W.GuestPing['10.20.30.40'] = $true
        $script:W.GuestPing['10.20.30.41'] = $false
        Test-MoveGuest -Ip '10.20.30.40' | Should -BeTrue
        Test-MoveGuest -Ip '10.20.30.41' | Should -BeFalse
        Clear-HVRun
        Test-MoveGuest -Ip '169.254.1.1' | Should -BeFalse
        Get-HVCallCount 'Get-PathLatency' | Should -Be 0
    }
    It 'Get-MoveGuestAnswer: the first address that answers; one that does not is skipped; at most three are tried' {
        $script:W.GuestPing['10.0.0.1'] = $false; $script:W.GuestPing['10.0.0.2'] = $false; $script:W.GuestPing['10.0.0.3'] = $false
        $script:W.GuestPing['10.0.0.4'] = $true
        $row = [pscustomobject]@{ cards = @(@{ Ips = @('10.0.0.1', '10.0.0.2') }, @{ Ips = @('10.0.0.3', '10.0.0.4') }) }
        Get-MoveGuestAnswer -Row $row | Should -Be ''
        Get-HVCallCount 'Get-PathLatency' | Should -Be 3
        $row2 = [pscustomobject]@{ cards = @(@{ Ips = @('10.0.0.1', '10.0.0.4') }) }
        Get-MoveGuestAnswer -Row $row2 | Should -Be '10.0.0.4'
    }
    It 'Get-MoveGuestAnswer: a VM that reports no address, or only ones that cannot be pinged, is not checked' {
        Get-MoveGuestAnswer -Row ([pscustomobject]@{ cards = @(@{ Ips = @() }) }) | Should -Be ''
        Get-MoveGuestAnswer -Row ([pscustomobject]@{ cards = @(@{ Ips = @('169.254.5.5', 'fe80::2') }) }) | Should -Be ''
        Get-HVCallCount 'Get-PathLatency' | Should -Be 0
    }
}
