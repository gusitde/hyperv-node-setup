# Statements that must not say more than was checked: the sentence of the undo for a port with DHCP, the team mapping that cannot be
# removed (a note with the command, the step still succeeds), the VLAN that is not back after the undo of the VLAN move, the report page
# that is opened only for a person at a desktop, and the reason named by Assert-DiskStillSafe. Fictional names only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Clear-HVExtraReview; Restore-HVEnvironment }

Describe 'Get-UndoPortsText and Undo-NodeSwitch: what is said about the ports' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Mock Get-SwitchState { 'present' }
        Mock Remove-VMSwitch { Add-HVCall 'Remove-VMSwitch' }
        Mock Restore-PortVlan { @() }
        Mock Restore-PortIpConfig { @() }
        $script:Static = [pscustomobject]@{ Name = 'Port1'; IfIndex = 5; Dhcp = $false; Addresses = @('10.0.0.5'); Gateway = '10.0.0.1'; Dns = @() }
        $script:Lease = [pscustomobject]@{ Name = 'Port2'; IfIndex = 6; Dhcp = $true; Addresses = @(); Gateway = ''; Dns = @() }
    }

    It 'no port had DHCP: the ports are as they were before (driver VLAN and address)' {
        Get-UndoPortsText -Saved @($script:Static) | Should -Be ' The ports are as they were before (driver VLAN and address).'
    }
    It 'a port had DHCP: DHCP is on again, and the address it gets was not checked' {
        $want = ' The driver VLAN is as before, and DHCP is on again on Port2 (the address it gets was not checked).'
        Get-UndoPortsText -Saved @($script:Static, $script:Lease) | Should -Be $want
    }
    It 'two ports with DHCP are named, in the order of the list' {
        $other = [pscustomobject]@{ Name = 'Port1'; Dhcp = $true }
        Get-UndoPortsText -Saved @($script:Lease, $other) | Should -Match 'DHCP is on again on Port2, Port1 \(the address it gets was not checked\)\.$'
    }
    It 'Undo-NodeSwitch with a DHCP port says so, and not "as they were before"' {
        $said = Undo-NodeSwitch -Cfg (New-HVCfg) -Rows @() -Saved @($script:Static, $script:Lease)
        $said | Should -Be ('The switch was removed again. The driver VLAN is as before, and DHCP is on again on Port2 ' +
            '(the address it gets was not checked).')
        $said | Should -Not -Match 'as they were before'
    }
    It 'Undo-NodeSwitch with static addresses only: the plain sentence' {
        $said = Undo-NodeSwitch -Cfg (New-HVCfg) -Rows @() -Saved @($script:Static)
        $said | Should -Be 'The switch was removed again. The ports are as they were before (driver VLAN and address).'
    }
    It 'an address that is not back is said to be NOT back, and no sentence says that the ports are as before' {
        Mock Restore-PortIpConfig { @('10.0.0.5') }
        $said = Undo-NodeSwitch -Cfg (New-HVCfg) -Rows @() -Saved @($script:Static, $script:Lease)
        $said | Should -Match 'The address 10\.0\.0\.5 is NOT back: set it from the iDRAC console\.'
        $said | Should -Not -Match 'as they were before|DHCP is on again'
    }
}

Describe 'Undo-SetupVlanMove: the VLAN is read back before it is said' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'the VLAN is back: the sentence says so' {
        Mock Restore-PortVlan { @() }
        $run = @{ Why = 'x'; Undo = '' }
        Undo-SetupVlanMove -Cfg (New-HVCfg) -Rows @() -Run $run
        $run.Undo | Should -Be 'The VLAN is back in the drivers of the ports.'
    }
    It 'the VLAN is not back on a port: the sentence names it and does not say that it is back' {
        Mock Restore-PortVlan { @('Port1 (VLAN 50)') }
        $run = @{ Why = 'x'; Undo = '' }
        Undo-SetupVlanMove -Cfg (New-HVCfg) -Rows @() -Run $run
        $run.Undo | Should -Be 'The VLAN is NOT back on Port1 (VLAN 50): set it from the iDRAC console.'
    }
}

Describe 'Remove-TeamMapping and Test-TeamMembers: a tie that cannot be taken away' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Card = @{ ManagementOS = $true; VMNetworkAdapterName = 'ExtSwitch' }
        $script:Facts = @{ Rows = @(@{ Current = 'Port1' }, @{ Current = 'Port2' }); HostCard = $true; Gateway = '10.0.0.1' }
    }

    It 'the removal works: an empty text' {
        Remove-TeamMapping -Card $script:Card | Should -BeExactly ''
    }
    It 'the removal fails: the note says why and gives the command to run by hand' {
        Mock Remove-VMNetworkAdapterTeamMapping { throw "The adapter is busy.`nsecond line" }
        $note = Remove-TeamMapping -Card $script:Card
        $note | Should -Match "^the host's card could not be untied from the port it was tested on \(The adapter is busy\.\): run "
        $note | Should -Match "Remove-VMNetworkAdapterTeamMapping -ManagementOS -VMNetworkAdapterName 'ExtSwitch', or the team does not fail over"
        $note | Should -Not -Match 'second line'
    }
    It 'the step still succeeds when the tie cannot be removed: no throw, the note is returned' {
        Mock Test-TeamMember { '' }
        Mock Remove-VMNetworkAdapterTeamMapping { throw 'The adapter is busy.' }
        $notes = @(Test-TeamMembers -Cfg (New-HVCfg) -Facts $script:Facts)
        $notes.Count | Should -Be 1
        $notes[0] | Should -Match 'could not be untied from the port it was tested on \(The adapter is busy\.\)'
        Should -Invoke Test-TeamMember -Times 2 -Exactly
    }
    It 'a port that fails the test throws, and the tie is still taken away (once)' {
        Mock Test-TeamMember { throw 'the gateway does not answer through Port1 alone' }
        { Test-TeamMembers -Cfg (New-HVCfg) -Facts $script:Facts } | Should -Throw '*does not answer through Port1 alone*'
        Get-HVCallCount 'Remove-VMNetworkAdapterTeamMapping' | Should -Be 1 -Because 'the card was tied to Port1 when its test failed'
    }
    It 'the second port fails after the first was tied: the tie is taken away' {
        $script:Calls = 0
        Mock Test-TeamMember { $script:Calls++; if ($script:Calls -eq 2) { throw 'the gateway does not answer through Port2 alone' }; '' }
        { Test-TeamMembers -Cfg (New-HVCfg) -Facts $script:Facts } | Should -Throw '*Port2 alone*'
        Get-HVCallCount 'Remove-VMNetworkAdapterTeamMapping' | Should -Be 1
    }
}

Describe 'Write-ReportPage: the page is opened for a person at a desktop only' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        Mock Start-Process { Add-HVCall 'Start-Process' }
        Invoke-HVTestScan | Should -Be 0
        $global:HVDesktop = $true
        $script:OldRoot = $env:SystemRoot; $env:SystemRoot = 'C:\Windows'
    }
    AfterEach { $env:SystemRoot = $script:OldRoot }

    It 'a session that cannot ask (a scheduled -Phase 4): the page is written, Start-Process is not called' {
        Set-HVCanAsk $false
        Invoke-HVTestReport | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.report.html') | Should -BeTrue
        Get-HVCallCount 'Start-Process' | Should -Be 0
    }
    It 'a person is there and a desktop exists: the page is opened once' {
        Invoke-HVTestReport | Should -Be 0
        Get-HVCallCount 'Start-Process' | Should -Be 1
        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'C:\Windows\explorer.exe' }
    }
    It 'a person is there and no desktop exists: the page is not opened' {
        $global:HVDesktop = $false
        Invoke-HVTestReport | Should -Be 0
        Get-HVCallCount 'Start-Process' | Should -Be 0
    }
}

Describe 'Assert-DiskStillSafe: the message names the reason' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:Cfg = New-HVCfg
        $prot = Get-ProtectedDisks -Disks @(Get-Disk)
        $script:Row = Get-DiskRow -Disk (Get-Disk -Number 1) -Protected $prot -MinBytes $script:Cfg.MinBytes
    }

    It 'another disk has the number now: the reason is said in words, not as empty parentheses' {
        $global:HVWorld.Disks[1].UniqueId = 'UID-OTHER'
        $caught = ''
        try { Assert-DiskStillSafe -Cfg $script:Cfg -Row $script:Row } catch { $caught = $_.Exception.Message }
        $caught | Should -Be 'Disk 1 changed since the plan (another disk has this number now). Nothing was erased.'
        $caught | Should -Not -Match '\(\)'
    }
    It 'the disk is no longer choosable: the reason of the list is in the message' {
        $global:HVWorld.Disks[1].PartitionStyle = 'GPT'
        $global:HVWorld.DiskParts[1] = @([pscustomobject]@{ Type = 'Basic' })
        $caught = ''
        try { Assert-DiskStillSafe -Cfg $script:Cfg -Row $script:Row } catch { $caught = $_.Exception.Message }
        $caught | Should -Match '^Disk 1 changed since the plan \(.+\)\. Nothing was erased\.$'
        $caught | Should -Not -Match '\(\)'
    }
    It 'the disk is the same: no error' {
        { Assert-DiskStillSafe -Cfg $script:Cfg -Row $script:Row } | Should -Not -Throw
    }
}
