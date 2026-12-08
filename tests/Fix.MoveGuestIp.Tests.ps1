# The ping check of a moved VM takes only an address whose answer says something about the VM. The addresses come from the VM
# itself: loopback (this server answers it), broadcast, multicast and the reserved range, 0.0.0.0 and link-local 169.254 prove
# nothing and are never pinged. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Test-MoveIpv4: an address that proves nothing is refused' {
    It '<Ip> is <Want>' -ForEach @(
        @{ Ip = '127.0.0.1'; Want = $false }, @{ Ip = '127.10.20.30'; Want = $false }, @{ Ip = '255.255.255.255'; Want = $false }
        @{ Ip = '224.0.0.1'; Want = $false }, @{ Ip = '239.255.255.250'; Want = $false }, @{ Ip = '240.0.0.1'; Want = $false }
        @{ Ip = '0.0.0.0'; Want = $false }, @{ Ip = '0.1.2.3'; Want = $false }, @{ Ip = '169.254.1.1'; Want = $false }
        @{ Ip = '10.20.30.40'; Want = $true }, @{ Ip = '126.255.255.254'; Want = $true }, @{ Ip = '128.0.0.1'; Want = $true }
        @{ Ip = '223.255.255.254'; Want = $true }, @{ Ip = '169.253.1.1'; Want = $true }
    ) {
        Test-MoveIpv4 -Ip $Ip | Should -Be $Want
    }
}

Describe 'Get-MoveGuestAnswer: a guest that reports only addresses that prove nothing is not checked by ping' {
    BeforeEach {
        Initialize-HVMoveTest
        Mock Get-PathLatency { 0.5 }
    }
    It 'a VM that reports 127.0.0.1 and 255.255.255.255: no ping is sent, and its network is not taken as checked' {
        $row = [pscustomobject]@{ cards = @(@{ Name = 'NIC'; Ips = @('127.0.0.1', '255.255.255.255', '224.0.0.251') }) }
        Get-MoveGuestAnswer -Row $row | Should -Be ''
        Should -Invoke Get-PathLatency -Times 0 -Exactly
    }
    It 'a VM that reports loopback first and its own address after it: its own address is the one pinged' {
        $row = [pscustomobject]@{ cards = @(@{ Name = 'NIC'; Ips = @('127.0.0.1', '10.20.30.101') }) }
        Get-MoveGuestAnswer -Row $row | Should -Be '10.20.30.101'
        Should -Invoke Get-PathLatency -Times 1 -Exactly -ParameterFilter { $ComputerName -eq '10.20.30.101' }
    }
}
