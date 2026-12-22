# Step 9 of chapter 2, the rules of the values that task 9.2 asks (S-PRULE-1 to S-PRULE-6): what a name or an
# address of the new cluster must look like before it is written into the parameters file. A rule gets the typed
# value and the answers so far and answers with the value as it is kept, and with why it cannot be used. No rule asks
# a network, a directory or a cloud. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The answers so far: a cluster of three servers in 10.10.50.0/24; the first server is answered.
    function script:New-PruleBag {
        param([string]$Start = '1', [string]$Gateway = '10.10.50.1')
        $now = [ordered]@{ 'cluster.start' = $Start; 'cluster.servers' = '3'; 'cluster.name' = 'AZL-NEW'; 'network.gateway' = $Gateway
            'network.prefix' = '24'; 'network.dns' = '10.10.50.2,10.10.50.3'; 'servers.1.name' = 'AZN-01'; 'servers.1.tag' = 'ABC1234'
            'servers.1.idrac' = '10.10.60.11'; 'servers.1.address' = '10.10.50.11'; 'network.vlan1' = '711' }
        return @{ Now = $now; Earlier = @{}; Saved = @{}; Known = @{}; File = @{} }
    }
    function script:Get-Prule {
        param([string]$Rule, [string]$Value, [int]$Index = 0, $Bag = (New-PruleBag))
        return (& $script:ParameterRules[$Rule] -Value $Value -Bag $Bag -Index $Index)
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Step 9, task 9.2: the rules of the names and the addresses' {
    # Given a typed name of the cluster, of a server, or a service tag; When its rule looks at it; Then a name that
    # Windows and Azure Local take is kept in capitals, and any other is refused with the reason, as is a name or a
    # tag that the cluster or another server has; So that a name that would stop the deployment is never written;
    # As measured by the kept value and the reason.
    It 'S-PRULE-1: a cluster name has 3 to 15 characters; a server has a name and a tag of its own' {
        (Get-Prule clusterName 'azl-new').Value | Should -Be 'AZL-NEW'
        (Get-Prule clusterName 'azl-new').Doubt | Should -Be ''
        $form = 'a name has 3 to 15 letters, digits or hyphens, not only digits, and no hyphen at an end'
        foreach ($bad in 'AB', 'ABCDEFGHIJKLMNOP', '12345', 'AZL_NEW', '-AZL', 'AZL-', 'AZL NEW') {
            (Get-Prule clusterName $bad).Doubt | Should -Be $form -Because $bad
        }
        (Get-Prule serverName 'azn-02' 2).Value | Should -Be 'AZN-02'
        (Get-Prule serverName 'azn-02' 2).Doubt | Should -Be ''
        (Get-Prule serverName 'A' 2).Doubt | Should -Be ''
        (Get-Prule serverName 'azl-new' 2).Doubt | Should -Be 'that is the name of the cluster: a server has a name of its own'
        (Get-Prule serverName 'azn-01' 2).Doubt | Should -Be 'another server of the cluster has that name'
        (Get-Prule serverName 'azn-01' 1).Doubt | Should -Be ''
        (Get-Prule serviceTag 'abc1235' 2).Value | Should -Be 'ABC1235'
        (Get-Prule serviceTag 'ABC123' 2).Doubt | Should -Match '\Aa service tag has 7 letters and digits'
        (Get-Prule serviceTag 'ABC-123' 2).Doubt | Should -Match '\Aa service tag has 7 letters and digits'
        (Get-Prule serviceTag 'abc1234' 2).Doubt | Should -Be 'another server of the cluster has that service tag'
        (Get-Prule serviceTag 'abc1234' 1).Doubt | Should -Be ''
    }

    # Given a typed gateway, size or list of DNS servers; When its rule looks at it; Then a usable value is kept in one
    # form, and a value that is no address, that lies in a range that Azure Local keeps for itself, or that does not
    # fit is refused with the reason; So that the network that cannot be changed later is right before it is
    # written; As measured by the kept value and the reason.
    It 'S-PRULE-2: the gateway, the size and the DNS servers of the management network' {
        (Get-Prule gateway '10.10.50.1').Doubt | Should -Be ''
        (Get-Prule gateway '10.10.50').Doubt | Should -Be 'an address is written as four numbers, like 10.10.50.11'
        (Get-Prule gateway '10.244.1.1').Doubt | Should -Be 'it lies in 10.244.0.0/16: Azure Local keeps that range for itself'
        (Get-Prule gateway '10.96.0.9').Doubt | Should -Be 'it lies in 10.96.0.0/24: Azure Local keeps that range for itself'
        (Get-Prule gateway '10.96.1.9').Doubt | Should -Be ''
        (Get-Prule prefix '/24').Value | Should -Be '24'
        (Get-Prule prefix '24').Doubt | Should -Be ''
        foreach ($bad in '7', '30', 'x', '255.255.255.0') {
            (Get-Prule prefix $bad).Doubt | Should -Be 'the size is a prefix length from 8 to 29: 24 stands for 255.255.255.0' -Because $bad
        }
        $edge = New-PruleBag -Gateway '10.10.51.0'
        (Get-Prule prefix '24' 0 $edge).Doubt | Should -Be 'in a network of that size the gateway 10.10.51.0 is no address of a machine'
        (Get-Prule prefix '23' 0 $edge).Doubt | Should -Be ''
        (Get-Prule dns '10.10.50.2, 10.10.50.3').Value | Should -Be '10.10.50.2,10.10.50.3'
        (Get-Prule dns '10.10.50.2 10.10.50.3').Doubt | Should -Be ''
        (Get-Prule dns '10.10.50.2,10.10.50.x').Doubt | Should -Be '10.10.50.x: an address is written as four numbers, like 10.10.50.11'
        (Get-Prule dns '10.10.50.2,10.10.50.2').Doubt | Should -Be 'a DNS server is named twice'
        (Get-Prule dns '10.1.1.1,10.1.1.2,10.1.1.3,10.1.1.4,10.1.1.5').Doubt | Should -Be 'one to four DNS servers, with commas between them'
        (Get-Prule dns '10.244.0.10').Doubt | Should -Be '10.244.0.10: it lies in 10.244.0.0/16: Azure Local keeps that range for itself'
    }

    # Given a typed address of a server or of its iDRAC; When its rule looks at it; Then the address of a server must be
    # an address of a machine in the management network, not the gateway, not a DNS server, and of this server alone;
    # an iDRAC may stand in any network, with its port when that is not the factory's, and has an address of its own;
    # So that two machines never get one address; As measured by the kept value and the reason.
    It 'S-PRULE-3: a server gets an address of its own in the management network; its iDRAC has an address of its own' {
        (Get-Prule serverAddress '10.10.50.12' 2).Doubt | Should -Be ''
        $out = 'it is no address of a machine in the management network 10.10.50.0/24'
        foreach ($bad in '10.10.51.12', '10.10.50.0', '10.10.50.255') { (Get-Prule serverAddress $bad 2).Doubt | Should -Be $out -Because $bad }
        (Get-Prule serverAddress '10.10.50.1' 2).Doubt | Should -Be 'that is the gateway'
        (Get-Prule serverAddress '10.10.50.3' 2).Doubt | Should -Be 'that is a DNS server'
        (Get-Prule serverAddress '10.10.50.11' 2).Doubt | Should -Be 'another server or an iDRAC of the plan has that address'
        (Get-Prule serverAddress '10.10.50.11' 1).Doubt | Should -Be ''
        $same = New-PruleBag
        $same.Now['servers.1.idrac'] = '10.10.50.40:8443'
        (Get-Prule serverAddress '10.10.50.40' 2 $same).Doubt | Should -Be 'another server or an iDRAC of the plan has that address'
        (Get-Prule idrac '10.10.60.12' 2).Value | Should -Be '10.10.60.12'
        (Get-Prule idrac '10.10.60.12:8443' 2).Value | Should -Be '10.10.60.12:8443'
        (Get-Prule idrac '10.10.60.12:443' 2).Value | Should -Be '10.10.60.12'
        (Get-Prule idrac 'idrac-02' 2).Doubt | Should -Be 'the address of an iDRAC is written like 10.10.60.11, or with its port like 10.10.60.11:8443'
        $taken = 'a server, an iDRAC, the gateway or a DNS server of the plan has that address'
        foreach ($bad in '10.10.60.11', '10.10.60.11:8443', '10.10.50.11', '10.10.50.1', '10.10.50.2') {
            (Get-Prule idrac $bad 2).Doubt | Should -Be $taken -Because $bad
        }
        (Get-Prule idrac '10.10.60.11' 1).Doubt | Should -Be ''
    }

    # Given the first of the six addresses for the cluster's own services; When its rule looks at it; Then all six, in a
    # row, must be addresses of machines in the management network, and none may be the gateway, a DNS server, or the
    # address of a server or of an iDRAC of the plan; the reason names the address that does not fit; So that the
    # range that cannot be changed later is whole and free of the plan's own machines; As measured by the reason.
    It 'S-PRULE-4: the six addresses lie in a row in the management network, and no machine of the plan has one of them' {
        (Get-Prule poolFirst '10.10.50.60').Doubt | Should -Be ''
        (Get-Prule poolFirst '10.10.50.249').Doubt | Should -Be ''
        $off = 'it is no address of a machine in the management network 10.10.50.0/24'
        (Get-Prule poolFirst '10.10.50.250').Doubt | Should -Be "the six addresses run to 10.10.50.255; 10.10.50.255: $off"
        (Get-Prule poolFirst '10.10.49.250').Doubt | Should -Be "the six addresses run to 10.10.49.255; 10.10.49.250: $off"
        $held = 'the six addresses run to 10.10.50.13; 10.10.50.11: a server or an iDRAC of the plan has that address'
        (Get-Prule poolFirst '10.10.50.8').Doubt | Should -Be $held
        (Get-Prule poolFirst '10.10.50.1').Doubt | Should -Be 'the six addresses run to 10.10.50.6; 10.10.50.1: that is the gateway'
        (Get-Prule poolFirst '10.10.50.4').Doubt | Should -Be ''
        (Get-Prule poolFirst '10.10.50.3').Doubt | Should -Be 'the six addresses run to 10.10.50.8; 10.10.50.3: that is a DNS server'
        (Get-Prule poolFirst 'sixty').Doubt | Should -Be 'an address is written as four numbers, like 10.10.50.11'
        # An address in the upper half of all addresses: the sums are done on numbers that hold it.
        $high = New-PruleBag -Gateway '172.20.1.1'
        $high.Now['network.dns'] = '172.20.1.2'
        $high.Now['servers.1.address'] = '172.20.1.11'
        (Get-Prule poolFirst '172.20.1.50' 0 $high).Doubt | Should -Be ''
        (Get-Prule poolFirst '172.20.1.250' 0 $high).Doubt | Should -Match '\Athe six addresses run to 172\.20\.1\.255; 172\.20\.1\.255: it is no address'
        (ConvertTo-ParametersAddress (ConvertTo-ParametersNumber '255.255.255.254')) | Should -Be '255.255.255.254'
        # A wide network: a row that starts outside a range that Azure Local keeps for itself and runs into it.
        $wide = New-PruleBag -Gateway '10.0.0.1'
        $wide.Now['network.prefix'] = '8'
        $kept = 'Azure Local keeps that range for itself'
        (Get-Prule poolFirst '10.243.255.252' 0 $wide).Doubt | Should -Be "the six addresses run to 10.244.0.1; 10.244.0.0: it lies in 10.244.0.0/16: $kept"
        (Get-Prule poolFirst '10.95.255.254' 0 $wide).Doubt | Should -Be "the six addresses run to 10.96.0.3; 10.96.0.0: it lies in 10.96.0.0/24: $kept"
        (Get-Prule poolFirst '10.243.255.250' 0 $wide).Doubt | Should -Be ''
    }

    # Given a typed name of the unit, of the deployment account, of the vault or of the witness; When its rule looks at
    # it; Then a name that Active Directory, Microsoft's tool or Azure take is kept, and any other is refused with the
    # rule in words; and the wizard proposes names made from the name of the cluster only where they keep the rule; So
    # that no name stops the deployment for its form; As measured by the kept value, the reason and the proposals.
    It 'S-PRULE-5: the unit, the deployment account, the vault and the witness have names in the form their system takes' {
        (Get-Prule unit 'AZL-NEW').Doubt | Should -Be ''
        (Get-Prule unit 'Azure Local 1').Doubt | Should -Be ''
        foreach ($bad in 'OU=AZL', 'A&B', 'a,b', "a'b", 'a<b', "a`tb", ('x' * 65)) {
            (Get-Prule unit $bad).Doubt | Should -Match '\Athe name of a unit has 1 to 64' -Because $bad
        }
        (Get-Prule deployAccount 'azl-new-deploy').Doubt | Should -Be ''
        (Get-Prule deployAccount '_svc').Doubt | Should -Be ''
        foreach ($bad in '1deploy', '-deploy', 'azl new', ('a' * 21)) {
            (Get-Prule deployAccount $bad).Doubt | Should -Match '\Athe name has 1 to 20 letters' -Because $bad
        }
        foreach ($bad in 'admin', 'Administrator') {
            (Get-Prule deployAccount $bad).Doubt | Should -Be 'admin and administrator are not taken: the account has a name of its own' -Because $bad
        }
        (Get-Prule vault 'azl-new-kv').Doubt | Should -Be ''
        foreach ($bad in 'kv', '1vault', 'vault-', 'azl--kv', 'azl_kv', ('a' * 25)) {
            (Get-Prule vault $bad).Doubt | Should -Match '\Athe name of a vault has 3 to 24' -Because $bad
        }
        (Get-Prule witness 'AzlNewWitness').Value | Should -Be 'azlnewwitness'
        (Get-Prule witness 'AzlNewWitness').Doubt | Should -Be ''
        foreach ($bad in 'az', 'azl-new', ('a' * 25)) {
            (Get-Prule witness $bad).Doubt | Should -Match '\Athe name of a storage account has 3 to 24' -Because $bad
        }
        (Get-ParametersNameProposal -Cluster 'AZL-NEW' -Kind 'deployAccount') | Should -Be 'azl-new-deploy'
        (Get-ParametersNameProposal -Cluster 'AZL-NEW' -Kind 'vault') | Should -Be 'azl-new-kv'
        (Get-ParametersNameProposal -Cluster 'AZL-NEW' -Kind 'witness') | Should -Be 'azlnewwitness'
        (Get-ParametersNameProposal -Cluster 'ABCDEFGHIJKLMNO' -Kind 'deployAccount') | Should -Be ''
        (Get-ParametersNameProposal -Cluster '' -Kind 'vault') | Should -Be ''
    }

    # Given a typed count of servers, a VLAN, a time zone or the path of the install image; When its rule looks at it;
    # Then the count runs from the servers of the start to 16, a VLAN from 1 to 4094 with the second other than the
    # first, the time zone is one that Windows knows, and the image is an ISO file that is there; So that every value
    # of the file can be used as it stands; As measured by the kept value and the reason.
    It 'S-PRULE-6: the count of servers, the VLANs, the time zone and the install image' {
        (Get-Prule count '3').Doubt | Should -Be ''
        (Get-Prule count '03').Value | Should -Be '3'
        foreach ($bad in '0', '17', 'two') { (Get-Prule count $bad).Doubt | Should -Be 'a number from 1 (the servers of the start) to 16' -Because $bad }
        (Get-Prule count '1' 0 (New-PruleBag -Start '2')).Doubt | Should -Be 'a number from 2 (the servers of the start) to 16'
        (Get-Prule vlan '711' 1).Doubt | Should -Be ''
        (Get-Prule vlan '0712' 2).Value | Should -Be '712'
        foreach ($bad in '0', '4095', 'x') { (Get-Prule vlan $bad 1).Doubt | Should -Be 'a VLAN is a number from 1 to 4094' -Because $bad }
        (Get-Prule vlan '711' 2).Doubt | Should -Be 'that is the VLAN of the first storage network: the second has its own'
        (Get-Prule timeZone 'w. europe standard time').Value | Should -Be 'W. Europe Standard Time'
        (Get-Prule timeZone 'w. europe standard time').Doubt | Should -Be ''
        (Get-Prule timeZone 'Mars Time').Doubt | Should -Match '\AWindows knows no time zone of that name'
        $folder = Join-Path ([System.IO.Path]::GetTempPath()) ('hvprule-' + [guid]::NewGuid().ToString('N'))
        $null = [System.IO.Directory]::CreateDirectory($folder)
        try {
            $iso = New-HVIso -Dir $folder -Name 'AzureLocal.iso'
            (Get-Prule image "`"$iso`"").Value | Should -Be $iso
            (Get-Prule image $iso).Doubt | Should -Be ''
            (Get-Prule image (Join-Path $folder 'gone.iso')).Doubt | Should -Be 'the file was not found, or this account cannot read it'
            (Get-Prule image (Join-Path $folder 'notes.txt')).Doubt | Should -Be 'the file name does not end in .iso'
        }
        finally { [System.IO.Directory]::Delete($folder, $true) }
    }

    # Given the time zone typed by its letters (est, PST, cst with spaces, utc, CET), or letters that name no zone; When
    # its rule looks at it; Then the zone is kept by its name of Windows, the line of an answer names it with what
    # Windows shows for it, and unknown letters are said with how to type a zone; So that nobody has to know the names
    # of Windows; As measured by what the rule keeps, its doubt, and the text of the line.
    It 'S-PRULE-7: a time zone is typed by its letters, like EST or PST, and kept by its name of Windows' {
        (Get-Prule timeZone 'est').Value | Should -Be 'Eastern Standard Time'
        (Get-Prule timeZone 'PST').Value | Should -Be 'Pacific Standard Time'
        (Get-Prule timeZone ' cst ').Value | Should -Be 'Central Standard Time'
        (Get-Prule timeZone 'utc').Value | Should -Be 'UTC'
        (Get-Prule timeZone 'CET').Value | Should -Be 'W. Europe Standard Time'
        (Get-Prule timeZone 'XYZ').Doubt | Should -Match 'type its letters, like EST, CST, MST, PST or UTC, or its name'
        Get-ParametersZoneText -Id 'Eastern Standard Time' | Should -Match '\AEastern Standard Time, \(UTC-05:00\) '
    }
}
