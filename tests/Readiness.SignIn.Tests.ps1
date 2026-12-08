# The readiness list with a cluster (Readiness/SignIn.ps1, Readiness/Readiness.ps1, Cluster/Plan.ps1): check 10 "Sign-in"
# reads the link with the cluster (PASS, WARN, FAIL; the FAIL texts name phase 2), and one row per node follows.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Add-ReadinessClusterSignInRow' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Cfg = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' }
        $script:Got = New-Object System.Collections.ArrayList
        $got = $script:Got
        $script:Add = { param($check, $result, $detail) [void]$got.Add(@($check, $result, $detail)) }.GetNewClosure()
    }

    It 'PASS when the delegation is complete' {
        Set-HVLinkDone -W $global:HVWorld
        $link = Get-ClusterLink -Cfg $script:Cfg -Running $true
        Add-ReadinessClusterSignInRow -Cfg $script:Cfg -Link $link -Add $script:Add
        $script:Got.Count | Should -Be 1
        $script:Got[0][0] | Should -Be 'Sign-in'
        $script:Got[0][1] | Should -Be 'PASS'
        $script:Got[0][2] | Should -Be 'Kerberos; constrained delegation from this host to all 3 node(s) of AZL-OLD (any authentication protocol)'
    }
    It 'WARN when it is complete but the signed-in account can never be delegated: the reason of Get-AccountDelegationBlock' {
        Set-HVLinkDone -W $global:HVWorld
        $global:HVDelegationBlock = "is marked 'sensitive and cannot be delegated'"
        $link = Get-ClusterLink -Cfg $script:Cfg -Running $true
        Add-ReadinessClusterSignInRow -Cfg $script:Cfg -Link $link -Add $script:Add
        $script:Got[0][1] | Should -Be 'WARN'
        $script:Got[0][2] | Should -Be ("Kerberos; constrained delegation from this host to all 3 node(s) of AZL-OLD is set, but the account CORP\hvadmin " +
            "is marked 'sensitive and cannot be delegated': a move that it starts from a third computer fails to sign in")
    }
    It 'FAIL naming the nodes and phase 2 when the delegation from this host is missing for some nodes' {
        Set-HVLinkDone -W $global:HVWorld
        $kept = @($global:HVWorld.AD['HV-NODE-01'].Targets | Where-Object { $_ -notlike '*azl-n2*' })
        $global:HVWorld.AD['HV-NODE-01'].Targets = $kept
        $link = Get-ClusterLink -Cfg $script:Cfg -Running $true
        Add-ReadinessClusterSignInRow -Cfg $script:Cfg -Link $link -Add $script:Add
        $script:Got[0][1] | Should -Be 'FAIL'
        $script:Got[0][2] | Should -Be 'Kerberos; constrained delegation from this host is missing for AZL-N2 (phase 2 sets it)'
    }
    It 'FAIL naming phase 2 when only the flag of this host is missing, and a block on the account does not turn it into a WARN' {
        Set-HVLinkDone -W $global:HVWorld
        $global:HVWorld.AD['HV-NODE-01'].Uac = [int64]4096
        $global:HVDelegationBlock = 'is a member of the group Protected Users'
        $link = Get-ClusterLink -Cfg $script:Cfg -Running $true
        Add-ReadinessClusterSignInRow -Cfg $script:Cfg -Link $link -Add $script:Add
        $script:Got[0][1] | Should -Be 'FAIL'
        $script:Got[0][2] | Should -Be ("Kerberos; this host is delegated with 'Kerberos only': live migration needs 'any authentication protocol' " +
            '(phase 2 sets it)')
    }
    It 'WARN when the cluster could not be read: the reason is the link error' {
        $link = @{ Error = "'AZL-OLD' was not found in DNS or Active Directory." }
        Add-ReadinessClusterSignInRow -Cfg $script:Cfg -Link $link -Add $script:Add
        $script:Got[0][1] | Should -Be 'WARN'
        $script:Got[0][2] | Should -Be "Kerberos; the cluster AZL-OLD could not be checked: 'AZL-OLD' was not found in DNS or Active Directory."
    }
}

Describe 'Get-ReadinessReport with a cluster' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Cfg2 = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24' }
    }

    It 'the link finished: check 10 PASS, then one PASS row per node (15 rows)' {
        Set-HVLinkDone -W $global:HVWorld
        $rows = @(Get-ReadinessReport $script:Cfg2)
        $rows.Count | Should -Be 15
        $rows[9].Result | Should -Be 'PASS'
        $rows[9].Detail | Should -Be 'Kerberos; constrained delegation from this host to all 3 node(s) of AZL-OLD (any authentication protocol)'
        @($rows[12..14] | ForEach-Object Check) | Should -Be @('Node AZL-N1', 'Node AZL-N2', 'Node AZL-N3')
        @($rows[12..14] | ForEach-Object Result | Sort-Object -Unique) | Should -Be @('PASS')
        $rows[12].Detail | Should -Be 'up, TCP 6600 and 445 open, delegation both ways, live migration on with Kerberos, switch and version 10.0 present'
        @($rows | ForEach-Object No) | Should -Be (1..15)
    }
    It 'with a block on the account the finished link is a WARN in check 10 and the node rows stay PASS' {
        Set-HVLinkDone -W $global:HVWorld
        $global:HVDelegationBlock = 'is a member of the group Protected Users'
        $rows = @(Get-ReadinessReport $script:Cfg2)
        $rows[9].Result | Should -Be 'WARN'
        $rows[9].Detail | Should -Match 'is set, but the account CORP\\hvadmin is a member of the group Protected Users: a move that it starts'
        @($rows[12..14] | ForEach-Object Result | Sort-Object -Unique) | Should -Be @('PASS')
    }
    It 'delegation missing for some nodes: check 10 FAIL naming them; the flag missing alone: FAIL; and the node rows FAIL' {
        $rows = @(Get-ReadinessReport $script:Cfg2)
        $rows[9].Result | Should -Be 'FAIL'
        $rows[9].Detail | Should -Match 'constrained delegation from this host is missing for AZL-N1, AZL-N2, AZL-N3 \(phase 2 sets it\)'
        $rows[12].Result | Should -Be 'FAIL'
        $rows[12].Detail | Should -Match 'constrained delegation from AZL-N1 to this host is missing \(phase 2\)'
        Set-HVLinkDone -W $global:HVWorld
        $global:HVWorld.AD['HV-NODE-01'].Uac = [int64]4096
        $r2 = @(Get-ReadinessReport $script:Cfg2)
        $r2[9].Result | Should -Be 'FAIL'
        $r2[9].Detail | Should -Match "this host is delegated with 'Kerberos only'"
        $r2[9].Detail | Should -Match '\(phase 2 sets it\)$'
    }
    It 'a cluster that cannot be checked: check 10 WARN and no node rows (12 rows)' {
        $global:HVWorld.ClusterResult = @{ Error = "'AZL-OLD' was not found in DNS or Active Directory."; Name = ''; Fqdn = ''; Domain = ''; Nodes = @() }
        $rows = @(Get-ReadinessReport $script:Cfg2)
        $rows.Count | Should -Be 12
        $rows[9].Result | Should -Be 'WARN'
        $rows[9].Detail | Should -Be "Kerberos; the cluster AZL-OLD could not be checked: 'AZL-OLD' was not found in DNS or Active Directory."
    }
    It 'without ClusterName the 12 rows are unchanged and the WARN of check 10 says that phase 2 sets it' {
        $global:HVWorld.Delegation = @{ Known = $true; Targets = @() }
        $rows = @(Get-ReadinessReport (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }))
        $rows.Count | Should -Be 12
        $rows[9].Result | Should -Be 'WARN'
        $rows[9].Detail | Should -Match 'Phase 2 sets it for the cluster you name there\.$'
        Get-HVCallCount 'Find-Cluster' | Should -Be 0
    }
}

Describe 'Get-ReadinessReport: the node rows' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld -States @('0', '1', '0')
        Set-HVLinkDone -W $global:HVWorld
        $script:Cfg2 = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24' }
    }

    It 'Down is WARN "not checked"; a closed port is only a WARN (it matters for a move back); settings that could not be read are WARN' {
        $global:HVWorld.Ports['azl-n1.corp.example:445'] = $false
        $rows = @(Get-ReadinessReport $script:Cfg2)
        $rows[13].Result | Should -Be 'WARN'
        $rows[13].Detail | Should -Be 'Down: not checked'
        $rows[12].Result | Should -Be 'WARN'
        $rows[12].Detail | Should -Be 'TCP 445 does not answer from this host (matters for a move back to the cluster)'
    }
    It 'live migration off is a FAIL and a warn is appended to it; sign-in other than Kerberos and a closed 6600 are warns' {
        $global:HVWorld.Nodes['azl-n3.corp.example'].Host.VirtualMachineMigrationEnabled = $false
        $global:HVWorld.Nodes['azl-n3.corp.example'].Switches = @('Other')
        $rows = @(Get-ReadinessReport $script:Cfg2)
        $rows[14].Result | Should -Be 'FAIL'
        $rows[14].Detail | Should -Be "live migration is off there; no switch named 'ExtSwitch' there"
        $global:HVWorld.Ports['azl-n3.corp.example:6600'] = $false
        $global:HVWorld.Nodes['azl-n3.corp.example'].Host.VirtualMachineMigrationAuthenticationType = 'CredSSP'
        $r2 = @(Get-ReadinessReport $script:Cfg2)
        $r2[14].Result | Should -Be 'FAIL'
        $r2[14].Detail | Should -Be ('live migration is off there; TCP 6600 does not answer from this host (matters for a move back to the cluster); ' +
            "sign-in CredSSP there (a move started from elsewhere needs Kerberos); no switch named 'ExtSwitch' there")
    }
    It 'a node whose settings could not be read: WARN with the reason' {
        Mock Get-VMHost { throw 'Access is denied' } -ParameterFilter { $ComputerName -eq 'azl-n3.corp.example' }
        $rows = @(Get-ReadinessReport $script:Cfg2)
        $rows[14].Result | Should -Be 'WARN'
        $rows[14].Detail | Should -Be 'its settings could not be read (Access is denied)'
    }
}

Describe 'Get-ReadinessReport: every node of the link was asked itself' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVLinkDone -W $global:HVWorld
        $script:Cfg2 = New-HVCfg -Extra @{ ClusterName = 'AZL-OLD'; MigrationNetwork = '10.10.50.0/24' }
    }

    It 'a node that could not be asked and lacks the delegation: check 10 names it, and its own row is a FAIL that names phase 2' {
        $W = $global:HVWorld
        $W.AD['HV-NODE-01'].Targets = @($W.AD['HV-NODE-01'].Targets | Where-Object { $_ -notmatch '(?i)azl-n2' })
        $W.AD['AZL-N2'].Targets = @()
        Set-HVNodeUnasked -W $W -Node 'AZL-N2' -Kind 'Refused'
        $rows = @(Get-ReadinessReport $script:Cfg2)
        $rows.Count | Should -Be 15
        $rows[9].Result | Should -Be 'FAIL'
        $rows[9].Detail | Should -Be 'Kerberos; constrained delegation from this host is missing for AZL-N2 (phase 2 sets it)'
        $rows[13].Check | Should -Be 'Node AZL-N2'
        $rows[13].Result | Should -Be 'FAIL'
        $rows[13].Detail | Should -Be ('constrained delegation from this host to AZL-N2 is missing (phase 2); ' +
            'constrained delegation from AZL-N2 to this host is missing (phase 2)')
        @($rows[12, 14] | ForEach-Object Result) | Should -Be @('PASS', 'PASS')
    }
    It 'a node that could not be asked and has all it needs: the list is as with a node that confirmed' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Refused'
        $rows = @(Get-ReadinessReport $script:Cfg2)
        $rows[9].Result | Should -Be 'PASS'
        @($rows[12..14] | ForEach-Object Result | Sort-Object -Unique) | Should -Be @('PASS')
    }
    It 'a node that answers and does not confirm: check 10 is a WARN with the reason, and no node has a row (12 rows)' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -NoCluster
        $rows = @(Get-ReadinessReport $script:Cfg2)
        $rows.Count | Should -Be 12
        $rows[9].Result | Should -Be 'WARN'
        $reason = Get-NodeDenialError -Node 'AZL-N2' -Fqdn 'azl-n2.corp.example' -Cluster 'AZL-OLD' -Why 'it has no failover cluster'
        $rows[9].Detail | Should -Be "Kerberos; the cluster AZL-OLD could not be checked: $reason"
    }
}
