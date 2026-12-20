# Step 13 of chapter 2, tasks 13.3 and 13.4 for real: Microsoft's checker for the hardware, and the way to Azure,
# the firewall test (S-FW-1 to S-FW-9). Both read the server that task 13.1 named, through a remote session, and
# change nothing. The stand-in: Helpers/Extra.Server.ps1 for the servers, and Helpers/Extra.Firewall.ps1 for what each server
# reaches. No test reaches a real server or a real network. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # What a server reaches, and the stand-ins for its reads: Helpers/Extra.Firewall.ps1 (Set-FwWorld, Install-FwMocks).
    function script:Invoke-FwRun {
        param([string[]]$Answers = @('1', 'OLD-N1'), [string[]]$Ids = @('13.1', '13.4'))
        return (Invoke-HVEntryRun -Key 13 -Ids $Ids -Answers $Answers)
    }
    function script:Get-FwText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    Remove-Variable -Name HVWho, HVServers, HVServerReads, HVNet -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 13, tasks 13.3 and 13.4: the hardware checker and the firewall test of a server that becomes a node' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVServers
        Install-HVServerMocks
        Set-FwWorld
        Install-FwMocks
    }

    # Given a server from which every address of the two official lists answers, the Arc names resolve to public
    # addresses, the time source answers and no proxy is set; When task 13.4 runs; Then every line reads OK, the lists
    # are named with their dates, the rows with a star are counted and said, and nothing is asked or changed; So that
    # an open way to Azure is known before the install; As measured by the lines, the row and the questions.
    It 'S-FW-1: with every address reached, public Arc names, a time source and no proxy, all lines read OK; the lists are named with their dates' {
        Set-HVPlanFile -Servers 1
        $run = Invoke-FwRun -Answers @('OLD-N1')
        $run.Exit | Should -Be 0
        $run.Rows[1].Result | Should -Be 'OK'
        $run.Rows[1].Detail | Should -Be '6 of 6 lines are OK'
        $text = Get-FwText
        $text | Should -Match "OK W-1 Microsoft's checker for EastUS: 3 checks, 3 passed, 0 critical, 0 warning\(s\)\."
        @($global:HVNet.Asked)[0] | Should -Be 'checker connectivity OLD-N1 EastUS'
        $text | Should -Match 'OK W-2 73 of 73 addresses answer on their port \(the list of November 27th, 2025; 11 row\(s\) with a star or a placeholder'
        $text | Should -Match 'OK W-3 4 of 4 addresses answer on their port \(the list of March 19, 2025\)\.'
        $text | Should -Match 'OK W-4 5 names of Azure Arc resolve to public addresses\.'
        $text | Should -Match 'OK W-5 the time source dc01\.corp\.example answers\.'
        $text | Should -Match 'OK W-6 no proxy is set: the server goes to Azure directly\.'
        @($global:HVLines | Where-Object { $_ -eq "INFO Microsoft's list for East US: 85 rows, updated November 27th, 2025." }).Count | Should -Be 1
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 1
        @($global:HVWho.Changes).Count | Should -Be 0
        @($global:HVLines | Where-Object { $_.Length -gt 100 }).Count | Should -Be 0
    }

    # Given the firewall closes some addresses of a list, and Microsoft's checker reports a critical finding; When task
    # 13.4 runs; Then each line reads MISSING, names the addresses with their port and why, the row reads GAPS and the
    # step goes on; So that a closed port is found in minutes, not in the middle of the deployment; As measured by
    # the lines and the row.
    It 'S-FW-2: an address that does not answer, or a critical finding of the checker, is MISSING with the address named; the row reads GAPS' {
        Set-HVPlanFile -Servers 1
        $global:HVNet.Closed = @{ 'management.azure.com:443' = 'no answer in 6 seconds'; 'crl3.digicert.com:80' = 'failed ConnectionRefused'
            'downloads.dell.com:443' = 'failed HostNotFound' }
        $global:HVNet.Checker[1].Status = 'FAILURE'
        $global:HVNet.Checker[1].AdditionalData = @([pscustomobject]@{ Detail = 'SSL inspection detected' })
        $run = Invoke-FwRun -Answers @('OLD-N1')
        $run.Exit | Should -Be 1
        $run.Rows[1].Result | Should -Be 'GAPS'
        $run.Rows[1].Detail | Should -Be '3 of 6 lines are OK; MISSING: W-1, W-2, W-3'
        $text = Get-FwText
        $text | Should -Match "FAIL W-1 MISSING: Microsoft's checker for EastUS: 3 checks, 2 passed, 1 critical, 0 warning\(s\); Endpoint 2 \(SSL inspection"
        @($global:HVLines | Where-Object { $_ -eq 'FAIL Test2 (critical, OLD-N1): SSL inspection detected' }).Count | Should -Be 1
        $text | Should -Match 'FAIL W-2 MISSING: 2 of 73 addresses do not answer: '
        $text | Should -Match 'management\.azure\.com:443 \(no answer in 6 seconds\)'
        $text | Should -Match 'crl3\.digicert\.com:80 \(failed ConnectionRefused\)'
        $text | Should -Match 'FAIL W-3 MISSING: 2 of 4 addresses do not answer: downloads\.dell\.com:443 \(failed HostNotFound\); crl3\.digicert\.com:80'
        $text | Should -Match 'Allow them in the firewall: the list names each address with its port\.'
    }

    # Given a name of Azure Arc that resolves to a private address or not at all, a time source that does not answer,
    # or a proxy of a kind that Azure Local does not take; When task 13.4 runs; Then each line reads MISSING with what
    # sets it right; So that what Microsoft's page rules out is found before the registration; As measured by the lines.
    It 'S-FW-3: a private or missing Arc name, a silent time source, a proxy chosen by a script or named .local is MISSING' {
        Set-HVPlanFile -Servers 1
        $global:HVNet.Private = @{ 'gbl.his.arc.azure.com' = '10.20.30.40' }
        $global:HVNet.Unresolved = @('eastus.dp.kubernetesconfiguration.azure.com')
        $global:HVNet.Time = @{ Source = 'Local CMOS Clock'; Answers = $false }
        $global:HVNet.Proxy = @{ Proxy = ''; Script = 'http://proxy.corp.example/proxy.pac' }
        $null = Invoke-FwRun -Answers @('OLD-N1')
        $text = Get-FwText
        $text | Should -Match 'FAIL W-4 MISSING: eastus\.dp\.kubernetesconfiguration\.azure\.com does not resolve; gbl\.his\.arc\.azure\.com resolves to a'
        $text | Should -Match 'resolves to a private address \(10\.20\.30\.40\)\. The DNS servers of the plan must give the public addresses'
        $text | Should -Match "FAIL W-5 MISSING: the time source is 'Local CMOS Clock', and it does not answer a time query\."
        $text | Should -Match 'FAIL W-6 MISSING: a script chooses the proxy \(http://proxy\.corp\.example/proxy\.pac\)\. Azure Local takes no such script'
        $global:HVLines.Clear()
        $global:HVNet.Proxy = @{ Proxy = 'proxy.corp.local:8080'; Script = '' }
        $null = Invoke-FwRun -Answers @('')
        (Get-FwText) | Should -Match 'FAIL W-6 MISSING: the proxy proxy\.corp\.local:8080 has a name that ends in \.local\.'
        # A sign-in in a proxy setting is cut out where it is read, with or without http:// in front, in a setting for one
        # proxy or for one per protocol, whatever signs the password holds; the line says only that there was one.
        $cases = [ordered]@{ 'http://name:word@proxy.corp.example:8080' = 'proxy.corp.example:8080'
            'name:word@proxy.corp.example:8080' = 'proxy.corp.example:8080'; 'name:1234@proxy.corp.example:8080' = 'proxy.corp.example:8080'
            'http://name:w@rd;=x@proxy.corp.example:8080' = 'proxy.corp.example:8080'
            'http=name:word@a.corp.example:80;https=b.corp.example:443' = 'a.corp.example:80;https=b.corp.example:443' }
        foreach ($case in $cases.GetEnumerator()) {
            $shown = ConvertTo-FirewallProxyShown -Text $case.Key
            "$($shown.Text)|$($shown.SignIn)" | Should -Be "$($case.Value)|True"
            $shown.Text | Should -Not -Match 'word|1234|w@rd|name'
        }
        (ConvertTo-FirewallProxyShown -Text ' http=a.corp.example:80;https=b.corp.example:443 ').SignIn | Should -Be $false
        # The function that cuts it out is sent to the server as its own text, and runs there as it runs here.
        $there = [scriptblock]::Create("${function:ConvertTo-FirewallProxyShown}")
        (& $there -Text 'name:word@proxy.corp.example:8080').Text | Should -Be 'proxy.corp.example:8080'
        $global:HVLines.Clear()
        $global:HVNet.Proxy = @{ Proxy = 'http://proxy.corp.example:8080'; SignIn = $true; Script = '' }
        $null = Invoke-FwRun -Answers @('')
        (Get-FwText) | Should -Match 'FAIL W-6 MISSING: the proxy http://proxy\.corp\.example:8080 is set with a sign-in in its setting\. Azure Local takes'
    }

    # Given a server that goes out through a plain proxy; When task 13.4 runs; Then the two lists are not tried on a
    # direct way: their lines read NOT CHECKED and point to Microsoft's checker, which goes through the proxy; the
    # proxy line is OK and says what must hold; So that a way that is closed by design is not reported as a closed
    # firewall; As measured by the lines and the attempts that were not made.
    It 'S-FW-4: through a plain proxy the lists are not tried directly: their lines are NOT CHECKED and point to the checker' {
        Set-HVPlanFile -Servers 1
        $global:HVNet.Proxy = @{ Proxy = 'proxy.corp.example:8080'; Script = '' }
        $run = Invoke-FwRun -Answers @('OLD-N1')
        $run.Rows[1].Detail | Should -Be '4 of 6 lines are OK; NOT CHECKED: W-2, W-3'
        $text = Get-FwText
        $text | Should -Match 'WARN W-2 NOT CHECKED: the server goes out through the proxy proxy\.corp\.example:8080: the list is tried on a direct way only'
        $text | Should -Match 'OK W-6 the proxy proxy\.corp\.example:8080 is set\. It must ask no sign-in, and its bypass list must hold the servers'
        @($global:HVNet.Asked | Where-Object { $_ -like 'reach*' }).Count | Should -Be 0
        @($global:HVNet.Asked)[0] | Should -Be 'checker connectivity OLD-N1 EastUS http://proxy.corp.example:8080'
        $text | Should -Match "OK W-1 Microsoft's checker for EastUS, through the proxy http://proxy\.corp\.example:8080: 3 checks, 3 passed"
        # One proxy per protocol: the lists are not tried directly, and the checker is given the proxy for https.
        (ConvertTo-FirewallProxyAddress -Proxy 'http=a.corp.example:80;https=b.corp.example:443') | Should -Be 'http://b.corp.example:443'
        (ConvertTo-FirewallProxyAddress -Proxy 'http=a.corp.example:80') | Should -Be 'http://a.corp.example:80'
        (ConvertTo-FirewallProxyAddress -Proxy 'https://p.corp.example:8443') | Should -Be 'https://p.corp.example:8443'
        $global:HVNet.Asked.Clear()
        $global:HVLines.Clear()
        $global:HVNet.Proxy = @{ Proxy = 'http=a.corp.example:80;https=b.corp.example:443'; Script = '' }
        $both = Invoke-FwRun -Answers @('')
        $both.Rows[1].Detail | Should -Be '4 of 6 lines are OK; NOT CHECKED: W-2, W-3'
        @($global:HVNet.Asked)[0] | Should -Be 'checker connectivity OLD-N1 EastUS http://b.corp.example:443'
        # A setting that names no proxy for the way to Azure: the checker is not run on a direct way, the line says so.
        $global:HVNet.Asked.Clear()
        $global:HVLines.Clear()
        $global:HVNet.Proxy = @{ Proxy = 'socks=s.corp.example:1080'; Script = '' }
        $null = Invoke-FwRun -Answers @('')
        @($global:HVNet.Asked | Where-Object { $_ -like 'checker*' }).Count | Should -Be 0
        (Get-FwText) | Should -Match "WARN W-1 NOT CHECKED: the proxy setting socks=s\.corp\.example:1080 names no proxy that Microsoft's checker can be given"
    }

    # Given a cluster that starts with two servers; When task 13.4 runs for the first before the second is known; Then
    # the line of the other servers reads NOT CHECKED and says to choose the step for that server; and When both
    # names are known; Then the ports between them are tried, and a closed one is MISSING; So that the servers of one
    # cluster reach each other before the install; As measured by the lines.
    It 'S-FW-5: the ports to the other server of the start are tried once its name is known; before that the line is NOT CHECKED' {
        Set-HVPlanFile
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json'
        [System.IO.File]::WriteAllText($path, ([System.IO.File]::ReadAllText($path) -replace '"serversAtStart":\s*1', '"serversAtStart": 2'))
        $first = Invoke-FwRun -Answers @('1', 'OLD-N1')
        $first.Rows[1].Detail | Should -Be '6 of 7 lines are OK; NOT CHECKED: W-7'
        (Get-FwText) | Should -Match 'WARN W-7 NOT CHECKED: the name of today of another server of the start is not known yet\. Choose this step'
        $global:HVLines.Clear()
        $second = Invoke-FwRun -Answers @('2', 'OLD-N2')
        $second.Rows[1].Detail | Should -Be '7 of 7 lines are OK'
        (Get-FwText) | Should -Match 'OK W-7 OLD-N1 answer\(s\) on 445 and 5985 from OLD-N2\.'
        $global:HVNet.Closed = @{ 'OLD-N1:445' = 'no answer in 6 seconds' }
        $global:HVLines.Clear()
        $null = Invoke-FwRun -Answers @('2', '')
        (Get-FwText) | Should -Match 'FAIL W-7 MISSING: from OLD-N2 no answer on OLD-N1:445\. Open these ports between the servers\.'
    }

    # Given Microsoft's checker is not on this server, or fails to run, or a read on the server fails; When task 13.4
    # runs; Then that line reads NOT CHECKED with the reason, the other lines are read, and the step goes on; So that
    # a test that did not run is never taken for an open way; As measured by the lines.
    It 'S-FW-6: a checker that is not there or does not run, or a read that fails, is NOT CHECKED with the reason, never OK' {
        Set-HVPlanFile -Servers 1
        $global:HVNet.CheckerFails = 'The WinRM client cannot process the request'
        Mock Get-ChapterTwoTimeState { throw 'Access is denied' }
        $run = Invoke-FwRun -Answers @('OLD-N1')
        $run.Rows[1].Detail | Should -Be '4 of 6 lines are OK; NOT CHECKED: W-1, W-5'
        $text = Get-FwText
        $text | Should -Match 'WARN W-1 NOT CHECKED: it could not be read: The WinRM client cannot process the request\.'
        $text | Should -Match 'WARN W-5 NOT CHECKED: it could not be read: Access is denied\.'
        Mock Get-Command { $null } -ParameterFilter { "$Name" -like 'Invoke-AzStackHci*Validation' }
        $global:HVLines.Clear()
        $null = Invoke-FwRun -Answers @('')
        (Get-FwText) | Should -Match "WARN W-1 NOT CHECKED: Microsoft's checker is not on this server\. Task 7\.1 installs it\."
    }

    # Given Microsoft's hardware checker passes with a warning, or reports a critical finding; When task 13.3 runs;
    # Then a warning is shown and counted and the line is OK, a critical finding makes the line MISSING and the row
    # GAPS; and the servers of the start whose names are known are judged together; So that Azure's own verdict on
    # the hardware is known hours earlier; As measured by the line, the row and which servers the checker was given.
    It 'S-FW-7: the hardware checker: a warning is shown and counted, a critical finding is MISSING; servers of one start are judged together' {
        Set-HVPlanFile
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json'
        [System.IO.File]::WriteAllText($path, ([System.IO.File]::ReadAllText($path) -replace '"serversAtStart":\s*1', '"serversAtStart": 2'))
        $global:HVNet.Checker[2].Status = 'FAILURE'
        $global:HVNet.Checker[2].Severity = 'WARNING'
        $global:HVNet.Checker[2].Name = 'AzStackHci_Hardware_PhysicalDisk-InstanceCountByGroup'
        $global:HVNet.Checker[2].AdditionalData = @([pscustomobject]@{ Detail = 'three against four disks of one model' })
        $one = Invoke-FwRun -Answers @('1', 'OLD-N1') -Ids '13.1', '13.3'
        $one.Rows[1].Result | Should -Be 'OK'
        (Get-FwText) | Should -Match "OK M-1 Microsoft's checker over OLD-N1: 3 checks, 2 passed, 0 critical, 1 warning\(s\)\."
        $alone = 'INFO OLD-N1 is judged alone: the name of today of another server of the start is not known yet.'
        @($global:HVLines | Where-Object { $_ -eq $alone }).Count | Should -Be 1
        $said = 'WARN PhysicalDisk-InstanceCountByGroup (warning, OLD-N1): three against four disks of one model'
        @($global:HVLines | Where-Object { $_ -eq $said }).Count | Should -Be 1
        $null = Invoke-FwRun -Answers @('2', 'OLD-N2') -Ids '13.1', '13.3'
        @($global:HVNet.Asked)[-1] | Should -Be 'checker hardware OLD-N2+OLD-N1'
        $global:HVNet.Checker[2].Severity = 'CRITICAL'
        $global:HVLines.Clear()
        $bad = Invoke-FwRun -Answers @('2', '') -Ids '13.1', '13.3'
        $bad.Rows[1].Result | Should -Be 'GAPS'
        (Get-FwText) | Should -Match 'FAIL M-1 MISSING: .* 1 critical, 0 warning\(s\); critical: PhysicalDisk-InstanceCountByGroup\. Set right what'
    }

    # Given the rows of the two official lists; When they are turned into what can be tried; Then a row with a path
    # or a scheme is tried by its name and port, a row with a star or a placeholder is not tried by name, the time
    # service is not a TCP attempt, and an address is public or private by its range; and Microsoft's checker is
    # never run for a repair; So that every row of the lists is either tried or said; As measured by the targets and
    # the text of the part.
    It 'S-FW-8: every row of the lists is tried by name and port, or said as not triable; the checker is never run for a repair' {
        $lists = Get-ChapterTwoEndpoints
        @($lists.RegionRows).Count | Should -Be 85
        $targets = @($lists.RegionRows | ForEach-Object { ConvertTo-FirewallTarget -Row $_ })
        $kinds = @('tcp', 'name', 'time' | ForEach-Object { $kind = $_; @($targets | Where-Object { $_.Kind -eq $kind }).Count })
        ($kinds -join '|') | Should -Be '73|11|1'
        $row = ConvertTo-FirewallTarget -Row @{ Id = 67; Address = 'http://www.microsoft.com/pkiops'; Port = 80 }
        "$($row.Name):$($row.Port):$($row.Kind)" | Should -Be 'www.microsoft.com:80:tcp'
        (ConvertTo-FirewallTarget -Row @{ Id = 73; Address = 'https://eastus.obo.arc.azure.com'; Port = 8084 }).Port | Should -Be 8084
        (ConvertTo-FirewallTarget -Row @{ Id = 49; Address = 'yourhcikeyvaultname.vault.azure.net'; Port = 443 }).Kind | Should -Be 'name'
        foreach ($private in '10.1.2.3', '172.16.0.1', '172.31.255.1', '127.0.0.1', '169.254.1.1', '100.64.0.1', 'fd00::1', 'fe80::1') {
            (Test-ChapterTwoPublicAddress -Address $private) | Should -Be $false -Because $private
        }
        foreach ($public in '20.50.1.1', '172.32.0.1', '100.128.0.1', '2603:1030::1') {
            (Test-ChapterTwoPublicAddress -Address $public) | Should -Be $true -Because $public
        }
        # The checker is never run with its switch for a repair, and its log goes next to the script.
        $part = [System.IO.File]::ReadAllText((Join-Path $script:C2Root 'Server/Checker.ps1'))
        $part | Should -Not -Match '-Repair'
        $part | Should -Match "OutputPath = \(Get-OutputPath 'HyperV-Node\.checker'\)"
    }

    # Given a firewall that closes two addresses, then a server that goes out through a proxy; When tasks 13.4 and
    # 13.6 run; Then the firewall report holds one row for every row of the two lists, with its line, its port and
    # its answer: a closed address reads DOES NOT ANSWER with the reason, a row with a star reads as not tried and
    # to be allowed, no row that was not tried reads as one that answers, the note counts them, and a second run
    # does not keep the rows of the first; So that the people of the firewall get every address with its port, not a
    # count; As measured by the rows and the text of the page.
    It 'S-FW-9: the firewall report holds every row of both lists with its port and its answer, and never an untried row as answering' {
        Set-HVPlanFile -Servers 1
        $lists = Get-ChapterTwoEndpoints
        $all = @($lists.RegionRows).Count + @($lists.MakerRows).Count
        $global:HVNet.Closed = @{ 'management.azure.com:443' = 'no answer in 6 seconds'; 'crl3.digicert.com:80' = 'failed ConnectionRefused' }
        $null = Invoke-FwRun -Answers @('OLD-N1') -Ids '13.1', '13.4', '13.6'
        $rows = @(Get-FirewallRows)
        $rows.Count | Should -Be $all
        @($rows | Where-Object { $_.Answer -like 'DOES NOT ANSWER*' }).Count | Should -Be 3
        @($rows | Where-Object { $_.Answer -like 'not tried: a star or a placeholder*' }).Count | Should -Be 11
        @($rows | Where-Object { $_.Answer -eq 'answers' }).Count | Should -Be ($all - 3 - 11 - 1)
        @($rows | Where-Object { $_.Line -eq 'W-3' }).Count | Should -Be 4
        $page = [System.IO.File]::ReadAllText([System.IO.Path]::Combine((Get-HVFolder), 'HyperV-Node.firewall-AZN-01.html'))
        $page | Should -Match '<th>LINE</th><th>ROW</th><th>PART</th><th>NEEDED</th><th>ADDRESS</th><th>PORT</th><th>ANSWER</th>'
        $one = '<td>W-2</td><td>\d+</td><td>[^<]*</td><td>[^<]*</td><td>[^<]*management\.azure\.com[^<]*</td><td>443</td>'
        $page | Should -Match ($one + '<td>DOES NOT ANSWER \(no answer in 6 seconds\)</td>')
        $two = '<td>W-3</td><td>3</td><td>certificate revocation</td><td>deployment and after</td><td>http://crl3\.digicert\.com/\*</td>'
        $page | Should -Match ($two + '<td>80</td><td>DOES NOT ANSWER \(failed ConnectionRefused\)</td>')
        $page | Should -Match "The table below holds every row of both lists: $($all - 15) answer, 3 do not answer, 12 could not be tried\."
        $page | Should -Match '<span class="pill warn">not ready</span>'
        # The rules for the people of the firewall: the addresses of the plan are the source.
        $from = 'the servers AZN-01 \(10\.10\.50\.11\); the cluster&#39;s services 10\.10\.50\.60 to 10\.10\.50\.65'
        $page | Should -Match "<h2>What the firewall must allow</h2>"
        $page | Should -Match "<td>To Azure</td><td>$from</td><td>the 85 row\(s\) of Microsoft&#39;s list for East US</td><td>TCP [\d, ]+</td>"
        $page | Should -Match '11 row\(s\) hold a star or a placeholder: allow them by their name pattern\.'
        $page | Should -Match '<td>Encrypted traffic</td>.*Azure Local takes no inspection of HTTPS'
        $page | Should -Match "<td>Time</td><td>$from</td><td>the time source of each server</td><td>UDP 123</td>"
        $page | Should -Match '<td>Between the servers</td><td>every server of the plan</td><td>every other server of the plan</td><td>TCP 445, 5985</td>'
        # Through a proxy no row is tried, and none reads as answering; the rows of the first run are gone.
        $global:HVNet.Closed = @{}
        $global:HVNet.Proxy = @{ Proxy = 'proxy.corp.example:8080'; Script = '' }
        $null = Invoke-FwRun -Answers @('OLD-N1') -Ids '13.1', '13.4'
        $rows = @(Get-FirewallRows)
        $rows.Count | Should -Be $all
        @($rows | Where-Object { $_.Answer -eq 'answers' -or $_.Answer -like 'DOES NOT ANSWER*' }).Count | Should -Be 0
        @($rows | Where-Object { $_.Answer -eq 'not tried: the server goes out through a proxy; read line W-1' }).Count | Should -Be ($all - 12)
    }
}
