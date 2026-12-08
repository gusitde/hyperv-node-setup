# Three small cases of phase 5 (the engine): the cards of the running VM that cannot be read after the repair
# of Hyper-V's report, an address in digits of another script that a guest reports, and the name of the copy of another computer's
# record for a long computer name. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Repair-MoveReport: the cards of the running VM cannot be read after the repair' {
    BeforeEach {
        Initialize-HVMoveTest
        $card = [pscustomobject]@{ Name = 'NIC A'; Mac = '00155D000001' }
        $row = [pscustomobject]@{ id = '11111111-1111-1111-1111-111111111111'; name = 'LIVE'; cards = @($card) }
        $script:Plan = @{ Connect = @(@{ Index = 0; Mac = '00155D000001'; To = 'ExtSwitch' }); Disconnect = @(); From = 'azl-n1.corp.example'
            Row = $row; SourceChanged = $false }
        $script:Reads = 0
        Mock Connect-MoveCards { 'repaired' }
        Mock Get-MoveLiveSwitches {
            $script:Reads++
            if ($script:Reads -eq 1) { return @{ '00155D000001' = 'ClusterOnly'; '00155D000002' = 'Mgmt' } }
            throw 'The operation on computer azl-n1 failed: RPC server unavailable'
        }
        $script:Lead = ("the cards of the running VM could not be read after the repair of Hyper-V's report (The operation on computer azl-n1 " +
            'failed: RPC server unavailable)')
    }
    It 'putting them back fails too: SourceChanged is set, and the card the repair touched is named with the command that puts it back' {
        Mock Restore-MoveLiveSwitches { throw 'RPC server unavailable' }
        $msg = ''
        try { $null = Repair-MoveReport -Plan $script:Plan -Answer 'report' } catch { $msg = "$_" }
        $back = ("Get-VM -Id '11111111-1111-1111-1111-111111111111' -ComputerName 'azl-n1.corp.example' | Get-VMNetworkAdapter | Where-Object " +
            "MacAddress -eq '00155D000001' | Connect-VMNetworkAdapter -SwitchName 'ClusterOnly'")
        $msg | Should -BeExactly ("$script:Lead, and putting them back failed (RPC server unavailable). Nothing was moved. Where its cards are now " +
            "could not be read (The operation on computer azl-n1 failed: RPC server unavailable). LIVE may have lost its network: card 'NIC A' " +
            "(00155D000001) was on 'ClusterOnly', where it is now is not known; to put it back: $back.")
        $script:Plan.SourceChanged | Should -BeTrue
        Should -Invoke Restore-MoveLiveSwitches -Times 1 -Exactly
    }
    It 'the cards are put back: the card is named, SourceChanged is set, nothing was moved' {
        Mock Restore-MoveLiveSwitches { @('NIC A') }
        { Repair-MoveReport -Plan $script:Plan -Answer 'report' } |
            Should -Throw -ExpectedMessage "$script:Lead, and the repair had changed them (card NIC A); they were put back at once. Nothing was moved."
        $script:Plan.SourceChanged | Should -BeTrue
    }
    It 'read again by the putting back, every card is where it was: said so, and SourceChanged stays unset' {
        Mock Restore-MoveLiveSwitches { @() }
        { Repair-MoveReport -Plan $script:Plan -Answer 'report' } |
            Should -Throw -ExpectedMessage "$script:Lead; read again, every card of it is on the switch it was on. Nothing was moved."
        $script:Plan.SourceChanged | Should -BeFalse
    }
}

Describe 'Test-MoveIpv4: digits of another script' {
    BeforeEach { Initialize-HVMoveTest }
    It 'Arabic-Indic digits (127 written so) are not taken and do not throw' {
        $d = [string][char]0x0661 + [char]0x0662 + [char]0x0667
        { Test-MoveIpv4 -Ip "$d.0.0.1" } | Should -Not -Throw
        Test-MoveIpv4 -Ip "$d.0.0.1" | Should -BeFalse
        Test-MoveIpv4 -Ip ('10.0.0.' + [char]0x0665) | Should -BeFalse
    }
    It 'a guest that reports such an address and its own: its own address is pinged, nothing throws' {
        $d = [string][char]0x0661 + [char]0x0662 + [char]0x0667
        Mock Get-PathLatency { 1 }
        $row = [pscustomobject]@{ cards = @([pscustomobject]@{ Ips = @("$d.0.0.1", '10.0.0.5') }) }
        Get-MoveGuestAnswer -Row $row | Should -Be '10.0.0.5'
        Should -Invoke Get-PathLatency -Times 1 -Exactly -ParameterFilter { $ComputerName -eq '10.0.0.5' }
    }
}

Describe 'The copy of the record of another computer with a long name' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:Path = Get-MoveRecordPath
        $label = 'a' * 62
        $script:Long = "$label.$label.$label.$label"
        $null = Set-HVMoveProof -Computer $script:Long -Node 'azl-n9.corp.example'
        $script:Bytes = [System.IO.File]::ReadAllBytes($script:Path)
    }
    It 'a full name of 251 characters: the copy is named another-computer, the page names that copy, and the save keeps it' {
        Test-MoveComputer -Name $script:Long | Should -BeTrue
        $r = Read-MoveRecord
        $copy = Join-Path (Split-Path -Parent $script:Path) 'HyperV-Node.moves.another-computer.json'
        Get-MoveKeepPath -Path $script:Path -Computer $script:Long | Should -Be $copy
        Get-MoveOtherRecordText -Record $r -Path $script:Path | Should -BeLike "*phase 5 copies it to $copy and then writes*"
        Save-MoveRecord -Record $r | Should -BeTrue
        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($copy)) | Should -BeExactly ([Convert]::ToBase64String($script:Bytes))
    }
    It 'a full name of 63 characters is still used for the name of the copy' {
        $name = ('b' * 30) + '.' + ('c' * 32)
        $name.Length | Should -Be 63
        Split-Path -Leaf (Get-MoveKeepPath -Path $script:Path -Computer $name) | Should -Be "HyperV-Node.moves.$name.json"
    }
}
