# Step 13 of chapter 2, task 13.7: which switch is read, and what counts as read (S-SWRD-2 to 4, 11, 14 and 15).
# PROPOSALS, from the independent reviews of the task on 22 December 2026: the switch that answers proves that it is the
# one which the storage ports hear; an answer that is not whole is NOT READ and never missing; long lists stay short on
# the console; and what was typed ahead of a question never answers it.
# NOT RUN AGAINST A REAL SWITCH: the stand-in is Helpers/Extra.SwitchPorts.ps1, written from Dell's documentation.
# No test starts ssh or reaches a switch. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The results that a read of tor-a gives, set for storage, when one command is cut off in its answer ($How 'cut') or
    # refused with the words of $How.
    function script:Get-SwrBroken {
        param([string]$Command, [string]$How)
        Set-HVSwitches
        Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/5' -Vlan 713
        $w = $global:HVSwitches
        if ($How -eq 'cut') { $w.Cut = $Command } else { $w.Refuse[$Command] = 1; $w.Refusal = $How }
        return "$How ${Command}: $(@(Read-HVSwitchRows | ForEach-Object { "$($_.Result)" } | Sort-Object -Unique) -join ', ')"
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
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Be 'GAPS|0 of 12 settings OK on 2 switch(es); nothing was sent'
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
    # connection that breaks in the middle of its answer, and a switch that refuses it, in the two forms that OS10 has
    # for that and in words that the task does not know; When the switch is read; Then each setting reads OK or NOT
    # READ, at least one NOT READ, and none MISSING or DIFFERENT, and the task names a command that the switch did not
    # take; only the command for the trust maps may be refused, and every setting then still reads OK; So that a broken
    # read never makes the wizard say that a setting is not there, or offer a line for it, and a person sees which command
    # another release does not know; As measured by the rows of each read and the WARN lines.
    It 'S-SWRD-3: an answer that breaks off or is refused is NOT READ, and never MISSING' {
        Set-HVSwitchReady -Name 'tor-a' -Port 'ethernet1/1/5' -Vlan 713
        Get-HVSwitchResults -Rows @(Read-HVSwitchRows) | Should -Be 'OK,OK,OK,OK,OK,OK'
        $commands = @(Get-SwitchReadCommands -Ports 'ethernet1/1/5')
        $trust = 'show running-configuration trust-map | no-more'
        $ways = @('cut', '% Error: Unrecognized command.', 'Illegal command line', 'Your account may not do that')
        $found = @(foreach ($how in $ways) {
                $commands | Where-Object { $how -eq 'cut' -or $_ -ne $trust } | ForEach-Object { Get-SwrBroken -Command $_ -How $how }
            })
        $found.Count | Should -Be 29
        @($found | Where-Object { $_ -match 'MISSING|DIFFERENT' -or $_ -notmatch 'NOT READ' }) | Should -BeNullOrEmpty
        # the command for the trust maps alone may be refused: the map of OS10 itself is known without it
        @($ways | Select-Object -Skip 1 | ForEach-Object { (Get-SwrBroken -Command $trust -How $_) -replace '\A.*: ', '' }) | Should -Be @('OK', 'OK', 'OK')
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
        # a release that does not know one of the commands: the line names it
        $global:HVSwitches.Refuse['show running-configuration wred | no-more'] = 1
        $global:HVSwitches.Refusal = 'Illegal command line'
        $run = Invoke-HVSwitchRun
        "$($run.Rows[2].Result)|$($run.Rows[2].Detail)" | Should -Be 'GAPS|3 of 12 settings OK on 2 switch(es); nothing was sent'
        $said = Get-HVSwitchText
        $said | Should -Match "WARN tor-a: not everything was read \(the policies and maps: the switch did not take 'show running-configuration wred'\)\."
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

    # Given two switches of which the second does not answer, then two that answer and one that is gone when its lines are
    # to be sent, and a person who types a password before ssh asks for it (ssh shows no sign while one is typed); When
    # task 13.7 runs; Then every question about the switches is asked before the first sign-in; what was typed before a
    # question, and before ssh starts, is dropped; after each sign-in that failed nothing is asked before Enter was
    # pressed, with what is typed until then neither shown nor kept; and without the OpenSSH client the task is left out
    # before any question; So that a password never becomes the answer to a question of the wizard, which stands on the
    # screen and in its logs, and a yes typed ahead never accepts a fingerprint; As measured by the order of the questions,
    # the sign-ins and the keys that were dropped.
    It 'S-SWRD-11: what is typed ahead is dropped before each question and before ssh starts, and a failed sign-in waits for Enter' {
        $global:HVSwitches.Order = [System.Collections.Generic.List[string]]::new()
        Mock Clear-PendingInput { $global:HVSwitches.Order.Add('drop') }
        Mock Wait-SwitchEnter { $global:HVSwitches.Order.Add('enter') }
        Mock Open-ChapterTwoSwitchWire { $global:HVSwitches.Order.Add("ssh $Address"); Open-HVSwitchWire -Address $Address }
        Mock Read-Answer { $global:HVSwitches.Order.Add("ask $($Prompt.Trim())"); Get-HVNextAnswer -Prompt $Prompt }
        $null = Invoke-HVSwitchRun -More @('no') -SecondAddress '10.10.50.9'
        $order = @($global:HVSwitches.Order)
        $about = @(0..($order.Count - 1) | Where-Object { $order[$_] -match '\Aask The (address|account)' })
        $signIns = @(0..($order.Count - 1) | Where-Object { $order[$_] -like 'ssh *' })
        "$($about.Count)|$($signIns.Count)" | Should -Be '4|2'
        $about[-1] | Should -BeLessThan $signIns[0]
        @(@($about) + @($signIns) | ForEach-Object { $order[$_ - 1] } | Sort-Object -Unique) | Should -Be @('drop')
        $order[$signIns[0] + 1] | Should -Be 'drop'
        $order[$signIns[1] + 1] | Should -Be 'enter'
        @($order | Where-Object { $_ -eq 'enter' }).Count | Should -Be 1
        # the sign-in for the lines fails: the next question is the one about tor-b, and it comes after Enter
        Set-HVSwitches
        $global:HVSwitches.Order = [System.Collections.Generic.List[string]]::new()
        $global:HVSwitches.At['sign-in 3'] = { $global:HVSwitches.Units['tor-a'].Gone = $true }
        $null = Invoke-HVSwitchRun -More @('tor-a', 'no')
        $order = @($global:HVSwitches.Order)
        $third = [array]::LastIndexOf($order, 'ssh 10.10.50.251')
        "$($order[$third - 1])|$($order[$third + 1])" | Should -Be 'drop|enter'
        (Get-HVSwitchText) | Should -Match 'WARN Nothing was sent to tor-a: ssh ended with 255 before the switch showed its prompt\.'
        Mock Get-ChapterTwoSwitchClient { '' }
        $run = Invoke-HVSwitchRun
        "$($run.Rows[2].Detail)" | Should -Match 'the OpenSSH client of Windows \(System32\\OpenSSH\\ssh\.exe\) is not on this server'
    }

    # Given a run in which one thing that task 13.7 needs is not there, for each of them in turn: the server of task 13.1, a
    # person at the console, storage through switches, what task 13.5 heard of this server, and a second port with a link;
    # When the task is reached; Then it is left out with that reason, asks nothing and signs in to no switch; So that nobody
    # types an address or a password for a task that cannot work; As measured by the reason of each and the sign-ins.
    It 'S-SWRD-14: what the task needs is looked at first, and without it the task is left out with the reason' {
        $null = Invoke-HVEntryRun -Key 13 -Ids '13.1' -Answers @('1', 'OLD-N1')
        $hear = { param([string]$Second)
            $heard = @{ NIC1 = '25 Gbps'; NIC2 = $Second }
            $said = New-HVHeardSwitch -Port 'e1'
            @('NIC1', 'NIC2' | ForEach-Object { ConvertTo-CablesNeighbour -Port (New-HVCablePort -Name $_ -Speed $heard[$_] -Parts $said) }) }
        $ctx = @{ Server = @{ Name = 'OLD-N2' }; Cables = @{ Server = 'OLD-N2'; Neighbours = @(& $hear '25 Gbps') } }
        Get-SwitchStepLeftOut -Ctx $ctx | Should -Be ''
        Get-SwitchStepLeftOut -Ctx @{ Cables = $ctx.Cables } | Should -Match '\Atask 13\.1 has not named the server in this run'
        Get-SwitchStepLeftOut -Ctx @{ Server = $ctx.Server } | Should -Match '\Atask 13\.5 has not read the cables of this server in this run'
        Get-SwitchStepLeftOut -Ctx @{ Server = @{ Name = 'OLD-N1' }; Cables = $ctx.Cables } |
            Should -Match '\Atask 13\.5 has not read the cables of this server'
        $ctx.Cables.Neighbours = @(& $hear '0 bps')
        Get-SwitchStepLeftOut -Ctx $ctx | Should -Match '\Afewer than two ports of this server hear a switch and have a link with a speed'
        $ctx.Cables.Neighbours = @(& $hear '25 Gbps')
        Mock Test-CanAsk { $false }
        Get-SwitchStepLeftOut -Ctx $ctx | Should -Match '\Athis session cannot ask'
        Mock Test-CanAsk { $true }
        Set-HVPlanFile
        Get-SwitchStepLeftOut -Ctx $ctx | Should -Match '\Athe parameters say that the storage goes over cables between the servers'
        $run = Invoke-HVEntryRun -Key 13 -Ids '13.1', '13.5', '13.7' -Answers @('2', 'OLD-N2', 'y')
        $run.Rows[2].Detail | Should -Match 'the storage goes over cables between the servers'
        @($global:HVSwitches.SignIns).Count | Should -Be 0
    }

    # Given an address and an account that start with a hyphen, which ssh would take for one of its own options, and a switch
    # of another maker at the right address; When they are typed; Then both are refused with their rule and asked again, and
    # never stand on the command line of ssh; and the switch is not read, because it does not say that it runs OS10; and a
    # conversation that ends inside the configuration gets no "exit", which would only leave a port there; So that a typed
    # text is never an order to ssh, and the task only reads what it knows; As measured by the WARN lines, the sign-ins, the
    # row and what was typed.
    It 'S-SWRD-15: a typed answer is never an option of ssh, and a switch that does not run OS10 is not read' {
        $global:HVSwitches.Units['tor-b'].Says = "Another System`nVersion 9"
        $null = Invoke-HVEntryRun -Key 13 -Ids '13.1' -Answers @('1', 'OLD-N1')
        $answers = @('2', 'OLD-N2', 'y', 'y', '1', '1', '-oProxyCommand=x', '10.10.50.251', '-lroot', '', '10.10.50.252', '', 'no')
        $run = Invoke-HVEntryRun -Key 13 -Ids '13.1', '13.5', '13.7' -Answers $answers
        $run.Rows[2].Detail | Should -Match ': 1 switch\(es\) could not be read: see the WARN lines\z'
        $said = Get-HVSwitchText
        $said | Should -Match "WARN '-oProxyCommand=x' cannot be used: an address like 10\.10\.50\.250, or a name, without spaces\."
        $said | Should -Match "WARN '-lroot' cannot be used: a name of letters, digits, dots, hyphens or underscores\."
        $said | Should -Match 'WARN tor-b was not read: it does not say that it runs SmartFabric OS10, which is all that this task reads\.'
        Should -Invoke Open-ChapterTwoSwitchWire -Times 2 -Exactly -ParameterFilter { $User -eq 'admin' -and $Address -like '10.10.50.*' }
        $global:HVSwitches.Typed.Clear()
        $talk = Open-SwitchTalk -Address '10.10.50.251' -User 'admin'
        $null = Read-SwitchAnswer -Talk $talk -Line 'configure terminal'
        $null = Close-SwitchTalk -Talk $talk
        @($global:HVSwitches.Typed) | Should -Be @('tor-a# configure terminal')
    }
}
