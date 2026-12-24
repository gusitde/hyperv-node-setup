# Step 16 of chapter 2 for real, part 17 (S-ACROSS-85, -89, -91, -92, -96, -97): a VM may be on a computer that nobody asked, from the
# fifth review of 23 December 2026. A node went down in the middle of a move, and the entry of that move was closed on a guess: the
# next run registered the VM on a third node. The stand-ins: Helpers/Extra.Across.ps1 and Extra.AcrossCut.ps1. Fictional names
# only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Folder = 'C:\ClusterStorage\UserStorage_1\APP-VM-01'
    # AZL-NEW has two nodes and two volumes: whoever moves the VM once more can take another node and another folder.
    function script:Reset-Across {
        Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks
        $global:HVAcross.Clusters['AZL-NEW'] = New-HVAcrossCluster -Name 'AZL-NEW' -Nodes 'AZN-01', 'AZN-02'
        $global:HVAcross.Volumes += @{ Name = 'Cluster Virtual Disk (UserStorage_2)'; Disk = 'UserStorage_2'; Path = 'C:\ClusterStorage\UserStorage_2'
            State = 'Online'; FreeGB = 500; SizeGB = 1000; Infra = $false }
    }
    # The next copy fails: Hyper-V on AZN-01 has taken the import (or not: -NotYet), and then this node goes down, or is paused, and is silent.
    function script:Set-AcrossGone {
        param([string]$Node, [string]$State = 'Down', [switch]$NotYet)
        $global:HVAcross.Gone = @{ Node = $Node; State = $State; NotYet = [bool]$NotYet }
        Mock Invoke-MoveCopySteps {
            $gone = $global:HVAcross.Gone
            if (-not $gone) { return (Invoke-HVAcrossCopy -Plan $Plan -Cfg $Cfg) }
            $global:HVAcross.Gone = $null
            $twin = New-HVAcrossRow -Name 'APP-VM-01' -Id '11111111-1111-4111-8111-111111111111' -On 'AZN-01' -State 'Off' -Clustered $false
            if (-not $gone.NotYet) { $global:HVAcross.Rows += $twin }
            foreach ($node in 'AZN-01', 'AZN-02') { $global:HVAcross.Folders["$node C:\ClusterStorage\UserStorage_1\APP-VM-01"] = @('APP-VM-01.vhdx') }
            Set-HVAcrossState -Node $gone.Node -State $gone.State
            $global:HVAcross.Mute = @($gone.Node)
            throw 'The RPC server is unavailable.'
        }
    }
    # The computers that have a VM of the id of APP-VM-01 now.
    function script:Get-AcrossPlaces { return (@($global:HVAcross.Rows | Where-Object { $_.id -eq $script:One } | ForEach-Object { $_.computer }) -join ' ') }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: a node goes down in the middle of a move' {
    BeforeEach { Reset-Across }

    # Given Hyper-V on AZN-01 has taken the copy of APP-VM-01 when AZN-01 goes down, is paused, or is silent, or AZL-N1 goes down;
    # When the run ends; Then its line says that its entry stays open and names the node that was not asked, and the entry still
    # says that the move began; and When the step runs again with that node as it is; Then the VM is not offered, nothing is
    # changed for it, and nobody is asked whether that move is settled; So that the VM is not registered on a third computer; As
    # measured by the lines, the record, the changes and the computers that have the VM.
    It 'S-ACROSS-85: the entry of a move whose end is not known stays open, and the next run does not move that VM' {
        $asks = { param($node) "; its entry in the record stays open: the next scan of this step asks $node whether it is there too" }
        $cases = @(@{ Node = 'AZN-01'; State = 'Down' }, @{ Node = 'AZN-01'; State = 'Paused' }, @{ Node = 'AZN-01'; State = 'Up' },
            @{ Node = 'AZL-N1'; State = 'Down' })
        foreach ($case in $cases) {
            Reset-Across
            Set-AcrossGone @case
            $because = "$($case.Node) $($case.State)"
            $null = Invoke-HVAcrossRun -Answers '1', '1', 'y', 'y', 'y', 'y', 'y', 'y'
            $open = & $asks $case.Node
            if ($case.State -eq 'Up') { $open = 'WARN APP-VM-01 is .*AZN-01.*; its entry in the record stays open\. Look for it before anything else ' }
            Get-HVAcrossText | Should -Match $open -Because $because
            Get-HVAcrossResults | Should -BeExactly 'started' -Because $because
            $global:HVAcross.Calls.Clear()
            $null = Invoke-HVAcrossRun -Answers '2', 'y', 'y', 'y', 'y', 'y', 'y', ''
            Get-HVAcrossText | Should -Match "did not end\. It is on (AZL-N1|AZN-01) now: .*$($case.Node)" -Because $because
            Get-HVAcrossText | Should -Not -Match 'Start-VM|To move it now' -Because $because
            Get-HVAcrossAsked | Should -Not -Match 'Is the move of APP-VM-01' -Because $because
            @($global:HVAcross.Calls).Count | Should -Be 0 -Because $because
            Get-AcrossPlaces | Should -BeExactly 'AZL-N1 AZN-01' -Because $because
            Get-HVAcrossResults | Should -BeExactly 'started' -Because $because
        }
    }

    # Given AZN-01 went down while the files were copied, before Hyper-V had taken the copy, and it is up again; When the step
    # runs; Then the VM is said to be on AZL-N1, off and without its role, with the part of its copy that is to be deleted first,
    # and it is offered; So that a node that is back ends the doubt by itself; As measured by the lines.
    It 'S-ACROSS-96: once the node is back, the scan says what is left of that move' {
        Set-AcrossGone -Node 'AZN-01' -NotYet
        $null = Invoke-HVAcrossRun -Answers '1', '1', 'y', 'y', 'y', 'y', 'y', 'y'
        Get-HVAcrossResults | Should -BeExactly 'started'
        Set-HVAcrossState -Node 'AZN-01' -State 'Up'
        $global:HVAcross.Mute = @(); $global:HVAcross.Mark = @()
        $null = Invoke-HVAcrossRun -Answers '', '1', '1', 'y'
        Get-HVAcrossText | Should -Match "It is on AZL-N1 now: .*a part of its copy lies in $([regex]::Escape($script:Folder)) on AZN-01"
        Get-HVAcrossText | Should -Match 'INFO To move it now: delete the part of its copy in '
    }
}

Describe 'Step 16: a role that no node shows, and a node that joined' {
    BeforeEach { Reset-Across; Set-HVAcrossCutOff; $global:HVAcross.Mark = @() }

    # Given APP-VM-01 of a move that was cut off is on no node that answered, and AZL-NEW has a role for it: online on AZN-02, which
    # is silent; online on AZN-02, which answers and does not show it; or stopped; When the step scans; Then the line says which of
    # the three it is, and only a stopped role is called stopped; and what is to be done first fits it; So that nobody starts the
    # VM elsewhere while it runs on a silent node; As measured by the lines.
    It 'S-ACROSS-89: a role on a node that was not asked is not called stopped' {
        $global:HVAcross.Rows = @($global:HVAcross.Rows | Where-Object { $_.id -ne $script:One })
        $global:HVAcross.Folders.Clear()
        $role = "AZL-NEW has a cluster role for it \('APP-VM-01'\)"
        $cases = @(@{ State = 'Online'; Mute = $true; Said = "$role, which is online on AZN-02, and that node was not asked"; Then = 'it may run there' },
            @{ State = 'Online'; Mute = $false; Said = "$role, which is online on AZN-02, and that node does not show it"; Then = 'it may run there' },
            @{ State = 'Offline'; Mute = $false; Said = "$role and shows it on no node: that role is stopped"
                Then = 'it is there again once that role is started' })
        foreach ($case in $cases) {
            $global:HVAcross.Role = @{ State = 'role'; Why = ''; Group = @{ Name = 'APP-VM-01'; State = $case.State; Owner = 'AZN-02' } }
            Mock Get-MoveRoleState -ParameterFilter { $Cluster -eq 'AZL-NEW' } { $global:HVAcross.Role }
            Set-HVAcrossState -Node 'AZN-02' -State @('Up', 'Paused')[[int]$case.Mute]
            $global:HVAcross.Mute = @(@(), @('AZN-02'))[[int]$case.Mute]
            $null = Invoke-HVAcrossRun -Answers '', '', '', 'y'
            Get-HVAcrossText | Should -Match $case.Said
            Get-HVAcrossText | Should -Match ("INFO Look at its role 'APP-VM-01' in AZL-NEW first, and do not start APP-VM-01 anywhere else: " +
                "$($case.Then)\.")
            ((Get-HVAcrossText) -match 'that role is stopped') | Should -Be ($case.State -eq 'Offline')
        }
    }

    # Given AZN-03 joins AZL-NEW after the scan, and has a VM of the id of APP-VM-01; When APP-VM-01 is checked for its move; Then
    # AZN-03 is asked, and the check stops the move and names it; So that a cluster that grows while the step runs hides no VM; As
    # measured by the reason, the computers that were asked, and the changes.
    It 'S-ACROSS-91: a node that joined a cluster after the scan is asked for the VM' {
        Reset-Across
        Mock Get-ClusterNodeNow {
            $new = $global:HVAcross.Clusters['AZL-NEW']
            if (@($new.Nodes).Count -eq 2) {
                $new.Nodes = @($new.Nodes) + @([pscustomobject]@{ Name = 'AZN-03'; Fqdn = 'azn-03.corp.example'; State = 'Up' })
                $global:HVAcross.Rows += (New-HVAcrossRow -Name 'APP-VM-01' -Id '11111111-1111-4111-8111-111111111111' -On 'AZN-03' -State 'Off')
            }
            ''
        }
        $null = Invoke-HVAcrossRun -Answers '1', '1', 'y', 'y', 'y', 'y', 'y'
        Get-HVAcrossText | Should -Match 'WARN Stops the move: its id is found on AZL-N1 and AZN-03'
        $global:HVAcross.Searched | Should -Contain 'AZN-03'
        @($global:HVAcross.Calls | Where-Object { $_ -like 'copy *' }).Count | Should -Be 0
    }

    # Given a cluster whose nodes were read as AZN-01 and AZN-02 of corp.example, and that names AZN-03 now; When the states of its
    # nodes are read again; Then AZN-03 is one of its nodes, with its full name in that domain, its state, and the reads of a node;
    # and it is added once; So that it is asked like the others from then on; As measured by the nodes.
    It 'S-ACROSS-97: a node that joined is read like the others, with its full name, and once' {
        $node = { param($name) @{ Name = $name; Fqdn = "$($name.ToLowerInvariant()).corp.example"; State = 'Up'; Why = '' } }
        $scan = @{ From = $null; To = @{ Address = 'AZL-NEW'; Nodes = @((& $node 'AZN-01'), (& $node 'AZN-02')) } }
        Mock Get-ClusterNode {
            if ($Cluster -ne 'AZL-NEW') { throw 'The cluster does not answer.' }
            foreach ($name in 'AZN-01', 'AZN-02', 'AZN-03') { [pscustomobject]@{ Name = $name; State = 'Up' } }
        }
        $scan.From = @{ Address = 'AZL-OLD'; Nodes = @(, (& $node 'AZL-N1')) }
        Read-AcrossStates -Scan $scan
        Read-AcrossStates -Scan $scan
        @($scan.To.Nodes | ForEach-Object { "$($_.Name) $($_.Fqdn) $($_.State) '$($_.Why)'" }) | Should -Be @("AZN-01 azn-01.corp.example Up ''",
            "AZN-02 azn-02.corp.example Up ''", "AZN-03 azn-03.corp.example Up ''")
        $scan.To.Nodes[2].Facts.Known | Should -BeTrue
        @($scan.From.Nodes).Count | Should -Be 1
    }
}

Describe 'Step 16: a planned VM on the node that takes it' {
    BeforeEach { Reset-Across }

    # Given a move whose task V.3 had begun and that no read showed as ended; When the node that was not asked for the VM is a third one, or one
    # of the two nodes of that move; Then only those two keep its entry open, each by its name, and a move that is read as ended keeps
    # none open; So that one node that is down does not hold back a VM that never went there; As measured by the end of the line.
    It 'S-ACROSS-100: a third node that is silent does not keep the entry of a move open' {
        $ctx = @{ Started = $true; Moved = $false; Node = @{ Name = 'AZL-N1' }; Scan = @{ Node = @{ Name = 'AZN-01' } } }
        $end = { param($names) Get-AcrossOpenEnd -Ctx $ctx -Where @{ Unasked = @($names | ForEach-Object { @{ Name = $_; Why = 'it is down' } }) } }
        & $end 'AZN-03' | Should -Be ''
        & $end 'AZN-03', 'AZL-N1' | Should -Match 'stays open: the next scan of this step asks AZL-N1 whether it is there too'
        & $end 'AZN-01', 'AZL-N1' | Should -Match 'asks AZN-01 and AZL-N1 whether'
        $ctx.Moved = $true
        & $end 'AZL-N1' | Should -Be ''
    }

    # Given Hyper-V on AZN-01 holds a planned VM of the id of APP-VM-01 when its check runs; When task V.1 has read it; Then a WARN
    # line says so, that task V.3 asks whether it is discarded, before the VM is touched, and that the VM is not moved after a no;
    # and Given none; Then nothing is said of it; So that the question of task V.3 does not come as a surprise once the VM has left
    # the care of its cluster; As measured by the line.
    It 'S-ACROSS-92: a planned VM on that node is said by the check, before the first change' {
        foreach ($there in $true, $false) {
            Reset-Across
            $global:HVAcross.PlannedOn = @(@(), @('AZN-01'))[[int]$there]
            Mock Find-MoveVM { $where = Find-HVAcrossVm -Id $Id -Nodes $Nodes; $where.Planned = @($global:HVAcross.PlannedOn); $where }
            $null = Invoke-HVAcrossRun -Answers '1', '1', 'y', 'y', 'n'
            $said = 'WARN A planned VM of its id is on AZN-01 \(a copy that Hyper-V read and never imported\): task V\.3 asks whether it is discarded, ' +
                'before the VM is touched\. After a no the VM is not moved\.'
            ((Get-HVAcrossText) -match $said) | Should -Be $there
        }
    }
}
