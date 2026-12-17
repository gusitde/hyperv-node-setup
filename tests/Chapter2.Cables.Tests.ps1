# Entry 26 of chapter 2, step 26.5 for real: cables and switch (S-CBL-1 to S-CBL-7). The step reads what every
# network port of a server hears by LLDP, after a yes, and switches LLDP off again where it was off. The stand-ins:
# Helpers/Extra.Server.ps1 for the servers, Helpers/Extra.Cables.ps1 for what their ports hear. No test reaches a
# real server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The plan with two servers that start the cluster together; $Switches: storage runs through switches.
    function script:Set-CblPlan {
        param([int]$Start = 2, [bool]$Switches = $false)
        Set-HVPlanFile
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json'
        $text = [System.IO.File]::ReadAllText($path) -replace '"serversAtStart":\s*1', "`"serversAtStart`": $Start"
        if ($Switches) { $text = $text -replace '"prefixLength":\s*24', '"prefixLength": 24, "storageThroughSwitches": true' }
        [System.IO.File]::WriteAllText($path, $text)
    }
    # Entry 26 for both servers one after the other, so that each knows the name of today of the other; the result
    # of the second run.
    function script:Invoke-CblBoth {
        $null = Invoke-HVEntryRun -Key 26 -Ids '26.1' -Answers @('1', 'OLD-N1')
        $global:HVLines.Clear()
        return (Invoke-HVEntryRun -Key 26 -Ids '26.1', '26.5' -Answers @('2', 'OLD-N2', 'y'))
    }
    function script:Get-CblText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    Remove-Variable -Name HVWho, HVServers, HVServerReads, HVCables -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Entry 26, step 26.5: what the network ports of a server hear, and how its storage is cabled' {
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

    # Given two servers that start a cluster together, cabled to each other on two ports and to a switch on two more,
    # and a plan that says storage without switches; When step 26.5 runs after a yes; Then every port is shown with
    # what it hears, three lines read OK, the row says that LLDP is off again, and one question was asked for it; So
    # that a cable in the wrong port is seen before the install; As measured by the table, the lines, the row and
    # the questions.
    It 'S-CBL-1: after a yes every port is shown with what it hears; storage on cables between the servers reads OK; LLDP is off again' {
        Set-CblPlan
        $run = Invoke-CblBoth
        $run.Exit | Should -Be 0
        $run.Rows[1].Result | Should -Be 'OK'
        $run.Rows[1].Detail | Should -Be '3 of 3 lines are OK; LLDP is off again where it was off'
        $text = Get-CblText
        $text | Should -Match 'OK N-1 4 of 4 ports heard a device\.'
        # NIC2 hears the adapter of the other server, which speaks by itself and names no computer: it is known by its address.
        $text | Should -Match 'OK N-2 NIC1 hears OLD-N1 \(its port 02-00-00-00-01-90\); NIC2 hears OLD-N1 \(its port 02-00-00-00-01-91\): storage'
        $text | Should -Match 'OK N-3 SLOT 1 Port 1 hears SW-A \(its port port8\); SLOT 1 Port 2 hears SW-A \(its port port10\)\.'
        ($global:HVConsole -join "`n") | Should -Match 'NIC1\s+25 Gbps\s+OLD-N1, its port 02-00-00-00-01-90'
        ($global:HVConsole -join "`n") | Should -Not -Match 'PFC on'
        ($global:HVConsole -join "`n") | Should -Match '(?m)^SLOT 1 Port 1\s+1 Gbps\s+SW-A, its port port8\s*$'
        ($global:HVConsole -join "`n") | Should -Match 'NIC2\s+25 Gbps\s+Example 25Gb Adapter fw_version:1\.\.\., its port 02-00-00-00-01-91'
        $quiet = 'INFO Storage on cables between the servers needs no setting of a switch. No switch was signed in to.'
        @($global:HVLines | Where-Object { $_ -eq $quiet }).Count | Should -Be 1
        @($global:HVCables.Asked) | Should -Be @('OLD-N2')
        @($global:HVConsole | Where-Object { $_ -match 'Switch LLDP on for the network ports of this server for a minute' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_.Length -gt 100 }).Count | Should -Be 0
    }

    # Given the same servers; When the question of step 26.5 is answered with no; Then nothing is switched on and
    # nothing is read, the row reads SKIP, and the entry goes on; So that nobody's port is changed without a yes; As
    # measured by the reads that were not made and the row.
    It 'S-CBL-2: a no switches nothing on and reads nothing: the step is left out, and the entry goes on' {
        Set-CblPlan
        $run = Invoke-HVEntryRun -Key 26 -Ids '26.1', '26.5' -Answers @('1', 'OLD-N1', 'n')
        $run.Exit | Should -Be 0
        $run.Rows[1].Result | Should -Be 'SKIP'
        @($global:HVCables.Asked).Count | Should -Be 0
    }

    # Given the parts of an LLDP message as Windows holds them; When they are turned into what can be read; Then an id
    # that is a name reads as text and one that is a MAC address as hex pairs, the frame size and the VLAN are read
    # from their two bytes, the PFC priorities from their bits, and a part that was not sent gives nothing; So that
    # what a switch says is read exactly, and nothing is guessed; As measured by the values.
    It 'S-CBL-3: names, MAC addresses, the frame size, the VLAN and the PFC priorities are read from the parts; a part not sent gives nothing' {
        $port = New-HVCablePort -Name 'NIC1' -Parts (New-HVHeardSwitch -Name 'SW-B' -Port 'ethernet1/1/5' -FrameSize 9216 -Vlan 711 -PfcBits 8 -Ets)
        $n = ConvertTo-CablesNeighbour -Port $port
        "$($n.Device)|$($n.DevicePort)|$($n.Chassis)|$($n.FrameSize)|$($n.Vlan)|$(@($n.Pfc) -join ',')|$($n.Ets)" |
            Should -Be 'SW-B|ethernet1/1/5|02-00-00-00-09-01|9216|711|3|True'
        $plain = ConvertTo-CablesNeighbour -Port (New-HVCablePort -Name 'NIC2' -Parts (New-HVHeardSwitch))
        "$($plain.FrameSize)|$($plain.Vlan)|$($null -eq $plain.Pfc)|$($plain.Ets)" | Should -Be '0|0|True|False'
        # A device that says nothing of frame size, VLAN or PFC gets no word of them in the table.
        @(Get-CablesRows -Neighbours @($plain))[0].'It says' | Should -Be ''
        (ConvertTo-CablesNeighbour -Port (New-HVCablePort -Name 'NIC3')).Heard | Should -Be $false
        "$($n.IsSwitch)|$($n.System)" | Should -Be 'True|SW-B'
        # A switch that sends the PFC part with no priority set says something: it is not the same as no part.
        $off = ConvertTo-CablesNeighbour -Port (New-HVCablePort -Name 'NIC4' -Parts (New-HVHeardSwitch -PfcBits 0))
        "$($null -eq $off.Pfc)|$(@($off.Pfc).Count)|$(@(Get-CablesRows -Neighbours @($off))[0].'It says')" | Should -Be 'False|0|PFC on no priority'
        # A hardware address whose bytes happen to be printable signs stays an address, in hex.
        $printable = New-HVLldpPart -Type 2 -Data @(3, 76, 111, 99, 97, 108, 49)
        (ConvertTo-CablesNeighbour -Port (New-HVCablePort -Name 'NIC5' -Parts @($printable))).DevicePort | Should -Be '4C-6F-63-61-6C-31'
        $server = ConvertTo-CablesNeighbour -Port (New-HVCablePort -Name 'NIC1' -Parts (New-HVHeardServer -Name 'old-n2.corp.example' -Last 16))
        (Get-CablesServer -Neighbour $server -Names @('OLD-N2')) | Should -Be 'OLD-N2'
        (Get-CablesServer -Neighbour $server -Names @('OLD-N3')) | Should -Be ''
        # An adapter that speaks by itself names no computer: the address of its port tells whose it is, and the name
        # that the adapter gives itself is never taken for a server.
        $adapter = ConvertTo-CablesNeighbour -Port (New-HVCablePort -Name 'NIC2' -Parts (New-HVHeardAdapter -Number 2 -Last 145))
        (Get-CablesServer -Neighbour $adapter -Names @('OLD-N2')) | Should -Be ''
        (Get-CablesServer -Neighbour $adapter -Names @('OLD-N2') -Ports @{ '02-00-00-00-02-91' = 'OLD-N2' }) | Should -Be 'OLD-N2'
        "$($adapter.IsSwitch)|$(Get-CablesShort -Text $adapter.Device -Max 20)" | Should -Be 'False|Example 25Gb Adap...'
        # A server names itself in its chassis id only: it is shown by that name, and it does not say it is a switch.
        "$($server.Device)|$($server.System)|$($server.IsSwitch)|$($server.DevicePort)" | Should -Be 'old-n2.corp.example||False|02-00-00-00-01-10'
        $row = @(Get-CablesRows -Neighbours @($n))[0]
        "$($row.Hears)|$($row.'It says')" | Should -Be 'SW-B, its port ethernet1/1/5|frame size 9216; VLAN 711; PFC on priority 3; ETS'
    }

    # Given a plan that says storage through switches; When step 26.5 runs; Then a server whose ports all hear a
    # switch that says a frame size of 9216 and PFC on priority 3 reads OK; a switch that says neither is NOT CHECKED
    # with what must hold on the switch; and a port that hears the other server directly is MISSING; So that the
    # settings for RDMA are known before the cluster forms, and a silent switch is never taken for a good one; As
    # measured by the lines.
    It 'S-CBL-4: through switches, the frame size and PFC that a switch says are judged; a switch that says nothing is NOT CHECKED, never OK' {
        Set-CblPlan -Switches $true
        foreach ($n in 1, 2) {
            $rdma = @{ Port = 'e1'; FrameSize = 9216; PfcBits = 8; Ets = $true }
            $global:HVCables["OLD-N$n"].Ports = @((New-HVCablePort -Name 'NIC1' -Parts (New-HVHeardSwitch -Name 'SW-A' @rdma)),
                (New-HVCablePort -Name 'NIC2' -Parts (New-HVHeardSwitch -Name 'SW-B' @rdma)),
                (New-HVCablePort -Name 'SLOT 1 Port 1' -Speed '1 Gbps' -Parts (New-HVHeardSwitch -Name 'SW-A' -Port 'e9')))
        }
        $run = Invoke-CblBoth
        $run.Rows[1].Detail | Should -Be '4 of 4 lines are OK; LLDP is off again where it was off'
        (Get-CblText) | Should -Match 'OK N-2 no port is cabled to another server: storage runs through switches\.'
        (Get-CblText) | Should -Match 'OK N-4 NIC1, NIC2: the switch says a frame size of 9216 or more and PFC on priority 3\.'
        $global:HVCables['OLD-N2'].Ports[1] = New-HVCablePort -Name 'NIC2' -Parts (New-HVHeardSwitch -Name 'SW-B' -Port 'e1' -FrameSize 1500)
        $global:HVLines.Clear()
        $quiet = Invoke-HVEntryRun -Key 26 -Ids '26.1', '26.5' -Answers @('2', '', 'y')
        $quiet.Rows[1].Result | Should -Be 'GAPS'
        (Get-CblText) | Should -Match 'WARN N-4 NOT CHECKED: 1 port\(s\) hear a switch that says a frame size of 9216 or more and PFC on priority 3'
        (Get-CblText) | Should -Match 'On the switch ports of the storage network: frame size \(MTU\) 9216 or more, PFC on priority 3, ETS\.'
        $global:HVCables['OLD-N2'].Ports[0] = New-HVCablePort -Name 'NIC1' -Parts (New-HVHeardServer -Name 'OLD-N1' -Number 1 -Last 144)
        $global:HVLines.Clear()
        $null = Invoke-HVEntryRun -Key 26 -Ids '26.1', '26.5' -Answers @('2', '', 'y')
        (Get-CblText) | Should -Match 'FAIL N-2 MISSING: the parameters say storage through switches, and NIC1 hears OLD-N1 \(its port 02-00-00-00-01-90\)\.'
    }

    # Given a port that hears nothing, a server with one port cabled to the other server though the plan says storage
    # without switches, or a start whose other server has no name of today yet; When step 26.5 runs; Then the silent
    # port is NOT CHECKED, the missing cable is MISSING with what to do, and the unknown name is NOT CHECKED; the row
    # reads GAPS; So that a port that says nothing is never read as a good cable; As measured by the lines.
    It 'S-CBL-5: a port that hears nothing is NOT CHECKED; one cable to the other server where two are needed is MISSING' {
        Set-CblPlan
        $global:HVCables['OLD-N2'].Ports[1] = New-HVCablePort -Name 'NIC2'
        $run = Invoke-CblBoth
        $run.Rows[1].Result | Should -Be 'GAPS'
        $run.Rows[1].Detail | Should -Be '1 of 3 lines are OK; MISSING: N-2; NOT CHECKED: N-1; LLDP is off again where it was off'
        $text = Get-CblText
        $text | Should -Match 'WARN N-1 NOT CHECKED: NIC2 heard nothing in a minute: the device there sends no LLDP, or seldom\.'
        $text | Should -Match 'FAIL N-2 MISSING: the parameters say storage without switches, and 1 port\(s\) of this server hear another server'
        Reset-HVGive
        Set-CblPlan
        $global:HVLines.Clear()
        $first = Invoke-HVEntryRun -Key 26 -Ids '26.1', '26.5' -Answers @('1', 'OLD-N1', 'y')
        $first.Rows[1].Detail | Should -Be '1 of 3 lines are OK; NOT CHECKED: N-2, N-3; LLDP is off again where it was off'
        (Get-CblText) | Should -Match 'WARN N-2 NOT CHECKED: the name of today of another server of the start is not known yet\.'
        # A port that hears the server that is not named yet is not known either: the line says how it becomes known.
        (Get-CblText) | Should -Match 'which does not say that it is a switch\. Choose this entry for the other server of the start too'
    }

    # Given a server whose Windows has no LLDP agent, or one on which LLDP could not be switched off again; When step
    # 26.5 runs; Then the step fails and says so in one sentence: nothing was switched on, or which ports are still
    # on and how to switch them off; So that a setting the step changed never stays changed unseen; As measured by
    # the row.
    It 'S-CBL-6: without an LLDP agent nothing is switched on and the step says so; LLDP that stays on fails the step with the ports named' {
        Set-CblPlan
        $global:HVCables['OLD-N1'].Feature = $false
        $none = Invoke-HVEntryRun -Key 26 -Ids '26.1', '26.5' -Answers @('1', 'OLD-N1', 'y', '')
        $none.Rows[1].Result | Should -Be 'FAIL'
        $none.Rows[1].Detail | Should -Match 'Windows on OLD-N1 has no LLDP agent \(the feature Data-Center-Bridging with its LLDP tools\): nothing was'
        Set-HVCables
        $global:HVCables['OLD-N1'].LeftOn = @('NIC1', 'NIC2')
        $left = Invoke-HVEntryRun -Key 26 -Ids '26.1', '26.5' -Answers @('1', '', 'y', '')
        $left.Rows[1].Result | Should -Be 'FAIL'
        $left.Rows[1].Detail | Should -Match 'LLDP is still on for NIC1, NIC2, where it was off: switch it off \(Disable-NetLldpAgent\)'
        # A read that fails after LLDP was switched on: LLDP is switched off again first, and the failure says on which
        # ports it is still on, or that it is off again. Here the real function runs, with its three reads replaced.
        $real = Get-Command -Name Get-ChapterTwoPortNeighbours -CommandType Function
        Mock Enable-ChapterTwoPortAgents { @{ Feature = $true; Was = @{ NIC1 = 'Disabled'; NIC2 = 'Disabled'; NIC3 = 'Enabled' } } }
        Mock Get-ChapterTwoPortMessages { throw 'The WinRM client cannot process the request' }
        Mock Disable-ChapterTwoPortAgents { @('NIC2') }
        Mock Get-ChapterTwoPortNeighbours { & $real -Server $Server }
        $read = { Get-ChapterTwoPortNeighbours -Server 'OLD-N1' }
        $read | Should -Throw '*the read of what the ports hear failed (The WinRM client*LLDP is still on for NIC2, where it was off*'
        Mock Disable-ChapterTwoPortAgents { @() }
        $read | Should -Throw '*failed (The WinRM client cannot process the request). LLDP is off again where it was off'
        Mock Disable-ChapterTwoPortAgents { throw 'the session is gone' }
        $read | Should -Throw '*LLDP is still on for NIC1, NIC2, where it was off*'
    }

    # Given a cluster that starts with one server, a run without step 26.1, and a session that cannot ask; When step
    # 26.5 comes up; Then a single server gets no line about storage between servers, the step is left out without
    # step 26.1, and the entry says that every step of it is real, and what this one changes; So that the step asks only what
    # applies; As measured by the lines, the row and the head.
    It 'S-CBL-7: one server alone has no storage line; without step 26.1 the step is left out; the entry says that every step is real' {
        Set-HVPlanFile -Servers 1
        $one = Invoke-HVEntryRun -Key 26 -Ids '26.1', '26.5' -Answers @('OLD-N1', 'y')
        $one.Rows[1].Detail | Should -Be '1 of 2 lines are OK; NOT CHECKED: N-3; LLDP is off again where it was off'
        # A computer at the other end of a cable does not say that it is a switch: its port is named, and is not OK.
        (Get-CblText) | Should -Match 'WARN N-3 NOT CHECKED: NIC1 hears OLD-N2 \(its port 02-00-00-00-02-90\); NIC2 hears Example 25Gb Adapter'
        (Get-CblText) | Should -Match 'which does not say that it is a switch\. Read at that device what it is: such a port belongs on a switch\.'
        (Get-CblText) | Should -Not -Match 'N-2|N-4'
        $alone = Invoke-HVEntryRun -Key 26 -Ids '26.5' -Answers @()
        $alone.Rows[0].Result | Should -Be 'SKIP'
        $alone.Rows[0].Detail | Should -Be 'step 26.1 has not named the server in this run: it says which server is read here'
        Set-HVCanAsk $false
        $global:HVLines.Clear()
        $null = Invoke-ChapterTwoEntry -Key 26
        @(Get-HVLineMatch '^WARN IN THIS VERSION every step of this entry does its work for real, each after its own questions\.$').Count | Should -Be 1
        @(Get-HVLineMatch '^TODO 26\.5 Cables and switch \(real in this version\): Switch LLDP on for the network ports of this server').Count | Should -Be 1
    }
}
