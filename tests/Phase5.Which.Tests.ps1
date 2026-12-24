# Step 5 (Move VMs), which cluster a run is for: beside the cluster of the settings, which is the old one, a new cluster can be noted by
# step 15 or by the catch-up (S-WHICH-1 to 5). In these tests the cluster that answers is AZL-OLD of the stand-in world; it plays the new
# one or the one of the settings. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # The parameters of chapter 2 as step 15 or the catch-up leaves them: the cluster that is noted as formed.
    function script:Set-FormedNote {
        param([string]$Cluster, [string]$Computer = "$env:COMPUTERNAME")
        $file = [ordered]@{ _note = 'a test'; _computer = $Computer; formed = [ordered]@{ cluster = $Cluster; at = '2026-12-23 10:00 UTC' } }
        [System.IO.File]::WriteAllText((Get-OutputPath -Name 'HyperV-Node.newcluster.json'), (ConvertTo-Json -InputObject $file -Depth 4))
    }
    # The settings with a cluster that a person typed at step 2; with -Fixed it stands on the command line.
    function script:New-WhichCfg {
        param([string]$Set, [switch]$Fixed)
        $cfg = New-HVP5Cfg -Extra @{ ClusterName = $Set }
        if (-not $Fixed) { $cfg | Add-Member -NotePropertyName FromSaved -NotePropertyValue @('ClusterName') -Force }
        return $cfg
    }
    # The question alone, as the gates of step 5 ask it: the cluster of the run after it, or the exit code when nothing was chosen.
    function script:Get-Which {
        param([string]$Set, [string[]]$Answers = @(), [switch]$Fixed)
        foreach ($list in $global:HVAnswers, $global:HVLines, $global:HVConsole, $global:HVPrompts) { $list.Clear() }
        Set-HVAnswers $Answers
        $run = @{ Cfg = (New-WhichCfg -Set $Set -Fixed:$Fixed) }
        $stop = Select-MoveCluster -Run $run
        if ($null -ne $stop) { return $stop }
        return "$($run.Cfg.ClusterName)"
    }
    function script:Get-WhichAsked { return (@($global:HVConsole) -join "`n") -match 'Which cluster do the VMs move to or from\?' }
}
AfterAll { Restore-HVEnvironment }

Describe 'The cluster that a run of step 5 is for' {
    BeforeEach { Initialize-HVP5 }

    # Given a new cluster that is noted as formed, and another one in the settings, or none; When step 5 starts; Then it asks which of the
    # two is meant, with no answer proposed; the new one counts for this run alone, and the settings keep theirs; an answer that is none
    # ends the step with nothing done; So that no VM goes to the wrong cluster; As measured by the cluster that is asked, the settings
    # and the code.
    It 'S-WHICH-1: with a new cluster noted beside the one of the settings, step 5 asks which one is meant' {
        Set-FormedNote -Cluster 'AZL-OLD'
        $cfg = New-WhichCfg -Set 'AZL-FIRST'
        Set-HVAnswers @('1', '4')
        Get-HVExit (Invoke-PhaseMove -Cfg $cfg) | Should -Be 2
        Get-WhichAsked | Should -BeTrue
        (Get-HVLineMatch '^INFO This run works with AZL-OLD\. The settings stay as they are\.$').Count | Should -Be 1
        $text = $global:HVConsole -join "`n"
        $text | Should -Match '1\) AZL-OLD, the new cluster\n'
        $text | Should -Match '2\) AZL-FIRST, the cluster of the settings\n'
        Should -Invoke Find-Cluster -ParameterFilter { $Name -eq 'AZL-OLD' }
        Should -Invoke Find-Cluster -Times 0 -Exactly -ParameterFilter { $Name -eq 'AZL-FIRST' }
        $cfg.ClusterName | Should -Be 'AZL-FIRST'
        Get-Which -Set 'AZL-FIRST' -Answers '1' | Should -Be 'AZL-OLD'
        Get-Which -Set 'AZL-FIRST' -Answers '2' | Should -Be 'AZL-FIRST'
        Get-Which -Set 'AZL-FIRST' -Answers '', '', '' | Should -Be 2
        @($global:HVPrompts).Count | Should -Be 3
        @($global:HVPrompts | Where-Object { $_ -match '\[' }) | Should -BeNullOrEmpty -Because 'Enter takes neither'
        Get-Which -Set '' -Answers '2' | Should -Be ''
        ($global:HVConsole -join "`n") | Should -Match '2\) another cluster: its name is asked'
    }

    # Given no parameters of chapter 2, a file without the note, one of another server, and one that names the cluster of the settings;
    # When step 5 starts; Then it asks nothing new; So that a site with one cluster sees the step as it was; As measured by the page.
    It 'S-WHICH-2: without a new cluster beside the one of the settings, step 5 asks nothing new' {
        $path = Get-OutputPath -Name 'HyperV-Node.newcluster.json'
        $cases = @({ }, { [System.IO.File]::WriteAllText($path, '{ "_computer": "HV-NODE-01", "cluster": { "name": "AZL-NEW" } }') },
            { Set-FormedNote -Cluster 'AZL-REAL' -Computer 'HV-NODE-09' }, { Set-FormedNote -Cluster 'AZL-OLD' })
        foreach ($case in $cases) {
            $null = & $case
            Get-Which -Set 'AZL-OLD.corp.example' | Should -Be 'AZL-OLD.corp.example'
            Get-WhichAsked | Should -BeFalse
            @($global:HVLines).Count | Should -Be 0
        }
    }

    # Given a new cluster beside the one of the settings; When the name comes from the command line or a settings file, or nobody can
    # answer; Then the step works with that name, asks nothing, and says how the new cluster is chosen; So that a run without a person
    # does what it did before; As measured by the cluster that is asked and the line.
    It 'S-WHICH-3: a name from the command line, or a session that cannot ask, takes the settings as they are' {
        Set-FormedNote -Cluster 'AZL-REAL'
        $line = '^INFO This run works with AZL-OLD\. For the new cluster: \.\\Setup-HyperVNode\.ps1 -ClusterName AZL-REAL$'
        Get-Which -Set 'AZL-OLD' -Fixed | Should -Be 'AZL-OLD'
        Get-WhichAsked | Should -BeFalse
        (Get-HVLineMatch $line).Count | Should -Be 1
        Set-HVCanAsk $false
        Get-Which -Set 'AZL-OLD' | Should -Be 'AZL-OLD'
        Get-WhichAsked | Should -BeFalse
        (Get-HVLineMatch $line).Count | Should -Be 1
        Get-Which -Set '' | Should -Be ''
        @($global:HVPrompts).Count + @($global:HVLines).Count | Should -Be 0
    }

    # Given a move to a server of another cluster that was cut off, whose VM is on no server that this run asks, and a VM that came from
    # that cluster; When step 5 runs with this cluster; Then the open move is named with its server and with what to do, also when that
    # server is in no cluster any more, its entry stays open, and the VM's old role gives its name and its priority but no preferred
    # servers that this cluster does not have; So that a VM on the other cluster is never called lost; As measured by the line, the
    # record and the role.
    It 'S-WHICH-4: an open move with another cluster is named and stays open, and foreign preferred owners are left out' {
        $web = [pscustomobject]@{ VMName = 'APP-FAR01'; Name = 'APP-FAR01'; VMId = [guid]'99999999-9999-4999-8999-999999999999'; State = 'Running' }
        $db = Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n2' -Name 'APP-DB02'
        $role = New-HVMoveGroupEntry -Name 'APP-DB02' -Priority 3000 -Preferred 'HCI-01', 'HCI-02' -AntiAffinity 'web'
        $moves = @((New-HVMoveEntry -Vm $web -Way 'to the cluster' -Result 'moving' -From 'HV-NODE-01' -To 'HCI-01.corp.example'),
            (New-HVMoveEntry -Vm $db -Way 'to this server' -From 'HCI-01' -To 'HV-NODE-01' -Group $role))
        $null = Set-HVMoveProof -Care 'proven' -Moves $moves
        $before = [System.IO.File]::ReadAllText((Get-HVMoveRecordPath))
        $null = Invoke-HVP5 -Answers @('4')
        $said = (@($global:HVLines) -join ' ') -replace '\s+', ' '
        $said | Should -Match ('WARN APP-FAR01 was found neither here nor on a usable node; not asked: HCI-01 \(no node of AZL-OLD\)\. Its move of ' +
            '2026-12-08 10:30 was with HCI-01: choose step 5 again and take the cluster of HCI-01\. If it is in no cluster any more, find APP-FAR01; ' +
            'when it is on a node of AZL-OLD, choose step 5 again\.')
        [System.IO.File]::ReadAllText((Get-HVMoveRecordPath)) | Should -BeExactly $before
        $run = @{ Record = (Read-MoveRecord); Link = @{ Nodes = @(@{ Name = 'AZL-N1' }, @{ Name = 'AZL-N2' }) }; Nodes = @(); Cluster = 'AZL-OLD' }
        $here = Get-MoveOriginRole -Run $run -Id "$($db.VMId)"
        "$($here.name) $($here.priority) $(@($here.preferred).Count) $($here.antiAffinity -join ',')" | Should -Be 'APP-DB02 3000 0 web'
    }

    # Given an open move to a server that is no node of this cluster any more (it was taken out, or it has another name now), and its VM on a
    # node of this cluster with its role; When step 5 runs; Then the VM is judged by where it is, and its entry is settled; So that no VM is
    # blocked by a server that is gone; As measured by the line and the record.
    It 'S-WHICH-5: a VM on a node of this cluster is judged by where it is, also when the server of its open move is gone' {
        $web = Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1' -Name 'APP-WEB01'
        $null = Set-HVMoveProof -Care 'proven' -Moves @(New-HVMoveEntry -Vm $web -Way 'to the cluster' -Result 'moving' -From 'HV-NODE-01' -To 'HCI-01')
        $null = Invoke-HVP5 -Answers @('4')
        ((@($global:HVLines) -join ' ') -replace '\s+', ' ') | Should -Match "INFO APP-WEB01 is on AZL-N1 under the cluster's care\."
        @((Read-MoveRecord).Moves)[0].result | Should -Be 'role made'
    }
}
