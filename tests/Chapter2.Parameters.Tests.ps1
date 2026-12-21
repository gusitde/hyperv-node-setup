# Step 9 of chapter 2, tasks 9.1 and 9.2 for real: what is known already, and the questions (S-PARAM-1 to
# S-PARAM-9). Task 9.1 reads this server and the parameters file, and changes nothing. Task 9.2 asks the parameters
# of the new cluster, each value once, and writes them into the parameters file, in sections of its own: it changes no
# server, no directory and no cloud. The stand-in for the file of task 7.2 and for the console: Helpers/Extra.Who.ps1,
# Extra.Rights.ps1 and Extra.Give.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # What task 9.1 read from this server, until a test says otherwise.
    function script:Set-ParamKnown {
        $net = @{ Address = '10.10.50.20'; Prefix = 24; Gateway = '10.10.50.1'; Dns = @('10.10.50.2', '10.10.50.3') }
        $clocks = @('dc01.corp.example', 'dc02.corp.example')
        $global:HVKnown = @{ Domain = 'corp.example'; Network = $net; TimeZone = 'W. Europe Standard Time'; TimeServers = $clocks; None = @(); Unread = @() }
    }
    # The answers of a whole run: one server at the start, two in the end. Enter keeps what is proposed.
    function script:Get-ParamAnswers {
        return @('1', '2', 'azl-new', '', '', '', '', 'azn-01', 'abc1234', '10.10.60.11', '10.10.50.11', 'azn-02', 'abc1235', '10.10.60.12',
            '10.10.50.12', '10.10.50.60', '1', '', '', '', '', '', '', '', '')
    }
    function script:Invoke-ParamRun { param([string[]]$Answers = (Get-ParamAnswers)) return (Invoke-HVEntryRun -Key 9 -Ids '9.2' -Answers $Answers) }
    function script:Get-ParamFile { return ([System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json')) | ConvertFrom-Json) }
    function script:Get-ParamText { return ($global:HVConsole -join "`n") }
}
AfterAll {
    Remove-Variable -Name HVWho, HVKnown -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 9, tasks 9.1 and 9.2: the parameters of the new cluster are read, asked and written' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-ParamKnown
        Mock Get-ChapterTwoKnown { $global:HVKnown }
        Mock Get-ChapterTwoUnitsBelow { @() }
        Mock Test-ChapterTwoAzureWindow { $false }
    }

    # Given the answers of task 7.2 and a person who answers every question; When task 9.2 runs; Then the parameters
    # file holds the cluster, its servers and its network in sections of its own, the sections of task 7.2 stay as
    # they were, the list of the parameters is shown, and nothing but that file is changed; So that every later
    # step reads one file; As measured by the file, the list, the row, and no change in Azure or the directory.
    It 'S-PARAM-1: every answer is written into sections of its own; the answers of task 7.2 stay; nothing else is changed' {
        Set-HVGiveFile
        $run = Invoke-ParamRun
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be 'the parameters file holds the 27 answers; no password is in it'
        $file = Get-ParamFile
        $c = $file.cluster
        "$($c.name)|$($c.serversAtStart)|$($c.serversInTheEnd)|$($c.domain)|$($c.unit)" | Should -Be 'AZL-NEW|1|2|corp.example|AZL-NEW'
        $c.unitPath | Should -Be 'OU=AZL-NEW,OU=Servers,DC=corp,DC=example'
        "$($c.deploymentAccount)|$($c.vault)|$($c.witness)|$($c.installImage)|$($c.timeZone)" |
            Should -Be 'azl-new-deploy|azl-new-kv|azlnewwitness||W. Europe Standard Time'
        @($file.servers).Count | Should -Be 2
        $s = @($file.servers)[1]
        "$($s.order)|$($s.name)|$($s.serviceTag)|$($s.idrac)|$($s.address)" | Should -Be '2|AZN-02|ABC1235|10.10.60.12|10.10.50.12'
        $w = $file.network
        "$($w.gateway)|$($w.prefixLength)|$($w.dnsServers -join '+')|$($w.servicesFirst)|$($w.servicesLast)" |
            Should -Be '10.10.50.1|24|10.10.50.2+10.10.50.3|10.10.50.60|10.10.50.65'
        "$($w.storageThroughSwitches)|$($w.storageVlans -join '+')" | Should -Be 'True|711+712'
        ($w.timeServers -join '+') | Should -Be 'dc01.corp.example+dc02.corp.example'
        "$($file.who.worker.directoryAccount)|$($file.azure.subscriptionName)|$($file.directory.unitPlace)" |
            Should -Be 'CORP\helper|Production|OU=Servers,DC=corp,DC=example'
        $text = Get-ParamText
        $text | Should -Match 'Server 1 \(starts the cluster\)\s+AZN-01, tag ABC1234, iDRAC 10\.10\.60\.11, 10\.10\.50\.11'
        $text | Should -Match 'Server 2 \(joins later\)\s+AZN-02, tag ABC1235, iDRAC 10\.10\.60\.12, 10\.10\.50\.12'
        $text | Should -Match "Addresses for the cluster's services\s+10\.10\.50\.60 to 10\.10\.50\.65 \(six, in a row\)"
        $text | Should -Match 'Install image\s+not on this server yet'
        $text | Should -Match 'Time servers\s+dc01\.corp\.example and dc02\.corp\.example'
        @($global:HVWho.Changes).Count | Should -Be 0
    }

    # Given values that task 9.1 read and names that follow from the name of the cluster; When task 9.2 asks; Then
    # each such question shows its value in [ ] and Enter keeps it, a question without one says that Enter cancels,
    # and the question that may stay open says what Enter means; So that a value that is known is not typed; As
    # measured by the prompts.
    It 'S-PARAM-2: a value that was read, or that follows from the cluster name, is proposed in [ ]; Enter keeps it' {
        Set-HVGiveFile
        $null = Invoke-ParamRun
        $asked = @($global:HVPrompts | ForEach-Object { "$_".Trim() })
        $withs = @('The gateway: one address, like 10.10.50.1 [10.10.50.1]',
            'The size of the network, as its prefix length: a number, like 24 for 255.255.255.0 [24]',
            'The DNS servers, with commas, like 10.10.50.10,10.10.50.11 [10.10.50.2,10.10.50.3]',
            'How many servers the cluster has in the end, as a number, like 2 [1]',
            'The time servers, with commas, like 10.10.50.10,10.10.50.11 [dc01.corp.example,dc02.corp.example]',
            'The VLAN of the first storage network: a number from 1 to 4094, like 711 [711]',
            'The VLAN of the second storage network: a number from 1 to 4094, like 712 [712]',
            'The name of the new OU for the cluster, like AZL-CLU01 [AZL-NEW]',
            'The name of the deployment account, like azl-deploy [azl-new-deploy]', 'The name of the vault for the secrets, like azl-clu01-kv [azl-new-kv]',
            'The name of the storage account for the witness, like azlclu01witness [azlnewwitness]',
            'The time zone of the servers, like EST, CST, MST, PST or UTC [W. Europe Standard Time]')
        foreach ($with in $withs) {
            $asked | Should -Contain $with
        }
        foreach ($without in 'The name of the new cluster, like AZL-CLU01 (Enter cancels)', 'Server 1: its computer name, like AZL-NODE01 (Enter cancels)',
            'Server 2: the address it gets in the management network, like 10.10.50.22 (Enter cancels)',
            'The first of the six addresses: one address, like 10.10.50.60 (Enter cancels)',
            'The path of the install image, like C:\Images\AzureLocal.iso (Enter = it is not on this server yet)') {
            $asked | Should -Contain $without
        }
        @($asked | Where-Object { $_.Length -gt 100 }).Count | Should -Be 0
    }

    # Given a typed value that breaks its rule; When task 9.2 gets it; Then it says why and asks again, and takes the
    # next good value; and Given three values in a row that break the rule; Then the task fails, and nothing is
    # written; So that a wrong value never reaches the file; As measured by the lines, the rows and the file.
    It 'S-PARAM-3: a value that cannot be used is said with the reason and asked again; after three, the task fails and writes nothing' {
        Set-HVGiveFile
        $answers = @(Get-ParamAnswers)
        $again = @($answers[0..1]) + @('AB') + @($answers[2..24])
        $run = Invoke-ParamRun -Answers $again
        $run.Rows[0].Result | Should -Be 'OK'
        @(Get-HVLineMatch "^WARN 'AB' cannot be used: a name has 3 to 15 letters, digits or hyphens, not only digits, and no").Count | Should -Be 1
        @($global:HVLines | Where-Object { $_.Length -gt 100 }).Count | Should -Be 0
        Reset-HVGive
        Set-HVGiveFile
        $global:HVLines.Clear()
        $bad = Invoke-ParamRun -Answers @('1', '2', 'AB', 'A_B', '12')
        $bad.Exit | Should -Be 3
        $bad.Rows[0].Result | Should -Be 'FAIL'
        $bad.Rows[0].Detail | Should -Match 'three answers could not be used for: The name of the new cluster'
        (Get-ParamFile).PSObject.Properties.Name | Should -Not -Contain 'cluster'
    }

    # Given a try of task 9.2 that broke off at a later question; When the task is tried again in place; Then every
    # answer of the first try is shown in [ ] and Enter keeps it, and the task goes on to the end; So that nothing is
    # typed twice; As measured by the prompts of the second try and the file.
    It 'S-PARAM-4: a task that is tried again shows the answers of the try that broke off, and Enter keeps each' {
        Set-HVGiveFile
        $first = @('1', '2', 'azl-new', '', '', '', '', 'azn-01', 'x', 'y', 'z')
        $second = @('r', '', '', '', '', '', '', '', '', 'abc1234', '10.10.60.11', '10.10.50.11', 'azn-02', 'abc1235', '10.10.60.12', '10.10.50.12',
            '10.10.50.60', '1', '', '', '', '', '', '', '', '')
        $run = Invoke-ParamRun -Answers ($first + $second)
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        $asked = @($global:HVPrompts | ForEach-Object { "$_".Trim() })
        $kepts = @('The name of the new cluster, like AZL-CLU01 [AZL-NEW]', 'Server 1: its computer name, like AZL-NODE01 [AZN-01]',
            'How many servers the cluster has in the end, as a number, like 2 [2]')
        foreach ($kept in $kepts) {
            $asked | Should -Contain $kept
        }
        $asked | Should -Contain 'choice # [1]'
        (Get-ParamFile).cluster.name | Should -Be 'AZL-NEW'
        @((Get-ParamFile).servers)[0].serviceTag | Should -Be 'ABC1234'
    }

    # Given a parameters file that an earlier run of task 9.2 wrote; When the task runs again and every question is
    # answered with Enter; Then the file holds the same values; and When task 7.2 writes its sections again; Then the
    # sections of this task stay; So that the step can be run again, and the two tasks never write over each other;
    # As measured by the file before and after.
    It 'S-PARAM-5: a second run proposes every saved value, Enter keeps them all; task 7.2 never writes over these sections' {
        Set-HVGiveFile
        $null = Invoke-ParamRun
        $before = Get-ParamFile
        # A file that was changed by hand: the number that it gives a server is not trusted.
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json'
        [System.IO.File]::WriteAllText($path, ([System.IO.File]::ReadAllText($path) -replace '"order":\s*\d+', '"order": "first"'))
        $global:HVPrompts.Clear()
        $run = Invoke-ParamRun -Answers @()
        $run.Rows[0].Result | Should -Be 'OK'
        $after = Get-ParamFile
        ($after.cluster | ConvertTo-Json -Compress) | Should -Be ($before.cluster | ConvertTo-Json -Compress)
        ($after.servers | ConvertTo-Json -Compress) | Should -Be ($before.servers | ConvertTo-Json -Compress)
        ($after.network | ConvertTo-Json -Compress) | Should -Be ($before.network | ConvertTo-Json -Compress)
        @($global:HVPrompts | ForEach-Object { "$_".Trim() }) | Should -Contain 'Server 2: its service tag, 7 letters and digits, like ABC1234 [ABC1235]'
        Set-HVGiveFile -Worker 'CORP\consultant'
        $kept = Get-ParamFile
        $kept.who.worker.directoryAccount | Should -Be 'CORP\consultant'
        $kept.cluster.name | Should -Be 'AZL-NEW'
        @($kept.servers).Count | Should -Be 2
    }

    # Given a cluster of one server for good, or of two servers from the start; When task 9.2 asks; Then one server
    # needs no witness and no storage networks, and is not asked for them; two servers at the start are both said to
    # start the cluster; So that only what the cluster needs is asked; As measured by the prompts, the file and the list.
    It 'S-PARAM-6: one server needs no witness and no storage networks; two servers at the start both start the cluster' {
        Set-HVGiveFile
        $one = @('1', '', 'azl-one', '', '', '', '', 'azn-01', 'abc1234', '10.10.60.11', '10.10.50.11', '10.10.50.60', '', '', '', '', '')
        $run = Invoke-ParamRun -Answers $one
        $run.Rows[0].Detail | Should -Be 'the parameters file holds the 19 answers; no password is in it'
        $asked = ($global:HVPrompts -join '|')
        $asked | Should -Not -Match 'witness|storage'
        $file = Get-ParamFile
        "$($file.cluster.witness)|$($file.network.PSObject.Properties.Name -contains 'storageVlans')" | Should -Be '|False'
        (Get-ParamText) | Should -Not -MatchExactly 'Witness \(from two servers on\)|Storage\s+(through|without) switches'
        Reset-HVGive
        Set-HVGiveFile
        $global:HVConsole.Clear()
        $two = @(Get-ParamAnswers)
        $two[0] = '2'
        $two[1] = ''
        $null = Invoke-ParamRun -Answers $two
        @($global:HVLines | Where-Object { $_ -like 'INFO Server ? of 2: it starts the cluster' }).Count | Should -Be 2
        (Get-ParamText) | Should -Match 'Server 2 \(starts the cluster\)'
        (Get-ParamFile).cluster.serversAtStart | Should -Be 2
    }

    # Given a session that cannot ask, no answers of task 7.2, or a parameters file that cannot be taken; When task
    # 9.2 comes up; Then it is left out with the reason, or it stops and says that the file is never written over;
    # So that nobody answers twenty questions for nothing and no file is lost; As measured by the rows and the file.
    It 'S-PARAM-7: the task is left out when nobody can answer or task 7.2 has not answered; a file of another server is not written over' {
        $none = Invoke-ParamRun -Answers @()
        $none.Rows[0].Result | Should -Be 'SKIP'
        $where = 'task 7.2 has not said yet where the new cluster lives: it writes the subscription, the resource group and the place of the unit'
        $none.Rows[0].Detail | Should -Be $where
        Set-HVGiveFile
        Set-HVCanAsk $false
        $mute = Invoke-ParamRun -Answers @()
        $mute.Rows[0].Detail | Should -Be 'this session cannot ask: the questions of this task are asked at the console of the server'
        Set-HVCanAsk $true
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json'
        $other = ([System.IO.File]::ReadAllText($path)) -replace '"_computer":\s*"[^"]*"', '"_computer": "OTHER-01"'
        [System.IO.File]::WriteAllText($path, $other)
        $kept = Invoke-ParamRun
        $kept.Rows[0].Result | Should -Be 'FAIL'
        $kept.Rows[0].Detail | Should -Match 'was written by another server \(OTHER-01\)\. It is never written over'
        [System.IO.File]::ReadAllText($path) | Should -Be $other
        @($global:HVPrompts | Where-Object { $_ -like '*new cluster*' }).Count | Should -Be 0
    }

    # Given this server in a domain, with a default route and a time zone, and the answers of task 7.2; When task 9.1
    # runs; Then it shows what it read and where, asks nothing and changes nothing; and Given a read that fails; Then
    # the row reads GAPS and says so, and the step goes on; So that a read is never shown as done when it failed; As
    # measured by the list, the rows, the questions and the step's head.
    It 'S-PARAM-8: task 9.1 shows what is known and where it was read; a read that failed is GAPS; the step names both tasks as real' {
        Set-HVGiveFile
        $run = Invoke-HVEntryRun -Key 9 -Ids '9.1'
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be 'known: 5 value(s) of this server, 3 of task 7.2, 0 of an earlier run of this step'
        $text = Get-ParamText
        $text | Should -Match 'Gateway and size of the network\s+10\.10\.50\.1, /24\s+this server'
        $text | Should -Match 'Resource group and region\s+rg-azl-old, East US\s+task 7\.2'
        $text | Should -Match 'Time servers \(the clocks of the domain\)\s+dc01\.corp\.example, dc02\.corp\.example\s+this server'
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 0
        $global:HVKnown.TimeZone = ''
        $global:HVKnown.Unread = @('the time zone (Access is denied)')
        $gaps = Invoke-HVEntryRun -Key 9 -Ids '9.1'
        $gaps.Exit | Should -Be 1
        $gaps.Rows[0].Result | Should -Be 'GAPS'
        $gaps.Rows[0].Detail | Should -Be 'known: 4 value(s) of this server, 3 of task 7.2, 0 of an earlier run of this step; 1 read(s) failed'
        @($global:HVLines | Where-Object { $_ -eq 'WARN Not read: the time zone (Access is denied). Its question has no proposal.' }).Count | Should -Be 1
        $global:HVLines.Clear()
        Set-HVCanAsk $false
        $null = Invoke-ChapterTwoEntry -Key 9
        @(Get-HVLineMatch '^WARN IN THIS VERSION every task of this step does its work for real, each after its own questions\.').Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'INFO 9.1 What is known already (real in this version): it reads' }).Count | Should -Be 1
        $writes = 'INFO 9.2 The questions (real in this version): it writes one file, and changes nothing else'
        @($global:HVLines | Where-Object { $_ -eq $writes }).Count | Should -Be 1
        $page = 'INFO 9.4 The parameters page (real in this version): it writes one file, and changes nothing else'
        @($global:HVLines | Where-Object { $_ -eq $page }).Count | Should -Be 1
    }

    # Given the clocks of the domain as its directory names them (task 9.1); When task 9.2 asks the time servers; Then
    # they are proposed in [ ] and Enter keeps them; Given a directory that names none; Then the DNS servers of the
    # answer before are proposed; Given names typed by the person; Then those are kept, and a value that is no name of
    # a server is said and asked again; So that every server of the new cluster gets a time source that was asked
    # once; As measured by the prompts, the file and the lines.
    It 'S-PARAM-9: the time servers are asked once: the clocks of the domain are proposed, else the DNS servers; typed names are kept' {
        Set-HVGiveFile
        $global:HVKnown.TimeServers = @()
        $null = Invoke-ParamRun
        $clocks = 'The time servers, with commas, like 10.10.50.10,10.10.50.11 [10.10.50.2,10.10.50.3]'
        @($global:HVPrompts | ForEach-Object { "$_".Trim() }) | Should -Contain $clocks
        ((Get-ParamFile).network.timeServers -join '+') | Should -Be '10.10.50.2+10.10.50.3'
        Reset-HVGive
        Set-HVGiveFile
        Set-ParamKnown
        $typed = @(Get-ParamAnswers)
        $run = Invoke-ParamRun -Answers (@($typed[0..5]) + @('time_a!', 'time-a.corp.example 10.10.50.9') + @($typed[7..24]))
        $run.Rows[0].Result | Should -Be 'OK'
        ((Get-ParamFile).network.timeServers -join '+') | Should -Be 'time-a.corp.example+10.10.50.9'
        @(Get-HVLineMatch "^WARN 'time_a!' cannot be used: time_a! is no name and no address of a server").Count | Should -Be 1
        (Get-ParamText) | Should -Match 'The servers take their time from the time servers'
    }

    # Given a whole run in which the first of the six addresses is typed once with a mask; When task 9.2 runs; Then the
    # answer with the mask is said with its reason and asked again, and every answer that is taken gets its OK line at
    # once, as the wizard keeps it: the name in capitals, a list with each entry, the six addresses from first to last;
    # So that whoever types sees that the form was right; As measured by the lines of the console.
    It 'S-PARAM-10: each answer that is taken is said at once as it is kept; a wrong form is said and asked again' {
        Set-HVGiveFile
        $answers = [System.Collections.ArrayList]@(Get-ParamAnswers)
        $answers.Insert($answers.IndexOf('10.10.50.60'), '10.10.50.60/24')
        $null = Invoke-ParamRun -Answers @($answers)
        @(Get-HVLineMatch "^WARN '10\.10\.50\.60/24' cannot be used: an address is written as four numbers").Count | Should -Be 1
        @(Get-HVLineMatch '^OK Taken: 10\.10\.50\.60, so the six addresses are 10\.10\.50\.60 to 10\.10\.50\.65$').Count | Should -Be 1
        @(Get-HVLineMatch '^OK Taken: AZL-NEW$').Count | Should -BeGreaterThan 0
        @(Get-HVLineMatch '^OK Taken: 2 entries: 10\.10\.50\.2, 10\.10\.50\.3$').Count | Should -Be 1
        ((Get-ParamFile).network.servicesFirst) | Should -Be '10.10.50.60'
    }
}
