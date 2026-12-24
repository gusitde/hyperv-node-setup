# Step 18 of chapter 2, task 18.2: each line by itself (S-ADD-22), the reads that fail (S-ADD-23), which server is meant and what leaves
# the task out (S-ADD-24), and the read that runs on both sides (S-ADD-26). The runs as a whole are in Chapter2.JoinServer.Tests.ps1.
# The stand-in: Helpers/Extra.JoinServer.ps1. No test reaches a real server, a real directory or Azure. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # Tasks 18.1 and 18.2 in one run: the row of 18.2.
    function script:Invoke-LineRun {
        param([string[]]$Answers = @('1', '1'), [string[]]$Ids = @('18.1', '18.2'))
        foreach ($list in $global:HVAnswers, $global:HVLines, $global:HVConsole, $global:HVPrompts, $global:HVFit.Asked) { $list.Clear() }
        $run = Invoke-HVEntryRun -Key 18 -Ids $Ids -Answers $Answers
        return @($run.Rows | Where-Object { $_.Id -eq '18.2' })[0]
    }
    # What the task said of one line, from its mark to the next one.
    function script:Get-LineSaid {
        param([string]$Id)
        $all = (@($global:HVLines | Where-Object { $_ -notmatch '^\w+ checked: ' }) -join ' ') -replace '\s+', ' '
        return [regex]::Match($all, "(OK|FAIL|WARN) $Id .*?(?= (OK|FAIL|WARN) N-\d|\z)").Value
    }
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVNew', 'HVServers', 'HVServerReads', 'HVGuard', 'HVJoin', 'HVFit'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 18, task 18.2: each line by itself' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVFit
        Install-HVFitMocks
    }

    # Given a server that fits but for one thing; When task 18.2 compares it; Then the line of that thing is MISSING with what was
    # found, and every other line stays OK; or, where the thing is no fault, all of them do; So that each fault is found by its own line
    # and nothing else is blamed; As measured by the row and the text of the line in each case.
    It 'S-ADD-22: <Id> <Why>' -ForEach @(
        @{ Id = 'N-2'; Why = 'a server that is a node of a cluster'; Do = { $global:HVFit.Marks.Cluster = 'AZL-FAR'; $global:HVFit.Marks.Domain = $true }
            Want = '^FAIL N-2 MISSING: it is a node of the cluster AZL-FAR; it is a member of a domain\. A server joins with a fresh system: step 14' }
        @{ Id = 'N-2'; Why = 'a released server that is not cleared'; Do = { Set-HVRelease @{ 'ABC1232' = 'released' } }
            Want = '^FAIL N-2 MISSING: it is the old node OLD-N2: step 17 has released it, and step 14 has not cleared it yet\. It joins once step 14' }
        @{ Id = 'N-3'; Why = 'a drive that is sick, and two that are not empty'
            Do = { $global:HVFit.Seen.Drives[0].Health = 'Warning'; foreach ($n in 1, 2) { $global:HVFit.Seen.Drives[$n].CanPool = $false } }
            Want = '^FAIL N-3 MISSING: 1 of its 8 drives are not healthy; 2 of its 8 drives are not empty\. .+ task 14\.7\.$' }
        @{ Id = 'N-3'; Why = 'no data drive at all'; Do = { $global:HVFit.Seen.Drives = @() }
            Want = '^FAIL N-3 MISSING: it has no data drive, and AZN-01 gives the pool 6 x' }
        @{ Id = 'N-4'; Why = 'a port that has another name'; Do = { $global:HVFit.Seen.Ports[1].Name = 'Ethernet 7' }
            Want = '^FAIL N-4 MISSING: it has no port of the name Port2\. The networks of the cluster go by the names of the ports: rename' }
        @{ Id = 'N-4'; Why = 'a port without a link'; Do = { $global:HVFit.Seen.Ports[1].Up = $false }
            Want = '^FAIL N-4 MISSING: its port Port2 has no link\.' }
        @{ Id = 'N-4'; Why = 'a port of the node without a link'; Do = { $global:HVFit.Node.Ports[1].Up = $false }
            Want = '^FAIL N-4 MISSING: the port Port2 of AZN-01 has no link, so its speed is not known\.' }
        @{ Id = 'N-5'; Why = 'a storage port with a VLAN and the default route'
            Do = { $global:HVFit.Seen.Ports[2].Vlan = 711; $global:HVFit.Seen.Ports[2].Route = $true }
            Want = '^FAIL N-5 MISSING: its storage port Port3 carries the VLAN 711 and carries the default route\. The join sets these ports itself' }
        @{ Id = 'N-5'; Why = 'storage on the ports of the management'; Ok = $true
            Do = { $all = $global:HVJoin.Network.Intents[0]; $all.Storage = $true; $all.Vlans = @('711', '712'); $global:HVJoin.Network.Intents = @($all) }
            Want = '^OK N-5 storage has no ports of its own in this cluster\.$' }
        @{ Id = 'N-5'; Why = 'a cluster without a storage network'; Ok = $true
            Do = { $global:HVJoin.Network.Intents = @($global:HVJoin.Network.Intents[0]) }
            Want = '^OK N-5 the cluster has no storage network yet: task 18\.4 names its ports, and this is read again after it\.$' }
        @{ Id = 'N-4, N-5'; Why = 'a storage port without a link'; Do = { $global:HVFit.Seen.Ports[3].Up = $false }
            Want = '^FAIL N-5 MISSING: its storage port Port4 has no link\.' }
        @{ Id = 'N-6'; Why = 'its address on the second port'
            Do = { $global:HVFit.Seen.Ports[0].Addresses = @(); $global:HVFit.Seen.Ports[1].Addresses = @('10.10.50.12') }
            Want = '^FAIL N-6 MISSING: its address 10\.10\.50\.12 is on Port2, and the first management port is Port1\.' }
        @{ Id = 'N-6'; Why = 'another address'; Do = { $global:HVFit.Seen.Ports[0].Addresses = @('10.10.50.99') }
            Want = '^FAIL N-6 MISSING: its address 10\.10\.50\.12 is on no port, and the first management port is Port1\.' }
        @{ Id = 'N-6'; Why = 'an address of the services of the cluster'
            Do = { $n = (Read-ChapterTwoParameters).network
                $n.servicesFirst = '10.10.50.10'
                Save-ChapterTwoParameters -Sections ([ordered]@{ network = $n }) }
            Want = '^FAIL N-6 MISSING: 10\.10\.50\.12 lies in the range of the services of the cluster \(10\.10\.50\.10 to 10\.10\.50\.65\)\.' }
        @{ Id = 'N-7'; Why = 'another DNS server'; Do = { $global:HVFit.Seen.Dns = @('10.10.50.2') }
            Want = '^FAIL N-7 MISSING: its DNS servers: 10\.10\.50\.2; those of AZN-01: 10\.10\.50\.2, 10\.10\.50\.3\. Task 9\.2 names both' }
        @{ Id = 'N-7'; Why = 'no time server in common'; Do = { $global:HVFit.Seen.Time = @('192.0.2.7'); $global:HVFit.Seen.TimeAt = @('192.0.2.7') }
            Want = '^FAIL N-7 MISSING: its time servers: 192\.0\.2\.7; those of AZN-01: DC01\.corp\.example\.' }
        @{ Id = 'N-7'; Why = 'a time server in common by its name'; Ok = $true
            Do = { $global:HVFit.Seen.Time = @('time.example', 'DC01.corp.example'); $global:HVFit.Seen.TimeAt = @(); $global:HVFit.Node.TimeAt = @() }
            Want = '^OK N-7 DNS 10\.10\.50\.2, 10\.10\.50\.3; time from DC01\.corp\.example, as on AZN-01\.$' }
        @{ Id = 'N-8'; Why = 'a closed way in both directions'
            Do = { $global:HVFit.Seen.Files = $global:HVFit.Seen.Remote = $global:HVFit.Node.Remote = $false }
            Want = '^FAIL N-8 MISSING: AZN-02 does not reach AZN-01 on port 445 and 5985; AZN-01 does not reach AZN-02 on port 5985\. Open' }
        @{ Id = 'N-8'; Why = 'port 445 of a fresh system is closed'; Ok = $true; Do = { $global:HVFit.Node.Files = $false }
            Want = '^OK N-8 AZN-02 reaches AZN-01 on 445' }
        @{ Id = 'N-9'; Why = 'a server that is not registered'; Do = { $global:HVFit.Machine = $null }
            Want = '^FAIL N-9 MISSING: Azure lists no machine AZN-02 in the resource group rg-azl-old\. Task 14\.9 registers' }
        @{ Id = 'N-9'; Why = 'a server that is away, in another region'
            Do = { $global:HVFit.Machine.properties.status = 'Disconnected'; $global:HVFit.Machine.location = 'westeurope' }
            Want = '^FAIL N-9 MISSING: Azure says that it is disconnected; its region is westeurope, that of the nodes eastus\.' }
        @{ Id = 'N-9'; Why = 'nodes that live in another resource group'; Do = { $global:HVJoin.Azure.ResourceGroup = 'rg-other' }
            Want = '^FAIL N-9 MISSING: its resource group is rg-azl-old, that of the nodes rg-other\.' }
        @{ Id = 'N-9'; Why = 'nodes of another subscription and tenant'
            Do = { $global:HVJoin.Azure.Subscription = 'the-other-one'; $global:HVJoin.Azure.Tenant = 'the-other-tenant' }
            Want = '^FAIL N-9 MISSING: its subscription is 1{8}-.+, that of the nodes the-other-one; its tenant is .+ nodes the-other-tenant\.' }) {
        $null = & $Do
        $row = Invoke-LineRun
        $ids = @($Id -split ', ')
        if ($Ok) { $row.Detail | Should -Be '10 of 10 lines are OK' } else { $row.Detail | Should -Be "$(10 - $ids.Count) of 10 lines are OK; MISSING: $Id" }
        Get-LineSaid -Id $ids[-1] | Should -Match $Want
        @($global:HVLines | Where-Object { $_.Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given one part that cannot be read, of the cluster, of the node, of the server's record in Azure, of the directory or of the old
    # cluster; When task 18.2 judges the server; Then every line that needs this part reads NOT CHECKED with the reason, never OK, the
    # others stand, and the table is shown; So that a read that failed is never taken for a server that fits; As measured by the row
    # in each case and the reason in the first of its lines.
    It 'S-ADD-23: without <Part> the lines <Lines> are NOT CHECKED' -ForEach @(
        @{ Part = 'the version of the cluster'; Lines = 'N-1'; Do = { $global:HVJoin.Fails['System'] = 'no answer of the test' } }
        @{ Part = 'the storage of the cluster'; Lines = 'N-3'; Do = { $global:HVJoin.Fails['Storage'] = 'no answer of the test' } }
        @{ Part = 'the networks of the cluster'; Lines = 'N-4, N-5, N-6'; Do = { $global:HVJoin.Fails['Network'] = 'no answer of the test' } }
        @{ Part = 'the place of the cluster in Azure'; Lines = 'N-9'; Do = { $global:HVJoin.Fails['Azure'] = 'no answer of the test' } }
        @{ Part = 'the node'; Lines = 'N-4, N-7, N-8'; Do = { $global:HVFit.Fails['Node'] = 'no answer of the test' } }
        @{ Part = 'the node and a noted version'; Lines = 'N-1, N-4, N-7, N-8'
            Do = { $global:HVFit.Fails['Node'] = 'no answer of the test'; Set-HVFitNotes -Images @{ '1' = 'AB'; '2' = 'AB' } } }
        @{ Part = 'an answer of Azure'; Lines = 'N-9'; Do = { $global:HVFit.Fails['Machine'] = 'no answer of the test' } }
        @{ Part = 'an answer of the directory'; Lines = 'N-10'; Do = { $global:HVFit.Fails['Account'] = 'no answer of the test' } }
        @{ Part = 'the list of step 17'; Lines = 'N-2'
            Do = { [System.IO.File]::WriteAllText((Get-GuardFilePath -Kind 'takedown'), '{ no answer of the test') } }) {
        $null = & $Do
        $row = Invoke-LineRun
        $row.Result | Should -Be 'GAPS'
        $count = 10 - @($Lines -split ', ').Count
        $row.Detail | Should -Be "$count of 10 lines are OK; NOT CHECKED: $Lines"
        foreach ($id in @($Lines -split ', ')) { Get-LineSaid -Id $id | Should -Match "^WARN $id NOT CHECKED: it could not be read: \S.+ Read it again" }
        if ($Part -ne 'the list of step 17') { Get-LineSaid -Id @($Lines -split ', ')[0] | Should -Match 'it could not be read: no answer of the test\. Read' }
        $console = $global:HVConsole -join "`n"
        $console | Should -Match '(?m)^Name\s+AZN-01\s+AZN-02, service tag ABC1232\s*$'
        if ($Part -like 'the node*') { $console | Should -Match '(?m)^Port Port1\s+not read\s+10 Gbit/s\s*$' }
    }

    # Given an old cluster that does not name the service tag of a node, or that nobody can read any more, and a server of which nobody
    # knows then whether it was one of its nodes; When task 18.2 judges it; Then its line reads NOT CHECKED and not MISSING, with the way
    # to say that the old cluster is gone; So that a doubt is told as a doubt; As measured by the line.
    It 'S-ADD-23: an old cluster that nobody can read leaves a doubt, and the line says so' {
        $untold = @{ Name = 'AZL-OLD'; Nodes = @(@{ Name = 'OLD-N2'; State = 'Up'; Serial = '' }) }
        Mock Get-ChapterTwoClusterBase { $untold } -ParameterFilter { $Node -like 'OLD-*' }
        [System.IO.File]::Delete((Get-GuardFilePath -Kind 'takedown'))
        (Invoke-LineRun).Detail | Should -Be '9 of 10 lines are OK; NOT CHECKED: N-2'
        Get-LineSaid -Id 'N-2' | Should -Match 'may be the node OLD-N2 of the old cluster AZL-OLD, which does not name the service tag of that node\.'
        $global:HVJoin.Of = @{ 'AZN-01' = 'AZL-NEW' }
        (Invoke-LineRun).Detail | Should -Be '9 of 10 lines are OK; NOT CHECKED: N-2'
        $said = Get-LineSaid -Id 'N-2'
        $said | Should -Match '^WARN N-2 NOT CHECKED: AZN-02 \(service tag ABC1232\) may be a node of the old cluster AZL-OLD, which could not be read now'
        $said | Should -Match 'If that cluster is gone for good, say so in the catch-up \(letter C on the first page\)'
    }

    # Given more than one server that is no node yet, one alone, a server that does not answer, or that is another one; and a session that cannot
    # ask, a cluster that was not read, one that is no Azure Local system or is not that of the parameters, and a plan whose servers
    # are nodes already; When task 18.2 is reached; Then the server is chosen or told, a server that is not reached or not proven fails the
    # task, and the others leave it out with the reason; So that no server is compared that was not meant; As measured by the rows.
    It 'S-ADD-24: one server is told, more are chosen, and what does not fit the task leaves it out with the reason' {
        (Invoke-LineRun -Answers @('1', '2')).Result | Should -Be 'FAIL'
        ($global:HVPrompts -join ' ') | Should -Not -Match 'ABC1231'
        ($global:HVConsole -join ' ') | Should -Match 'AZN-02, service tag ABC1232.+AZN-03, service tag ABC1233'
        ($global:HVLines -join ' ') | Should -Match 'the system at 10\.10\.50\.13 is the server with the service tag ABC1232'
        $global:HVNew.Reaches = $false
        (Invoke-LineRun).Detail | Should -Match 'the new system of AZN-02 could not be reached at 10\.10\.50\.12, port 5986'
        $global:HVNew.Reaches = $true
        $global:HVJoin.Base.Nodes += @{ Name = 'AZN-03'; State = 'Up'; Model = 'Server R1'; Serial = '' }
        (Invoke-LineRun -Answers @('1')).Detail | Should -Be '10 of 10 lines are OK'
        ($global:HVLines -join ' ') | Should -Match 'INFO One server of the parameters is no node of AZL-NEW yet: AZN-02, service tag ABC1232\.'
        $global:HVJoin.Base.Nodes += @{ Name = 'AZN-02'; State = 'Up'; Model = 'Server R1'; Serial = 'ABC1232' }
        (Invoke-LineRun).Detail | Should -Be 'every server of the parameters is a node of AZL-NEW already: task 9.2 names a further one'
        (Invoke-LineRun -Answers @('2')).Detail | Should -Be 'the parameters file is that of the cluster AZL-NEW, and task 18.1 read AZL-OLD'
        $global:HVJoin.System = @{ Version = ''; Initial = ''; Package = ''; Switchless = '' }
        (Invoke-LineRun).Detail | Should -Be 'AZL-NEW is no Azure Local system, and this step adds a server to such a system alone'
        (Invoke-LineRun -Ids @('18.2') -Answers @()).Detail | Should -Be 'task 18.1 has read no cluster in this run: the server is compared with that one'
        $unnamed = (Read-ChapterTwoParameters).cluster
        $unnamed.name = ''
        Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $unnamed })
        $global:HVJoin.System.Version = '12.2606.1003.205'
        (Invoke-LineRun).Detail | Should -Be 'task 9.2 has not named the cluster and its servers yet'
        Set-HVCanAsk $false
        (Invoke-LineRun -Answers @()).Detail | Should -Be 'this session cannot ask: the server is chosen at the console of the server'
    }
}

Describe 'Step 18, task 18.2: the read that runs on both sides' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Mock Get-NetIPAddress {
            $all = @('Port1', '10.10.50.12'), @('Port3', '169.254.7.7'), @('Port1', '10.10.50.13')
            foreach ($one in $all) { @{ InterfaceAlias = $one[0]; IPAddress = $one[1] } }
        }
        Mock Get-NetRoute { @{ InterfaceIndex = 4; RouteMetric = 256 } }
        Mock Get-DnsClientServerAddress { @{ ServerAddresses = @('10.10.50.2', '10.10.50.3') } }
        $script:Clock = @{ Type = 'NTP'; NtpServer = '10.10.50.2,0x8 localhost,0x9' }
        Mock Get-ItemProperty { [pscustomobject]$script:Clock } -ParameterFilter { $LiteralPath -like '*W32Time*' }
        Mock Get-ItemProperty { [pscustomobject]@{ CurrentBuild = '26100'; UBR = 34034 } } -ParameterFilter { $LiteralPath -like '*CurrentVersion' }
        Mock w32tm.exe { 'localhost,0x9' }
        Mock Get-Disk { @{ Number = 6; IsBoot = $true; IsSystem = $true }, @{ Number = 0; IsBoot = $false; IsSystem = $false } }
        # Pester makes no stand-in for this command of Windows: the test gives its name to this function.
        function script:Get-LineDrive {
            [CmdletBinding()] param()
            $all = @('0', 'SAS', 'EXAMPLE SSD', $true), @('1', 'NVMe', 'EXAMPLE SSD', $false), @('6', 'SATA', 'EXAMPLE BOOT', $false),
            @('7', 'SATA', 'DELLBOSS VD', $false), @('8', 'USB', 'Example Flash', $false), @('9', 'SAS', 'Virtual HDD', $false)
            foreach ($d in $all) {
                $one = @{ DeviceId = $d[0]; BusType = $d[1]; FriendlyName = $d[2]; CanPool = $d[3] }
                [pscustomobject]($one + @{ MediaType = 'SSD'; Size = 373GB; HealthStatus = 'Healthy' })
            }
        }
        Mock Get-NetAdapter {
            [pscustomobject]@{ Name = 'Port3'; Status = 'Disconnected'; Speed = 0; VlanID = 711; InterfaceIndex = 7 }
            [pscustomobject]@{ Name = 'Port1'; Status = 'Up'; Speed = 10000000000; VlanID = $null; InterfaceIndex = 4 }
        }
        Mock Get-Content { '{ "SolutionVersion": "12.2606.1003" }' } -ParameterFilter { $LiteralPath -like '*VSRInfo.json' }
        $script:Made = [DateTime]::SpecifyKind([DateTime]'2026-12-17 12:00', 'Utc').ToLocalTime()
        Mock Get-CimInstance { [pscustomobject]@{ InstallDate = $script:Made } } -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' }
        Mock Get-CimInstance { @{ NumberOfCores = 16 }, @{ NumberOfCores = 16 } } -ParameterFilter { $ClassName -eq 'Win32_Processor' }
        Mock Get-CimInstance { [pscustomobject]@{ TotalPhysicalMemory = 256GB } } -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }
        # A connection that only the named ports take.
        $script:Open = @(445, 5985)
        $script:Tried = @()
        Mock New-Object {
            $client = [pscustomobject]@{ Connected = $false }
            $client | Add-Member -MemberType ScriptMethod -Name Close -Value { }
            $client | Add-Member -MemberType ScriptMethod -Name BeginConnect -Value {
                param($to, $port)
                $script:Tried += "${to}:$port"
                $this.Connected = ($script:Open -contains $port)
                $wait = [pscustomobject]@{} | Add-Member -MemberType ScriptMethod -Name WaitOne -Value { param($ms) $ms -le 5000 } -PassThru
                return [pscustomobject]@{ AsyncWaitHandle = $wait }
            }
            return $client
        } -ParameterFilter { $TypeName -eq 'System.Net.Sockets.TcpClient' }
    }

    # Given another side that takes a connection on one of the two ports alone; When the read runs; Then it says for each port whether the
    # other side took it, and has tried both there; So that a closed way is found before the join; As measured by the answer and by
    # what was tried.
    It 'S-ADD-26: the read tries both ports of the other side' {
        Set-Alias -Name 'Get-PhysicalDisk' -Value 'Get-LineDrive' -Scope Local
        foreach ($port in 445, 5985) {
            $script:Open = @($port)
            $script:Tried = @()
            $read = & $script:JoinRead 'AZN-01.corp.example'
            "$($read.Files) $($read.Remote)" | Should -Be "$($port -eq 445) $($port -eq 5985)"
            $script:Tried | Should -Be @('AZN-01.corp.example:445', 'AZN-01.corp.example:5985')
        }
    }

    # Given a server with an address that Windows gave itself, a port without a link, a boot card, a USB drive and a virtual one; and then one that
    # takes its time from its domain and has no file of its version; When the read runs there; Then only what counts is in the
    # answer: its data drives, the addresses that somebody set, the time servers that are in use, its version or none; So that the
    # lines judge the server and not what lies beside it; As measured by the answer.
    It 'S-ADD-26: the read gives the data drives, the set addresses, the time servers in use, and the version when the file is there' {
        Set-Alias -Name 'Get-PhysicalDisk' -Value 'Get-LineDrive' -Scope Local
        $read = & $script:JoinRead '127.0.0.1'
        $read.Build | Should -Be '26100.34034'
        $read.Installed | Should -Be '2026-12-17 12:00'
        $read.Version | Should -Be '12.2606.1003'
        @($read.Ports | ForEach-Object { $_.Name }) | Should -Be @('Port1', 'Port3')
        $read.Ports[0].Addresses | Should -Be @('10.10.50.12', '10.10.50.13')
        @($read.Ports | ForEach-Object { "$($_.Up) $($_.Speed) $($_.Vlan) $($_.Route)" }) | Should -Be @('True 10000000000 0 True', 'False 0 711 False')
        @($read.Ports[1].Addresses).Count | Should -Be 0
        $read.Dns | Should -Be @('10.10.50.2', '10.10.50.3')
        $read.Time | Should -Be @('10.10.50.2', 'localhost')
        $read.TimeAt | Should -Contain '10.10.50.2'
        $read.TimeAt | Should -Contain '127.0.0.1'
        @($read.Drives | ForEach-Object { "$($_.Kind) $($_.Health) $($_.CanPool)" }) | Should -Be @('SSD 373 GB Healthy True', 'SSD 373 GB Healthy False')
        "$($read.MemoryGB) $($read.Cores)" | Should -Be '256 32'
        "$($read.Files) $($read.Remote)" | Should -Be 'True True'
        $script:Clock = @{ Type = 'NT5DS'; NtpServer = 'time.windows.com,0x8' }
        Mock Get-Content { throw 'no such file' } -ParameterFilter { $LiteralPath -like '*VSRInfo.json' }
        $domain = & $script:JoinRead '127.0.0.1'
        $domain.Time | Should -Be @('localhost')
        $domain.Version | Should -Be ''
        Mock w32tm.exe { 'The following error occurred: The service has not been started. (0x80070426)' }
        @((& $script:JoinRead '127.0.0.1').Time).Count | Should -Be 0
    }
}
