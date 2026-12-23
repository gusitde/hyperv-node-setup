# Step 13 of chapter 2: the switch report for Azure Local (S-SWR-1 to S-SWR-4). Task 13.5 hears what a switch says
# on each port; task 13.6 writes it into the switch report with the settings that a top-of-rack switch must have for
# Azure Local (Microsoft's, with the VLANs of the plan) and with each port held against them. The wizard signs in
# to no switch and prints no command of a switch. The stand-in: Helpers/Extra.Cables.ps1. Fictional names only.
# ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Os10 = 'Example Networking OS10 Enterprise. OS Version: 10.5.6.1. System Type: S5248F-ON'
    # A port as task 13.5 holds it, from what a switch says.
    function script:New-SwrPort {
        param([string]$Name = 'NIC1', [string]$Speed = '25 Gbps', [hashtable]$Says = @{})
        return (ConvertTo-CablesNeighbour -Port (New-HVCablePort -Name $Name -Speed $Speed -Parts (New-HVHeardSwitch @Says)))
    }
    # The rows of one port by setting: its check, and what the switch says.
    function script:Get-SwrChecks {
        param($File, $Port)
        $map = @{}
        foreach ($row in @(Get-SwitchPortRows -File $File -Neighbours @($Port))) { $map["$($row.Setting)"] = "$($row.Check)|$($row.'The switch says')" }
        return $map
    }
    $script:Good = @{ FrameSize = 9216; Vlan = 99; PfcBits = 8; Shares = @(49, 0, 0, 50, 0, 0, 0, 1); Vlans = @(7, 711); About = $script:Os10 }
    $script:Through = @{ network = @{ storageThroughSwitches = $true } }
}
AfterAll {
    Remove-Variable -Name HVWho, HVServers, HVServerReads, HVCables -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 13: the switch report holds the settings for Azure Local and each port against them' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVServers
        Install-HVServerMocks
        Set-HVCables
        Install-HVCablesMocks
    }

    # Given a plan with storage through switches, and a server whose two fast ports each hear a switch that says
    # everything as Microsoft's policy asks; When tasks 13.5 and 13.6 run; Then the switch report holds the settings
    # for Azure Local with the storage VLANs, the priorities and the shares, names the Dell switches of Microsoft's
    # list, prints no command of a switch, and holds six rows for each of the two ports, all OK; So that the people
    # of the network have the whole of what to set, and proof of what is set; As measured by the page and the line.
    It 'S-SWR-1: the report names every setting for Azure Local with the values of the plan, and each port reads OK when its switch says them' {
        Set-HVPlanFile
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json'
        $text = [System.IO.File]::ReadAllText($path) -replace '"prefixLength":\s*24', '"prefixLength": 24, "storageThroughSwitches": true'
        [System.IO.File]::WriteAllText($path, $text)
        $two = $script:Good + @{ Name = 'SW-B'; Port = 'ethernet1/1/2' }
        $two.Vlans = @(7, 712)
        $global:HVCables['OLD-N1'].Ports = @((New-HVCablePort -Name 'NIC1' -Parts (New-HVHeardSwitch @script:Good -Port 'ethernet1/1/1')),
            (New-HVCablePort -Name 'NIC2' -Parts (New-HVHeardSwitch @two)))
        $null = Invoke-HVEntryRun -Key 13 -Ids '13.1', '13.5', '13.6' -Answers @('1', 'OLD-N1', 'y')
        $said = 'INFO Switch report: 11 setting(s) for Azure Local, 12 row(s) of the ports against them, 0 not OK.'
        @($global:HVLines | Where-Object { $_ -eq $said }).Count | Should -Be 1
        $page = [System.IO.File]::ReadAllText([System.IO.Path]::Combine((Get-HVFolder), 'HyperV-Node.switch-AZN-01.html'))
        $page | Should -Match '<h2>What the switch must be set to for Azure Local</h2>'
        $page | Should -Match 'The plan says: the storage goes through switches\.'
        $page | Should -Match 'VLAN 711 on the first switch only, VLAN 712 on the second only: tagged, with no address on the switch'
        $page | Should -Match 'On, for priority 3 only: the storage is the one class that loses no frame\.'
        $shares = 'Priority 3, storage: at least 50 percent\. Priority 7, the heartbeat of the cluster: 1 percent on a port of 25 Gbps or more'
        $page | Should -Match "$shares, 2 percent"
        $page | Should -Match '<td>Largest frame</td><td>9216 bytes on the ports to the servers\.</td>'
        $page | Should -Match 'S52xx series \(SmartFabric OS10 10\.5\.4 or later\)'
        $page | Should -Match 'The wizard signs in to no switch and changes none for this page; optional task 13\.7 reads'
        $page | Should -Not -Match 'switchport|priority-flow-control mode|service-policy'
        $page | Should -Match '<th>PORT</th><th>SWITCH</th><th>SETTING</th><th>WANTED</th><th>THE SWITCH SAYS</th><th>CHECK</th>'
        $one = '<td>NIC1</td><td>SW-A, its port ethernet1/1/1</td><td>Priority flow control</td><td>on, for priority 3 only</td>'
        $page | Should -Match ($one + '<td>on for priority 3</td><td>OK</td>')
        $two = '<td>NIC2</td><td>SW-B, its port ethernet1/1/2</td><td>Storage VLAN</td><td>[^<]*</td>'
        $page | Should -Match ($two + '<td>it names 2 VLAN\(s\): 7; 712</td><td>OK</td>')
        @([regex]::Matches($page, '<td>OK</td></tr>')).Count | Should -Be 12
        # The rows have a line of their own, so that the page is judged by them too: here every row reads OK.
        $page | Should -Match '<td class="num">N-5</td><td>Every setting of every port that heard a switch is as Azure Local needs</td>'
        $page | Should -Match '12 of 12 row\(s\) read OK'
        $page | Should -Match '<span class="pill ok">ready</span>'
        # The page gives no column a width of its own: a table with many columns fits a small screen.
        $page | Should -Match 'td:first-child,td:nth-child\(2\),td:nth-child\(8\)\{min-width:0\} td\{overflow-wrap:anywhere\}'
        # The mark of a result stays whole there: NOT CHECKED is not cut inside a word.
        $page | Should -Match '\.pill\{white-space:nowrap\}</style>'
    }

    # Given ports whose switch says something else than the policy asks; When the rows are made; Then a frame that
    # is too small, flow control on no priority or on another one, shares that are too small (the heartbeat needs
    # 2 percent on a port of 10 Gbps), a port with no storage VLAN and a storage VLAN that is untagged read NOT AS
    # STORAGE NEEDS; flow control on a further priority and both storage VLANs on one port read LOOK; a system older
    # than the list reads so, and one that is not OS10 is left to a person; So that a wrong setting is seen before
    # the storage is slow; As measured by the rows.
    It 'S-SWR-2: a switch that says something else reads NOT AS STORAGE NEEDS or LOOK, by setting; a system older than the list is said' {
        $bad = @{ FrameSize = 1500; Vlan = 711; PfcBits = 16; Shares = @(69, 0, 0, 30, 0, 0, 0, 1); Vlans = @(7, 8) }
        $bad.About = 'Example OS10 Enterprise. OS Version: 10.5.2.0. System Type: S5232F-ON'
        $rows = Get-SwrChecks -File $script:Through -Port (New-SwrPort -Says $bad)
        $rows['Largest frame'] | Should -Be 'NOT AS STORAGE NEEDS|1500'
        $rows['Priority flow control'] | Should -Be 'NOT AS STORAGE NEEDS|on for priority 4'
        $rows['Shares of the port (ETS)'] | Should -Be 'NOT AS STORAGE NEEDS|priority 3: 30 percent; priority 7: 1 percent'
        $rows['Storage VLAN'] | Should -Be 'NOT AS STORAGE NEEDS|it names 2 VLAN(s): 7; 8'
        $rows['VLAN of untagged frames'] | Should -Be 'NOT AS STORAGE NEEDS|VLAN 711'
        $rows['The switch'] | Should -Match '^OLDER THAN THE LIST\|Example OS10 Enterprise'
        $more = @{ FrameSize = 9216; Vlan = 99; PfcBits = 24; Shares = @(49, 0, 0, 50, 0, 0, 0, 1); Vlans = @(711, 712); About = 'Example SONiC 4.5.0' }
        $look = Get-SwrChecks -File $script:Through -Port (New-SwrPort -Says $more)
        $look['Priority flow control'] | Should -Be 'LOOK|on for priority 3, 4'
        $look['Storage VLAN'] | Should -Be 'LOOK|it names 2 VLAN(s): 711; 712'
        $look['The switch'] | Should -Be 'LOOK|Example SONiC 4.5.0'
        $off = Get-SwrChecks -File $script:Through -Port (New-SwrPort -Says @{ PfcBits = 0 })
        $off['Priority flow control'] | Should -Be 'NOT AS STORAGE NEEDS|on for no priority'
        # The switch reads OK only with a model of the list and a version after the word "version": a model that is
        # not listed, an address that looks like a version, and a version that cannot be read are for a person.
        $good = $script:Good.Clone()
        $good.Remove('About')
        $kind = { param($about) (Get-SwrChecks -File $script:Through -Port (New-SwrPort -Says ($good + @{ About = $about })))['The switch'] }
        (& $kind 'Example OS10 Enterprise. OS Version: 10.5.6.0. System Type: N3248TE-ON') | Should -Match '^LOOK\|'
        (& $kind 'Example OS10 at 10.20.30.40. OS Version: 10.5.6.1. System Type: S5248F-ON') | Should -Match '^OK\|'
        (& $kind 'Example OS10 at 10.20.30.40. System Type: S5248F-ON') | Should -Match '^LOOK\|'
        (& $kind 'Example OS10 Enterprise. OS Version: 10.5.99999999999. System Type: S5248F-ON') | Should -Match '^LOOK\|'
        # A switch on which nothing is set gives all traffic one class with all of the port: that is not a share of
        # the storage. The heartbeat in a class with other traffic is for a person to weigh.
        $flat = New-HVLldpPart -Type 127 -Oui '00-80-C2' -Sub 9 -Data (@(0, 0, 0, 0, 0) + @(100, 0, 0, 0, 0, 0, 0, 0) + @(2, 2, 2, 2, 2, 2, 2, 2))
        $port = New-SwrPort -Says $script:Good
        $port.Shares = Get-CablesShares -Part $flat
        $shares = (Get-SwrChecks -File $script:Through -Port $port)['Shares of the port (ETS)']
        $shares | Should -Match '^NOT AS STORAGE NEEDS\|.*priority 3 shares its class with priority 0, 1, 2, 4, 5, 6, 7'
        $mixed = New-HVLldpPart -Type 127 -Oui '00-80-C2' -Sub 9 -Data (@(0, 0, 1, 0, 0) + @(50, 50, 0, 0, 0, 0, 0, 0) + @(2, 2, 2, 2, 2, 2, 2, 2))
        $port.Shares = Get-CablesShares -Part $mixed
        $shares = (Get-SwrChecks -File $script:Through -Port $port)['Shares of the port (ETS)']
        $shares | Should -Match '^LOOK\|.*priority 7 shares its class with priority 0, 1, 2, 4, 5, 6'
        # Other traffic that is served strictly first comes before every share, also the share of the storage.
        $ahead = New-HVLldpPart -Type 127 -Oui '00-80-C2' -Sub 9 -Data (@(0, 1, 35, 69, 103) + @(49, 0, 0, 50, 0, 0, 0, 1) + @(2, 2, 2, 2, 2, 2, 0, 2))
        $port.Shares = Get-CablesShares -Part $ahead
        $shares = (Get-SwrChecks -File $script:Through -Port $port)['Shares of the port (ETS)']
        $shares | Should -Be 'LOOK|priority 3: 50 percent; priority 7: 1 percent; served before every share: priority 6'
        # A part that does not hold all three tables was not read whole: its shares are not taken as said.
        $short = New-HVLldpPart -Type 127 -Oui '00-80-C2' -Sub 9 -Data (@(0, 1, 35, 69, 103) + @(49, 0, 0, 50, 0, 0, 0, 1))
        (Get-CablesShares -Part $short) | Should -BeNullOrEmpty
        # Each storage VLAN belongs on one switch: the same one named by two switches is for a person to weigh.
        $a = New-SwrPort -Name 'NIC1' -Says $script:Good
        $b = New-SwrPort -Name 'NIC2' -Says ($good + @{ Name = 'SW-B'; About = $script:Os10 })
        $same = @(Get-SwitchPortRows -File $script:Through -Neighbours @($a, $b) | Where-Object { $_.Setting -eq 'Storage VLAN' })
        @($same | ForEach-Object { $_.Check }) | Should -Be @('LOOK', 'LOOK')
        $same[0].'The switch says' | Should -Match 'another switch names VLAN 711 too'
        # The line of the page for the rows: one row that does not read OK, and the page is not ready.
        $line = Get-SwitchPortsLine -Rows @(Get-SwitchPortRows -File $script:Through -Neighbours @($a, $b))
        "$($line.Id)|$($line.Result)|$($line.Found)" | Should -Be 'N-5|NOT CHECKED|2 of 12 row(s) do not read OK'
        # The heartbeat needs 2 percent on a port of 10 Gbps: 1 percent is too little there, and enough at 25 Gbps.
        $slow = Get-SwrChecks -File $script:Through -Port (New-SwrPort -Speed '10 Gbps' -Says $script:Good)
        $slow['Shares of the port (ETS)'] | Should -Be 'NOT AS STORAGE NEEDS|priority 3: 50 percent; priority 7: 1 percent'
        (Get-SwrChecks -File $script:Through -Port (New-SwrPort -Says $script:Good))['Shares of the port (ETS)'] | Should -Match '^OK\|'
        # The plan's own storage VLANs are the ones that are looked for.
        $own = @{ network = @{ storageThroughSwitches = $true; storageVlans = @(801, 802) } }
        (Get-SwrChecks -File $own -Port (New-SwrPort -Says $script:Good))['Storage VLAN'] | Should -Match '^NOT AS STORAGE NEEDS\|'
        $set = @(Get-SwitchOptimumRows -File $own | Where-Object { $_.Setting -eq 'Storage VLANs' })[0]
        $set.'For this cluster' | Should -Match '^VLAN 801 on the first switch only, VLAN 802'
    }

    # Given a switch that says only its name, or that it shares the port without saying how, and a server whose
    # ports hear no switch at all; When the rows are made; Then every setting that was not said reads NOT SAID, the
    # shares that were not read are not taken as said, and with no switch heard one row says so; no such row reads
    # OK; So that silence is never taken for a good setting; As measured by the rows.
    It 'S-SWR-3: what a switch does not say reads NOT SAID, never OK; with no switch heard the report says so' {
        $quiet = Get-SwrChecks -File $script:Through -Port (New-SwrPort -Says @{ Ets = $true })
        $quiet['Largest frame'] | Should -Be 'NOT SAID|nothing'
        $quiet['Priority flow control'] | Should -Be 'NOT SAID|nothing'
        $quiet['Shares of the port (ETS)'] | Should -Be 'NOT SAID|that it shares the port, but not how'
        $quiet['Storage VLAN'] | Should -Be 'NOT SAID|no VLAN by name'
        $quiet['VLAN of untagged frames'] | Should -Be 'NOT SAID|nothing'
        $quiet['The switch'] | Should -Be 'LOOK|SW-A example switch'
        @($quiet.Values | Where-Object { $_ -like 'OK|*' }).Count | Should -Be 0
        $server = ConvertTo-CablesNeighbour -Port (New-HVCablePort -Name 'NIC1' -Parts (New-HVHeardServer -Name 'OLD-N2' -Number 2 -Last 144))
        $none = @(Get-SwitchPortRows -File $script:Through -Neighbours @($server))
        $none.Count | Should -Be 1
        "$($none[0].Switch)|$($none[0].Check)" | Should -Be 'no port heard a switch in this run|NOT SAID'
        (@($none[0].PSObject.Properties.Name) -join '|') | Should -Be 'Port|Switch|Setting|Wanted|The switch says|Check'
        # The shares follow the class that each priority is given; a part that is too short gives no shares.
        $part = New-HVLldpPart -Type 127 -Oui '00-80-C2' -Sub 9 -Data (@(0, 0, 1, 0, 15) + @(40, 60, 0, 0, 0, 0, 0, 0) + @(2, 2, 2, 2, 2, 2, 2, 2))
        $shares = Get-CablesShares -Part $part
        "$($shares[0])|$($shares[3])|$($shares[7])" | Should -Be '40|60|0'
        (Get-CablesShares -Part (New-HVLldpPart -Type 127 -Oui '00-80-C2' -Sub 9 -Data @(0, 0, 0, 0))) | Should -BeNullOrEmpty
        # A class that is served strictly first has no share to judge: the row is for a person to weigh.
        $strict = New-HVLldpPart -Type 127 -Oui '00-80-C2' -Sub 9 -Data (@(0, 1, 35, 69, 103) + @(50, 0, 0, 50, 0, 0, 0, 0) + @(2, 2, 2, 2, 2, 2, 2, 0))
        @((Get-CablesShares -Part $strict).Strict) | Should -Be @(7)
        $port = New-SwrPort -Says $script:Good
        $port.Shares = Get-CablesShares -Part $strict
        $weigh = Get-SwrChecks -File $script:Through -Port $port
        $weigh['Shares of the port (ETS)'] | Should -Be 'LOOK|priority 3: 50 percent; priority 7: 0 percent; served strictly first: priority 7'
        # A switch that names ten VLANs or more may have cut its list short: no storage VLAN among them is for a person.
        $many = $script:Good + @{}
        $many.Vlans = @(1..10)
        (Get-SwrChecks -File $script:Through -Port (New-SwrPort -Says $many))['Storage VLAN'] | Should -Match '^LOOK\|it names 10 VLAN\(s\)'
    }

    # Given a plan that says the storage goes over cables between the servers, and a plan of one server, which says
    # nothing about it; When the settings and the rows are made; Then the page says that the switch needs no setting
    # for the storage and holds only the switch itself and its untagged VLAN for each port, as task 13.5 reads the
    # same plans; and what a switch sends never stops the task: parts that cannot be made are said, and the parts of
    # an earlier read are gone; So that nobody sets up a switch for storage it does not carry, the page never
    # contradicts the task, and the task never fails on the report; As measured by the rows, the note and the parts.
    It 'S-SWR-4: without storage on the switch nothing is asked for it, also for one server; the report never stops the task' {
        $cables = @{ network = @{ storageThroughSwitches = $false } }
        $settings = @(Get-SwitchOptimumRows -File $cables)
        @($settings | ForEach-Object { $_.Setting }) | Should -Be @('The switch', 'The rack', 'LLDP (802.1AB)', 'VLANs (802.1Q)', 'Storage', 'The commands')
        $storage = @($settings | Where-Object { $_.Setting -eq 'Storage' })[0]
        $storage.'For this cluster' | Should -Match 'No storage of this cluster goes through the switch: it carries none of it, and needs no setting for it'
        $none = 'The plan names no switch for the storage: it goes over cables between the servers, or the cluster has one server\.'
        (Get-SwitchOptimumNote -File $cables) | Should -Match $none
        @((Get-SwrChecks -File $cables -Port (New-SwrPort -Says $script:Good)).Keys | Sort-Object) | Should -Be @('The switch', 'VLAN of untagged frames')
        $one = @{ cluster = @{ serversInTheEnd = 1 }; network = @{ } }
        @(Get-SwitchOptimumRows -File $one).Count | Should -Be 6
        @((Get-SwrChecks -File $one -Port (New-SwrPort -Says $script:Good)).Keys).Count | Should -Be 2
        # What a switch sent never stops the task: the parts are left out with a warning, and none of an earlier read stays.
        $ctx = @{ Report = @{ optimum = @{ Title = 'old' }; ports = @{ Title = 'old' }; cables = @{ Title = 'kept' } } }
        Mock Get-SwitchPortRows { throw 'the rows could not be made' }
        Add-SwitchReportParts -Ctx $ctx -File $script:Through -Neighbours @(New-SwrPort -Says $script:Good)
        @($ctx.Report.Keys) | Should -Be @('cables')
        $warn = 'WARN The settings and rows of the switch report could not be made (the rows could not be made): the page holds what the ports heard.'
        @($global:HVLines | Where-Object { $_ -eq $warn }).Count | Should -Be 1
    }
}
