# The question to a node demands Kerberos (Cluster/NodeAnswer.ps1). A node is asked over a CIM session that is made with
# -Authentication Kerberos under the full name of its account, never with Get-CimInstance -ComputerName (that would let the
# session fall back to NTLM, which does not prove who answers). The session is removed after every answer. A node to which no
# such session can be made could not be asked: it is left out and nothing is written for it. Fictional names only. ASCII only.

BeforeDiscovery {
    $endings = @(
        @{ Label = 'a yes'; Says = 'AZL-OLD'; Said = 'yes' }
        @{ Label = 'a no: another cluster'; Says = 'OTHER-CL'; Said = 'no' }
        @{ Label = 'a no: no failover cluster'; Says = 'NoCluster'; Said = 'no' }
        @{ Label = 'a failed question: access refused'; Says = 'Refuses'; Said = '' }
        @{ Label = 'an answer without a name'; Says = ''; Said = '' }
    )
    $kerberos = @(
        @{ Label = 'the word Kerberos in a text that is not English'; Id = 'x'; Message = 'Fehler bei der Kerberos-Authentifizierung.' }
        @{ Label = '0x80090311 alone'; Id = 'x'; Message = 'Fehlercode 0x80090311 aufgetreten.' }
        @{ Label = '0x80090322 alone'; Id = 'x'; Message = 'Fehlercode 0x80090322 aufgetreten.' }
        @{ Label = '0x8009030E alone, in small letters'; Id = 'x'; Message = 'Fehlercode 0x8009030e aufgetreten.' }
        @{ Label = '0x80090303 alone'; Id = 'x'; Message = 'Fehlercode 0x80090303 aufgetreten.' }
        @{ Label = 'a number in the error id only'; Id = 'HRESULT 0x80090322,x'; Message = 'Fehler.' }
        @{ Label = 'the word Kerberos beside the number of access refused'; Id = 'HRESULT 0x80070005,x'; Message = 'Kerberos: Zugriff verweigert' }
    )
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Fqdn = 'azl-n2.corp.example'
    $script:KerberosWhy = 'it could not be asked with Kerberos, and the wizard asks no other way: WinRM cannot process the request. ' +
        'The following error with errorcode 0x80090322 occurred while using Kerberos authentication: An unknown security error occurred.'
    $script:Checks = 'check that azl-n2.corp.example resolves to AZL-N2 itself, that the clocks of this host and AZL-N2 agree, and that no ' +
        'account other than AZL-N2 holds the name HTTP/azl-n2.corp.example (setspn -Q HTTP/azl-n2.corp.example)'
    # A mock that fails the test when the product asks root\MSCluster of a computer by name: it notes the call (the product
    # catches what a mock throws, so the note is what the test reads) and throws.
    function script:Install-ForbiddenAsk {
        $global:HVForbiddenAsk = @()
        Mock Get-CimInstance { $global:HVForbiddenAsk += "$ComputerName"; throw 'asked by name' } -ParameterFilter {
            $ComputerName -and $Namespace -eq 'root\MSCluster' }
    }
}
AfterAll { $global:HVForbiddenAsk = $null; Restore-HVEnvironment }

Describe 'Get-NodeClusterAnswer: the session that demands Kerberos' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        $script:Ask = { Get-NodeClusterAnswer -Fqdn $script:Fqdn -Cluster 'AZL-OLD' -Node 'AZL-N2' }
    }

    It 'it is made once, under the full name, with Kerberos and a time-out of 30 seconds, and never another way' {
        (& $script:Ask).Said | Should -Be 'yes'
        $kerberos = { (@($ComputerName) -join '|') -eq $script:Fqdn -and $Authentication -eq 'Kerberos' -and $OperationTimeoutSec -eq 30 }
        Should -Invoke New-CimSession -Times 1 -Exactly -ParameterFilter $kerberos
        Should -Invoke New-CimSession -Times 1 -Exactly
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { $ComputerName }
        $s = @(Get-HVCimSessions $script:Fqdn)
        $s.Count | Should -Be 1
        $s[0].Authentication | Should -BeExactly 'Kerberos'
        $s[0].Asked | Should -Be @('MSCluster_Cluster', 'Win32_ComputerSystem')
    }
    It 'it is removed after <Label>, once, after the question' -ForEach $endings {
        if ($Says -eq 'NoCluster') { Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -NoCluster }
        elseif ($Says -eq 'Refuses') { Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Refuses }
        else { Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Cluster $Says }
        (& $script:Ask).Said | Should -BeExactly $Said
        @(Get-HVCimSessions $script:Fqdn)[0].Removed | Should -BeTrue
        Get-HVCallCount 'Remove-CimSession' | Should -Be 1
        Test-HVCallOrder @('New-CimSession', 'Get-CimInstance', 'Remove-CimSession') | Should -BeTrue
    }
    It 'a removal that fails itself is ignored: <Label> stays as it was' -ForEach @($endings[0], $endings[1], $endings[3]) {
        $global:HVWorld.CimRemoveThrow = 'The WS-Management service cannot process the request.'
        if ($Says -eq 'Refuses') { Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Refuses }
        else { Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Cluster $Says }
        $a = & $script:Ask
        $a.Said | Should -BeExactly $Said
        $a.Why | Should -Not -Match 'WS-Management'
        Get-HVCallCount 'Remove-CimSession' | Should -Be 1
    }
    It 'Kerberos fails: it could not be asked, with the reason that says so; no question is sent and there is no session to remove' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Kerberos'
        $a = & $script:Ask
        $a.Said | Should -BeExactly ''
        $a.Open | Should -BeTrue
        $a.Why | Should -BeExactly $script:KerberosWhy
        Get-HVCallCount 'New-CimSession' | Should -Be 1
        Get-HVCallCount 'Get-CimInstance' | Should -Be 0
        Get-HVCallCount 'Remove-CimSession' | Should -Be 0
    }
    It 'the stand-in server: a session to that node that does not demand Kerberos would still be made, and the node would say yes' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Kerberos'
        $s = New-CimSession -ComputerName $script:Fqdn
        $s.ComputerName | Should -Be $script:Fqdn
        (Get-CimInstance -CimSession $s -Namespace 'root\MSCluster' -ClassName 'MSCluster_Cluster').Name | Should -Be 'AZL-OLD'
        { New-CimSession -ComputerName $script:Fqdn -Authentication Kerberos } | Should -Throw '*0x80090322*'
    }
    It 'no session is handed back: the node is not asked, and it could not be asked' {
        $global:HVWorld.CimSessionGone = $true
        $a = & $script:Ask
        $a.Said | Should -BeExactly ''
        $a.Why | Should -BeExactly 'the question failed: no session to it was made'
        Get-HVCallCount 'Get-CimInstance' | Should -Be 0
    }
    It 'a session that cannot be made is never a no, even when its error carries the number of a missing namespace' {
        $global:HVWorld.Nodes[$script:Fqdn].NoKerberos = New-HVCimError -Message 'Ungueltiger Namespace' -ErrorId 'HRESULT 0x8004100e,x'
        $a = & $script:Ask
        $a.Said | Should -BeExactly ''
        $a.Why | Should -BeExactly 'the question failed: Ungueltiger Namespace'
    }
    It 'a session that is refused access is told as before, by its number: the reason names the account' {
        $global:HVWorld.Nodes[$script:Fqdn].NoKerberos = New-HVCimError -Message 'Zugriff verweigert' -ErrorId 'HRESULT 0x80070005,x'
        $a = & $script:Ask
        $a.Said | Should -BeExactly ''
        $a.Why | Should -BeExactly 'it refuses the account CORP\hvadmin, which must be an administrator there'
    }
    It 'the number of a missing namespace and of access refused arrive from the question over the session: told as before' {
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -NoCluster
        (& $script:Ask).Why | Should -BeExactly 'it has no failover cluster'
        Set-HVNodeSays -W $global:HVWorld -Node 'AZL-N2' -Refuses
        (& $script:Ask).Why | Should -BeExactly 'it refuses the account CORP\hvadmin, which must be an administrator there'
        Should -Invoke Get-CimInstance -Times 2 -Exactly -ParameterFilter { @($CimSession)[0].ComputerName -eq $script:Fqdn }
    }
}

Describe 'How a failure of the question is told' {
    BeforeEach { Mock Get-CurrentAccount { 'CORP\hvadmin' } }

    It 'Get-NodeAskFault: a failure of Kerberos, told by <Label>' -ForEach $kerberos {
        $text = Get-NodeAskFault -Problem (New-HVCimError -Message $Message -ErrorId $Id)
        $text | Should -BeExactly "it could not be asked with Kerberos, and the wizard asks no other way: $Message"
        Test-NodeKerberosFault -Problem (New-HVCimError -Message $Message -ErrorId $Id) | Should -BeTrue
    }
    It 'Get-NodeAskFault: the Kerberos error of WinRM shows its first line only' {
        Get-NodeAskFault -Problem (New-HVKerberosError) | Should -BeExactly $script:KerberosWhy
    }
    It 'Get-NodeAskFault: a time-out, access refused and another number are no failure of Kerberos' {
        Test-NodeKerberosFault -Problem (New-HVCimError -Message 'The operation timed out.' -ErrorId 'x') | Should -BeFalse
        Test-NodeKerberosFault -Problem (New-HVCimError -Message 'Zugriff verweigert' -ErrorId 'HRESULT 0x80070005,x') | Should -BeFalse
        Test-NodeKerberosFault -Problem (New-HVCimError -Message 'Fehlercode 0x80090302.' -ErrorId 'x') | Should -BeFalse
    }
    It 'Get-LinkAgainText: <Label>' -ForEach @(
        @{ Label = 'one node that does not answer'; Rows = @(@{ Name = 'A'; Retry = '' }); Want = 'choose phase 2 again when it answers' }
        @{ Label = 'two such nodes'; Rows = @(@{ Name = 'A'; Retry = '' }, @{ Name = 'B' }); Want = 'choose phase 2 again when they answer' }
        @{ Label = 'one Kerberos node'; Rows = @(@{ Name = 'K'; Fqdn = 'k.corp.example'; Retry = 'Kerberos' })
            Want = 'check that k.corp.example resolves to K itself, that the clocks of this host and K agree, and that no account other than K ' +
                'holds the name HTTP/k.corp.example (setspn -Q HTTP/k.corp.example); then choose phase 2 again' }
        @{ Label = 'one node not Up that did not confirm'; Rows = @(@{ Name = 'D'; Retry = 'Up' })
            Want = 'wait until the cluster shows D as Up, or no longer lists it; then choose phase 2 again' }
        @{ Label = 'all three kinds'
            Rows = @(@{ Name = 'A'; Retry = '' }, @{ Name = 'K'; Fqdn = 'k.x'; Retry = 'Kerberos' }, @{ Name = 'D'; Retry = 'Up' },
                @{ Name = 'E'; Retry = 'Up' })
            Want = 'check that k.x resolves to K itself, that the clocks of this host and K agree, and that no account other than K holds the name ' +
                'HTTP/k.x (setspn -Q HTTP/k.x); wait until the cluster shows D, E as Up, or no longer lists them; wait until A answers; ' +
                'then choose phase 2 again' }) {
        Get-LinkAgainText -Nodes @($Rows | ForEach-Object { [pscustomobject]$_ }) | Should -BeExactly $Want
    }
    It 'Get-LinkUntilText: <Retry>: until <Want>' -ForEach @(
        @{ Retry = ''; Want = 'it answers' }, @{ Retry = 'Kerberos'; Want = 'it can be asked with Kerberos' }
        @{ Retry = 'Up'; Want = 'the cluster shows it as Up and it confirms' }) {
        Get-LinkUntilText -Node ([pscustomobject]@{ Name = 'A'; Retry = $Retry }) | Should -BeExactly $Want
    }
    It 'the answer of a node carries Retry Kerberos only for a failure of Kerberos' {
        Mock Test-TcpPort { $true }
        Mock Read-NodeOwnCluster { throw (New-HVKerberosError) }
        (Get-NodeClusterAnswer -Fqdn 'k.corp.example' -Cluster 'AZL-OLD' -Node 'K').Retry | Should -BeExactly 'Kerberos'
        Mock Read-NodeOwnCluster { throw (New-HVCimError -Message 'Zugriff verweigert' -ErrorId 'HRESULT 0x80070005,x') }
        (Get-NodeClusterAnswer -Fqdn 'k.corp.example' -Cluster 'AZL-OLD' -Node 'K').Retry | Should -BeExactly ''
        Mock Read-NodeOwnCluster { @{ Cluster = 'AZL-OLD'; Computer = 'K'; Dns = 'k' } }
        (Get-NodeClusterAnswer -Fqdn 'k.corp.example' -Cluster 'AZL-OLD' -Node 'K').Retry | Should -BeExactly ''
    }
    It 'Test-NodeHasNoCluster: <Label>: <Want>' -ForEach @(
        @{ Label = 'the number of a missing namespace, from the question'; Id = 'HRESULT 0x8004100e,x'; Message = 'x'; Mark = $false; Want = $true }
        @{ Label = 'the English text, from the question'; Id = 'x'; Message = 'Invalid namespace '; Mark = $false; Want = $true }
        @{ Label = 'the number, from a session that could not be made'; Id = 'HRESULT 0x8004100e,x'; Message = 'x'; Mark = $true; Want = $false }
        @{ Label = 'the number and Kerberos'; Id = 'HRESULT 0x8004100e,x'; Message = 'Kerberos'; Mark = $false; Want = $false }
        @{ Label = 'access refused'; Id = 'HRESULT 0x80070005,x'; Message = 'Access is denied.'; Mark = $false; Want = $false }) {
        $problem = New-HVCimError -Message $Message -ErrorId $Id
        if ($Mark) { $problem.Exception.Data['HVNodeNoSession'] = $true }
        Test-NodeHasNoCluster -Problem $problem | Should -Be $Want
    }
}

Describe 'Phase 2 with a node to which no session with Kerberos can be made' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
    }

    It 'exit 1: the node is left out with the reason, nothing is written for it, the three other accounts are' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Kerberos'
        Invoke-HVLinkRun | Should -Be 1
        Should -Invoke Add-DirectoryDelegation -Times 0 -Exactly -ParameterFilter { "$Name" -match '(?i)azl-n2' }
        Should -Invoke Add-DirectoryDelegation -Times 0 -Exactly -ParameterFilter { @($Spns | Where-Object { $_ -match '(?i)azl-n2' }).Count -gt 0 }
        $trace = Get-HVNodeTrace -Node 'AZL-N2'
        $trace.Writes, $trace.Own, $trace.Names, $trace.Recorded, $trace.Commands | Should -Be @(0, 0, 0, 0, 0)
        $trace.Flag | Should -BeFalse
        @($global:HVAdCalls) | Should -Be @('HV-NODE-01 +8 flag=True', 'AZL-N1 +4 flag=True', 'AZL-N3 +4 flag=True')
        $warn = "WARN 2.4b Account AZL-N2: AZL-N2 could not be asked whether it is a node of AZL-OLD ($script:KerberosWhy). " +
            'Nothing is written for it until it can be asked with Kerberos: no change of its account, and none of its names on HV-NODE-01.'
        @($global:HVLines | Where-Object { $_ -ceq $warn }).Count | Should -Be 1
        (Get-HVLineMatch '^WARN Phase 2 is not complete for AZL-N2: ').Count | Should -Be 1
    }
    It 'what to check comes before "choose phase 2 again": in the step of the node and in the last line, and "when it answers" nowhere' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Kerberos'
        Invoke-HVLinkRun | Should -Be 1
        $info = "INFO 2.4b Account AZL-N2: not done, AZL-N2 could not be asked whether it is a node of AZL-OLD ($script:KerberosWhy); " +
            "$script:Checks; then choose phase 2 again. Nothing was changed by this step."
        @($global:HVLines | Where-Object { $_ -ceq $info }).Count | Should -Be 1
        $last = 'WARN Phase 2 is not complete for AZL-N2: a node that could not be asked whether it belongs to AZL-OLD gets nothing written. ' +
            "C$($script:Checks.Substring(1)); then choose phase 2 again."
        @($global:HVLines | Where-Object { $_ -ceq $last }).Count | Should -Be 1
        (Get-HVLineMatch 'when it answers|until it answers').Count | Should -Be 0
    }
    It 'Active Directory refuses the writer: the commands file holds the other accounts, and no line of it names the node' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Kerberos'
        $global:HVWorld.AdFail = '*'
        Invoke-HVLinkRun | Should -Be 3
        (Get-HVNodeTrace -Node 'AZL-N2').Commands | Should -Be 0
        (Get-HVNodeTrace -Node 'AZL-N1').Commands | Should -Be 3 -Because 'the file is there, and a node that is named is found in it'
        @(Get-HVRecord).Count | Should -Be 0
    }
    It 'no node can be asked with Kerberos: nothing at all is written, not even the setting of this host' {
        foreach ($n in 'AZL-N1', 'AZL-N2', 'AZL-N3') { Set-HVNodeUnasked -W $global:HVWorld -Node $n -Kind 'Kerberos' }
        Invoke-HVLinkRun | Should -Be 1
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 0
        @(Get-HVRecord).Count | Should -Be 0
        [int64]$global:HVWorld.AD['HV-NODE-01'].Uac | Should -Be 4096
        $hostInfo = @($global:HVLines | Where-Object { $_ -like 'INFO 2.3 Account HV-NODE-01: not done, nothing is written to it for a node *' })
        $hostInfo.Count | Should -Be 1
        $hostInfo[0] | Should -BeLike '*(AZL-N1, AZL-N2, AZL-N3); check that azl-n1.corp.example resolves to AZL-N1 itself, *'
        ([regex]::Matches($hostInfo[0], '; check that azl-n[123]\.corp\.example resolves to AZL-N[123] itself')).Count | Should -Be 3
        $hostInfo[0] | Should -BeLike '*(setspn -Q HTTP/azl-n3.corp.example); then choose phase 2 again. Nothing was changed by this step.'
        $facts = { $ClassName -eq 'Win32_OperatingSystem' -and $ComputerName -eq 'azl-n2.corp.example' }
        Should -Invoke Get-CimInstance -ParameterFilter $facts -Because 'the facts of a node are still read by name, as before'
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { $Namespace -eq 'root\MSCluster' -and -not $CimSession }
        $nodeRead = { $Namespace -eq 'root\MSCluster' -and @($CimSession)[0].ComputerName -ne 'azl-old.corp.example' }
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter $nodeRead -Because 'no node was asked'
        Should -Invoke Get-CimInstance -Times 4 -Exactly -ParameterFilter { $Namespace -eq 'root\MSCluster' } -Because 'the cluster itself, twice per reading'
    }
    It 'every node is asked over its own session, with Kerberos, under its full name, in both readings, and every session is removed' {
        foreach ($row in $global:HVWorld.ClusterResult.Nodes) { $row.Fqdn = "$($row.Name.ToLower()).wrong.example" }
        $global:HVWorld.AD['AZL-OLD'].Dns = 'azl-old.wrong.example'
        Invoke-HVLinkRun | Should -Be 0
        $all = @($global:HVWorld.CimSessions | Where-Object { $_.ComputerName -ne 'azl-old.wrong.example' })
        $all.Count | Should -Be 6 -Because 'three nodes, read for the plan and again for the proof (2.6)'
        @($all | ForEach-Object ComputerName | Sort-Object -Unique) | Should -Be @('azl-n1.corp.example', 'azl-n2.corp.example', 'azl-n3.corp.example')
        @(Get-HVCimSessions 'azl-old.wrong.example').Count | Should -Be 2 -Because 'the cluster itself, once in each reading, under the name of its account'
        @($global:HVWorld.CimSessions | Where-Object { $_.Authentication -cne 'Kerberos' -or -not $_.Removed }).Count | Should -Be 0
        Get-HVCallCount 'Remove-CimSession' | Should -Be 8
    }
}

Describe 'The product never asks a node by name in root\MSCluster any more' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        Install-ForbiddenAsk
    }

    It 'the source of NodeAnswer.ps1: the question goes over the session, and the session demands Kerberos' {
        $code = [System.IO.File]::ReadAllText((Join-Path $global:HVRoot 'HyperVNode/Cluster/NodeAnswer.ps1'))
        $lines = @($code -split "`r?`n" | Where-Object { $_ -notmatch '^\s*#' })
        @($lines | Where-Object { $_ -match 'Get-CimInstance' -and $_ -match '-ComputerName' }).Count | Should -Be 0
        @($lines | Where-Object { $_ -match 'Get-CimInstance' }).Count | Should -Be 1
        @($lines | Where-Object { $_ -match 'Get-CimInstance -CimSession \$session -Namespace \$space -ClassName \$class ' }).Count | Should -Be 1
        # The namespace of each class: root\MSCluster for the cluster, root\cimv2 for the computer's own name, and no other.
        @($lines | Where-Object { $_ -match "return 'root\\(MSCluster|cimv2)'" }).Count | Should -Be 2
        @($lines | Where-Object { $_ -match "'root\\" -and $_ -notmatch "return 'root\\(MSCluster|cimv2)'" }).Count | Should -Be 0
        Get-KerberosClassSpace -ClassName 'MSCluster_Cluster' | Should -BeExactly 'root\MSCluster'
        Get-KerberosClassSpace -ClassName 'MSCluster_Node' | Should -BeExactly 'root\MSCluster'
        Get-KerberosClassSpace -ClassName 'Win32_ComputerSystem' | Should -BeExactly 'root\cimv2'
        @($lines | Where-Object { $_ -match 'New-CimSession' }).Count | Should -Be 1
        @($lines | Where-Object { $_ -match 'New-CimSession -ComputerName \$Fqdn -Authentication Kerberos ' }).Count | Should -Be 1
        @($lines | Where-Object { $_ -match 'Remove-CimSession -CimSession \$session' }).Count | Should -Be 1
    }
    It 'a whole run where every node confirms: exit 0, four accounts written, and the forbidden question was never asked' {
        Invoke-HVLinkRun | Should -Be 0
        @($global:HVAdCalls).Count | Should -Be 4
        @($global:HVForbiddenAsk).Count | Should -Be 0
    }
    It 'a whole run with a node whose Kerberos fails: the wizard does not try another way' {
        Set-HVNodeUnasked -W $global:HVWorld -Node 'AZL-N2' -Kind 'Kerberos'
        Invoke-HVLinkRun | Should -Be 1
        @($global:HVForbiddenAsk).Count | Should -Be 0
        Should -Invoke New-CimSession -Times 0 -Exactly -ParameterFilter { $Authentication -ne 'Kerberos' }
        @(Get-HVCimSessions $script:Fqdn).Count | Should -Be 0 -Because 'no session to it was made'
    }
}
