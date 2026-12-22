# Step 13 of chapter 2, task 13.7: which switch is read, and what counts as read (S-SWRD-2 to S-SWRD-4). PROPOSALS, from
# the independent review of the task on 22 December 2026: the switch that answers proves that it is the one which the
# storage ports hear; an answer that is not whole is NOT READ and never missing; long lists stay short on the console.
# NOT RUN AGAINST A REAL SWITCH: the stand-in is Helpers/Extra.SwitchPorts.ps1, written from Dell's documentation.
# No test starts ssh or reaches a switch. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The rows of the port of tor-a, from one read of the switch as the world has it now.
    function script:Read-SwrRows {
        $talk = Open-SwitchTalk -Address '10.10.50.251' -User 'admin'
        $switch = @{ Name = 'tor-a'; Key = 'k' }
        Set-SwitchRead -Switch $switch -Read (Read-SwitchNow -Talk $talk -Ports 'ethernet1/1/5')
        $null = Close-SwitchTalk -Talk $talk
        $target = @{ Port = 'NIC1'; Speed = '25 Gbps'; Index = 0; Key = 'k'; SwitchPort = 'ethernet1/1/5' }
        return @(Get-SwitchReadRows -File (Read-ChapterTwoParameters) -Targets @($target) -Switches @{ k = $switch })
    }
    # The results that a read of tor-a gives, set for storage, when one command is cut off in its answer or refused.
    function script:Get-SwrBroken {
        param([string]$Command, [string]$How)
        Set-HVSwitches
        Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/5' -Vlan 713
        if ($How -eq 'cut') { $global:HVSwitches.Cut = $Command } else { $global:HVSwitches.Refuse[$Command] = 1 }
        return "$How ${Command}: $(@(Read-SwrRows | ForEach-Object { "$($_.Result)" } | Sort-Object -Unique) -join ', ')"
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVServers, HVServerReads, HVCables, HVSwitches -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 13, task 13.7: which switch is read, and what counts as read' {
    BeforeEach { Reset-HVSwitchWorld }

    # Given two switches, and the address of tor-a typed for both of them; and in a second run the right addresses, and
    # another switch that answers at the address of tor-a when the lines are to be sent; When task 13.7 signs in; Then
    # the switch is asked which identity it sends on that port, the task says that another switch answers and names
    # both identities, takes nothing of it for tor-b, sends nothing and fails, and after r with the right address it
    # reads tor-b; So that a typing error never makes the settings of one switch count for another, no line goes to a
    # switch that the storage port is not on, and the error is set right at once; As measured by the rows, the WARN
    # lines and what was typed.
    It 'S-SWRD-2: a switch that is not the one which the storage port hears is not read and gets no line' {
        $global:HVSwitches.Units['tor-a'].Ports['ethernet1/1/3'] = @('no shutdown', 'switchport access vlan 1')
        $run = Invoke-HVSwitchRun -More @('no') -SecondAddress '10.10.50.251'
        $run.Rows[2].Detail | Should -Match ': 1 switch\(es\) could not be read: see the WARN lines\z'
        $said = Get-HVSwitchText
        $said | Should -Match ('WARN tor-b was not read: another switch answers at that address: it calls itself tor-a and sends the identity ' +
            '02:00:00:00:0a:01, and NIC2 hears 02-00-00-00-0A-02\.')
        ($global:HVConsole -join "`n") | Should -Match '(?m)^NIC2\s+tor-b ethernet1/1/3\s+Largest frame\s+the port was not shown\s+NOT READ'
        Get-HVSwitchNotShown | Should -BeNullOrEmpty
        $run = Invoke-HVSwitchRun -More @('no', 'r', '1', '1', '10.10.50.251', '', '10.10.50.252', '', 'no', 'no') -SecondAddress '10.10.50.251'
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Be 'GAPS|2 of 12 settings OK on 2 switch(es); nothing was sent'
        # another switch at the address of tor-a, from the third sign-in on: the one for the lines
        Set-HVSwitches
        $global:HVSwitches.At['sign-in 3'] = { $global:HVSwitches.Units['tor-a'].Last = 7 }
        $run = Invoke-HVSwitchRun -More @('tor-a', 'no')
        $run.Rows[2].Detail | Should -Match ': nothing was sent to 1 switch\(es\) whose name was typed: see the WARN lines\z'
        (Get-HVSwitchText) | Should -Match 'WARN Nothing was sent to tor-a: another switch answers at that address: it calls itself tor-a and sends'
        Get-HVSwitchNotShown | Should -BeNullOrEmpty
        Get-HVSwitchFile -Like 'tor-a-10.10.50.251-before-*.txt' | Should -Be '0 files'
    }

    # Given tor-a set for storage, so that every setting reads OK, and for each show command of the read in turn a
    # connection that breaks in the middle of its answer, and a switch that refuses it; When the switch is read; Then
    # each setting reads OK or NOT READ, at least one NOT READ, and none MISSING or DIFFERENT; So that a broken read
    # never makes the wizard offer a line for a setting that is there; As measured by the rows of each read.
    It 'S-SWRD-3: an answer that breaks off or is refused is NOT READ, and never MISSING' {
        Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/5' -Vlan 713
        @(Read-SwrRows | ForEach-Object { "$($_.Result)" } | Sort-Object -Unique) | Should -Be @('OK')
        $commands = @(Get-SwitchReadCommands -Ports 'ethernet1/1/5')
        $found = @(foreach ($how in 'cut', 'refused') { $commands | ForEach-Object { Get-SwrBroken -Command $_ -How $how } })
        $found.Count | Should -Be 14
        @($found | Where-Object { $_ -match 'MISSING|DIFFERENT' -or $_ -notmatch 'NOT READ' }) | Should -BeNullOrEmpty
        # the task itself: nothing is offered, and the line says what was not read
        Set-HVSwitches
        Set-HVSwitchReady -Name 'tor-b' -Port 'ethernet1/1/3' -Vlan 714
        $global:HVSwitches.Cut = 'show vlan | no-more'
        $run = Invoke-HVSwitchRun
        $run.Rows[2].Detail | Should -Match ': 1 switch\(es\) could not be read: see the WARN lines\z'
        $said = Get-HVSwitchText
        $said | Should -Match 'WARN tor-a was not read: the connection ended\.'
        $said | Should -Match 'WARN tor-a: not everything was read \(the VLANs; the policies and maps\)\. Nothing is sent on a guess\.'
        $said | Should -Not -Match 'Send these lines'
    }

    # Given two switches of the same name, each with a storage port that allows every VLAN but the one that the plan
    # gives to the other storage network, and a port with an address of its own; When task 13.7 reads them; Then the
    # table names the VLANs as ranges, no line of the console is longer than 104 characters, each switch has a file of
    # its own for the people of the network, with its address in the name, and the lines that the task does not know
    # are named and nothing is offered; So that a person can read what is in the way, and one switch never takes the
    # place of the other; As measured by the console, the files and the questions.
    It 'S-SWRD-4: many VLANs read as ranges, two switches of one name have a file each, and an unknown line stops the offer' {
        Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/5' -Vlan 713
        Set-HVSwitchReady -Name 'tor-b' -Port 'ethernet1/1/3' -Vlan 714
        $a = $global:HVSwitches.Units['tor-a']; $b = $global:HVSwitches.Units['tor-b']
        $b.Name = 'tor-a'
        $a.Ports['ethernet1/1/5'] = @($a.Ports['ethernet1/1/5']) -replace 'allowed vlan 713', 'allowed vlan 1-713,715-4094'
        $b.Ports['ethernet1/1/3'] = @($b.Ports['ethernet1/1/3']) + @('ip address 10.10.50.9/24')
        $run = Invoke-HVSwitchRun
        $run.Rows[2].Detail | Should -Be '10 of 12 settings OK on 2 switch(es); nothing was sent'
        $said = Get-HVSwitchText
        $said | Should -Match 'it also allows VLAN 1-712, 715-4094'
        $said | Should -Not -Match 'Send these lines'
        Get-HVSwitchFile -Like 'tor-a-10.10.50.251-for-the-network-team.txt' | Should -Match 'DIFFERENT\. it also allows VLAN 1-712, 715-4094\.'
        $other = Get-HVSwitchFile -Like 'tor-a-10.10.50.252-for-the-network-team.txt'
        $other | Should -Match "DIFFERENT\. it has lines that this task does not know: 'ip address 10\.10\.50\.9/24'\."
        Get-HVSwitchNotShown | Should -BeNullOrEmpty
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
    }
}
