# Step 18 of chapter 2, task 18.4 for real: the storage network of a cluster of one node (S-ADD-16, S-ADD-37 to S-ADD-42). Every run is task 18.1,
# task 18.2 and then task 18.4, as the step runs them. The stand-in: Helpers/Extra.JoinNet.ps1. No test reaches a real server.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The three tasks in one run: the first cluster of the list, the first server that is no node of it yet, and then the answers of the test:
    # the ports (Enter takes the proposal), the name of the cluster, and whether the command was typed.
    function script:Invoke-NetRun {
        param([string[]]$Answers = @('', 'AZL-NEW', 'y'))
        foreach ($list in $global:HVAnswers, $global:HVLines, $global:HVConsole, $global:HVPrompts, $global:HVFit.Asked) { $list.Clear() }
        return (Invoke-HVEntryRun -Key 18 -Ids '18.1', '18.2', '18.4' -Answers (@('1', '1') + @($Answers)))
    }
    # One more free port of the node, of the kind and speed of its storage ports.
    function script:Add-NetPort {
        param([string]$Name)
        $port = $global:HVJoinNet.Ports[2].Clone()
        $port.Name = $Name
        $global:HVJoinNet.Ports += $port
    }
    function script:Get-NetRow { param($Run) return @($Run.Rows | Where-Object { $_.Id -eq '18.4' })[0] }
    function script:Get-NetSaid { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-NetShown { return (($global:HVConsole -join ' ') -replace '\s+', ' ') }
    $script:Block = 'if \(\(Get-Cluster\)\.Name -eq ''AZL-NEW''\) \{ \$ports = ''Port3, Port4''; \$vlans = ''711, 712'' ' +
        'Set-StorageNetworkIntent -StorageIntentAdapters \$ports -Switchless \$false -VlanId \$vlans ' +
        '\} else \{ ''WRONG CLUSTER, nothing was done'' \}'
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVNew', 'HVServers', 'HVServerReads', 'HVGuard', 'HVJoin', 'HVFit', 'HVJoinAzure', 'HVLab', 'HVJoinNet'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 18, task 18.4: the storage network' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVJoinNet
        Install-HVJoinNetMocks
    }

    # Given a cluster of one node without a storage network, with two free ports; When task 18.4 runs, the two ports are taken as proposed and the
    # name of the cluster is typed; Then the block is shown, and the network is read until Success and Completed; So that storage
    # gets its network before the join, and nobody changes the wrong cluster with a copied command; As measured by the saved
    # file, which is there before the block; the block, which holds the test for the name, the ports and the VLANs; the row, OK only
    # after the node says Success and Completed; the lines C-6 and N-5, judged again; and no line longer than the window.
    It 'S-ADD-16: the command is shown as one block after the typed name, and the row is OK once the network is ready' {
        $run = Invoke-NetRun
        $run.Exit | Should -Be 1 -Because 'line C-6 of task 18.1 was open'
        (Get-NetRow $run).Result | Should -Be 'OK'
        (Get-NetRow $run).Detail |
            Should -Be 'AZL-NEW has its storage network, Success and Completed: storage runs on Port3, Port4, VLANs 711, 712'
        $shown = Get-NetShown
        $shown | Should -Match 'TASK 3/3 18\.4 Storage network \[CHANGES THE CLUSTER\]'
        $shown | Should -Match 'Port4 +Card of 25 Gbit 25 Gbit/s nothing: it is free'
        $shown | Should -Match $script:Block
        $file = @(Get-HVNetFiles)
        $file.Count | Should -Be 1
        [System.IO.File]::ReadAllText($file[0]) | Should -Match 'compute_management'
        $saved = "How the networks are now is in $([regex]::Escape((Split-Path -Leaf $file[0])))"
        $shown | Should -Match "$saved, next to the script\. .+Sign in at the iDRAC console of AZN-01 with the deployment account.+Set-StorageNetworkIntent"
        $global:HVPrompts[2] | Should -Match 'Ports for storage, two \(the first on VLAN 711, the second on 712\) \[Port3, Port4\]'
        $global:HVPrompts[3] | Should -Match 'Type the name of the cluster \(AZL-NEW\) to do it'
        $shown | Should -Match 'Show the command that gives AZL-NEW its storage network on Port3 and Port4, VLANs 711 and 712\?'
        @($global:HVConsole -split "`r?`n" | Where-Object { $_.Length -gt 104 -and $_ -notmatch 'checked: ' }) | Should -BeNullOrEmpty
    }

    # Given the same cluster; When another word than the name of the cluster is typed; Then the step ends there; So that no command
    # is on the screen that nobody asked for; As measured by the row, the console without the command, and the file, which is not there.
    It 'S-ADD-16: after a wrong word there is no command and no file' {
        $run = Invoke-NetRun -Answers '', 'AZL-OLD'
        $run.Exit | Should -Be 2
        (Get-NetRow $run).Result | Should -Be 'STOP'
        Get-NetShown | Should -Not -Match 'Set-StorageNetworkIntent'
        @(Get-HVNetFiles).Count | Should -Be 0
    }

    # Given a node with one free port, for a virtual switch that no network of the cluster names holds the other one, without an address; When task
    # 18.4 reads the ports; Then the switch is named, no port is asked and no command is shown; So that nobody cuts off VMs; As
    # measured by the output, which holds no Set-StorageNetworkIntent and names Microsoft Support, and by the prompts.
    It 'S-ADD-16: a port that carries a virtual switch is named, and without two free ports no command is shown' {
        $global:HVJoinNet.Ports[2].Use = @('the virtual switch Backup')
        $run = Invoke-NetRun -Answers @()
        $run.Exit | Should -Be 3
        (Get-NetRow $run).Detail | Should -Be 'it could not be prepared: AZN-01 has no two free ports for storage'
        $shown = Get-NetShown
        $shown | Should -Match 'Port3 +Card of 25 Gbit 25 Gbit/s the virtual switch Backup'
        $shown | Should -Match 'Port5 +Card of 0 Gbit +nothing, and it has no link'
        $shown | Should -Match 'Storage takes two free ports with a link, and AZN-01 has 1\. .+ maintenance window with Microsoft Support'
        $shown | Should -Not -Match 'Set-StorageNetworkIntent'
        $global:HVPrompts.Count | Should -Be 2
    }

    # Given ports that cannot carry storage: in use on the node, with a sign in the name that the command cannot take, or on the server that joins with a
    # VLAN, without a link or slower; When such a port is typed; Then it is refused with the reason, and the ports are asked again; So
    # that the network is made on ports that both servers have free; As measured by the words of the refusal and by the block, which
    # holds the two ports of the second answer.
    It 'S-ADD-37: a port that cannot carry storage is refused with the reason, and asked again: <Why>' -ForEach @(
        @{ Why = 'in use on the node'; Typed = 'Port1, Port3'; Do = { }
            Want = 'the port Port1 is not free: the virtual switch VMs, the network compute_management' }
        @{ Why = 'a sign in the name'; Typed = 'Port[4], Port3'; Want = 'the port Port\[4\] is not free: a sign in its name that Microsoft''s command'
            Do = { Add-NetPort 'Port[4]' } }
        @{ Why = 'a VLAN on the new server'; Typed = 'Port6, Port7'; Want = 'on AZN-02, the port Port6 is not free: the VLAN 713'
            Do = { $script:On.Vlan = 713 } }
        @{ Why = 'the default route on the new server'; Typed = 'Port6, Port7'; Want = 'on AZN-02, the port Port6 is not free: the default route'
            Do = { $script:On.Route = $true } }
        @{ Why = 'not there on the new server'; Typed = 'Port6, Port7'; Want = 'on AZN-02, the server has no port named Port6'
            Do = { $global:HVFit.Seen.Ports = @($global:HVFit.Seen.Ports | Where-Object { $_.Name -ne 'Port6' }) } }
        @{ Why = 'slower on the new server'; Typed = 'Port6, Port7'; Want = 'they are not of the same kind and speed on every server'
            Do = { foreach ($port in @($global:HVFit.Seen.Ports | Select-Object -Last 2)) { $port.Speed = [long]10000000000 } } }) {
        foreach ($name in 'Port6', 'Port7') {
            Add-NetPort $name
            $one = $global:HVFit.Seen.Ports[2].Clone()
            $one.Name = $name
            $global:HVFit.Seen.Ports += $one
        }
        $script:On = @($global:HVFit.Seen.Ports | Where-Object { $_.Name -eq 'Port6' })[0]
        . $Do
        $run = Invoke-NetRun -Answers $Typed, 'Port3, Port4', 'AZL-NEW', 'y'
        (Get-NetRow $run).Result | Should -Be 'OK'
        Get-NetSaid | Should -Match $Want
        Get-NetShown | Should -Match $script:Block
    }

    # Given something that must hold before the ports are asked, and does not; When task 18.4 prepares its question; Then it fails with that reason,
    # asks nothing and shows no command; So that the network is not made beside one that is broken, on ports that nobody could read, or
    # against the plan; As measured by the reason, the prompts and the console.
    It 'S-ADD-38: nothing is asked or shown when <Why>' -ForEach @(
        @{ Why = 'a network is not ready'; Do = { $global:HVJoinNet.Other = 'Provisioning' }
            Want = 'a network of AZL-NEW is not ready, .+: compute_management on AZN-01 reads Provisioning, Validating$' }
        @{ Why = 'the ports cannot be read'; Do = { $global:HVJoinNet.Fails.Ports = 'Access is denied.' }; Want = 'Access is denied\.$' }
        @{ Why = 'the plan says cables from server to server'; Want = 'the parameters file says that the storage ports are cabled from server to server'
            Do = { $script:Plan = @{ storageThroughSwitches = $false } } }
        @{ Why = 'the plan names one VLAN twice'; Want = 'does not name two VLANs for storage: task 9\.2'
            Do = { $script:Plan = @{ storageVlans = @(711, 711) } } }) {
        $script:Plan = @{}
        . $Do
        if ($script:Plan.Count -gt 0) {
            $network = [ordered]@{}
            foreach ($one in (Read-ChapterTwoParameters).network.PSObject.Properties) { $network[$one.Name] = $one.Value }
            foreach ($name in $script:Plan.Keys) { $network[$name] = $script:Plan[$name] }
            Save-ChapterTwoParameters -Sections ([ordered]@{ network = $network })
        }
        $run = Invoke-NetRun -Answers @()
        $run.Exit | Should -Be 3
        (Get-NetRow $run).Detail | Should -Match "^it could not be prepared: .*$Want"
        $global:HVPrompts.Count | Should -Be 2
        Get-NetShown | Should -Not -Match 'Set-StorageNetworkIntent'
    }

    # Given a node that first shows no network, then one that is being made, does not answer at one look, and reads Failed with an error for a while;
    # When task 18.4 waits; Then each state is said once, a look that fails is told, and the task is done at Success and Completed
    # alone; So that a person sees that it works, and an error that the system mends itself is no end; As measured by the lines, in
    # their order, the seconds, and the row.
    It 'S-ADD-39: the wait tells every new state once and ends at Success and Completed alone' {
        $making = 'Provisioning, Validating'
        $global:HVJoinNet.After = @('none', 'none', 'none', $making, $making, 'fails', 'Completed, Failed, AdapterBindingConflict', 'silent', 'ready')
        $run = Invoke-NetRun
        (Get-NetRow $run).Result | Should -Be 'OK'
        $told = @($global:HVLines | Where-Object { $_ -match 'storage network yet|Not ready yet|could not be read' -and $_ -notmatch 'C-6|N-5' })
        $told | Should -Be @('INFO There is no storage network yet.', 'INFO Not ready yet: storage on AZN-01 reads Provisioning, Validating.',
            'WARN The networks could not be read (the node did not answer). They are read again.',
            'INFO Not ready yet: storage on AZN-01 reads Completed, Failed, AdapterBindingConflict.', 'INFO Not ready yet: storage says nothing yet.')
        $global:HVJoinAzure.Slept | Should -Be 140
    }

    # Given nobody typed the command, no network comes, it does not get ready, or the node does not answer any more; When the wait is over; Then the
    # task fails, says how long it waited and where to look, and with r it shows the same command once more, with the one file; So
    # that the join is never begun without the network, and nobody is left alone with a window; As measured by the reason, the
    # seconds, the blocks and the files.
    It 'S-ADD-40: the task fails when <Why>, and can be tried again in place' -ForEach @(
        @{ Why = 'nobody typed it'; First = @('none'); Said = 'n'; Slept = 0; Want = 'nobody typed the command: AZL-NEW has no storage network yet' }
        @{ Why = 'no network comes'; First = @('none'); Said = 'y'; Slept = 580
            Want = 'after 10 minutes there is no storage network: read what the window on AZN-01 says' }
        @{ Why = 'it does not get ready'; First = @('Completed, Failed, NoLink'); Said = 'y'; Slept = 1780
            Want = 'after 30 minutes the storage network is not ready\. Not ready yet: storage on AZN-01 reads Completed, Failed, NoLink\. Read what the' }
        @{ Why = 'the node does not answer any more'; First = @('none', 'fails'); Said = 'y'; Slept = 100
            Want = 'the networks of the node could not be read 6 times in a row: the node did not answer' }) {
        $global:HVJoinNet.After = $First
        $run = Invoke-NetRun -Answers '', 'AZL-NEW', $Said
        $run.Exit | Should -Be 3
        (Get-NetRow $run).Detail | Should -Match "^$Want"
        $global:HVJoinAzure.Slept | Should -Be $Slept
        Get-HVNetBlocks | Should -Be 1
        if ($Why -ne 'nobody typed it') { return }
        Set-HVJoinNet
        $global:HVJoinNet.After = @('none', 'none', 'ready')
        $run = Invoke-NetRun -Answers '', 'AZL-NEW', 'n', 'r', 'y'
        (Get-NetRow $run).Result | Should -Be 'OK'
        Get-HVNetBlocks | Should -Be 2
        @(Get-HVNetFiles).Count | Should -BeLessOrEqual 2
    }

    # Given a cluster whose storage network is there: ready, on a cluster of two nodes, or still being made because somebody typed the command a minute
    # ago; When the step comes to task 18.4; Then it is left out with where storage runs, and in the last case only watched, without a
    # question; So that the command is never typed a second time while the first one may still run; As measured by the rows, the
    # prompts, the head without the mark of a change, and a console without the command.
    It 'S-ADD-41: a storage network that is there is left alone, and one that is still being made is only watched' {
        $there = 'AZL-NEW has its storage network: storage runs on Port3, Port4, VLANs 711, 712'
        $storage = @{ Name = 'storage'; Kinds = @('storage'); Storage = $true; Ports = @('Port3', 'Port4'); Vlans = @('711', '712') }
        $global:HVJoin.Network.Intents += $storage
        $global:HVJoinNet.Before = 'ready'
        $row = Get-NetRow (Invoke-NetRun -Answers @())
        "$($row.Result) $($row.Detail)" | Should -Be "SKIP $there"
        $global:HVJoinNet.Looks.Clear()
        $global:HVJoin.Base.Nodes += @{ Name = 'AZN-03'; State = 'Up'; Model = 'Server R1'; Serial = 'ABC1233' }
        $row = Get-NetRow (Invoke-NetRun -Answers @())
        "$($row.Result) $($row.Detail)" | Should -Be "SKIP $there"
        $global:HVJoinNet.Looks.Count | Should -Be 0
        Set-HVJoinNet
        $global:HVJoin.Network.Intents += $storage
        $global:HVJoinNet.Before = 'Provisioning'
        Mock Start-Sleep { $global:HVJoinNet.Before = 'ready' }
        $run = Invoke-NetRun -Answers @()
        "$($run.Exit) $((Get-NetRow $run).Result)" | Should -Be '0 OK'
        $global:HVPrompts.Count | Should -Be 2
        $shown = Get-NetShown
        $shown | Should -Match 'TASK 3/3 18\.4 Storage network (?!\[CHANGES)'
        $shown | Should -Not -Match 'Set-StorageNetworkIntent|WRONG CLUSTER'
        @(Get-HVNetFiles).Count | Should -Be 0
    }

    # Given the network is ready, and the system says only later, or not at all, that storage goes through switches; or a port of the new server lost its
    # link since task 18.2 read it; When the task takes the network into what this run knows; Then it asks the system again for two
    # minutes, and what is still open then is named in the row, which reads GAPS; So that a third server is not refused later
    # for a word that nobody wrote, and the join waits for what is open; As measured by the rows and the seconds.
    It 'S-ADD-42: what is still open after the network is ready is named, and the row reads GAPS' {
        $good = 'AZL-NEW has its storage network, Success and Completed: storage runs on Port3, Port4, VLANs 711, 712'
        $global:HVJoinNet.SaysAt = 3
        $row = Get-NetRow (Invoke-NetRun)
        "$($row.Result) $($row.Detail)" | Should -Be "OK $good"
        $global:HVJoinAzure.Slept | Should -Be 40
        Set-HVJoinNet
        $global:HVJoinNet.SaysAt = 99
        $row = Get-NetRow (Invoke-NetRun)
        "$($row.Result) $($row.Detail)" | Should -Be "GAPS $good; the system does not say yet that storage goes through switches"
        $global:HVJoinAzure.Slept | Should -Be 120
        Set-HVJoinNet
        Mock Read-YesNo { $global:HVFit.Seen.Ports[3].Vlan = 712; return $true } -ParameterFilter { $Question -like 'Was it typed*' }
        $row = Get-NetRow (Invoke-NetRun -Answers '', 'AZL-NEW')
        "$($row.Result) $($row.Detail)" | Should -Be "GAPS $good; now open: N-5"
        Get-NetSaid | Should -Match 'FAIL N-5 MISSING: its storage port Port4 carries the VLAN 712'
    }

    # Given a node that says nothing of its networks for the file; When the name of the cluster was typed; Then no command is shown; So that the network is
    # never changed without a note of how it was; As measured by the reason and the console.
    It 'S-ADD-42: without the file of how the networks were there is no command' {
        $global:HVJoinNet.Fails.Text = '{}'
        $run = Invoke-NetRun -Answers '', 'AZL-NEW'
        (Get-NetRow $run).Detail | Should -Be 'the node said nothing of its networks'
        Get-HVNetBlocks | Should -Be 0
    }
}
