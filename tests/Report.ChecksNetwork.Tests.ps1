# The sizing report (phase 4), part 5: two findings of the path. Add-ReportNetworkCheck: a WARN "No migration network in common
# with ..." only when this host AND the node both name their networks and share none. The account that scanned: meta.accountBlock
# gives a WARN when the delegation is complete.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Report: the migration network in common and the account that scanned' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        $script:Node = {
            param([string]$Name, $Over = @{})
            $n = @{ name = $Name; state = 'Up'; scanned = $true; port6600 = $true; port445 = $true; delegationTo = $true; delegationFrom = $true
                auth = 'Kerberos'; migrationOn = $true; anyNetwork = $false; networks = @('10.20.0.0/24') }
            foreach ($k in $Over.Keys) { $n[$k] = $Over[$k] }
            return $n
        }
        $script:Inbound = {
            param($Over = @{})
            $in = @{ migrationOn = $true; anyNetwork = $false; networks = @('10.10.50.0/24'); port6600 = 'open'; port445 = 'open' }
            foreach ($k in $Over.Keys) { $in[$k] = $Over[$k] }
            return $in
        }
        $script:Net = {
            param($Nodes, $In = (& $script:Inbound))
            $checks = New-Object System.Collections.ArrayList
            Add-ReportNetworkCheck -Checks $checks -Data (New-HVScanData -Nodes $Nodes -Inbound $In)
            return , @($checks.ToArray())
        }
    }

    Context 'Add-ReportNetworkCheck' {
        It 'this host and the node both name their networks and share none: a WARN naming the node' {
            $c = & $script:Net @(& $script:Node 'N1')
            $c.Count | Should -Be 1
            $c[0].level | Should -Be 'WARN'; $c[0].area | Should -Be 'Path'; $c[0].title | Should -Be 'No migration network in common with N1'
            $c[0].detail | Should -Match 'This host takes live migrations on 10\.10\.50\.0/24 only, and these nodes send theirs on other networks'
            $c[0].detail | Should -Match 'the setting MigrationNetwork'
        }
        It 'the networks of this host are all listed in the detail' {
            $in = & $script:Inbound @{ networks = @('10.10.50.0/24', '10.10.60.0/24') }
            (& $script:Net @(& $script:Node 'N1') $in)[0].detail | Should -Match 'on 10\.10\.50\.0/24, 10\.10\.60\.0/24 only'
        }
        It 'one network in common: no finding' {
            (& $script:Net @(& $script:Node 'N1' @{ networks = @('10.20.0.0/24', '10.10.50.0/24') })).Count | Should -Be 0
        }
        It 'this host takes any network: no finding, whatever the node names' {
            (& $script:Net @(& $script:Node 'N1') (& $script:Inbound @{ anyNetwork = $true })).Count | Should -Be 0
        }
        It 'the node takes any network: no finding, a side that takes any cannot be judged' {
            (& $script:Net @(& $script:Node 'N1' @{ anyNetwork = $true; networks = @() })).Count | Should -Be 0
            (& $script:Net @(& $script:Node 'N1' @{ anyNetwork = $true; networks = @('10.20.0.0/24') })).Count | Should -Be 0
        }
        It 'this host names no network at all: no finding' {
            (& $script:Net @(& $script:Node 'N1') (& $script:Inbound @{ networks = @() })).Count | Should -Be 0
        }
        It 'the node names no network although it does not take any: no finding' {
            (& $script:Net @(& $script:Node 'N1' @{ networks = @() })).Count | Should -Be 0
        }
        It 'a node that was not scanned, or not read (no sign-in method): not judged' {
            (& $script:Net @(& $script:Node 'N1' @{ scanned = $false })).Count | Should -Be 0
            (& $script:Net @(& $script:Node 'N1' @{ auth = '' })).Count | Should -Be 0
        }
        It 'two nodes apart and one that shares: the two are named, in the order of the nodes' {
            $nodes = @((& $script:Node 'N1'), (& $script:Node 'N2' @{ networks = @('10.10.50.0/24') }),
                (& $script:Node 'N3' @{ networks = @('172.16.0.0/16') }))
            (& $script:Net $nodes)[0].title | Should -Be 'No migration network in common with N1, N3'
        }
        It 'without the inbound facts of this host: no finding' {
            $checks = New-Object System.Collections.ArrayList
            Add-ReportNetworkCheck -Checks $checks -Data (New-HVScanData -Nodes @(& $script:Node 'N1'))
            $checks.Count | Should -Be 0
        }
        It 'the finding is part of the report: Get-ReportChecks has it once' {
            $data = New-HVScanData -Nodes @(& $script:Node 'N1') -Inbound (& $script:Inbound)
            @(Get-ReportChecks -Data $data | Where-Object { $_.title -match '^No migration network in common' }).Count | Should -Be 1
        }
    }

    Context 'the account that scanned' {
        BeforeEach {
            $script:Delegation = {
                param($Block, [bool]$Complete = $true)
                $n = & $script:Node 'N1' @{ delegationTo = $Complete }
                $data = New-HVScanData -Nodes @($n) -Meta @{ account = 'CORP\svc-move'; accountBlock = $Block }
                return , @(Get-ReportChecks -Data $data)
            }
        }
        It 'an account that Active Directory never lets a server act for: a WARN after the delegation PASS' {
            $c = & $script:Delegation 'is marked "Account is sensitive and cannot be delegated"'
            $f = (Find-HVScanCheck $c 'Path' 'The account that scanned')[0]
            $f.level | Should -Be 'WARN'
            $f.title | Should -Be 'The account that scanned (CORP\svc-move) is marked "Account is sensitive and cannot be delegated"'
            $f.detail | Should -Match 'Start the moves while signed in on the source node, or with another administrator account'
            (Find-HVScanCheck $c 'Path' 'set both ways for every node')[0].level | Should -Be 'PASS'
        }
        It 'no block: no finding about the account' {
            (Find-HVScanCheck (& $script:Delegation '') 'Path' 'The account that scanned').Count | Should -Be 0
        }
        It 'the delegation is not complete: that is said first and the account finding is not made' {
            $c = & $script:Delegation 'is in the group Protected Users' $false
            (Find-HVScanCheck $c 'Path' 'delegation is not complete')[0].level | Should -Be 'FAIL'
            (Find-HVScanCheck $c 'Path' 'The account that scanned').Count | Should -Be 0
        }
    }
}
