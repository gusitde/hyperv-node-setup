# Step 13 of chapter 2, task 13.7, optional: the storage ports on the switches (S-SWRD-1, S-SWCFG-1 to -3), on
# the owner's word of 22 December 2026; S-SWCFG-3 is a proposal. The task signs in to the Dell switches (SmartFabric OS10) that the two
# storage ports of a server hear, reads what they have for those ports, and sends lines of the ports and their
# storage VLAN only after the name of the switch was typed; a setting of the switch as a whole is never sent.
# NOT RUN AGAINST A REAL SWITCH: the stand-in is Helpers/Extra.SwitchPorts.ps1, written from Dell's documentation.
# No test starts ssh or reaches a switch. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll {
    Remove-Variable -Name HVWho, HVServers, HVServerReads, HVCables, HVSwitches -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 13, task 13.7: the storage ports on the switches' {
    BeforeEach { Reset-HVSwitchWorld }

    # Given the storage ports of OLD-N2 on two Dell switches that have nothing set for storage yet, and a second run
    # in which one switch does not answer; When task 13.7 runs after a yes, the identity of each switch is confirmed
    # at ssh's own prompt, and the offer to send lines is answered with another word than the name of the switch;
    # Then the task lists, for each port, the settings of task 13.6 one for one, each OK, DIFFERENT, MISSING or NOT
    # READ; nothing but show commands is typed, and the switches are as they were; the wizard asks no password
    # itself; and the switch that did not answer reads NOT READ and is offered nothing; So that the person sees what
    # each port lacks, and a read never changes a switch; As measured by the rows against the settings of task 13.6,
    # the typed lines, the world, and the one part that starts ssh.
    It 'S-SWRD-1: the read lists each setting of task 13.6 for each storage port and changes nothing' {
        $run = Invoke-HVSwitchRun -More @('no', 'no')
        $run.Rows[2].Result | Should -Be 'GAPS'
        $run.Rows[2].Detail | Should -Be '0 of 12 settings OK on 2 switch(es); nothing was sent'
        Get-HVSwitchNotShown | Should -BeNullOrEmpty
        @($global:HVSwitches.Units['tor-a'].Ports['ethernet1/1/5']) | Should -Be @('no shutdown', 'switchport access vlan 1')
        @($global:HVSwitches.Units['tor-a'].Vlans) | Should -Be @(1)
        @($global:HVSwitches.SignIns) | Should -Be @('tor-a', 'tor-b')
        $switch = @{ Name = 'tor-a'; Key = 'k' }
        Set-SwitchRead -Switch $switch -Read (Read-SwitchNow -Talk (Open-SwitchTalk -Address '10.10.50.251' -User 'admin') -Ports 'ethernet1/1/5')
        $target = @{ Port = 'NIC1'; Speed = '25 Gbps'; Index = 0; Key = 'k'; SwitchPort = 'ethernet1/1/5' }
        $rows = @(Get-SwitchReadRows -File (Read-ChapterTwoParameters) -Targets @($target) -Switches @{ k = $switch })
        $settings = @(Get-SwitchStorageRows -Plan (Get-ChapterTwoSwitchPlan) -Vlans 713, 714 | ForEach-Object { "$($_.Setting)" })
        @($rows | ForEach-Object { "$($_.Setting)" }) | Should -Be $settings
        @($rows | ForEach-Object { "$($_.Result)" }) | Should -Be @('MISSING', 'MISSING', 'MISSING', 'MISSING', 'MISSING', 'MISSING')
        $console = ($global:HVConsole -join "`n")
        foreach ($setting in $settings) { $console | Should -Match "(?m)^NIC2\s+tor-b ethernet1/1/3\s+$([regex]::Escape($setting))\s" }
        Should -Invoke Read-GuestSecret -Times 0 -Exactly
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
        $starts = @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts | Where-Object {
                [System.IO.File]::ReadAllText((Join-Path $script:C2Root $_)) -match '(?m)^[^#\r\n]*(&\s*\$ssh\b|ssh\.exe''\s*-|FileName = \$ssh\b)' })
        $starts | Should -Be @('Switch/Session.ps1')
        # a switch that does not answer is not read: its rows read NOT READ, and nothing is offered for it
        Set-HVSwitches
        $deaf = Invoke-HVSwitchRun -More @('no') -SecondAddress '10.10.50.9'
        "$($deaf.Rows[2].Result)|$($deaf.Rows[2].Detail)" | Should -Match '\AFAIL\|.*: 1 switch\(es\) could not be read: see the WARN lines\z'
        $said = Get-HVSwitchText
        $said | Should -Match 'WARN tor-b was not read: ssh ended with 255 before the switch showed its prompt\.'
        $said | Should -Match 'WARN tor-b: not everything was read \(port ethernet1/1/3; the VLANs; the policies and maps\)\. Nothing is sent on a guess\.'
        ($global:HVConsole -join "`n") | Should -Match '(?m)^NIC2\s+tor-b ethernet1/1/3\s+Largest frame\s+the port was not shown\s+NOT READ'
    }

    # Given the same two switches, with the policies and maps of the storage there and nothing set at the two ports;
    # When task 13.7 reads them and the name of each switch is typed for its lines; Then what each switch showed is
    # saved to a file with the lines and the lines that take them back, before anything is sent; only lines of the
    # port and of the storage VLAN of that switch are typed; the switch is read back, and the comparison names the
    # port and the VLAN alone; the ports then hear the settings as task 13.5 hears them. And when a switch does not
    # keep a line, the lines are taken back and the task fails; and when a cable moved since task 13.5, nothing is
    # sent; So that the ports meet what Azure Local needs and no other part of a switch is touched; As measured by
    # the file, the typed lines, the comparison, the world before and after, and the lines of task 13.5.
    It 'S-SWCFG-1: after the typed name only lines of the storage ports and their VLAN are sent, read back, and taken back when they fail' {
        $global:HVSwitches.Units['tor-a'].Ports['ethernet1/1/6'] = @('no shutdown', 'switchport access vlan 1')
        $run = Invoke-HVSwitchRun -More @('tor-a', 'tor-b')
        # task 13.5 read the ports before the switches were set: its N-4 has a gap, so the run ends with 1
        "$($run.Exit)|$($run.Rows[1].Result)|$($run.Rows[2].Result)" | Should -Be '1|GAPS|OK'
        $run.Rows[2].Detail | Should -Be '12 of 12 settings OK on 2 switch(es); lines sent to 2, read back; N-4 and N-5 OK'
        (Get-HVSwitchText) | Should -Match 'OK N-4 NIC1, NIC2: the switch says a frame size of 9216 or more and PFC on priority 3\.'
        $lines = @('interface vlan 713', 'exit', 'interface ethernet 1/1/5', 'switchport mode trunk', 'switchport trunk allowed vlan 713',
            'spanning-tree port type edge', 'mtu 9216', 'service-policy input type network-qos pfc', 'priority-flow-control mode on',
            'service-policy output type queuing ets', 'qos-map traffic-class queues', 'ets mode on', 'exit')
        @(Get-HVSwitchSent -Name 'tor-a') | Should -Be $lines
        @(Get-HVSwitchSent -Name 'tor-b')[0, 2, 4] | Should -Be @('interface vlan 714', 'interface ethernet 1/1/3', 'switchport trunk allowed vlan 714')
        $a = $global:HVSwitches.Units['tor-a']
        @($a.Vlans) | Should -Be @(1, 713)
        @($a.Qos) | Should -Be @($global:HVSwitchQos)
        @($a.Ports['ethernet1/1/6']) | Should -Be @('no shutdown', 'switchport access vlan 1')
        $said = Get-HVSwitchText
        $said | Should -Match 'OK tor-a: sent and read back\. Before and after differ in: port ethernet1/1/5; VLAN 713 \(new\)\.'
        $said | Should -Match 'the lines that take them back, in HyperV-Node\.switch-tor-a-10\.10\.50\.251-before-[0-9-]+\.txt, next to the script\.'
        $kept = Get-HVSwitchFile -Like 'tor-a-10.10.50.251-before-*.txt'
        $kept | Should -Match '(?s)# What the switch showed:.*interface ethernet1/1/5\s+no shutdown\s+switchport access vlan 1\s'
        $kept | Should -Match '(?s)switchport access vlan 1\s.*# The lines that task 13\.7 sends'
        $kept | Should -Match '(?s)# The lines that take them back.*interface ethernet 1/1/5\s+no ets mode on.*no mtu.*no interface vlan 713'
        # what a switch of the customer showed never goes into a repository that somebody makes of this folder
        $ignored = @([System.IO.File]::ReadAllLines((Join-Path $global:HVRoot '.gitignore')) | Where-Object { $_ -like 'HyperV-Node*' })
        $files = @(Get-ChildItem -LiteralPath (Get-HVFolder) -Filter 'HyperV-Node.switch-tor*' | ForEach-Object { $_.Name })
        $files += @('HyperV-Node.switch-hosts.txt', 'HyperV-Node.switch-tor-a-10.10.50.251-for-the-network-team.txt')
        @($files | Where-Object { $name = $_; -not @($ignored | Where-Object { $name -like $_ }) }) | Should -BeNullOrEmpty
        $files.Count | Should -Be 4
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
        # a switch that takes a line and does not keep it: the lines are taken back, and the task fails
        Set-HVSwitches
        $global:HVSwitches.Drop = 'mtu 9216'
        $back = Invoke-HVSwitchRun -More @('tor-a', 'no')
        $back.Rows[2].Result | Should -Be 'FAIL'
        $back.Rows[2].Detail | Should -Match ': the lines did not hold on 1 switch\(es\), and none is left there: see the WARN lines\z'
        $said = Get-HVSwitchText
        $said | Should -Match 'WARN tor-a: after the lines were sent it does not read OK: ethernet1/1/5 Largest frame \(MISSING\)\. The lines'
        $said | Should -Match 'OK tor-a: nothing of the lines is left; it shows what it showed before\.'
        @($global:HVSwitches.Units['tor-a'].Vlans) | Should -Be @(1)
        @($global:HVSwitches.Units['tor-a'].Ports['ethernet1/1/5']) | Should -Be @('no shutdown', 'switchport access vlan 1')
        # a cable that moved since task 13.5: the port is heard once more before anything is sent, and nothing is sent
        Set-HVSwitches
        $global:HVSwitches.Moved = 'NIC1'
        $moved = Invoke-HVSwitchRun -More @('tor-a', 'no')
        $moved.Rows[2].Detail | Should -Match ': nothing was sent to 1 switch\(es\) whose name was typed: see the WARN lines\z'
        @(Get-HVSwitchSent -Name 'tor-a').Count | Should -Be 0
        (Get-HVSwitchText) | Should -Match 'WARN NIC1 does not hear tor-a, port ethernet1/1/5, any more: its cable moved, or the first read was an old one\.'
    }

    # Given tor-a without the policies and maps of the storage (the switch as a whole is not set for it), and tor-b,
    # set for storage, which also has the storage VLAN of the other switch; When task 13.7 reads them; Then no line
    # is sent to either switch, not even a line of a port, and nothing is asked for them; a file for the people of
    # the network names each missing setting of the switch as a whole with its lines in the form of Dell's guide; So
    # that a switch which also carries other systems never gets a setting of the switch as a whole from the wizard;
    # As measured by the typed lines, the questions, the rows and the file.
    It 'S-SWCFG-2: a setting of the switch as a whole is never sent: it is named for the people of the network, and the task stops there' {
        $global:HVSwitches.Units['tor-a'].Qos = @('system qos', ' trust-map dot1p default')
        Set-HVSwitchReady -Name 'tor-b' -Port 'ethernet1/1/3' -Vlan 714
        $global:HVSwitches.Units['tor-b'].Vlans = @(1, 713, 714)
        $run = Invoke-HVSwitchRun
        $run.Rows[2].Result | Should -Be 'GAPS'
        $run.Rows[2].Detail | Should -Be '5 of 12 settings OK on 2 switch(es); nothing was sent'
        Get-HVSwitchNotShown | Should -BeNullOrEmpty
        $said = Get-HVSwitchText
        $said | Should -Not -Match 'Send these lines'
        $said | Should -Match 'WARN tor-a: 3 setting\(s\) that the wizard never sets are not as the storage needs\. Nothing is sent to this switch\. They'
        $said | Should -Match 'WARN tor-b: 1 setting\(s\) that the wizard never sets are not as the storage needs\.'
        $team = Get-HVSwitchFile -Like 'tor-a-10.10.50.251-for-the-network-team.txt'
        $team | Should -Match 'Priority flow control \(802\.1Qbb\): MISSING\. the switch has no policy that pauses priority 3 alone\.'
        $team | Should -Match '(?s)policy-map type network-qos AZL_PFC\s+class AZL_STORAGE\s+pause\s+pfc-cos 3'
        $team | Should -Match '(?s)policy-map type queuing AZL_ETS.*bandwidth percent 50.*bandwidth percent 1'
        $team | Should -Match 'Congestion notification \(ECN\): MISSING\.'
        $other = Get-HVSwitchFile -Like 'tor-b-10.10.50.252-for-the-network-team.txt'
        $other | Should -Match 'Storage VLANs: DIFFERENT\. VLAN 714 and VLAN 713 are both there: this switch must have VLAN 714 alone\.'
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given two switches that are set for storage, a storage port on tor-a that also allows the VLAN of another system,
    # and a storage port on tor-b that is a member of a port channel; When task 13.7 reads them; Then neither port is
    # offered a line, nothing is asked and nothing is sent, and the file for the people of the network names VLAN 10 and
    # the port channel; So that the wizard never cuts off what a port carries today, this server's own network included;
    # As measured by the typed lines, the world, the questions, the rows and the files.
    It 'S-SWCFG-3: a port that also carries another VLAN or belongs to a port channel is named for the people of the network and gets no line' {
        Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/5' -Vlan 713
        Set-HVSwitchReady -Name 'tor-b' -Port 'ethernet1/1/3' -Vlan 714
        $a = $global:HVSwitches.Units['tor-a']; $b = $global:HVSwitches.Units['tor-b']
        $a.Ports['ethernet1/1/5'] = @($a.Ports['ethernet1/1/5'] | Where-Object { $_ -notlike 'mtu *' }) -replace 'allowed vlan 713', 'allowed vlan 10,713'
        $b.Ports['ethernet1/1/3'] = @($b.Ports['ethernet1/1/3'] | Where-Object { $_ -notlike 'mtu *' }) + @('channel-group 20 mode active')
        $was = "$($a.Ports['ethernet1/1/5'] -join '|')$($b.Ports['ethernet1/1/3'] -join '|')"
        $run = Invoke-HVSwitchRun
        $run.Rows[2].Detail | Should -Be '8 of 12 settings OK on 2 switch(es); nothing was sent'
        Get-HVSwitchNotShown | Should -BeNullOrEmpty
        "$($a.Ports['ethernet1/1/5'] -join '|')$($b.Ports['ethernet1/1/3'] -join '|')" | Should -Be $was
        $said = Get-HVSwitchText
        $said | Should -Not -Match 'Send these lines'
        $said | Should -Match 'WARN tor-a: 1 setting\(s\) that the wizard never sets are not as the storage needs\.'
        $said | Should -Match 'WARN tor-b: 1 setting\(s\) that the wizard never sets are not as the storage needs\.'
        $one = Get-HVSwitchFile -Like 'tor-a-10.10.50.251-for-the-network-team.txt'
        $one | Should -Match 'Ports to the storage adapters: DIFFERENT\. it also allows VLAN 10\.'
        $two = Get-HVSwitchFile -Like 'tor-b-10.10.50.252-for-the-network-team.txt'
        $two | Should -Match 'Ports to the storage adapters: DIFFERENT\. it is a member of port channel 20\.'
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
    }
}
