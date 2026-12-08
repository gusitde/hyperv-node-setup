# Core: the two pure address functions, ConvertTo-SubnetCidr and Test-IpInSubnet. Fictional addresses only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Core: subnet and address functions' {
    Context 'ConvertTo-SubnetCidr' {
        It 'normalizes <In> to <Out>' -ForEach @(
            @{ In = '10.10.50.17/24'; Out = '10.10.50.0/24' }
            @{ In = '10.10.50.0/24'; Out = '10.10.50.0/24' }
            @{ In = ' 10.10.50.17/24 '; Out = '10.10.50.0/24' }
            @{ In = '192.168.1.130/25'; Out = '192.168.1.128/25' }
            @{ In = '172.16.5.9/32'; Out = '172.16.5.9/32' }
            @{ In = '10.200.3.4/8'; Out = '10.0.0.0/8' }
            @{ In = '10.10.50.17/33'; Out = '' }
            @{ In = '10.10.50.17/0'; Out = '' }
            @{ In = '/33'; Out = '' }
            @{ In = '256.1.1.1/24'; Out = '' }
            @{ In = '10.10.50/24'; Out = '' }
            @{ In = '10.10.50.17'; Out = '' }
            @{ In = 'abc'; Out = '' }
            @{ In = ''; Out = '' }
        ) {
            ConvertTo-SubnetCidr $In | Should -BeExactly $Out
        }
    }

    Context 'Test-IpInSubnet' {
        It '<Ip> in <Cidr> is <Want>' -ForEach @(
            @{ Ip = '10.10.50.17'; Cidr = '10.10.50.0/24'; Want = $true }
            @{ Ip = '10.10.50.255'; Cidr = '10.10.50.99/24'; Want = $true }
            @{ Ip = '10.10.51.1'; Cidr = '10.10.50.0/24'; Want = $false }
            @{ Ip = '10.10.50.17'; Cidr = '10.10.50.17/32'; Want = $true }
            @{ Ip = '10.10.50.18'; Cidr = '10.10.50.17/32'; Want = $false }
            @{ Ip = '300.1.1.1'; Cidr = '10.10.50.0/24'; Want = $false }
            @{ Ip = '10.10.50.17'; Cidr = 'garbage'; Want = $false }
            @{ Ip = 'not-an-ip'; Cidr = '10.10.50.0/24'; Want = $false }
        ) {
            Test-IpInSubnet -Ip $Ip -Cidr $Cidr | Should -Be $Want
        }
    }
}
