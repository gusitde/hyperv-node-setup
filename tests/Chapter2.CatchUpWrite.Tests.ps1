# The catch-up (letter C): the values that it writes, the servers next to each other, the marks of the steps, and what the steps after it do
# with the values. Each test says what must hold. The world is Helpers/Extra.CatchUp.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll {
    $names = 'HVWho', 'HVJoin', 'HVAcross', 'HVCatchUp', 'HVGuard', 'HVServers', 'HVServerReads', 'HVIdrac', 'HVInstall', 'HVNew', 'HVPlan'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The catch-up: values that the catch-up writes' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
        # The new cluster runs on the hardware that the plan calls AZN-02; the person gave it the name and the address of the first server.
        function script:Set-CuOtherHardware {
            param([string]$Name = 'AZN-01', [string]$Tag = 'ABC1232', [string]$Address = '10.10.50.11')
            $global:HVJoin.Base.Nodes = @(@{ Name = $Name; State = 'Up'; Model = 'Server R1'; Serial = $Tag })
            $global:HVJoin.Of = @{ 'AZL-N1' = 'AZL-OLD'; $Name = 'AZL-REAL' }
            $global:HVCatchUp.Address = @{ $Name = $Address }
            $global:HVCatchUp.Old = [ordered]@{ 'AZL-N1' = 'ABC1231'; 'AZL-N2' = 'ABC1232' }
        }
        function script:Get-CuServerTexts {
            $servers = @((Read-ChapterTwoParameters).servers)
            return (@($servers | ForEach-Object { "$($_.name) $($_.serviceTag) $($_.address)" }) -join ', ')
        }
    }

    # Given a real server that has the name, and the address, that the plan gives to other hardware; When the values are taken over; Then no
    # two servers of the file have one name or one address, or the task says so (the rules of task 9.3 refuse such a file).
    It 'S-CATCH-57: no two servers of the file have one name or one address after the catch-up' {
        Set-CuOtherHardware
        Invoke-HVCatchUp | Should -Be 0
        $servers = @((Read-ChapterTwoParameters).servers)
        $twice = @(@($servers | Group-Object name) + @($servers | Group-Object address) | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
        ($twice -join ' and ') | Should -Be '' -Because "the file holds $(Get-CuServerTexts)"
    }

    # The same with a real name of its own, whose address is the one that the plan gives to a server that joins later.
    It 'S-CATCH-58: the address of a server that runs is not left with a planned server that joins later' {
        Set-CuOtherHardware -Name 'REAL-01' -Tag 'ABC1231' -Address '10.10.50.12'
        Invoke-HVCatchUp | Should -Be 0
        $servers = @((Read-ChapterTwoParameters).servers)
        $twice = @($servers | Group-Object address | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
        ($twice -join ' and ') | Should -Be '' -Because "the file holds $(Get-CuServerTexts), and the task said: $(Get-HVCatchUpSaid 'checked')"
    }

    # Given an agent of Azure Arc that says neither the tenant nor the subscription, and a network without DNS servers: the read did not
    # fail, and its answer is empty; Then the values that stay as planned are named (S-CATCH-21).
    It 'S-CATCH-59: a value that was read as empty and stays as planned is named' {
        $global:HVJoin.Azure.Tenant = ''
        $global:HVJoin.Azure.Subscription = ''
        $global:HVJoin.Network.Dns = @()
        $null = Invoke-HVCatchUp
        $said = Get-HVCatchUpSaid 'Not read'
        $said | Should -Match 'the subscription'
        $said | Should -Match 'the DNS servers'
    }

    # Given a cluster whose name lies in a container of the directory, which is no unit; Then the planned unit, which is not there, is named
    # as one that stays unread.
    It 'S-CATCH-60: the planned unit is named when the name of the cluster lies in no unit' {
        $global:HVJoin.Known = @(@{ Name = 'AZL-OLD'; Place = 'OU=Old,DC=corp,DC=example' }, @{ Name = 'AZL-REAL'; Place = 'CN=Computers,DC=corp,DC=example' })
        $null = Invoke-HVCatchUp
        "$((Read-ChapterTwoParameters).cluster.unitPath)" | Should -Be 'OU=AZL-NEW,OU=Servers,DC=corp,DC=example' -Because 'nobody read another one'
        Get-HVCatchUpSaid 'Not read' | Should -Match 'the name of the unit'
    }

    # Given the only server of the cluster, which holds the cluster's own address beside its own on one interface; When its network is read;
    # Then the address of the server is not the one of the cluster.
    It 'S-CATCH-61: the address of a server is not the one of the cluster that it carries' {
        function global:Get-NetIntent { [CmdletBinding()] param() }
        Mock Get-NetIntent { }
        Mock Get-ClusterResource { foreach ($type in 'IP Address', 'Virtual Machine') { [pscustomobject]@{ Name = $type; ResourceType = $type } } }
        Mock Get-ClusterParameter { [pscustomobject]@{ Name = 'Address'; Value = '10.10.50.90' } }
        Mock Get-NetRoute { [pscustomobject]@{ InterfaceIndex = 7; NextHop = '10.10.50.1'; RouteMetric = 0 } }
        Mock Get-DnsClientServerAddress { [pscustomobject]@{ ServerAddresses = @('10.10.50.2') } }
        Mock Get-NetIPAddress { foreach ($ip in '10.10.50.90', '10.10.50.81') { [pscustomobject]@{ IPAddress = $ip; PrefixLength = 24 } } }
        $file = [System.IO.File]::ReadAllText((Join-Path $script:C2Root 'Cluster/Read.ps1'))
        $one = @($file -split '(?m)^function ' | Where-Object { $_ -match '\AGet-ChapterTwoClusterNetwork ' })[0]
        $text = [regex]::Match($one, '(?s)\$read = \{(.*?)\r?\n    \}\r?\n').Groups[1].Value
        $facts = & ([scriptblock]::Create($text))
        $global:HVCatchUp.Address['REAL-01'] = $facts.Address
        $null = Invoke-HVCatchUp
        "$(@((Read-ChapterTwoParameters).servers)[0].address)" |
            Should -Be '10.10.50.81' -Because "the address of the cluster is $($global:HVCatchUp.More.Address)"
    }

    # Given step 14 that ran after the catch-up for the server that joins next, and failed; When C is run again and answered yes; Then the
    # first page does not say of step 14 that it is done; that run finds nothing to take over, so it asks nothing and writes nothing.
    It 'S-CATCH-62: a step 14 that failed for the next server does not become done by a later catch-up' {
        $null = Invoke-HVCatchUp
        Save-PhaseResult -Phase 14 -Code 3
        $was = Get-PhaseStateText -State (Read-PhaseState) -Phase 14
        Invoke-HVCatchUp | Should -Be 0
        (Get-HVConsoleMatch '^  CU\.5  .* SKIP ').Count | Should -Be 1 -Because 'only the first run had something to write'
        "$was -> $(Get-PhaseStateText -State (Read-PhaseState) -Phase 14)" | Should -Not -Match '-> done without this wizard'
    }
}

Describe 'The catch-up: where the advice of the catch-up leads' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVCatchUp
        Install-HVCatchUpMocks
        Set-HVChkWorld
        Install-HVChkMocks -Tools $script:ChapterTwoTools
        $global:HVPlan.Computers = @('AZL-REAL', 'REAL-01')
        $global:HVPlan.Answers['10.10.50.81'] = 'a ping'
    }

    # Given a cluster that the catch-up noted as formed, and task 9.2 done as the page advises (the range is answered again); When task 9.3,
    # which follows it in the same step, reads the parameters; Then it does not advise another name for the cluster that runs.
    It 'S-CATCH-63: after the advice "task 9.2 asks it again", task 9.3 does not advise another name for the cluster that runs' {
        $null = Invoke-HVCatchUp
        Get-HVCatchUpText | Should -Match 'task 9\.2 asks it then\.'
        $network = (Read-ChapterTwoParameters).network
        $out = [ordered]@{}
        foreach ($p in $network.PSObject.Properties) { $out[$p.Name] = $p.Value }
        $out.servicesFirst = '10.10.50.90'; $out.servicesLast = '10.10.50.95'
        $out.storageThroughSwitches = $true; $out.storageVlans = @(711, 712)
        Save-ChapterTwoParameters -Sections ([ordered]@{ network = $out })
        Get-CheckStepLeftOut | Should -Be 'AZL-REAL is formed: its names and its addresses are taken by itself. Task 18.2 checks a server that joins it'
    }
}

Describe 'The catch-up: guard when the name of the plan changes after the catch-up' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVGuard
        Set-HVGuardServer -Number 1
        Install-HVServerMocks
        Install-HVGuardWorld
    }

    # Given the cluster AZL-NEW, noted as formed, with its only server AZN-01; When the name of the cluster in the plan is another one
    # afterwards (task 9.3 advises that); Then steps 13 and 14 still refuse that server: it carries the cluster that is noted as formed.
    It 'S-CATCH-64: a server of the cluster that is noted as formed is refused also when the plan names another cluster now' {
        Save-ChapterTwoParameters -Sections ([ordered]@{ formed = [ordered]@{ cluster = 'AZL-NEW'; at = '2026-12-23 10:00 UTC'; by = 'the catch-up' } })
        (Get-ServerGuard -Tag 'ABC1231' -Name 'AZN-01').Stop | Should -Match 'is a node of the new cluster AZL-NEW' -Because 'the guard knows it before'
        $cluster = [ordered]@{}
        foreach ($p in (Read-ChapterTwoParameters).cluster.PSObject.Properties) { $cluster[$p.Name] = $p.Value }
        $cluster.name = 'AZL-NEXT'
        Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $cluster })
        $global:HVGuard.There = $false
        (Get-ServerGuard -Tag 'ABC1231' -Name 'AZN-01').Stop | Should -Not -BeNullOrEmpty
    }
}
