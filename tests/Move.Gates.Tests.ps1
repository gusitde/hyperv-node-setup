# Phase 5, the gates (Move/Gates.ps1): which nodes may be used, which of them can take a VM from here, the processors and the Windows
# builds of both sides, whether Azure Local's cloud layer runs on the cluster, and whether Active Directory lets a server act for the
# signed-in account. All reads: no changing command ever runs. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-UsableNodes and Get-NodeUnusableWhy: the nodes phase 5 may use' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'a cluster that is linked and set to Kerberos: every node is usable, nobody is left out' {
        $u = Get-HVEngNodes
        @($u.Usable).Name | Should -Be @('AZL-N1', 'AZL-N2', 'AZL-N3')
        @($u.Others).Count | Should -Be 0
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'a node that the cluster shows as Down is not usable, with the cluster own word' {
        Add-HVCluster -W $script:W -States @('0', '1', '0')
        Set-HVLinkDone -W $script:W
        $u = Get-HVEngNodes
        @($u.Usable).Name | Should -Be @('AZL-N1', 'AZL-N3')
        $u.Others[0].Name | Should -Be 'AZL-N2'
        $u.Others[0].Why | Should -Be 'the cluster shows it as Down'
    }
    It 'a node that is Paused or Joining is not usable' {
        Add-HVCluster -W $script:W -States @('2', '0', '3')
        Set-HVLinkDone -W $script:W
        $u = Get-HVEngNodes
        $told = @($u.Others | ForEach-Object { "$($_.Name): $($_.Why)" })
        $told | Should -Be @('AZL-N1: the cluster shows it as Paused', 'AZL-N3: the cluster shows it as Joining')
    }
    It 'a node that did not confirm that it is a node of the cluster (it refused the question) is not usable' {
        Set-HVNodeSays -W $script:W -Node 'AZL-N2' -Refuses
        $u = Get-HVEngNodes
        @($u.Others).Count | Should -Be 1
        $u.Others[0].Name | Should -Be 'AZL-N2'
        $u.Others[0].Why | Should -BeLike 'it did not confirm that it is a node of the cluster (*'
    }
    It 'the delegation that phase 2 sets is missing for a node: not usable, with the sentence of the missing delegation' {
        $script:W.AD['HV-NODE-01'].Targets = @($script:W.AD['HV-NODE-01'].Targets | Where-Object { "$_" -notmatch 'azl-n3' })
        $u = Get-HVEngNodes
        @($u.Usable).Name | Should -Be @('AZL-N1', 'AZL-N2')
        $u.Others[0].Name | Should -Be 'AZL-N3'
        $u.Others[0].Why | Should -BeLike 'constrained delegation from this host to AZL-N3 is missing (phase 2)*'
    }
    It 'a node whose settings cannot be read is not usable, and phase 5 never asks it again' {
        Mock Get-VMHost -ParameterFilter { "$ComputerName" -eq 'azl-n2.corp.example' } { throw "The WS-Management service cannot process the request.`nmore" }
        $u = Get-HVEngNodes
        $u.Others[0].Name | Should -Be 'AZL-N2'
        $u.Others[0].Why | Should -BeLike 'its settings could not be read (*'
    }
    It 'live migration off on a node: not usable (the settings carry a FAIL)' {
        $script:W.Nodes['azl-n1.corp.example'].Host.VirtualMachineMigrationEnabled = $false
        $u = Get-HVEngNodes
        $u.Others[0].Name | Should -Be 'AZL-N1'
        $u.Others[0].Why | Should -Be 'live migration is off there'
    }
    It 'a node that signs in with CredSSP is not usable, and the reason says it in the words of the move' {
        $script:W.Nodes['azl-n3.corp.example'].Host.VirtualMachineMigrationAuthenticationType = 'CredSSP'
        $u = Get-HVEngNodes
        @($u.Usable).Name | Should -Be @('AZL-N1', 'AZL-N2')
        $want = 'it signs in to live migration with CredSSP, not with Kerberos: a move that is started here cannot sign in there'
        $u.Others[0].Why | Should -Be $want
    }
    It 'a node that names no sign-in method is not usable either: only the word Kerberos passes' {
        $script:W.Nodes['azl-n1.corp.example'].Host.VirtualMachineMigrationAuthenticationType = ''
        $u = Get-HVEngNodes
        $u.Others[0].Name | Should -Be 'AZL-N1'
        $want = 'it signs in to live migration with no method that it names, not with Kerberos: a move that is started here cannot sign in there'
        $u.Others[0].Why | Should -Be $want
    }
    It 'a node with a closed move port is still usable (a source for flow I): the ports only decide whether it is a destination' {
        $script:W.Ports['azl-n2.corp.example:445'] = $false
        $u = Get-HVEngNodes
        @($u.Usable).Name | Should -Contain 'AZL-N2'
        @($u.Others).Count | Should -Be 0
    }
}

Describe 'Get-NodeDestinationWhy: a node takes a VM from here only when both its ports answer' {
    BeforeEach { Initialize-HVMoveTest; $script:W = $global:HVWorld }
    It 'both ports answer: no reason' {
        Get-NodeDestinationWhy -Node (Get-HVEngNodeRow 'azl-n1') | Should -Be ''
    }
    It '<Label>' -ForEach @(
        @{ Label = 'TCP 6600 closed'; Key = 'azl-n1.corp.example:6600'
            Want = 'it does not answer on TCP 6600 from this server: it cannot take a VM from here' }
        @{ Label = 'TCP 445 closed'; Key = 'azl-n1.corp.example:445'
            Want = 'it does not answer on TCP 445 from this server: it cannot take a VM from here' }
    ) {
        $script:W.Ports[$Key] = $false
        Get-NodeDestinationWhy -Node (Get-HVEngNodeRow 'azl-n1') | Should -Be $Want
    }
    It 'both closed: both are named' {
        $script:W.Ports['azl-n1.corp.example:6600'] = $false
        $script:W.Ports['azl-n1.corp.example:445'] = $false
        $want = 'it does not answer on TCP 6600 and 445 from this server: it cannot take a VM from here'
        Get-NodeDestinationWhy -Node (Get-HVEngNodeRow 'azl-n1') | Should -Be $want
    }
}

Describe 'Get-MoveProcessor, Get-MoveBuildGap and Get-MoveCloudSign' {
    BeforeEach { Initialize-HVMoveTest; $script:W = $global:HVWorld }
    It 'Get-MoveProcessor: the maker and the name of the processor of a node and of this server' {
        $n = Get-MoveProcessor -Fqdn 'azl-n1.corp.example'
        $n.Vendor | Should -Be 'GenuineIntel'
        $n.Id | Should -Be 'Intel64 Family 6 Model 85 Stepping 7'
        $n.Why | Should -Be ''
        $h = Get-MoveProcessor -Fqdn ''
        $h.Vendor | Should -Be 'GenuineIntel'
        $h.Id | Should -Be 'Intel64 Family 6 Model 143 Stepping 8'
    }
    It 'Get-MoveProcessor: a read that fails gives the first line, nothing else; a computer that names no processor says so' {
        $script:W.Nodes['azl-n1.corp.example'].CimFails = @{ Win32_Processor = "RPC unavailable`nmore" }
        $r = Get-MoveProcessor -Fqdn 'azl-n1.corp.example'
        $r.Why | Should -Be 'RPC unavailable'
        $r.Vendor | Should -Be ''
        Mock Get-CimInstance { @() }
        (Get-MoveProcessor -Fqdn '').Why | Should -Be 'Windows named no processor'
    }
    It 'Get-MoveBuildGap: this server runs the same build or a newer one: no gap' {
        Get-MoveBuildGap -Nodes @((Get-HVEngNodes).Usable) | Should -BeNullOrEmpty
        $script:W.HostBuild = '26100'
        Get-MoveBuildGap -Nodes @((Get-HVEngNodes).Usable) | Should -BeNullOrEmpty
    }
    It 'Get-MoveBuildGap: an older server names the usable node with the highest build above its own' {
        $script:W.HostBuild = '20348'
        $nodes = @((Get-HVEngNodes).Usable)
        $nodes[1].Facts.Build = '26100'
        $gap = Get-MoveBuildGap -Nodes $nodes
        $gap.Here | Should -Be '20348'
        $gap.Node | Should -Be 'AZL-N2'
        $gap.Build | Should -Be '26100'
    }
    It 'Get-MoveBuildGap: a build of this server that cannot be read is taken as older (older tools may not manage a newer cluster)' {
        $script:W.HostCimFails = @{ Win32_OperatingSystem = 'access denied' }
        $gap = Get-MoveBuildGap -Nodes @((Get-HVEngNodes).Usable)
        $gap.Here | Should -Be 'not read'
        $gap.Build | Should -Be '25398'
    }
    It 'Get-MoveBuildGap: nodes that name no build make no gap, whatever this server runs' {
        $script:W.HostBuild = '10000'
        $nodes = @((Get-HVEngNodes).Usable)
        foreach ($n in $nodes) { $n.Facts.Build = '' }
        Get-MoveBuildGap -Nodes $nodes | Should -BeNullOrEmpty
    }
    It 'Get-MoveCloudSign: no node has wssdagent: no' {
        $s = Get-MoveCloudSign -Nodes @((Get-HVEngNodes).Usable)
        $s.State | Should -Be 'no'
        @($s.Yes).Count + @($s.Unread).Count | Should -Be 0
    }
    It 'Get-MoveCloudSign: wssdagent on a node: yes, the node is named' {
        $script:W.Nodes['azl-n2.corp.example'].Wssd = $true
        $s = Get-MoveCloudSign -Nodes @((Get-HVEngNodes).Usable)
        $s.State | Should -Be 'yes'
        $s.Yes | Should -Be @('AZL-N2')
    }
    It 'Get-MoveCloudSign: a node whose services cannot be read counts as having the sign: unread, with the node and the line' {
        $script:W.Nodes['azl-n3.corp.example'].CimFails = @{ Win32_Service = "Access denied`nmore" }
        $s = Get-MoveCloudSign -Nodes @((Get-HVEngNodes).Usable)
        $s.State | Should -Be 'unread'
        $s.Unread | Should -Be @('AZL-N3: Access denied')
        @($s.Yes).Count | Should -Be 0
    }
    It 'Get-MoveCloudSign: a node that has it wins over a node that could not be read' {
        $script:W.Nodes['azl-n1.corp.example'].Wssd = $true
        $script:W.Nodes['azl-n3.corp.example'].CimFails = @{ Win32_Service = 'Access denied' }
        $s = Get-MoveCloudSign -Nodes @((Get-HVEngNodes).Usable)
        $s.State | Should -Be 'yes'
        @($s.Unread).Count | Should -Be 1
    }
}

Describe 'Get-MoveAccountBlock: Active Directory never lets a server act for some accounts' {
    BeforeEach { Initialize-HVMoveTest; $script:W = $global:HVWorld }
    It 'an ordinary administrator: no block and nothing unread' {
        $b = Get-MoveAccountBlock
        $b.Why | Should -Be ''
        $b.Unread | Should -Be ''
    }
    It 'a member of Protected Users (a group SID that ends in -525 in the token, nested groups are in the token): a block' {
        Set-HVMoveAccount -W $script:W -ProtectedUsers
        (Get-MoveAccountBlock).Why | Should -Be 'is a member of the group Protected Users'
    }
    It 'a SID that only looks like it is no block: -5250, a well known group, a SID of another shape' {
        $script:W.TokenSids = @('S-1-5-21-111-222-333-5250', 'S-1-5-32-525', 'S-1-5-21-111-525', 'S-1-5-21-111-222-333-513')
        (Get-MoveAccountBlock).Why | Should -Be ''
    }
    It 'the flag "sensitive and cannot be delegated": a block' {
        Set-HVMoveAccount -W $script:W -Sensitive
        (Get-MoveAccountBlock).Why | Should -Be "is marked 'sensitive and cannot be delegated'"
    }
    It 'a token that cannot be read and no flag: not a block, but unread, with the first line' {
        Set-HVMoveAccount -W $script:W -TokenFails "the token is gone`nmore"
        $b = Get-MoveAccountBlock
        $b.Why | Should -Be ''
        $b.Unread | Should -Be 'the token is gone'
    }
    It 'a flag that cannot be read and a token without Protected Users: unread, with the first line' {
        Set-HVMoveAccount -W $script:W -FlagFails 'the directory does not answer'
        $b = Get-MoveAccountBlock
        $b.Why | Should -Be ''
        $b.Unread | Should -Be 'the directory does not answer'
    }
    It 'a token that cannot be read but a flag that is set: it is a block all the same, and nothing is unread' {
        Set-HVMoveAccount -W $script:W -TokenFails 'the token is gone' -Sensitive
        $b = Get-MoveAccountBlock
        $b.Why | Should -Be "is marked 'sensitive and cannot be delegated'"
        $b.Unread | Should -Be ''
    }
    It 'both unreadable: the first one named is kept; no block' {
        Set-HVMoveAccount -W $script:W -TokenFails 'the token is gone' -FlagFails 'the directory does not answer'
        $b = Get-MoveAccountBlock
        $b.Why | Should -Be ''
        $b.Unread | Should -Be 'the token is gone'
    }
}
