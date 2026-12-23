# Step 13 of chapter 2, task 13.7: what happens when a send does not go as planned (S-SWCFG-4 to 8, and 12 to 15; for the
# tries after it see Chapter2.SwitchTries.Tests.ps1). PROPOSALS, from the independent reviews of the task on 22 December
# 2026: a switch that changed gets nothing; a connection that breaks is never called "taken back"; after r the task can
# end OK; only what was typed is taken back, each line inside its own port, and a port gets back what it had; a VLAN that
# somebody else uses by now stays; and without the file with the way back nothing is sent.
# NOT RUN AGAINST A REAL SWITCH: the stand-in is Helpers/Extra.SwitchPorts.ps1, written from Dell's documentation.
# No test starts ssh or reaches a switch. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The answers of a second try: the two ports, and the address and the account of each switch.
    $script:SwsAgain = @('r', '1', '1', '10.10.50.251', '', '10.10.50.252', '')
    # The lines of tor-a that the change of these tests types, up to its line for the largest frame.
    $script:SwsFirst = @('interface vlan 713', 'exit', 'interface ethernet 1/1/5', 'switchport mode trunk', 'switchport trunk allowed vlan 713',
        'spanning-tree port type edge', 'mtu 9216')
}
AfterAll {
    Remove-Variable -Name HVWho, HVServers, HVServerReads, HVCables, HVSwitches -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 13, task 13.7: a send that does not go as planned' {
    BeforeEach { Reset-HVSwitchWorld }

    # Given tor-a as the person saw it in the table, and somebody else who puts its storage port into VLAN 10 before the
    # lines are sent; When the name of the switch is typed; Then the switch is read once more, no line is typed and no
    # file is written, the task says what changed and fails, and after r it reads the switch anew; So that lines that
    # were made for one state of a switch are never sent to another; As measured by what was typed, the files, the row
    # and the world.
    It 'S-SWCFG-4: a switch that changed since the person saw its settings gets no line' {
        $other = @('no shutdown', 'switchport access vlan 10')
        $global:HVSwitches.At['sign-in 3'] = { $global:HVSwitches.Units['tor-a'].Ports['ethernet1/1/5'] = $other }.GetNewClosure()
        $run = Invoke-HVSwitchRun -More @('tor-a', 'no')
        $wanted = '\AFAIL\|.*: nothing was sent to 1 switch\(es\) whose name was typed: see the WARN lines\z'
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Match $wanted
        (Get-HVSwitchText) | Should -Match 'WARN Nothing was sent to tor-a: it changed since the table above, in: port ethernet1/1/5\. Choose r below'
        Get-HVSwitchNotShown | Should -BeNullOrEmpty
        Get-HVSwitchFile -Like 'tor-a-10.10.50.251-before-*.txt' | Should -Be '0 files'
        @($global:HVSwitches.Units['tor-a'].Ports['ethernet1/1/5']) | Should -Be $other
    }

    # Given a connection that breaks at the line for the largest frame, once before the switch took it and once after;
    # When the lines are sent to tor-a; Then nothing more is typed, no other sign-in follows, the task fails with the
    # words that lines may still be on the switch, names the line that got no answer and the file with the lines that
    # take them back, and never says that they were taken back; So that a person knows that the switch is half set;
    # As measured by the row, the WARN lines, the sign-ins, what was typed and the world.
    It 'S-SWCFG-5: a connection that breaks while lines are sent is said as lines that may be left, never as taken back' {
        foreach ($late in $false, $true) {
            Set-HVSwitches
            $global:HVSwitches.Cut = 'mtu 9216'; $global:HVSwitches.Late = $late
            $run = Invoke-HVSwitchRun -More @('tor-a', 'no')
            $run.Rows[2].Result | Should -Be 'FAIL'
            $run.Rows[2].Detail | Should -Match ': lines may still be on 1 switch\(es\): see the WARN lines\z'
            @(Get-HVSwitchSent -Name 'tor-a') | Should -Be $script:SwsFirst
            @($global:HVSwitches.SignIns) | Should -Be @('tor-a', 'tor-b', 'tor-a')
            $said = Get-HVSwitchText
            $said | Should -Match "WARN tor-a: no answer came to 'mtu 9216': the connection ended\. "
            $said | Should -Match ('WARN tor-a: lines of this task may still be on it \(what it has now was not read\)\. Choose r below: the task then ' +
                'reads it again and offers what is missing\. The lines to take them back by hand are in HyperV-Node\.switch-tor-a-10\.10\.50\.251-before-' +
                '[0-9-]+\.txt, next to the script\.')
            $said | Should -Not -Match 'The lines are taken back|nothing of the lines is left|Lines that this task sent in try'
            @($global:HVSwitches.Units['tor-a'].Vlans) | Should -Be @(1, 713)
            ($global:HVSwitches.Units['tor-a'].Ports['ethernet1/1/5'] -contains 'mtu 9216') | Should -Be $late
            Get-HVSwitchFile -Like 'tor-a-10.10.50.251-before-*.txt' | Should -Match 'no interface vlan 713'
            Get-ChildItem -LiteralPath (Get-HVFolder) -Filter 'HyperV-Node.switch-*' | Remove-Item
        }
    }

    # Given the same broken connection, and the answer r; When the task runs again: once with the name typed again, once
    # with a no to the lines, and once after a person took the lines back by hand; Then the second read offers only
    # what is missing, and the task ends OK; with the no it still fails, because lines may be left; and with the lines
    # taken back by hand it says that none is left; So that a failure that was set right does not follow the person, and
    # one that was not is never forgotten; As measured by the three rows and what was typed in the second try.
    It 'S-SWCFG-6: after r the task ends OK once the lines are there, and still fails while they may be half there' {
        $global:HVSwitches.Cut = 'mtu 9216'
        $run = Invoke-HVSwitchRun -More (@('tor-a', 'no') + $script:SwsAgain + @('tor-a', 'tor-b'))
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Be 'OK|12 of 12 settings OK on 2 switch(es); lines sent to 2, read back; N-4 and N-5 OK'
        @(Get-HVSwitchSent -Name 'tor-a')[7..14] | Should -Be @('interface ethernet 1/1/5', 'mtu 9216', 'service-policy input type network-qos pfc',
            'priority-flow-control mode on', 'service-policy output type queuing ets', 'qos-map traffic-class queues', 'ets mode on', 'exit')
        Set-HVSwitches
        $global:HVSwitches.Cut = 'mtu 9216'
        $run = Invoke-HVSwitchRun -More (@('tor-a', 'no') + $script:SwsAgain + @('no', 'no'))
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Match '\AFAIL\|.*: lines may still be on 1 switch\(es\): see the WARN lines\z'
        Set-HVSwitches
        $global:HVSwitches.Cut = 'mtu 9216'
        $global:HVSwitches.At['sign-in 4'] = {
            $global:HVSwitches.Units['tor-a'].Vlans = @(1)
            $global:HVSwitches.Units['tor-a'].Ports['ethernet1/1/5'] = @('no shutdown', 'switchport access vlan 1')
        }
        $run = Invoke-HVSwitchRun -More (@('tor-a', 'no') + $script:SwsAgain + @('no', 'no'))
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Be 'GAPS|0 of 12 settings OK on 2 switch(es); no line of this task is left'
    }

    # Given tor-a that refuses the line for the shares; and in a second run also lets nobody into the port again; When
    # the lines are sent; Then only the lines that were typed before the refusal are taken back, the last one first and
    # each inside the port, and the switch shows what it showed before; in the second run no line is typed outside the
    # port, the maps and policies of the switch stay whole, and the task says that lines may be left; So that a line
    # that takes a setting off a port never takes it off the switch; As measured by each typed line with its place, the
    # world, and the rows.
    It 'S-SWCFG-7: only what was typed is taken back, each line inside its own port, and the switch as a whole is never touched' {
        $global:HVSwitches.Refuse['service-policy output type queuing ets'] = 1
        $run = Invoke-HVSwitchRun -More @('tor-a', 'no')
        $run.Rows[2].Detail | Should -Match ': the lines did not hold on 1 switch\(es\), and none is left there: see the WARN lines\z'
        $back = @('no priority-flow-control mode on', 'no service-policy input type network-qos pfc', 'no mtu', 'no spanning-tree port type edge',
            'no switchport trunk allowed vlan 713', 'switchport mode access' | ForEach-Object { "conf-if-eth1/1/5: $_" })
        $back = @('config: interface ethernet 1/1/5') + $back + @('conf-if-eth1/1/5: exit', 'config: no interface vlan 713')
        @(Get-HVSwitchSent -Name 'tor-a' -At | Select-Object -Skip 10) | Should -Be $back
        $a = $global:HVSwitches.Units['tor-a']
        "$($a.Vlans)|$($a.Ports['ethernet1/1/5'] -join ',')" | Should -Be '1|no shutdown,switchport access vlan 1'
        @($a.Qos) | Should -Be @($global:HVSwitchQos)
        $said = Get-HVSwitchText
        $said | Should -Match ("WARN tor-a: the switch refused 'service-policy output type queuing ets': % Error: Unrecognized command\. " +
            'The lines are taken back\.')
        $said | Should -Match 'OK tor-a: nothing of the lines is left; it shows what it showed before\.'
        # a line at the end of the change is refused, and the port cannot be entered a second time
        Set-HVSwitches
        $global:HVSwitches.Refuse['ets mode on'] = 1; $global:HVSwitches.Refuse['interface ethernet 1/1/5'] = 2
        $run = Invoke-HVSwitchRun -More @('tor-a', 'no')
        $run.Rows[2].Detail | Should -Match ': lines may still be on 1 switch\(es\): see the WARN lines\z'
        @(Get-HVSwitchSent -Name 'tor-a' -At | Where-Object { $_ -like 'config: no *' }) | Should -BeNullOrEmpty
        @($global:HVSwitches.Units['tor-a'].Qos) | Should -Be @($global:HVSwitchQos)
        $said = Get-HVSwitchText
        $said | Should -Match 'WARN VLAN 713 stays: it names Eth1/1/5\.'
        # a line of a port, while the prompt does not show that port: it is not typed at all
        $global:HVSwitches.Typed.Clear()
        $talk = Open-SwitchTalk -Address '10.10.50.251' -User 'admin'
        $one = Send-SwitchLine -Talk $talk -Line 'no qos-map traffic-class queues' -From 'ethernet1/1/5' -To 'ethernet1/1/5'
        "$($one.Ok)|$($one.May)|$($one.Why)" | Should -Be "False|False|'no qos-map traffic-class queues' was not typed: the prompt says ''"
        @($global:HVSwitches.Typed).Count | Should -Be 0
        $said | Should -Match 'WARN tor-a: lines of this task may still be on it \(it differs from before in: port ethernet1/1/5; VLAN 713 \(new\)\)\.'
    }

    # Given somebody else who puts another port of tor-a into the storage VLAN while the lines are sent, and a line that
    # does not hold; When the change is taken back; Then the port of the task is as it was, the VLAN stays with the port
    # of the other person in it, and the task says so and fails; So that taking a change back never cuts off what
    # somebody else uses; As measured by the world, the WARN lines and the row.
    It 'S-SWCFG-8: a VLAN that this task made stays when another port uses it by now' {
        $global:HVSwitches.Drop = 'mtu 9216'
        $global:HVSwitches.At['mtu 9216'] = { $global:HVSwitches.Units['tor-a'].Ports['ethernet1/1/6'] = @('no shutdown', 'switchport access vlan 713') }
        $run = Invoke-HVSwitchRun -More @('tor-a', 'no')
        $run.Rows[2].Detail | Should -Match ': lines may still be on 1 switch\(es\): see the WARN lines\z'
        $a = $global:HVSwitches.Units['tor-a']
        "$($a.Vlans)|$($a.Ports['ethernet1/1/5'] -join ',')" | Should -Be '1 713|no shutdown,switchport access vlan 1'
        @(Get-HVSwitchSent -Name 'tor-a' | Where-Object { $_ -like 'no interface*' }) | Should -BeNullOrEmpty
        $said = Get-HVSwitchText
        $said | Should -Match 'WARN VLAN 713 stays: it names Eth1/1/6\.'
        $said | Should -Match 'WARN tor-a: lines of this task may still be on it \(it differs from before in: VLAN 713 \(new\)\)\.'
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 -and "$_" -notlike 'FAIL Task *' }) | Should -BeNullOrEmpty
    }

    # Given a task that is stopped while the lines of tor-a are typed (Ctrl+C, or an error); When it ends; Then the last
    # thing that it says about tor-a is that lines of it may be on the switch, that none was taken back, and which file
    # holds the lines for it; and the detail log names each line before it is typed; So that a person who stops a task
    # that seems to hang knows what is left behind; As measured by the WARN line, the row and the detail log.
    It 'S-SWCFG-12: a task that is stopped while it sends lines says that they may be on the switch' {
        $global:HVSwitches.Typing = [System.Collections.Generic.List[string]]::new()
        Mock Write-DetailLog { $global:HVSwitches.Typing.Add("log $Text") } -ParameterFilter { $Text -like 'typed to *' }
        Mock Write-ChapterTwoSwitchWire { $global:HVSwitches.Typing.Add("wire $($Text.Trim())"); Write-HVSwitchWire -Wire $Wire -Text $Text }
        Mock Exit-SwitchConfiguration { throw 'stopped from outside' }
        $run = Invoke-HVSwitchRun -More @('tor-a')
        (Get-HVSwitchText) | Should -Match ('WARN tor-a: the sending was stopped\. Lines of this task may be on it now, and none was taken back\. The lines ' +
            'to take them back by hand are in HyperV-Node\.switch-tor-a-10\.10\.50\.251-before-[0-9-]+\.txt, next to the script\.')
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Match '\AFAIL\|.*lines may still be on 1 switch\(es\).*: stopped from outside'
        $typing = @($global:HVSwitches.Typing)
        $at = $typing.IndexOf('wire mtu 9216')
        $typing[$at - 1] | Should -Be 'log typed to tor-a(conf-if-eth1/1/5)# mtu 9216'
    }

    # Given two switches that work as a pair (VLT), whose link is in every VLAN by itself, and a line that tor-a refuses;
    # then the same with a port channel of somebody else in the new VLAN, and with a port channel 1000 that is in this VLAN
    # alone; When the change is taken back; Then the link does not count as somebody who uses the VLAN: the VLAN goes, and
    # nothing is left; the other two do count: the VLAN stays, and the task says so; So that a pair of switches, the usual
    # build for a cluster, is left as it was, and a VLAN in use is never cut; As measured by the world, the WARN lines and
    # the row.
    It 'S-SWCFG-13: the link between two switches of a pair does not keep a VLAN of this task, a port channel of somebody else does' {
        $a = $global:HVSwitches.Units['tor-a']
        $a.Pair = $true; $global:HVSwitches.Refuse['ets mode on'] = 1
        $run = Invoke-HVSwitchRun -More @('tor-a', 'no')
        $run.Rows[2].Detail | Should -Match ': the lines did not hold on 1 switch\(es\), and none is left there: see the WARN lines\z'
        "$($a.Vlans)" | Should -Be '1'
        $global:HVSwitches.At['ets mode on'] = { $global:HVSwitches.Units['tor-a'].Ports['port-channel20'] = @('switchport trunk allowed vlan 713') }
        $run = Invoke-HVSwitchRun -More @('tor-a', 'no')
        $run.Rows[2].Detail | Should -Match ': lines may still be on 1 switch\(es\): see the WARN lines\z'
        "$($a.Vlans)" | Should -Be '1 713'
        (Get-HVSwitchText) | Should -Match 'WARN VLAN 713 stays: it names Po20\.'
        Set-HVSwitches
        $global:HVSwitches.Refuse['ets mode on'] = 1
        $global:HVSwitches.At['ets mode on'] = { $global:HVSwitches.Units['tor-a'].Ports['port-channel1000'] = @('switchport trunk allowed vlan 713') }
        $null = Invoke-HVSwitchRun -More @('tor-a', 'no')
        (Get-HVSwitchText) | Should -Match 'WARN VLAN 713 stays: it names Po1000\.'
    }

    # Given a folder in which the file with the way back cannot be written; When the name of the switch is typed; Then no
    # line is typed, and the row says that nothing was sent and why; So that nobody has to guess whether a switch was
    # changed; As measured by what was typed and the row.
    It 'S-SWCFG-14: without the file with the way back nothing is sent, and the row says so' {
        Mock Get-SwitchFilePath { Join-Path (Get-HVFolder) 'no such folder\file.txt' }
        $run = Invoke-HVSwitchRun -More @('tor-a')
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Match ('\AFAIL\|.*nothing was sent to tor-a: the file with its settings could not be ' +
            'written \(Could not find a part of the path')
        Get-HVSwitchNotShown | Should -BeNullOrEmpty
    }

    # Given a port with a frame size of its own that is too small for the storage, and tor-a that refuses a later line; When
    # the lines are taken back; Then the port has its own frame size again, and nothing is left; So that taking back means
    # what the port had, not what a new port has; As measured by the line in the file, the world and the row.
    It 'S-SWCFG-15: a port gets back the frame size that it had' {
        $a = $global:HVSwitches.Units['tor-a']
        $a.Ports['ethernet1/1/5'] = @('no shutdown', 'switchport access vlan 1', 'mtu 1554')
        $global:HVSwitches.Refuse['ets mode on'] = 1
        $run = Invoke-HVSwitchRun -More @('tor-a', 'no')
        $run.Rows[2].Detail | Should -Match ': the lines did not hold on 1 switch\(es\), and none is left there: see the WARN lines\z'
        @(Get-HVSwitchSent -Name 'tor-a') | Should -Contain 'mtu 9216'
        @($a.Ports['ethernet1/1/5'] | Sort-Object) | Should -Be @('mtu 1554', 'no shutdown', 'switchport access vlan 1')
        Get-HVSwitchFile -Like 'tor-a-10.10.50.251-before-*.txt' | Should -Match '(?m)^mtu 1554\r?$'
    }
}
