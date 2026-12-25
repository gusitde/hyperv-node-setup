# Step 16 of chapter 2 for real, when one server stands in both clusters (S-ACROSS-109 to -118): AZL-OLD still lists AZL-N3 as down, and
# that server was installed again and is a node of AZL-NEW now, under the same name or under another one. The stand-ins:
# Helpers/Extra.Across.ps1, Extra.AcrossCut.ps1 and Extra.AcrossTwin.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Three = '33333333-3333-4333-8333-333333333333'
    $script:Disk = 'C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01.vhdx'
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: a server that the old cluster lists as down, and that the new cluster has under the same name' {
    # Given AZL-OLD lists AZL-N3 as down, and AZL-NEW has a node of that name, up, to which the same full name leads; When APP-VM-01 is
    # marked and each of its tasks gets its yes; Then it goes to the node of AZL-NEW, is read back there, comes under its care, and its old
    # disk file is deleted, as with a node of any other name; the node that is down is named with its cluster wherever it was not asked, line
    # X-3 stays open, and the entry holds the names that the two clusters give; So that a server that a cluster has not forgotten ends no
    # move as failed after the copy; As measured by the calls, the entry, the lines and the exit code.
    It 'S-ACROSS-109: a VM moves to a server whose name the old cluster still lists as down' {
        Reset-HVTwin
        $run = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        $text = Get-HVAcrossText
        @($global:HVAcross.Calls) | Should -Be @("role-off AZL-OLD $($script:One)", 'ready APP-VM-01',
            'copy APP-VM-01 AZL-N1>AZL-N3 direct=True verify=hash', 'role-on AZL-NEW APP-VM-01', "delete $($script:Disk)") -Because $text
        $entry = @(Get-HVAcrossRecord)[0]
        "$($entry.result)" | Should -BeExactly 'moved by copy (it was away for 01:35); not looked at: AZL-N3 of AZL-OLD (its cluster shows it as down)'
        "$($entry.fromNode)>$($entry.toNode)" | Should -BeExactly 'AZL-N1>AZL-N3'
        $text | Should -Match 'X-3 NOT CHECKED: AZL-N3 of AZL-OLD: its cluster shows it as down\.'
        $text | Should -Match 'APP-VM-01 is on AZL-N3 alone, [^;]*; it was away for 01:35; not looked at: AZL-N3 of AZL-OLD \(its cluster shows it as down\)'
        Get-HVAcrossAsked | Should -Match 'AZL-N3 of AZL-OLD did not say which VMs it has \(its cluster shows it as down\): a VM there may still use'
        $run.Exit | Should -Be 1
    }

    # Given both clusters name the same service tag for AZL-N3 of AZL-OLD, which is down, and for a node of AZL-NEW, under the same name or
    # another one; When APP-VM-01 is moved; Then line X-3 reads OK and says which server that node is by now, nothing is named as not known,
    # and the step ends with 0; and Given the tag is another one, stands at two servers of one cluster, is a word of the BIOS, or is missing,
    # or that server is down in AZL-NEW too; Then the line stays open; So that the freed server of every such move leaves no open line, and a
    # server that is only down is never taken for it; As measured by the line, the text and the exit code.
    It 'S-ACROSS-110: a server that both clusters name by one service tag is told from one that is only down' {
        foreach ($name in 'AZL-N3', 'AZN-01') {
            Reset-HVTwinKnown -New $name
            $run = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
            $text = Get-HVAcrossText
            $run.Exit | Should -Be 0 -Because $text
            $text | Should -Match ('OK X-3 3 of the 4 nodes of AZL-OLD and AZL-NEW; ' +
                "AZL-N3 of AZL-OLD: it is $name of AZL-NEW by now: both clusters name the service tag ABC1233 for it")
            "$text $(Get-HVAcrossAsked)" | Should -Not -Match 'not looked at|whether it is on|did not say'
        }
        $cases = @{ other = @{ Old = 'ABC1233'; New = 'ABC1234' }; word = @{ Old = 'Unknown'; New = 'Unknown' }; none = @{ Old = ''; New = '' }
            long = @{ Old = '1234-5678-90'; New = '1234-5678-90' }; twiceOld = @{ Old = 'ABC1232'; New = 'ABC1232' }
            twiceNew = @{ Old = 'ABC1233'; New = 'ABC1233' } }
        foreach ($case in $cases.Keys) {
            $two = @{ 'AZN-01' = $cases[$case].New }
            if ($case -eq 'twiceNew') { $two['AZN-02'] = $cases[$case].New }
            Reset-HVTwin -New 'AZN-01', 'AZN-02' -OldTags @{ 'AZL-N1' = 'ABC1231'; 'AZL-N2' = 'ABC1232'; 'AZL-N3' = $cases[$case].Old } -NewTags $two
            $global:HVAcross.Mark = @()
            $null = Invoke-HVAcrossRun -Answers '1', 'y'
            Get-HVAcrossText | Should -Match 'X-3 NOT CHECKED: AZL-N3 of AZL-OLD: its cluster shows it as down' -Because $case
        }
        Reset-HVTwin -New 'AZN-01', 'AZN-02' -OldTags @{ 'AZL-N3' = 'ABC1233' } -NewTags @{ 'AZN-02' = 'ABC1233' }
        $global:HVAcross.Mark = @()
        Set-HVAcrossState -Node 'AZN-02' -State 'Down'
        $null = Invoke-HVAcrossRun -Answers 'y'
        Get-HVAcrossText | Should -Match 'X-3 NOT CHECKED: AZL-N3 of AZL-OLD: its cluster shows it as down; AZN-02 of AZL-NEW: its cluster shows it as down'
    }

    # Given a move of APP-VM-01 from AZL-N3 of AZL-OLD that was cut off once the VM had reached AZL-NEW, where a node has that name now: the
    # one that took the VM or another one; and AZL-OLD lists that name no more, or as that server; When the step runs; Then no file is read on
    # the server of AZL-NEW, whose disk of that path is the one that the VM runs on; the old files are said to be not looked at, with the
    # cluster that they were on; and nobody is told to delete them; So that a person never deletes the disk of the VM on the word of the
    # wizard; As measured by the reads, the lines and the entry.
    It 'S-ACROSS-111: the disk of a VM is not taken for its old one where a server of the new cluster has the old name' {
        $cases = @(@{ New = @('AZL-N3'); Say = @('y') }, @{ New = @('AZL-N3'); Say = @('y'); Known = $true },
            @{ New = @('AZN-01', 'AZL-N3'); Say = @('1', 'y') })
        foreach ($case in $cases) {
            $because = "$($case.New) $($case.Known)"
            if ($case.Known) { Reset-HVTwinKnown } else { Reset-HVTwin -New $case.New -Old 'AZL-N1', 'AZL-N2' }
            Set-HVTwinReached -On $case.New[0]
            $global:HVLooked = @()
            Mock Get-MoveKeptFile { $global:HVLooked += "$Fqdn"; @{ Path = "$Path"; Open = "$Path"; State = 'there'; Bytes = [int64]21474836480 } }
            $null = Invoke-HVAcrossRun -Answers $case.Say
            $text = Get-HVAcrossText
            $global:HVLooked | Should -Not -Contain 'azl-n3.corp.example' -Because $because
            $text | Should -Not -Match 'Delete them once|No VM of AZL-OLD uses them' -Because $because
            $text | Should -Match "An earlier run began to move APP-VM-01 from AZL-N3 of AZL-OLD to $($case.New[0])( of AZL-NEW)? on 2026" -Because $because
            $text | Should -Match "may still be on AZL-OLD: $([regex]::Escape($script:Disk))\. Look there once .*, and not through AZL-N3: " -Because $because
            Get-HVAcrossResults | Should -Match 'its old disk files stay on AZL-OLD: ' -Because $because
        }
    }

    # Given a role of AZL-OLD whose VM no node shows, on AZL-N3, which is down; When the step scans, moves another VM, and looks for the VM
    # of that role; Then the role is told with that server, as one whose VMs nobody could read, and not as one that is stopped; and Given that
    # server is a node of AZL-NEW by now; Then the role is named as one that hides its VM; So that the owner that a cluster names is found
    # among the nodes of that cluster; As measured by line X-9, the question of task V.7 and what is said of the role.
    It 'S-ACROSS-112: a role on the server that is down is told with that server, and is hidden once that server is another one' {
        Reset-HVTwin
        $global:HVAcross.Roles['AZL-OLD'][$script:Three] = 'APP-VM-03'
        $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        Get-HVAcrossText | Should -Match 'X-9 NOT CHECKED: the VMs of AZL-N3 of AZL-OLD are not in it \(line X-3\)'
        @($global:HVAcross.Calls)[-1] | Should -BeExactly "delete $($script:Disk)" -Because (Get-HVAcrossText)
        $scan = @{ From = @{ Name = 'AZL-OLD'; Address = 'AZL-OLD'; Nodes = @((New-HVTwinNode 'AZL-N3' 'Down'), (New-HVTwinNode 'AZL-N1')) }
            To = @{ Name = 'AZL-NEW'; Address = 'AZL-NEW'; Nodes = @(, (New-HVTwinNode 'AZL-N3')) } }
        Set-AcrossNames -Scan $scan
        $where = @{ Here = $false; Nodes = @(); Unread = @(); Planned = @(); Unasked = @(@{ Name = 'AZL-N3 of AZL-OLD'; Why = 'down' }) }
        @(Get-AcrossHeldSaid -Held @(Get-AcrossHeld -Scan $scan -Id $script:Three -Where $where)) | Should -Be @(
            "AZL-OLD has a cluster role for it ('APP-VM-03'), which is offline on AZL-N3 of AZL-OLD, and that node was not asked")
        Reset-HVTwinKnown
        $global:HVAcross.Roles['AZL-OLD'][$script:Three] = 'APP-VM-03'
        $global:HVAcross.Mark = @()
        $null = Invoke-HVAcrossRun -Answers 'y'
        Get-HVAcrossText | Should -Match 'X-9 MISSING: 1 role\(s\) of AZL-OLD hide their VM: APP-VM-03 \(Offline, on AZL-N3\)'
    }

    # Given a move of APP-VM-01 that was cut off while it was copied, and AZL-OLD lists AZL-N3 as down; When the step runs again; Then the VM
    # is not moved while nobody knows whether that server has it; and Given both clusters name one service tag for it; Then the VM is moved;
    # So that one freed server does not hold back for ever each VM whose move was cut off; As measured by the calls and the lines.
    It 'S-ACROSS-113: a VM whose move was cut off can be moved again once the server that is down is known by its tag' {
        foreach ($known in $false, $true) {
            if ($known) { Reset-HVTwinKnown } else { Reset-HVTwin }
            Set-HVAcrossCutOff -NoFiles
            $null = Invoke-HVAcrossRun -Answers '', 'y', 'y', 'y', 'y', 'y', ''
            $copies = @($global:HVAcross.Calls | Where-Object { $_ -like 'copy APP-VM-01 AZL-N1>AZL-N3*' }).Count
            $copies | Should -Be ([int]$known) -Because (Get-HVAcrossText)
            ((Get-HVAcrossText) -match 'whether it is on AZL-N3 of AZL-OLD is not known') | Should -Be (-not $known)
        }
    }
}

Describe 'Step 16: the names of the nodes of both clusters' {
    BeforeEach { Reset-HVTwin }

    # Given two clusters with a node of one name each, one of them down, or both of them up in two domains; When this step names the nodes; Then
    # no two of them have the same name: the one that is down, or else that of the cluster that the VMs leave, is named with its cluster; and
    # When their states are read again, When that node is up again in a domain of its own, When a server of a name that is known joins the other
    # cluster, and When it is the other one that goes down; Then each keeps the name that it has, the one that joined is named with its cluster,
    # each is asked under its own full name, and is there once; So that an answer of the one is never taken for an answer of the other, and what was
    # said of a node before is found under its name; As measured by the nodes.
    It 'S-ACROSS-114: no two nodes of the two clusters have one name, for the whole run' {
        $global:HVStates = @{ 'AZL-OLD' = @{ 'AZL-N1' = 'Up'; 'AZL-N3' = 'Down' }; 'AZL-NEW' = @{ 'AZL-N3' = 'Up' } }
        Mock Get-ClusterNode {
            $now = $global:HVStates[$Cluster]
            foreach ($one in @($now.Keys | Sort-Object)) { [pscustomobject]@{ Name = $one; State = $now[$one] } }
        }
        $show = { param($scan) @(@($scan.From.Nodes) + @($scan.To.Nodes) | ForEach-Object { "$($_.Name)|$($_.Fqdn)|$($_.State)|$([bool]$_.Twin)" }) }
        $old = @((New-HVTwinNode 'AZL-N1' 'Up' 'old.example'), (New-HVTwinNode 'AZL-N3' 'Down' 'old.example'))
        $scan = @{ From = @{ Name = 'AZL-OLD'; Address = 'AZL-OLD'; Nodes = $old }
            To = @{ Name = 'AZL-NEW'; Address = 'AZL-NEW'; Nodes = @(, (New-HVTwinNode 'AZL-N3')) } }
        Set-AcrossNames -Scan $scan
        $names = 'AZL-N1|azl-n1.old.example|Up|False', 'AZL-N3 of AZL-OLD|azl-n3.old.example|Down|True', 'AZL-N3|azl-n3.corp.example|Up|True'
        & $show $scan | Should -Be $names
        foreach ($again in 1, 2) { Read-AcrossStates -Scan $scan; & $show $scan | Should -Be $names -Because "$again" }
        $global:HVStates['AZL-OLD']['AZL-N3'] = 'Up'
        $global:HVStates['AZL-NEW']['AZL-N1'] = 'Up'
        foreach ($again in 1, 2) {
            Read-AcrossStates -Scan $scan
            & $show $scan | Should -Be @('AZL-N1|azl-n1.old.example|Up|True', 'AZL-N3 of AZL-OLD|azl-n3.old.example|Up|True',
                'AZL-N3|azl-n3.corp.example|Up|True', 'AZL-N1 of AZL-NEW|azl-n1.corp.example|Up|True') -Because "$again"
        }
        $global:HVStates['AZL-NEW']['AZL-N3'] = 'Down'
        Read-AcrossStates -Scan $scan
        & $show $scan | Should -Be @('AZL-N1|azl-n1.old.example|Up|True', 'AZL-N3 of AZL-OLD|azl-n3.old.example|Up|True',
            'AZL-N3|azl-n3.corp.example|Down|True', 'AZL-N1 of AZL-NEW|azl-n1.corp.example|Up|True')
        Should -Invoke Get-NodeFacts -Times 1 -Exactly -ParameterFilter { $Fqdn -eq 'azl-n3.old.example' }
        $back = @{ From = @{ Name = 'AZL-NEW'; Nodes = @(, (New-HVTwinNode 'AZL-N3')) }
            To = @{ Name = 'AZL-OLD'; Nodes = @(, (New-HVTwinNode 'AZL-N3' 'Down')) } }
        Set-AcrossNames -Scan $back
        "$($back.From.Nodes[0].Name) / $($back.To.Nodes[0].Name)" | Should -BeExactly 'AZL-N3 / AZL-N3 of AZL-OLD'
    }

    # Given a node of AZL-OLD that was proven to be a server of AZL-NEW by now; When AZL-OLD shows it as up again; Then that proof counts no
    # more: the node is read and asked like any other; So that no node of a cluster that runs is left unasked; As measured by the node.
    It 'S-ACROSS-115: the proof by the service tag ends when the old cluster shows that node as up again' {
        Reset-HVTwinKnown -New 'AZN-01'
        $scan = @{ From = Get-AcrossCluster -Name 'AZL-OLD'; To = Get-AcrossCluster -Name 'AZL-NEW' }
        Set-AcrossNow -Cluster $scan.From -Other $scan.To
        $node = @($scan.From.Nodes | Where-Object { $_.Name -eq 'AZL-N3' })[0]
        "$($node.Now)|$($node.Tag)" | Should -BeExactly 'AZN-01 of AZL-NEW|ABC1233'
        @((Find-AcrossVm -Scan $scan -Id $script:One).Unasked).Count | Should -Be 0
        $global:HVAcross.Searched | Should -Not -Contain 'AZL-N3'
        Set-HVAcrossState -Node 'AZL-N3' -State 'Up'
        $null = Find-AcrossVm -Scan $scan -Id $script:One
        "$($node.Now)|$($node.Tag)|$($node.Why)|$($node.Facts.Known)" | Should -BeExactly '|||True'
        $global:HVAcross.Searched | Should -Contain 'AZL-N3'
    }

    # Given the record of step 5, which names the node that a VM left and not its cluster, and a node of that name in both clusters; When the
    # names of the old disk files in a folder are asked for; Then what step 5 kept on that node is not counted for either; and for a node whose
    # name stands in one cluster it is, when the proof of the path names that cluster and is older than the move, and else not: the server can have had
    # that name in the other cluster, which lists it no more; So that a file on the one is not called an old file for what was kept on the
    # other; As measured by the names.
    It 'S-ACROSS-116: old files that step 5 kept on a server are not looked for on its namesake' {
        $global:HVKept = @{ id = $script:One; from = 'AZL-N3'; at = '2026-12-20 11:00 UTC+01:00'
            kept = @('C:\ClusterStorage\UserStorage_1\APP-VM-01\old.vhdx') }
        $global:HVProof = @{ cluster = 'AZL-OLD'; at = '2026-12-20 10:00 UTC+01:00' }
        Mock Read-MoveRecord { @{ Moves = @(, $global:HVKept); Proof = $global:HVProof } }
        $scan = @{ From = @{ Name = 'AZL-OLD'; Nodes = @((New-HVTwinNode 'AZL-N1'), (New-HVTwinNode 'AZL-N3' 'Down')) }
            To = @{ Name = 'AZL-NEW'; Nodes = @(, (New-HVTwinNode 'AZL-N3')) } }
        Set-AcrossNames -Scan $scan
        $ask = @{ Id = $script:One; Folder = 'C:\ClusterStorage\UserStorage_1\APP-VM-01' }
        @(Get-AcrossKeptNames -Cluster $scan.To @ask).Count | Should -Be 0
        @(Get-AcrossKeptNames -Cluster $scan.From @ask).Count | Should -Be 0
        $global:HVKept.from = 'azl-n1.corp.example'
        @(Get-AcrossKeptNames -Cluster $scan.From @ask) | Should -Be @('old.vhdx')
        @(Get-AcrossKeptNames -Cluster $scan.To @ask).Count | Should -Be 0
        $later = @{ Name = 'AZL-NEW'; Nodes = @(, (New-HVTwinNode 'AZL-N1')) }
        @(Get-AcrossKeptNames -Cluster $later @ask).Count | Should -Be 0
        $global:HVProof.cluster = 'AZL-NEW'
        @(Get-AcrossKeptNames -Cluster $later @ask) | Should -Be @('old.vhdx')
        $global:HVProof.at = '2026-12-24 10:00 UTC+01:00'
        @(Get-AcrossKeptNames -Cluster $later @ask).Count | Should -Be 0
    }

    # Given an open move from AZL-N3 of AZL-OLD to AZL-N3 of AZL-NEW, or to AZN-01 there, and a scan that cannot read the cluster named AZL-N3; When
    # the step asks whether that move is settled; Then the question names both clusters: a server of that name can be in either, and nobody
    # knows which of them did not answer; and for the name of a cluster it names that one; So that a yes is given for both; As measured by the
    # question.
    It 'S-ACROSS-117: the name of a node asks for both clusters of a move' {
        $global:HVSaid = @()
        Mock Read-YesNo { $global:HVSaid += "$Question"; $false }
        Set-HVTwinReached -On 'AZN-01'
        Confirm-AcrossLeftUnread -Name 'AZL-N3'
        @($global:HVSaid) | Should -Be @('Is it certain that APP-VM-01 does not run on AZL-OLD or AZL-NEW, and is that move settled?')
        $global:HVSaid = @()
        Set-HVTwinReached -On 'AZL-N3'
        foreach ($name in 'azl-n3.corp.example', 'AZL-OLD', 'AZL-NEW', 'AZL-N1') { Confirm-AcrossLeftUnread -Name $name }
        $global:HVSaid | Should -Be @('AZL-OLD or AZL-NEW', 'AZL-OLD', 'AZL-NEW' | ForEach-Object {
                "Is it certain that APP-VM-01 does not run on $_, and is that move settled?" })
        Get-HVAcrossText | Should -Match 'An earlier run began to move APP-VM-01 from AZL-N3 of AZL-OLD to AZL-N3 of AZL-NEW on 2026-12-20'
    }

    # Given two clusters whose nodes AZL-N3 are both up, and a VM that is to go from the one to the other; When both nodes are asked for
    # right before the move, and When its entry is written; Then each cluster is asked for AZL-N3, the name that it knows; what stands
    # against that of AZL-OLD is said of 'AZL-N3 of AZL-OLD'; and the entry holds the two names and the two clusters; So that no cluster is
    # asked for a node that it does not have, and no reason is read as one against the other server; As measured by the questions, the
    # sentences and the entry.
    It 'S-ACROSS-118: each cluster is asked for a node by the name that it gives it, and the record holds that name' {
        $scan = @{ From = @{ Name = 'AZL-OLD'; Address = 'old.example'; Nodes = @(, (New-HVTwinNode 'AZL-N3' 'Up' 'old.example')) }
            To = @{ Name = 'AZL-NEW'; Address = 'new.example'; Nodes = @(, (New-HVTwinNode 'AZL-N3')) } }
        Set-AcrossNames -Scan $scan
        $scan.Node = $scan.To.Nodes[0]
        $ctx = @{ Scan = $scan; Node = $scan.From.Nodes[0] }
        $global:HVNamed = @()
        Mock Get-ClusterNodeNow { $global:HVNamed += "$Cluster $Name"; "$Name is Paused now" }
        @(Get-AcrossEndsNow -Ctx $ctx) | Should -Be @('AZL-N3 of AZL-OLD: AZL-N3 is Paused now', 'AZL-N3 is Paused now')
        $global:HVNamed | Should -Be @('old.example AZL-N3', 'new.example AZL-N3')
        $plan = @{ FromLabel = $ctx.Node.Name; ToLabel = $scan.Node.Name; Folder = 'C:\new'
            Row = @{ id = $script:One; name = 'APP-VM-01'; path = 'C:\old'; files = @() } }
        $entry = Add-AcrossEntry -Scan $scan -Plan $plan -Group $null -State 'Running'
        "$($entry.fromNode) of $($entry.fromCluster) > $($entry.toNode) of $($entry.toCluster)" | Should -BeExactly 'AZL-N3 of AZL-OLD > AZL-N3 of AZL-NEW'
        "$(@(Get-HVAcrossRecord)[0].fromNode)" | Should -BeExactly 'AZL-N3'
        $turned = @{ From = @{ Name = 'AZL-OLD'; Nodes = @(, (New-HVTwinNode 'AZL-N3')) }
            To = @{ Name = 'AZL-NEW'; Nodes = @(, (New-HVTwinNode 'AZL-N3' 'Down')) } }
        Set-AcrossNames -Scan $turned
        $plan.Row.id = $script:Three
        $plan.FromLabel = $turned.From.Nodes[0].Name
        $plan.ToLabel = $turned.To.Nodes[0].Name
        "$($plan.FromLabel) > $($plan.ToLabel)" | Should -BeExactly 'AZL-N3 > AZL-N3 of AZL-NEW'
        $entry = Add-AcrossEntry -Scan $turned -Plan $plan -Group $null -State 'Running'
        "$($entry.fromNode) > $($entry.toNode)" | Should -BeExactly 'AZL-N3 > AZL-N3'
    }
}
