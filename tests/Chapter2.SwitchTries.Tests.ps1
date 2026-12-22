# Step 13 of chapter 2, task 13.7: a second try after a send that did not go as planned (S-SWCFG-9 to 11, and 16). PROPOSALS,
# from the second independent review of the task on 22 December 2026: lines that may be left on a switch are named until a
# read of their port settles it, whatever the next try does and however it ends; and one that was set right by hand does
# not follow the person.
# NOT RUN AGAINST A REAL SWITCH: the stand-in is Helpers/Extra.SwitchPorts.ps1, written from Dell's documentation.
# No test starts ssh or reaches a switch. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The answers of a second try: the two ports, and the address and the account of each switch.
    $script:SwsAgain = @('r', '1', '1', '10.10.50.251', '', '10.10.50.252', '')
}
AfterAll {
    Remove-Variable -Name HVWho, HVServers, HVServerReads, HVCables, HVSwitches -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 13, task 13.7: a second try after a send that did not go as planned' {
    BeforeEach { Reset-HVSwitchWorld }

    # Given a connection that broke in the first try, with lines left on tor-a, and a line that tor-a refuses in the second
    # try; When the lines of the second try are taken back; Then the task says that the switch shows what it showed before
    # this try, never that nothing is left, names the first try with the port and the file that hold its lines, and fails;
    # So that nobody walks away from a switch that is half set; As measured by the console, the row and the world.
    It 'S-SWCFG-9: a second try that is taken back never says that nothing is left of the first one' {
        $global:HVSwitches.Cut = 'spanning-tree port type edge'
        $global:HVSwitches.Refuse['ets mode on'] = 1
        $run = Invoke-HVSwitchRun -More (@('tor-a', 'no') + $script:SwsAgain + @('tor-a', 'no'))
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Match '\AFAIL\|.*: lines may still be on 1 switch\(es\): see the WARN lines\z'
        $said = Get-HVSwitchText
        $said | Should -Match 'INFO tor-a: it shows what it showed before this try\.'
        $said | Should -Not -Match 'nothing of the lines is left'
        $said | Should -Match ('WARN Lines that this task sent in try 1 may still be on tor-a \(port ethernet1/1/5\)\. The lines to take them back by hand ' +
            'are in HyperV-Node\.switch-tor-a-10\.10\.50\.251-before-[0-9-]+\.txt, next to the script\.')
        $a = $global:HVSwitches.Units['tor-a']
        "$($a.Vlans)|$($a.Ports['ethernet1/1/5'] -contains 'switchport mode trunk')" | Should -Be '1 713|True'
    }

    # Given a first try on the wrong port of the server, whose connection broke with lines left on that switch port, and a
    # second try on the right port, which is set for storage already, once with those lines still there and once after a
    # person took them back by hand; When every setting of the second try reads OK; Then the task still fails and names the
    # port of the first try with the file that holds its lines; and once they are gone it ends OK, with the word that none
    # is left; So that a port which has nothing to do with the storage is never left half set and forgotten; As measured by
    # the row and the WARN line.
    It 'S-SWCFG-10: lines that are left on one port are not settled by a read of another port of the same switch' {
        $global:HVSwitches.More = [ordered]@{ NIC3 = @('tor-a', 'ethernet1/1/6') }
        Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/6' -Vlan 713
        Set-HVSwitchReady -Name 'tor-b' -Port 'ethernet1/1/3' -Vlan 714
        $global:HVSwitches.Cut = 'mtu 9216'
        $more = @('tor-a', 'r', '3', '2', '10.10.50.251', '', '10.10.50.252', '')
        $run = Invoke-HVSwitchRun -More $more
        $said = Get-HVSwitchText
        $said | Should -Match 'OK tor-a: every setting of its storage port\(s\) reads OK\. Nothing is sent\.'
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Match '\AFAIL\|.*: lines may still be on 1 switch\(es\): see the WARN lines\z'
        $said | Should -Match 'WARN Lines that this task sent in try 1 may still be on tor-a \(port ethernet1/1/5\)\. The lines to take'
        $global:HVSwitches.Units['tor-a'].Ports['ethernet1/1/5'] = @('no shutdown', 'switchport access vlan 1')
        $global:HVSwitches.SignIns.Clear(); $global:HVSwitches.Cut = 'mtu 9216'
        $global:HVSwitches.At['sign-in 4'] = { $global:HVSwitches.Units['tor-a'].Ports['ethernet1/1/5'] = @('no shutdown', 'switchport access vlan 1') }
        $run = Invoke-HVSwitchRun -More $more
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Be 'OK|12 of 12 settings OK on 2 switch(es); no line of this task is left'
    }

    # Given lines that are left on tor-a after the first try, and a second try that ends early because no address was given;
    # When the task ends; Then its row still says that lines may be on a switch, and why the try ended, and the WARN line
    # names the port and the file; So that the last row of the step, which also stands in the logs, never hides it; As
    # measured by the row and the WARN line.
    It 'S-SWCFG-11: a second try that ends early still says that lines of the first one may be on the switch' {
        $global:HVSwitches.Cut = 'mtu 9216'
        $run = Invoke-HVSwitchRun -More @('tor-a', 'no', 'r', '1', '1', '', '', '')
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Match ('\AFAIL\|.*lines may still be on 1 switch\(es\): see the WARN lines\. This try ended' +
            ' early: no answer that can be used was given')
        (Get-HVSwitchText) | Should -Match 'WARN Lines that this task sent in try 1 may still be on tor-a \(port ethernet1/1/5\)\.'
    }

    # Given a server whose four storage ports hear one switch, a first try on two of them of which only the first one lacks
    # lines, whose connection broke, and a person who took these lines back by hand; When the second try chooses the two
    # other ports, which are set for storage; Then the task reads all ports of the first try too, and ends OK with the word
    # that none of its lines is left; So that a failure which was set right does not follow the person, whichever ports
    # come next; As measured by the row.
    It 'S-SWCFG-16: a second try on other ports reads every port of the first one, and settles it' {
        $global:HVSwitches.More = [ordered]@{ NIC2 = @('tor-a', 'ethernet1/1/6'); NIC3 = @('tor-a', 'ethernet1/1/7'); NIC4 = @('tor-a', 'ethernet1/1/8') }
        Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/6' -Vlan 714
        Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/7' -Vlan 713
        Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/8' -Vlan 714
        $global:HVSwitches.Units['tor-a'].Vlans = @(1, 713, 714)
        $global:HVSwitches.Cut = 'mtu 9216'
        $global:HVSwitches.At['sign-in 3'] = { $global:HVSwitches.Units['tor-a'].Ports['ethernet1/1/5'] = @('no shutdown', 'switchport access vlan 1') }
        $null = Invoke-HVEntryRun -Key 13 -Ids '13.1' -Answers @('1', 'OLD-N1')
        $answers = @('2', 'OLD-N2', 'y', 'y', '1', '1', '10.10.50.251', '', 'tor-a', 'r', '3', '3', '10.10.50.251', '')
        $run = Invoke-HVEntryRun -Key 13 -Ids '13.1', '13.5', '13.7' -Answers $answers
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Be 'OK|12 of 12 settings OK on 1 switch(es); no line of this task is left'
    }
}
