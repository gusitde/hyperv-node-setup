# Step 13 of chapter 2, task 13.7: how the settings of a switch are judged (S-SWRD-5 to 10, 12 and 13). PROPOSALS, from the
# second independent review of the task on 22 December 2026: two ports chosen in the other order, a port that another VLAN
# uses, the policies of other systems, the trust map, a table of VLANs in other words, two ports on one switch port, what
# else is in a storage VLAN, and each part of a setting that has to be right for an OK.
# One rule stands behind them: a line is offered only for a port on which nothing is set yet but what the storage needs;
# and what was not read is never taken for missing.
# NOT RUN AGAINST A REAL SWITCH: the stand-in is Helpers/Extra.SwitchPorts.ps1, written from Dell's documentation.
# No test starts ssh or reaches a switch. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The settings of another system on the same switch: a policy that gives queue 0 most of the port, and a map that
    # puts nearly everything there, the storage and the heartbeat of the cluster too.
    $script:SwjCameras = @('class-map type queuing c5', ' match queue 5', 'qos-map traffic-class cam-map', ' queue 0 qos-group 0-4,6-7',
        ' queue 5 qos-group 5', 'policy-map type queuing cameras', ' class q0', '  bandwidth percent 70', '  random-detect ecn', ' class c5',
        '  bandwidth percent 30')
    # A second policy with the same shares as the one of the storage.
    $script:SwjTwin = @('policy-map type queuing aaa', ' class q0', '  bandwidth percent 49', ' class q3', '  bandwidth percent 50',
        '  random-detect ecn', ' class q7', '  bandwidth percent 1')
}
AfterAll {
    Remove-Variable -Name HVWho, HVServers, HVServerReads, HVCables, HVSwitches -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 13, task 13.7: how the settings of a switch are judged' {
    BeforeEach { Reset-HVSwitchWorld }

    # Given two switches that carry the storage of another server already, each with its own storage VLAN, and a person
    # who chooses the two ports in the other order; When task 13.7 reads them; Then it says that the two ports may have
    # been chosen in the other order, offers nothing on either switch, writes no file for the people of the network and
    # fails; and after r, with the ports chosen the other way round, each switch has its VLAN and gets its lines offered;
    # So that one slip of a person never becomes a request to take a working storage VLAN away; As measured by the WARN
    # line, the questions, the files, what was typed and the rows.
    It 'S-SWRD-5: two ports chosen in the other order are named as that, and nobody is asked to take a VLAN away' {
        $global:HVSwitches.Units['tor-a'].Vlans = @(1, 714); $global:HVSwitches.Units['tor-b'].Vlans = @(1, 713)
        $run = Invoke-HVSwitchRun
        $run.Rows[2].Result | Should -Be 'FAIL'
        $run.Rows[2].Detail | Should -Match ': the two ports may have been chosen in the other order: see the WARN lines\z'
        $said = Get-HVSwitchText
        $said | Should -Match ('WARN NIC1 was chosen for VLAN 713, and tor-a ethernet1/1/5 is on a switch that has VLAN 714 and not VLAN 713: the two ' +
            'ports may have been chosen in the other order\. Nothing is offered and nothing is sent\. Choose r below, and choose them the other way round\.')
        $said | Should -Not -Match 'both there|Send these lines'
        @(Get-ChildItem -LiteralPath (Get-HVFolder) -Filter '*for-the-network-team*').Count | Should -Be 0
        $run = Invoke-HVSwitchRun -More @('r', '2', '1', '10.10.50.252', '', '10.10.50.251', '', 'no', 'no')
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Be 'GAPS|2 of 12 settings OK on 2 switch(es); nothing was sent'
        (Get-HVSwitchText) | Should -Match 'INFO tor-b at 10\.10\.50\.252: these 11 line\(s\) set its storage port\(s\) and VLAN as the storage needs:'
        Get-HVSwitchNotShown | Should -BeNullOrEmpty
    }

    # Given a storage port of tor-a that sends its untagged frames to VLAN 10, as the port of a server in an older cluster
    # does; When task 13.7 reads it; Then no line is offered for it, and the file for the people of the network names VLAN
    # 10; a port that has every line of the storage and such a VLAN reads OK, and its row names the VLAN; and on a switch
    # with another default VLAN than 1 a port in that one counts as a port on which nothing is set; So that a port which
    # something uses today is never set for storage; As measured by the questions, the file and the rows.
    It 'S-SWRD-6: a port whose untagged frames go to another VLAN than the default one of the switch gets no line' {
        $a = $global:HVSwitches.Units['tor-a']
        $a.Vlans = @(1, 10); $a.Ports['ethernet1/1/5'] = @('no shutdown', 'switchport access vlan 10', 'description old cluster')
        $run = Invoke-HVSwitchRun -More @('no')
        $run.Rows[2].Detail | Should -Be '0 of 12 settings OK on 2 switch(es); nothing was sent'
        $said = Get-HVSwitchText
        $said | Should -Not -Match 'Type the name of the switch \(tor-a\)'
        $said | Should -Match 'Type the name of the switch \(tor-b\)'
        Get-HVSwitchFile -Like 'tor-a-10.10.50.251-for-the-network-team.txt' | Should -Match ('Ports to the storage adapters: DIFFERENT\. untagged frames ' +
            'go to VLAN 10, which the switch does not mark as its default one: something may use it\.')
        Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/5' -Vlan 713
        $a.Vlans = @(1, 10, 713); $a.Ports['ethernet1/1/5'] = @($a.Ports['ethernet1/1/5']) -replace 'access vlan 1\z', 'access vlan 10'
        $rows = @(Read-HVSwitchRows)
        Get-HVSwitchResults -Rows $rows | Should -Be 'OK,OK,OK,OK,OK,OK'
        $rows[1].'The switch has' | Should -Be 'a trunk for VLAN 713 alone, an edge port; untagged: VLAN 10'
        $a.Default = 20; $a.Vlans = @(1, 20); $a.Ports['ethernet1/1/5'] = @('no shutdown', 'switchport access vlan 20')
        @(Read-HVSwitchRows)[1].Judged.Send[0] | Should -Be 'switchport mode trunk'
    }

    # Given a switch that also has a policy and a map of another system, which put the storage into one queue with nearly
    # everything else; then one with a second policy that does what the storage needs; and then a port whose map puts all
    # into one queue, or whose policy serves a class strictly first; When the switch is read; Then the policy of the
    # storage is the one that is named, never the other system's; of two that would do, the people of the network choose
    # and no line is named; the port with one queue, or with a class served first, does not read OK; and the marking of
    # congestion does not read as on before the port has its policy; So that no policy of another system reaches a
    # storage port, and OK means that the storage has its share for itself; As measured by the rows and their lines.
    It 'S-SWRD-7: a policy counts only when the storage has a queue for itself, and of several the people of the network choose' {
        $a = $global:HVSwitches.Units['tor-a']
        $a.Qos = @($global:HVSwitchQos) + $script:SwjCameras
        $rows = @(Read-HVSwitchRows)
        $rows[4].Judged.Send -join '|' | Should -Be 'service-policy output type queuing ets|qos-map traffic-class queues|ets mode on'
        $rows[5].Result | Should -Be 'MISSING'
        $rows[5].'The switch has' | Should -Be 'not on at the port: it comes with the policy ets and its map (the profile ecn)'
        $a.Qos = @($global:HVSwitchQos) + $script:SwjTwin
        $row = @(Read-HVSwitchRows)[4]
        "$($row.Result)|$($row.Judged.Fix)|$($row.Judged.Send.Count)|$($row.'The switch has')" | Should -Be ('MISSING|switch|0|the switch has 2 pairs of ' +
            'policy and map for them (aaa with queues; ets with queues): its people choose')
        $a.Qos = @($global:HVSwitchQos) + @($script:SwjTwin | Where-Object { $_ -notlike '*random-detect*' })
        @(Read-HVSwitchRows)[4].Judged.Send[0] | Should -Be 'service-policy output type queuing ets'
        Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/5' -Vlan 713
        $a.Qos = @($global:HVSwitchQos | Where-Object { $_ -notmatch '\A queue [37] ' }) -replace '\A queue 0 .*', ' queue 0 qos-group 0-7' -replace
            'percent 49', 'percent 100'
        $row = @(Read-HVSwitchRows)[4]
        "$($row.Result). $($row.'The switch has')" | Should -Be ('DIFFERENT. the port has ets and queues, which does not give priority 3 alone 50 percent ' +
            'or more, priority 7 alone 1 percent or more, or not in a way that this task can judge')
        $a.Qos = @($global:HVSwitchQos | ForEach-Object { $_; if ($_ -eq ' class q7') { '  priority' } })
        @(Read-HVSwitchRows)[4].Result | Should -Be 'DIFFERENT'
    }

    # Given a port that is set for storage, on a switch with a trust map of its own: one that keeps priority 3 and 7 apart,
    # one that puts every priority into one class, and one that the switch does not show; then a line in "system qos" that
    # holds for every port; and policies that pause with sizes of their buffers, for another class, for a second priority,
    # and two that would do; When the switch is read; Then the rows of the policies read OK, DIFFERENT, NOT READ, NOT READ,
    # OK, DIFFERENT, DIFFERENT, and of the two its people choose; and nothing is offered while one of them is NOT READ; So
    # that OK means what the switch does with a frame of the storage, not that a name was found; As measured by the rows.
    It 'S-SWRD-8: a priority is followed through the trust map to its class, and a map that was not shown is NOT READ' {
        Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/5' -Vlan 713
        $a = $global:HVSwitches.Units['tor-a']; $whole = @($global:HVSwitchQos)
        $site = $whole -replace 'trust-map dot1p default', 'trust-map dot1p site'
        $one = @('trust dot1p-map site', ' qos-group 0 dot1p 0-7')
        $a.Qos = $site + @('trust dot1p-map site', ' qos-group 0 dot1p 0-2,4-6', ' qos-group 3 dot1p 3', ' qos-group 7 dot1p 7')
        Get-HVSwitchResults -Rows @(Read-HVSwitchRows) | Should -Be 'OK,OK,OK,OK,OK,OK'
        $a.Qos = $site + $one
        Get-HVSwitchResults -Rows @(Read-HVSwitchRows) | Should -Be 'OK,OK,OK,DIFFERENT,DIFFERENT,MISSING'
        $a.Qos = $whole + $one; $a.Ports['ethernet1/1/5'] += 'trust-map dot1p site'
        Get-HVSwitchResults -Rows @(Read-HVSwitchRows) | Should -Be 'OK,OK,OK,DIFFERENT,DIFFERENT,MISSING'
        $a.Qos = $whole
        $rows = @(Read-HVSwitchRows)
        Get-HVSwitchResults -Rows $rows | Should -Be 'OK,OK,OK,NOT READ,NOT READ,NOT READ'
        $rows[3].'The switch has' | Should -Be 'the priorities go through the trust map site, which the switch did not show whole'
        $null = Invoke-HVSwitchRun -More @('no')
        $said = Get-HVSwitchText
        $said | Should -Match 'WARN tor-a: 3 setting\(s\) cannot be judged by this task: the table says why\. Nothing is sent on a guess\.'
        $said | Should -Not -Match 'Type the name of the switch \(tor-a\)'
        $a.Ports['ethernet1/1/5'] = @($a.Ports['ethernet1/1/5'] | Where-Object { $_ -notlike 'trust-map *' })
        $a.Qos = @($whole | ForEach-Object { $_; if ($_ -eq 'system qos') { ' service-policy output type queuing ets' } })
        $rows = @(Read-HVSwitchRows)
        Get-HVSwitchResults -Rows $rows | Should -Be 'OK,OK,OK,NOT READ,NOT READ,NOT READ'
        $rows[4].'The switch has' | Should -Match "\A'system qos' has a line for every port that this task does not judge: 'service-policy output"
        $a.Qos = $whole -replace '\A  pause\z', '  pause buffer-size 120 pause-threshold 60 resume-threshold 40'
        Get-HVSwitchResults -Rows @(Read-HVSwitchRows) | Should -Be 'OK,OK,OK,OK,OK,OK'
        $a.Qos = $whole -replace 'match qos-group 3', 'match qos-group 5'
        $row = @(Read-HVSwitchRows)[3]
        "$($row.Result)|$($row.Judged.Fix)|$($row.'The switch has')" | Should -Be 'DIFFERENT|switch|its policy pfc does not pause priority 3 alone'
        $a.Qos = $whole -replace 'pfc-cos 3', 'pfc-cos 3-4'
        @(Read-HVSwitchRows)[3].Result | Should -Be 'DIFFERENT'
        $a.Qos = $whole + @('policy-map type network-qos another', ' class storage', '  pause', '  pfc-cos 3')
        $a.Ports['ethernet1/1/5'] = @($a.Ports['ethernet1/1/5'] | Where-Object { $_ -notlike 'service-policy input *' })
        $row = @(Read-HVSwitchRows)[3]
        "$($row.Result)|$($row.Judged.Fix)|$($row.'The switch has')" | Should -Be ('MISSING|switch|the switch has 2 policies that pause priority 3 alone ' +
            '(another; pfc): its people choose one')
    }

    # Given a switch that writes other words for the state of a VLAN than the two that OS10 has, and one whose table names
    # no VLAN at all; When it is read; Then the row of the storage VLANs reads NOT READ, and nothing is offered; So that
    # a release of OS10 that writes its table in another way never makes the wizard say that a VLAN is not there; As
    # measured by the rows and the questions.
    It 'S-SWRD-9: a table of the VLANs that the task does not understand is NOT READ, and no VLAN is called missing' {
        $a = $global:HVSwitches.Units['tor-a']
        $a.States = @('down', 'up')
        $null = Invoke-HVSwitchRun -More @('no')
        ($global:HVConsole -join "`n") | Should -Match '(?m)^NIC1\s+tor-a ethernet1/1/5\s+Storage VLANs\s+the table of the VLANs was not shown\s+NOT READ'
        $said = Get-HVSwitchText
        $said | Should -Match 'WARN tor-a: not everything was read \(the VLANs\)\. Nothing is sent on a guess\.'
        $said | Should -Not -Match 'Type the name of the switch \(tor-a\)'
        $a.States = @('Inactive', 'Active'); $a.Vlans = @()
        @(Read-HVSwitchRows)[0].Result | Should -Be 'NOT READ'
    }

    # Given a third port of the server that hears the same switch port as NIC1 (two parts of one card, or a small switch in
    # between), and then a server on which NIC2 is that port; When the storage ports are asked; Then the third port is
    # not offered as the second one, and the task says why; and where no other port is left it says so and signs in to no
    # switch; So that the lines for both storage networks never go to one switch port; As measured by the questions, the
    # INFO line, the row and the sign-ins.
    It 'S-SWRD-10: two ports of the server that hear the same switch port are never both taken as storage ports' {
        $global:HVSwitches.More = [ordered]@{ NIC3 = @('tor-a', 'ethernet1/1/5') }
        $run = Invoke-HVSwitchRun -More @('no', 'no')
        $run.Rows[2].Detail | Should -Be '0 of 12 settings OK on 2 switch(es); nothing was sent'
        $said = Get-HVSwitchText
        $said | Should -Match 'INFO NIC3 is not offered: it hears the same switch port as NIC1\.'
        $said | Should -Match 'second storage network \(VLAN 714\)\? 1\) NIC2: tor-b, its port ethernet1/1/3 '
        Set-HVSwitches
        $global:HVSwitches.More = [ordered]@{ NIC2 = @('tor-a', 'ethernet1/1/5'); 'SLOT 1 Port 1' = @('tor-a', 'ethernet1/1/5') }
        $run = Invoke-HVSwitchRun
        $run.Rows[2].Result | Should -Be 'FAIL'
        $run.Rows[2].Detail | Should -Match 'no other port of this server hears a switch port of its own: the storage needs two'
        @($global:HVSwitches.SignIns).Count | Should -Be 0
    }

    # Given a storage VLAN that also holds the port of another server, an uplink, and the link between the two switches of a
    # pair, which stands in every VLAN; then the same VLAN with nothing else in it; and a table that names ports in lists
    # and ranges; When the switch is read; Then the row that reads OK names the other port and the uplink, one by one,
    # neither the storage port itself nor the link of the pair, or says that no other port is in it; and below the table
    # the task says what it did not read; So that OK never hides that a storage VLAN leaves its switch; As measured by the
    # row and the INFO line.
    It 'S-SWRD-12: the row of a storage VLAN names what else is in it, and the task says what it did not read of it' {
        Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/5' -Vlan 713
        $a = $global:HVSwitches.Units['tor-a']; $a.Pair = $true
        $a.Ports['ethernet1/1/20'] = @('switchport mode trunk', 'switchport trunk allowed vlan 713')
        $a.Ports['port-channel10'] = @('switchport mode trunk', 'switchport trunk allowed vlan 713')
        $row = @(Read-HVSwitchRows)[0]
        "$($row.Result)|$($row.'The switch has')" | Should -Be 'OK|VLAN 713 is there; also in it: Eth1/1/20; Po10'
        $null = Invoke-HVSwitchRun -More @('no')
        (Get-HVSwitchText) | Should -Match ('INFO Not read by this task: whether a storage VLAN has an address on its switch, and what the other ports in ' +
            'it are\. An uplink, or a link to another switch, does not belong in a storage VLAN: only the people of the network know which port that is\.')
        $a.Ports.Remove('ethernet1/1/20'); $a.Ports.Remove('port-channel10')
        @(Read-HVSwitchRows)[0].'The switch has' | Should -Be 'VLAN 713 is there; no other port is in it'
        $table = @{ 1 = 'A Eth1/1/9'; 713 = 'T Eth1/1/5,1/1/20-1/1/24,1/1/54 T Po10,Po1000' }
        @(Get-SwitchVlanOthers -Table $table -Vlan 713 -Port 'ethernet1/1/5') | Should -Be @('Eth1/1/20-1/1/24', 'Eth1/1/54', 'Po10', 'Po1000')
    }

    # Given a port and a switch that are set for storage, with one part of one setting changed at a time: the untagged frames,
    # the trust, the share of the storage, the share of the heartbeat, the profile that marks congestion; and policies that
    # somebody changes between the read and the sending; When the switch is read; Then exactly the row of that part does not
    # read OK, and says why; and the changed switch gets no line; So that each part of a setting counts, and an OK means all
    # of them; As measured by the rows, their words and what was typed.
    It 'S-SWRD-13: each part of a setting counts: one that is not right keeps its row from reading OK' {
        $a = $global:HVSwitches.Units['tor-a']; $whole = @($global:HVSwitchQos)
        $say = { param([int]$Row, [scriptblock]$Break)
            Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/5' -Vlan 713; $a.Qos = $whole
            & $Break
            $rows = @(Read-HVSwitchRows)
            "$(Get-HVSwitchResults -Rows $rows)|$($rows[$Row].Judged.Fix)|$($rows[$Row].'The switch has')" }
        $port = 'ethernet1/1/5'
        & $say 1 { $a.Ports[$port] = @($a.Ports[$port]) -replace 'access vlan 1\z', 'access vlan 713' } |
            Should -Be 'OK,DIFFERENT,OK,OK,OK,OK|switch|untagged frames go to the storage VLAN 713'
        & $say 3 { $a.Qos = @($whole | Where-Object { $_ -notlike '*trust-map*' }) } |
            Should -Be 'OK,OK,OK,MISSING,OK,OK|port|the port does not trust the priority of a frame'
        & $say 4 { $a.Qos = $whole -replace 'percent 50', 'percent 49' } |
            Should -Match '\AOK,OK,OK,OK,DIFFERENT,OK\|switch\|the port has ets and queues, which'
        & $say 4 { $a.Qos = @($whole | Where-Object { $_ -notmatch 'percent 1\z' }) } | Should -Match '\AOK,OK,OK,OK,DIFFERENT,OK\|switch\|the port has ets'
        & $say 5 { $a.Qos = @($whole | Select-Object -SkipLast 1) } |
            Should -Be 'OK,OK,OK,OK,OK,MISSING|switch|the class of the storage in the policy ets names no profile that marks congestion'
        Set-HVSwitches
        $global:HVSwitches.At['sign-in 3'] = { $global:HVSwitches.Units['tor-a'].Qos += @('class-map type queuing q5', ' match queue 5') }
        $null = Invoke-HVSwitchRun -More @('tor-a', 'no')
        (Get-HVSwitchText) | Should -Match 'WARN Nothing was sent to tor-a: it changed since the table above, in: the policies and maps of the switch\.'
        Get-HVSwitchNotShown | Should -BeNullOrEmpty
    }
}
