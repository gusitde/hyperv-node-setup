# The sizing report (step 4), part 4: the findings of the Checks tab about the path between the cluster and this host: this
# host's readiness, the nodes, the delegation, the migration network in common, the account that scanned, the measured transfer.
# Ports that do not answer on a node are a WARN.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Report: the findings about the path' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        $script:Checks = { param($Data) return , @(Get-ReportChecks -Data $Data) }
        $script:Node = {
            param([string]$Name, $Over = @{})
            $n = @{ name = $Name; state = 'Up'; scanned = $true; port6600 = $true; port445 = $true; delegationTo = $true; delegationFrom = $true
                auth = 'Kerberos'; migrationOn = $true; anyNetwork = $true; networks = @() }
            foreach ($k in $Over.Keys) { $n[$k] = $Over[$k] }
            return $n
        }
        $script:Inbound = {
            param($Over = @{})
            $in = @{ migrationOn = $true; anyNetwork = $true; networks = @(); port6600 = 'open'; port445 = 'open' }
            foreach ($k in $Over.Keys) { $in[$k] = $Over[$k] }
            return $in
        }
    }

    Context 'this host takes a move in' {
        It 'live migration on and both ports open: PASS, on any network or on the networks it names' {
            $c = & $script:Checks (New-HVScanData -Inbound (& $script:Inbound))
            $f = (Find-HVScanCheck $c 'Path' 'This host accepts a move')[0]
            $f.level | Should -Be 'PASS'; $f.title | Should -Be 'This host accepts a move: live migration is on, TCP 6600 and 445 are let in'
            $f.detail | Should -Be 'It takes live migrations on any network.'
            $named = & $script:Inbound @{ anyNetwork = $false; networks = @('10.10.50.0/24', '10.10.60.0/24') }
            (Find-HVScanCheck (& $script:Checks (New-HVScanData -Inbound $named)) 'Path' 'accepts a move')[0].detail |
                Should -Be 'It takes live migrations on the network(s) 10.10.50.0/24, 10.10.60.0/24.'
        }
        It 'live migration off: FAIL, and no PASS' {
            $c = & $script:Checks (New-HVScanData -Inbound (& $script:Inbound @{ migrationOn = $false }))
            $f = (Find-HVScanCheck $c 'Path' 'Live migration is off on this host')[0]
            $f.level | Should -Be 'FAIL'; $f.detail | Should -Match 'task 1\.5'
            (Find-HVScanCheck $c 'Path' 'accepts a move').Count | Should -Be 0
        }
        It 'a port that is closed or blocked: FAIL naming the port and what was found' {
            $in = & $script:Inbound @{ port6600 = 'closed'; port445 = 'blocked' }
            $f = (Find-HVScanCheck (& $script:Checks (New-HVScanData -Inbound $in)) 'Path' 'firewall')[0]
            $f.level | Should -Be 'FAIL'; $f.title | Should -Be "This host's firewall does not let in TCP 6600 (closed) and TCP 445 (blocked)"
            $f.detail | Should -Match 'task 1\.3'
        }
        It 'one port closed: only that port is named' {
            $f = (Find-HVScanCheck (& $script:Checks (New-HVScanData -Inbound (& $script:Inbound @{ port445 = 'closed' }))) 'Path' 'firewall')[0]
            $f.title | Should -Be "This host's firewall does not let in TCP 445 (closed)"
        }
        It 'nothing known about this host''s inbound side: no finding about it' {
            $c = & $script:Checks (New-HVScanData)
            (Find-HVScanCheck $c 'Path' 'accepts a move|Live migration is off on this host|firewall').Count | Should -Be 0
        }
    }

    Context 'the nodes' {
        It 'closed ports on a node that is Up: WARN (a move back only); a node that is Down is not judged' {
            $n = @((& $script:Node 'N1' @{ port6600 = $false }), (& $script:Node 'N2' @{ state = 'Down'; scanned = $false; port445 = $false }))
            $f = (Find-HVScanCheck (& $script:Checks (New-HVScanData -Nodes $n)) 'Path' 'TCP 6600 or 445 does not answer on')[0]
            $f.level | Should -Be 'WARN'; $f.title | Should -Be 'TCP 6600 or 445 does not answer on N1 from this host'
            $f.detail | Should -Match 'only for a move from this host back to the cluster'
        }
        It 'the path: missing delegation FAIL, complete PASS; CredSSP WARN, Kerberos none; live migration off on a node FAIL' {
            $n = @((& $script:Node 'N1' @{ auth = 'CredSSP' }), (& $script:Node 'N2' @{ delegationTo = $false }),
                (& $script:Node 'N3' @{ migrationOn = $false }))
            $c = & $script:Checks (New-HVScanData -Nodes $n)
            (Find-HVScanCheck $c 'Path' 'delegation is not complete for N2')[0].level | Should -Be 'FAIL'
            (Find-HVScanCheck $c 'Path' 'signs in with CredSSP on N1$')[0].level | Should -Be 'WARN'
            (Find-HVScanCheck $c 'Path' 'Live migration is off on N3')[0].level | Should -Be 'FAIL'
            $ok = & $script:Checks (New-HVScanData -Nodes @(& $script:Node 'N1'))
            (Find-HVScanCheck $ok 'Path' 'set both ways for every node')[0].level | Should -Be 'PASS'
        }
        It 'a node that was not read (no sign-in method) is not judged for live migration or CredSSP' {
            $c = & $script:Checks (New-HVScanData -Nodes @(& $script:Node 'N1' @{ auth = ''; migrationOn = $false }))
            (Find-HVScanCheck $c 'Path' 'Live migration is off on|CredSSP').Count | Should -Be 0
        }
        It 'delegation missing in the other direction is just as open' {
            $c = & $script:Checks (New-HVScanData -Nodes @(& $script:Node 'N1' @{ delegationFrom = $false }))
            (Find-HVScanCheck $c 'Path' 'delegation is not complete for N1')[0].level | Should -Be 'FAIL'
        }
        # S-EDIT-2 The report asks for no delegation where no move uses it.
        # Given a cluster of the other edition of Windows, without a delegation, with CredSSP on its node N1 and with its node N2
        # down; When the findings of the report are made; Then the delegation is one PASS that says it is not needed, and there is
        # no finding about a missing delegation or about CredSSP; So that nobody sets up step 2 for moves that go by copy; As
        # measured by the findings of the area Path.
        It 'S-EDIT-2: two editions of Windows: the delegation is not needed, and CredSSP is no finding' {
            $n = @((& $script:Node 'N1' @{ twoEditions = $true; delegationTo = $false; delegationFrom = $false; auth = 'CredSSP' }),
                (& $script:Node 'N2' @{ state = 'Down'; scanned = $false; auth = ''; delegationTo = $false; delegationFrom = $false }))
            $c = & $script:Checks (New-HVScanData -Nodes $n)
            $f = @(Find-HVScanCheck $c 'Path' 'delegation')
            $f.Count | Should -Be 1
            $f[0].level | Should -Be 'PASS'; $f[0].title | Should -Be 'Constrained delegation is not needed: VMs move by copy'
            $f[0].detail | Should -Match 'two editions of Windows.+by copy.+Step 2 is not needed'
            (Find-HVScanCheck $c 'Path' 'CredSSP').Count | Should -Be 0
        }
    }
}
