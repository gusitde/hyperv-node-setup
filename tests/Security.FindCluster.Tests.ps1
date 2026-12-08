# Security (C2, C3 of 2.0.1): the real Find-Cluster against the stand-in CIM answers. A cluster that names itself, its full name
# or one of its nodes with something that is not a computer name is refused: the error names the refused text without control
# characters and cut short, and no node is handed on. Good names still pass. ASCII only.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'Helpers/Extra.Security.ps1')
    $lf = [string][char]0x0A
    $hostile = [ordered]@{
        'a line break inside' = "AZL${lf}Start-Process calc #"; 'a line break at the end' = "AZL-X$lf"
        'a carriage return at the end' = (Join-SecText 'AZL-X' 0x0D)
        'a quote and a command' = "x'+(Start-Process calc)+'"; 'a dot' = 'AZL-N3.dc01.corp.example'; 'a space' = 'AZL N3'
        'a semicolon' = 'AZL;calc'; 'a subexpression' = 'AZL$(calc)'; 'a curved quote' = (Join-SecText 'AZL' 0x2019 '+calc+' 0x2019)
        'an escape character' = (Join-SecText 'AZL' 0x1B '[2J'); 'a C1 control' = (Join-SecText 'AZL' 0x9B '2J'); 'an empty name' = ''
        '64 characters' = ('a' * 64); 'a very long name' = ('a' * 5000)
    }
    $names = @($hostile.GetEnumerator() | ForEach-Object { @{ Label = $_.Key; Value = $_.Value } })
    $fulls = @($names | Where-Object { $_.Label -ne 'a dot' -and $_.Label -ne 'an empty name' })
    $domains = @($names | Where-Object { $_.Label -ne 'a dot' })
}

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll {
    Remove-Item 'function:global:Find-ClusterReal' -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Find-Cluster refuses an answer that holds a name which is no computer name' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Add-HVCluster -W $global:HVWorld
        Import-HVRealFunction -Name 'Find-Cluster'
    }

    It 'refuses a cluster name with <Label>' -ForEach $names {
        $global:HVWorld.Cluster.Name = $Value
        $r = Find-ClusterReal -Name 'AZL-OLD'
        $r.Error | Should -Match '^.AZL-OLD. answers with a name that is not a computer name'
        $r.Nodes.Count | Should -Be 0
        $r.Name | Should -Be ''
    }
    It 'refuses the name of the third node with <Label>' -ForEach $names {
        $global:HVWorld.Cluster.Nodes[2].Name = $Value
        $r = Find-ClusterReal -Name 'AZL-OLD'
        $r.Error | Should -Match 'is not a computer name'
        $r.Nodes.Count | Should -Be 0
    }
    It 'refuses the name of the first node with <Label>' -ForEach $names {
        $global:HVWorld.Cluster.Nodes[0].Name = $Value
        $r = Find-ClusterReal -Name 'AZL-OLD'
        $r.Error | Should -Match 'is not a computer name'
        $r.Nodes.Count | Should -Be 0
    }
    It 'refuses a full name of the cluster with <Label>' -ForEach $fulls {
        $global:HVWorld.Cluster.Fqdn = "azl-old.corp.example$Value"
        $r = Find-ClusterReal -Name 'AZL-OLD'
        $r.Error | Should -Match 'is not a computer name'
        $r.Nodes.Count | Should -Be 0
        $r.Fqdn | Should -Be ''
    }
    It 'refuses a full name with a quote after its first dot' {
        $global:HVWorld.Cluster.Fqdn = "azl-old.x'+(calc)+'"
        (Find-ClusterReal -Name 'AZL-OLD').Error | Should -Match 'is not a computer name'
    }
    It 'names the refused text without control characters, cut at 60 characters, and nothing in it can act' {
        $global:HVWorld.Cluster.Nodes[1].Name = (Join-SecText 'AZL' 0x1B '[2J' 0x0A ('Z' * 200) 0x07)
        $r = Find-ClusterReal -Name 'AZL-OLD'
        $r.Error | Should -Not -Match '[\x00-\x1F\x7F-\x9F]'
        $r.Error | Should -Match ([regex]::Escape("('AZL?[2J?" + ('Z' * 52) + "...')"))
        $r.Error | Should -Match 'Nothing more is read from it, and nothing is written\.$'
        $r.Error.Length | Should -BeLessThan 200
    }
    It 'refuses a node named with the Kelvin sign U+212A (no letter of a computer name)' {
        $global:HVWorld.Cluster.Nodes[2].Name = (Join-SecText 'AZL-' 0x212A)
        $r = Find-ClusterReal -Name 'AZL-OLD'
        $r.Error | Should -Match 'is not a computer name'
        @($r.Nodes).Count | Should -Be 0
    }
    It 'reads nothing more from a refused answer: the domain of its computers is not asked' {
        $global:HVWorld.Cluster.Nodes[2].Name = "AZL-N3'x"
        $null = Find-ClusterReal -Name 'AZL-OLD'
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }
    }
    It 'one hostile node among good ones: no good node is handed on either' {
        $global:HVWorld.Cluster.Nodes[1].Name = "AZL-N2`nx"
        $r = Find-ClusterReal -Name 'AZL-OLD'
        @($r.Nodes).Count | Should -Be 0
        $r.Fqdn | Should -Be ''
        $r.Domain | Should -Be ''
    }
}

Describe 'Find-Cluster still passes good names' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Add-HVCluster -W $global:HVWorld
        Import-HVRealFunction -Name 'Find-Cluster'
    }

    It 'the honest answer: three nodes, no error' {
        $r = Find-ClusterReal -Name 'AZL-OLD'
        $r.Error | Should -Be ''
        @($r.Nodes).Count | Should -Be 3
    }
    It 'passes a node of <Count> characters, with digits, a hyphen and an underscore' -ForEach @(@{ Count = 15 }, @{ Count = 63 }) {
        $name = ('a1_-' * 20).Substring(0, $Count)
        $global:HVWorld.Cluster.Nodes[2].Name = $name
        $r = Find-ClusterReal -Name 'AZL-OLD'
        $r.Error | Should -Be ''
        @($r.Nodes | ForEach-Object Name) | Should -Contain $name.ToUpperInvariant()
    }
    It 'passes a cluster whose full name is a short name or empty' -ForEach @(@{ Fqdn = 'azl-old' }, @{ Fqdn = '' }) {
        $global:HVWorld.Cluster.Fqdn = $Fqdn
        (Find-ClusterReal -Name 'AZL-OLD').Error | Should -Be ''
    }
}

Describe 'Get-ComputerAdDomain gives nothing for an answer that is no domain name' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Import-HVRealFunction -Name 'Get-ComputerAdDomain'
        $global:SecDomain = 'corp.example'
        Mock Get-CimInstance { [pscustomobject]@{ Domain = $global:SecDomain } } -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }
    }
    AfterAll { Remove-Item 'function:global:Get-ComputerAdDomainReal' -ErrorAction SilentlyContinue }

    It 'reads <Domain> as <Want>' -ForEach @(@{ Domain = 'CORP.Example'; Want = 'corp.example' }, @{ Domain = 'WORKGROUP'; Want = 'workgroup' }) {
        $global:SecDomain = $Domain
        Get-ComputerAdDomainReal -Name 'AZL-N1' | Should -Be $Want
    }
    It 'gives an empty text for <Label>' -ForEach $domains {
        $global:SecDomain = $Value
        Get-ComputerAdDomainReal -Name 'AZL-N1' | Should -Be ''
    }
    It 'gives an empty text for a domain with a quote after its first dot, and for a line break at its end' {
        $global:SecDomain = "corp.x'y"
        Get-ComputerAdDomainReal -Name 'AZL-N1' | Should -Be ''
        $global:SecDomain = "corp.example`n"
        Get-ComputerAdDomainReal -Name 'AZL-N1' | Should -Be ''
    }
}
