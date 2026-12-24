# The catch-up (letter C): the scripts that it runs on a server, given to stand-ins of the commands that they call, and what steps 13 and 14
# do with a server that the catch-up left without a name or an address. No server is reached. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVServers', 'HVServerReads', 'HVParameters'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The catch-up: what its reads ask of a server' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Mock Get-ChapterTwoFromNode { & $Script }
        $global:HVParameters = @{ 'Cloud Witness.AccountName' = 'azlwitness'; 'Cluster IP Address.Address' = '10.10.50.90'
            'Address of FILES.Address' = '10.10.50.95'; 'Virtual Machine APP-VM-01.VmID' = '11111111-1111-4111-8111-111111111111'
            'Virtual Machine PAYROLL.VmID' = '22222222-2222-4222-8222-222222222222' }
        Mock Get-ClusterResource { foreach ($one in $script:Parts) { [pscustomobject]@{ Name = $one[0]; ResourceType = $one[1]; OwnerGroup = $one[2] } } }
        Mock Get-ClusterParameter {
            if (-not $global:HVParameters.Contains("$($InputObject.Name).$Name")) { throw "$($InputObject.Name) has no $Name" }
            [pscustomobject]@{ Name = $Name; Value = $global:HVParameters["$($InputObject.Name).$Name"] }
        }
    }

    # Given a cluster with a witness in Azure, an address of its own, and a role with another address that comes first in the list; When the
    # catch-up reads its extras; Then the account of the witness, the address of the cluster itself, and the source of the time are read;
    # and a cluster without that witness has none; So that no address of a role is taken for the one of the cluster; As measured by what
    # the script returns.
    It 'S-CATCH-88: the read of the new cluster finds its witness, its own address and its time servers' {
        $script:Parts = @(@('Address of FILES', 'IP Address', 'FILES'), @('Cluster IP Address', 'IP Address', 'Cluster Group'),
            @('Cloud Witness', 'Cloud Witness', 'Cluster Group'), @('Cluster Name', 'Network Name', 'Cluster Group'))
        Mock Get-ClusterGroup {
            foreach ($g in @('FILES', 'FileServer'), @('Cluster Group', 'Cluster')) { [pscustomobject]@{ Name = $g[0]; GroupType = $g[1] } }
        }
        $clock = [pscustomobject]@{ Type = 'NTP'; NtpServer = 'time.example,0x8 clock.example,0x9' }
        Mock Get-ItemProperty { $clock } -ParameterFilter { "$LiteralPath" -like '*W32Time*' }
        $more = Get-CatchUpMore -Node 'REAL-01'
        "$($more.Witness)|$($more.Address)|$($more.TimeType)" | Should -Be 'azlwitness|10.10.50.90|NTP'
        @(Get-CatchUpTimeServers -More $more) | Should -Be @('time.example', 'clock.example')
        $script:Parts = @($script:Parts[0], $script:Parts[1])
        (Get-CatchUpMore -Node 'REAL-01').Witness | Should -Be ''
    }

    # Given a cluster with a role of a VM that runs, one whose role failed, the configuration of a VM and the cluster itself; When the
    # catch-up reads the roles of its VMs; Then each VM is named once, with its id and the state and the server of its role; So that a VM
    # that no server shows is found by its role; As measured by what the script returns.
    It 'S-CATCH-89: the read of the old cluster finds the role of every VM, with its state and its server' {
        $script:Parts = @(@('Virtual Machine APP-VM-01', 'Virtual Machine', 'APP-VM-01'), @('Virtual Machine PAYROLL', 'Virtual Machine', 'PAYROLL-01'),
            @('Virtual Machine Configuration APP-VM-01', 'Virtual Machine Configuration', 'APP-VM-01'), @('Cluster Name', 'Network Name', 'Cluster Group'))
        Mock Get-ClusterGroup {
            foreach ($g in @('APP-VM-01', 'Online', 'AZL-N1'), @('PAYROLL-01', 'Failed', 'AZL-N2'), @('Cluster Group', 'Online', 'AZL-N1')) {
                [pscustomobject]@{ Name = $g[0]; State = $g[1]; OwnerNode = $g[2] }
            }
        }
        @(Get-CatchUpRoleVms -Node 'AZL-N1' | ForEach-Object { "$($_.Role) $($_.State) $($_.Owner) $($_.Id)" }) | Should -Be @(
            'APP-VM-01 Online AZL-N1 11111111-1111-4111-8111-111111111111', 'PAYROLL-01 Failed AZL-N2 22222222-2222-4222-8222-222222222222')
    }
}

Describe 'Steps 13 and 14: a server of the plan without its name or its address' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 2
        Set-HVIdrac
        Install-HVIdracMocks
        Set-HVServers
        Install-HVServerMocks
    }

    # Given a plan in which a real server has taken the name, or the address, of a server that joins later, so that it stands open there;
    # When that server is chosen in task 13.1 or 14.1; Then the task fails and says what the plan lacks and which task asks it, and nothing is
    # read of the server or its iDRAC; So that no server is prepared or installed with an empty name or without an address; As measured by
    # the row, the reads and the questions to the iDRAC.
    It 'S-CATCH-90: a server without its planned <Lacks> is not prepared or installed' -ForEach @(
        @{ Lacks = 'name'; Said = 'no name' }, @{ Lacks = 'address'; Said = 'no address' }, @{ Lacks = 'name,address'; Said = 'no name and no address' }
    ) {
        $servers = @((Read-ChapterTwoParameters).servers)
        foreach ($key in $Lacks -split ',') { $servers[1].$key = '' }
        Save-ChapterTwoParameters -Sections ([ordered]@{ servers = $servers })
        foreach ($key in 13, 14) {
            $global:HVAnswers.Clear()
            $row = @((Invoke-HVEntryRun -Key $key -Ids "$key.1" -Answers '2').Rows)[0]
            $want = "\AFAIL: .*the parameters have $Said for the server with the service tag ABC1232: task 9\.2 asks it"
            "$($row.Result): $($row.Detail)" | Should -Match $want -Because "step $key"
        }
        $global:HVServerReads.Count | Should -Be 0
        $global:HVIdrac.Asked.Count | Should -Be 0
    }
}
