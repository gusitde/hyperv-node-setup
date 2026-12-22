# Step 9 of chapter 2, task 9.3, the network around the new cluster (S-PCHK-12 to S-PCHK-15, S-PCHK-17), added on the owner's
# word of 21 December 2026: the gateway answers, every DNS server answers and knows the domain, every iDRAC answers on its
# port; and an address where nobody answers is free only when this server stands in its network (third review). A
# line reads OK, MISSING or NOT CHECKED; what cannot be told from this server is NOT CHECKED, never OK. The stand-ins:
# Helpers/Extra.ParamCheck.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll {
    Remove-Variable -Name HVWho, HVPlan -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 9, task 9.3: the gateway, the DNS servers and the iDRACs' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVChkWorld
        Install-HVChkMocks -Tools $script:ChapterTwoTools
        Set-HVChkFile
    }

    # Given the gateway answers a ping, both DNS servers know the domain controllers of corp.example, and both iDRACs
    # answer on TCP 443; When task 9.3 runs; Then P-12, P-13 and P-14 read OK and say what they read; So that the
    # network around the new cluster is known to work before anything is installed; As measured by the three lines.
    It 'S-PCHK-12: a gateway that answers, DNS servers that know the domain and iDRACs that answer read OK' {
        $null = Invoke-HVChkRun
        $text = Get-HVChkText
        $text | Should -Match 'OK P-12 the gateway 10\.10\.50\.1 answers \(a ping\)\.'
        $text | Should -Match 'OK P-13 2 DNS server\(s\) answer and know the domain controllers of corp\.example: 10\.10\.50\.2, 10\.10\.50\.3\.'
        $text | Should -Match 'OK P-14 2 iDRAC\(s\) answer: 10\.10\.60\.11 on TCP 443, 10\.10\.60\.12 on TCP 443\.'
    }

    # Given the gateway answers no ping and is not in the neighbour table; When task 9.3 runs; Then P-12 reads NOT
    # CHECKED with that sentence, never MISSING and never OK; So that a gateway that refuses pings is neither failed
    # nor trusted; As measured by the line and its result.
    It 'S-PCHK-13: a gateway that does not answer reads NOT CHECKED, with what to look at' {
        $global:HVPlan.Answers = @{}
        $null = Invoke-HVChkRun
        Get-HVChkText | Should -Match ('WARN P-12 NOT CHECKED: the gateway 10\.10\.50\.1 answers no ping from this server and is not in its ' +
            'neighbour table: it may refuse pings\. Check the address of the gateway in task 9\.2, and the way to it\.')
    }

    # Given the DNS server 10.10.50.3 answers but knows no domain controller of corp.example; When task 9.3 runs; Then
    # P-13 reads MISSING and names it; and given a DNS server that does not answer at all instead, P-13 reads NOT CHECKED
    # with the reason; So that the new servers never meet a DNS server that cannot find their domain; As measured by
    # the line in both cases.
    It 'S-PCHK-14: a DNS server that does not know the domain is MISSING; one that does not answer is NOT CHECKED' {
        $global:HVPlan.DnsDomain = @{ '10.10.50.3' = 'unknown' }
        $null = Invoke-HVChkRun
        Get-HVChkText | Should -Match 'FAIL P-13 MISSING: 10\.10\.50\.3: no domain controller of corp\.example\. Name the DNS servers of the domain'
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks; Set-HVChkWorld; Install-HVChkMocks -Tools $script:ChapterTwoTools; Set-HVChkFile
        $global:HVPlan.DnsDomain = @{ '10.10.50.2' = 'silent' }
        $null = Invoke-HVChkRun
        Get-HVChkText | Should -Match ('WARN P-13 NOT CHECKED: no answer from 10\.10\.50\.2 \(This operation returned because the timeout period ' +
            'expired\)\. Check the addresses of the DNS servers in task 9\.2, and UDP and TCP 53 on the way to them\.')
    }

    # Given the iDRAC 10.10.60.12 does not answer on TCP 443, and the parameters name the iDRAC of server 1 with its port
    # 8443; When task 9.3 runs; Then P-14 reads MISSING for 10.10.60.12, and the iDRAC of server 1 is tried on 8443;
    # So that the install of step 14 never starts toward an iDRAC that cannot be reached; As measured by the line and
    # the ports that were tried.
    It 'S-PCHK-15: an iDRAC that does not answer on its port is MISSING; a port that the parameters name is the one tried' {
        $file = Read-ChapterTwoParameters
        $file.servers[0].idrac = '10.10.60.11:8443'
        Save-ChapterTwoParameters -Sections ([ordered]@{ servers = @($file.servers) })
        $global:HVPlan.IdracShut = @('10.10.60.12:443')
        $null = Invoke-HVChkRun
        Get-HVChkText | Should -Match 'FAIL P-14 MISSING: 10\.10\.60\.12 does not answer on TCP 443\. Check the address of each iDRAC in task 9\.2'
        Should -Invoke Test-TcpPort -ParameterFilter { $ComputerName -eq '10.10.60.11' -and $Port -eq 8443 } -Times 1 -Exactly
    }

    # Given this server has no address in the network of the second server and of the last of the six addresses, and
    # nobody answers at any of them; When task 9.3 runs; Then P-4 and P-5 read NOT CHECKED, each with the first address
    # that is not in its network and with what to do; and an address of the six that answers is MISSING all the same;
    # So that silence is taken for a free address only where a machine that refuses pings would show; As measured by the
    # lines.
    It 'S-PCHK-17: from another network an address where nobody answers is NOT CHECKED, never OK' {
        $global:HVPlan.Far = @('10.10.50.12', '10.10.50.65')
        $null = Invoke-HVChkRun
        $text = Get-HVChkText
        $far = { param($at) "; but this server has no address in the network of $([regex]::Escape($at)): a machine there that answers no ping does not " +
            'show from here' }
        $do = 'Run this step on a server in that network, or ask the people who keep its addresses\.'
        $text | Should -Match "WARN P-4 NOT CHECKED: no machine answers at them, and no DNS record names them$(& $far '10.10.50.12')\. $do"
        $six = 'no machine answers at 10\.10\.50\.60 to 10\.10\.50\.65, and no DNS record names one of them'
        $text | Should -Match "WARN P-5 NOT CHECKED: $six$(& $far '10.10.50.65')\. $do"
        $global:HVPlan.Answers['10.10.50.61'] = 'a ping'
        $global:HVLines.Clear()
        $null = Invoke-HVChkRun
        Get-HVChkText | Should -Match 'FAIL P-5 MISSING: 10\.10\.50\.61 answers \(a ping\)\. Choose six other addresses'
    }
}
