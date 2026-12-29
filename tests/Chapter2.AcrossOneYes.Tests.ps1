# Step 16 of chapter 2, one typed yes for all marked VMs (S-ONEYES-1 to -7; Across/OneYes.ps1), and the step on a server that is no Hyper-V host
# (S-ACROSS-142, -143). The stand-ins: Helpers/Extra.Across.ps1, Extra.AcrossCut.ps1 and Extra.AcrossYes.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Ask = 'Move these 3 VM\(s\) to AZN-01 of AZL-NEW one after the other, with no further question\?'
}
AfterAll {
    Remove-Variable -Name 'HVAcross' -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: one yes for all marked VMs' {
    # Given three marked VMs, two that run and one that is off, and an earlier move on the same way; When the typed yes is given once; Then a table
    # names each VM with its size, from when and for how long it is off, all three move one after the other without a further question, those that
    # ran run again, the one that was off stays off, each has a cluster role in AZL-NEW, and no old disk file is deleted; So that nobody has to
    # sit at the window for days; As measured by the questions, the places, the roles, the deletes and the exit code.
    It 'S-ONEYES-1: one typed yes moves all marked VMs, with no question between them, and deletes and starts nothing that was not asked' {
        Reset-HVYesWorld
        $run = Invoke-HVAcrossRun -Answers 'y', 'yes'
        $text = Get-HVAcrossText
        @($global:HVPrompts).Count | Should -Be 2 -Because ($global:HVPrompts -join ' / ')
        Get-HVAcrossAsked | Should -Match $script:Ask
        Get-HVYesPlaces | Should -Be 'APP-VM-01 AZN-01 Running, APP-VM-02 AZN-01 Off, APP-VM-03 AZN-01 Running' -Because $text
        @($global:HVAcross.Roles['AZL-NEW'].Values | Sort-Object) | Should -Be @('APP-VM-01', 'APP-VM-02', 'APP-VM-03')
        Get-HVYesDeletes | Should -Be 0
        $run.Exit | Should -Be 0 -Because $text
        $rows = @(($global:HVConsole -join "`n") -split "`r?`n" | Where-Object { $_ -match '^\s*APP-VM-0\d\s.*\d{4}-\d\d-\d\d \d\d:\d\d' })
        $rows.Count | Should -Be 3
        $rows[2] | Should -Match 'APP-VM-03\s+AZL-N2\s+Running\s+40 GB\s+\d{4}-\d\d-\d\d \d\d:\d\d\s+about 14 min'
        $text | Should -Match 'APP-VM-01 \(now on AZN-01\): moved by copy .*its old disk files stay on AZL-N1: '
        $text | Should -Match 'Take APP-VM-01 out of the care of AZL-OLD\? Covered by your yes for this run\.'
    }

    # Given such a run with a VM that takes no shut-down from outside and with a domain controller; When the typed yes is given; Then both are left
    # where they are with the reason, nothing is changed for them, and the VM after them moves; So that the one yes covers nothing that cannot be
    # taken back; As measured by the places, the reasons and the calls.
    It 'S-ONEYES-2: a VM that could only be turned off, and a domain controller, are left out with the reason, and the next one moves' {
        Reset-HVYesWorld
        $global:HVAcross.Controllers = @('app-vm-02.corp.example')
        Mock Test-MoveCopyHard { "$($Plan.Vm.Name)" -eq 'APP-VM-01' }
        $run = Invoke-HVAcrossRun -Answers 'y', 'yes'
        $text = Get-HVAcrossText
        Get-HVYesPlaces | Should -Be 'APP-VM-01 AZL-N1 Running, APP-VM-02 AZL-N2 Off, APP-VM-03 AZN-01 Running' -Because $text
        $text | Should -Match 'APP-VM-01 \(now on AZL-N1\): not moved: its check found what stops the move .*it could only be turned off'
        $text | Should -Match 'APP-VM-02 \(now on AZL-N2\): not moved: its check found what stops the move .*names it a domain controller: the one yes'
        @(@($global:HVAcross.Calls) -match 'APP-VM-0[12]').Count | Should -Be 0 -Because (@($global:HVAcross.Calls) -join ' | ')
        @($global:HVPrompts).Count | Should -Be 2
        $run.Exit | Should -Be 1
    }

    # Given such a run; When the copy of its first VM fails; Then that VM runs where it was and has its cluster role again, without a question, and no
    # further VM is started; When instead the first VM comes back without its network; Then no further VM is started either; So that one cause does
    # not take down every VM of the list while nobody is there; As measured by the places, the roles, the lines and the exit codes.
    It 'S-ONEYES-3: the run stops at the first VM that fails or comes back without its network, and puts a role back by itself' {
        Reset-HVYesWorld
        $global:HVAcross.CopyFails = 'the network path was lost'
        $run = Invoke-HVAcrossRun -Answers 'y', 'yes'
        $text = Get-HVAcrossText
        Get-HVYesPlaces | Should -Be 'APP-VM-01 AZL-N1 Running, APP-VM-02 AZL-N2 Off, APP-VM-03 AZL-N2 Running' -Because $text
        @($global:HVAcross.Roles['AZL-OLD'].Values | Sort-Object) | Should -Be @('APP-VM-01', 'APP-VM-03')
        foreach ($name in 'APP-VM-02', 'APP-VM-03') { $text | Should -Match "$name \(now on AZL-N2\): not started: a VM before it in this run failed" }
        @($global:HVPrompts).Count | Should -Be 2 -Because ($global:HVPrompts -join ' / ')
        $run.Exit | Should -Be 3
        Reset-HVYesWorld
        Mock Wait-ForValue { @(& $Read) }
        @($global:HVAcross.Rows)[0].cards[0].Ips = @('10.10.50.21')
        $global:HVAcross.NewIps = @('169.254.7.9')
        $run = Invoke-HVAcrossRun -Answers 'y', 'yes'
        $text = Get-HVAcrossText
        Get-HVYesPlaces | Should -Be 'APP-VM-01 AZN-01 Running, APP-VM-02 AZL-N2 Off, APP-VM-03 AZL-N2 Running' -Because $text
        foreach ($name in 'APP-VM-02', 'APP-VM-03') {
            $text | Should -Match "$name \(now on AZL-N2\): not started: APP-VM-01 before it came back without its network" -Because $text
        }
        $run.Exit | Should -Be 1
    }

    # Given no move on this way yet; When VMs are marked; Then the one yes is not offered, a line says when it is, and every question comes for each VM;
    # and Given an earlier move, When Enter is the answer, or the word is not the whole yes; Then the questions come as before; So that the first VM
    # always moves with a person at the window, and nobody gives the one yes by a slip; As measured by the questions and the places.
    It 'S-ONEYES-4: it is offered only after a first move on the same way, and only the whole word gives it' {
        Reset-HVYesWorld -First
        $null = Invoke-HVAcrossRun -Answers 'y'
        $text = Get-HVAcrossText
        $text | Should -Match 'One yes for all marked VMs is offered once this step has moved a VM of 1 GB or more from AZL-OLD to AZL-NEW, and that VM'
        Get-HVAcrossAsked | Should -Not -Match $script:Ask
        Get-HVAcrossAsked | Should -Match 'Shut running VMs down for their move\?'
        foreach ($word in '', 'y') {
            Reset-HVYesWorld
            $null = Invoke-HVAcrossRun -Answers 'y', $word, 'n'
            Get-HVAcrossAsked | Should -Match "$($script:Ask).*Shut running VMs down for their move\?"
            Get-HVYesPlaces | Should -Be 'APP-VM-01 AZL-N1 Running, APP-VM-02 AZL-N2 Off, APP-VM-03 AZL-N2 Running' -Because "the answer was '$word'"
        }
    }

    # Given a run that one yes covers; When a VM that was off in the list runs by the time that its turn comes, and when a planned VM of an earlier try
    # is left for another one; Then both stay where they are, with the reason, and no question comes for them; and Given the domain controllers could
    # not be read; Then the one yes is not offered at all; So that the yes counts for what the person saw, and no question waits in the middle of the
    # night; As measured by the places, the reasons and the questions.
    It 'S-ONEYES-7: a VM that is another one than in the list is left out, no question waits, and unknown domain controllers end the offer' {
        Reset-HVYesWorld
        # the list keeps the row that it read; the world has a changed copy of it from the first copy on
        Mock Set-AcrossRunStop {
            $new = @($global:HVAcross.Rows)[1].PSObject.Copy()
            $new.state = 'Running'; $new.running = $true
            $global:HVAcross.Rows = @(@($global:HVAcross.Rows)[0], $new, @($global:HVAcross.Rows)[2])
        }
        Mock Find-AcrossVm {
            $where = @{ Here = $false; Nodes = @(@($global:HVAcross.Rows | Where-Object { "$($_.id)" -eq "$Id" })[0].computer); Unread = @(); Unasked = @()
                Planned = @(); Held = @() }
            if ("$Id" -like '3333*' -and $where.Nodes[0] -ne 'AZN-01') { $where.Planned = @('AZN-01') }
            $where
        }
        $null = Invoke-HVAcrossRun -Answers 'y', 'yes'
        $text = Get-HVAcrossText
        Get-HVYesPlaces | Should -Be 'APP-VM-01 AZN-01 Running, APP-VM-02 AZL-N2 Running, APP-VM-03 AZL-N2 Running' -Because $text
        $text | Should -Match 'it was Off in the list that the one yes was given for, and is Running now: somebody works with it'
        $text | Should -Match 'a planned VM of its id is left on AZN-01 from an earlier try, and its end is asked for: move it in a run of its own'
        @($global:HVPrompts).Count | Should -Be 2 -Because ($global:HVPrompts -join ' / ')
        Reset-HVYesWorld
        $global:HVAcross.Controllers = @()
        $null = Invoke-HVAcrossRun -Answers 'y', 'n'
        Get-HVAcrossAsked | Should -Not -Match $script:Ask
        Get-HVAcrossText | Should -Match 'One yes for all marked VMs is not offered in this run: the domain controllers of the domain could not be read'
    }

    # Given Azure Local's cloud layer runs on AZL-OLD; When the one yes is asked; Then the risk of a VM that was made in Azure stands under it in
    # Microsoft's words, once, and no VM is asked for that again; So that the yes is given with that risk in view; As measured by the questions.
    It 'S-ONEYES-5: the risk of a VM that was made in Azure stands under the one question' {
        Reset-HVYesWorld
        $global:HVAcross.Cloud = 'yes'
        $run = Invoke-HVAcrossRun -Answers 'y', 'yes'
        $asked = Get-HVAcrossAsked
        [regex]::Matches($asked, 'Live migrate a VM from one cluster to another').Count | Should -Be 1
        $asked | Should -Match 'Type yes only when you know that none of these VMs was made in Azure\.'
        $asked | Should -Not -Match 'was NOT made in Azure: move it\?'
        $run.Exit | Should -Be 0
    }

    # Given a run that one yes covers, and one with every question; When a VM is copied; Then the first tells the move that nobody is there: a VM may take
    # six hours to shut down, one that ran is ordered to start for three days, once a minute, and a server that is silent at the end of a copy is asked
    # for twelve hours; and in the second it has an hour, and a person takes over after some minutes; So that a VM is not left off for a night because
    # of its updates or because the network was gone for a moment; As measured by the settings of the move.
    It 'S-ONEYES-6: a run without a person gives a VM hours to shut down, and tries for days to start one that ran' {
        $all = 'this server, AZL-N1, AZL-N2, AZN-01'
        foreach ($case in @{ Answers = @('y', 'yes'); Want = "4320 360 True 2880 $all" },
            @{ Answers = @('y', '', 'y', 'y', 'y'); Want = "0 60 False 20 $all" }) {
            Reset-HVYesWorld
            $global:HVYesTries = ''
            Mock Invoke-MoveCopySteps {
                $ways = "$([bool]$Cfg.NoQuestion) $($script:MoveSourceAsk.Tries) $(@($Cfg.Places.Name) -join ', ')"
                $global:HVYesTries = "$([int]$Cfg.StartTries) $([int]$Cfg.StopMinutes) $ways"
                throw 'the network path was lost'
            }
            $null = Invoke-HVAcrossRun -Answers $case.Answers
            $global:HVYesTries | Should -Be $case.Want -Because (Get-HVAcrossText)
        }
        Remove-Variable -Name 'HVYesTries' -Scope Global -ErrorAction SilentlyContinue
    }
}

Describe 'Step 16 on a server that is no Hyper-V host' {
    BeforeEach { Reset-HVYesWorld }

    # Given a server without the commands of Hyper-V, and without its role; When step 16 is chosen first of all; Then task 16.1 installs what is
    # missing after a yes, and nothing that is there already; So that the step works alone, on any server; As measured by the features that are
    # installed and by the row of the task.
    It 'S-ACROSS-142: it installs the commands that are missing here, those of Hyper-V too' {
        $global:HVYesHas = @{ 'RSAT-Clustering-PowerShell' = $true; 'Hyper-V-PowerShell' = $false }
        $global:HVYesCalls = @()
        Mock Get-Command { if ($global:HVYesHas['Hyper-V-PowerShell']) { @{ Name = 'Get-VM' } } } -ParameterFilter { $Name -eq 'Get-VM' }
        Mock Install-ClusterTools { $global:HVYesCalls += "$Feature"; $global:HVYesHas["$Feature"] = $true; $false }
        Mock Test-PrereqLoads { @{ Ok = $true; Why = '' } }
        $global:HVAcross.Mark = @()
        $run = Invoke-HVEntryRun -Key 16 -Ids '16.1', '16.2', '16.3', '16.4' -Answers 'y', 'y'
        $global:HVYesCalls | Should -Be @('Hyper-V-PowerShell')
        "$(@($run.Rows)[0].Id) $(@($run.Rows)[0].Result)" | Should -Be '16.1 OK' -Because (Get-HVAcrossText)
        Get-AcrossToolsLeftOut | Should -Be 'the cluster commands are on this server already'
        foreach ($name in 'HVYesHas', 'HVYesCalls') { Remove-Variable -Name $name -Scope Global -ErrorAction SilentlyContinue }
    }
}

Describe 'Step 16 on a server that is a node of one of the two clusters' {
    BeforeEach { Reset-HVYesWorld; $script:Me = $env:COMPUTERNAME }
    AfterEach { $env:COMPUTERNAME = $script:Me }

    # Given this server is a node of the cluster that takes the VMs, or of the one that they leave; When step 16 is chosen; Then its scan ends with the name
    # of that cluster and with where to start the wizard, and no VM is offered; and Given a server that only bears the name of a node of the old cluster and
    # has no cluster service, for it was installed anew; Then the scan goes on; So that no VM ends without its cluster role because it was moved through
    # its own new node; As measured by the row of the task and by the lines.
    It 'S-ACROSS-146: it does not run on a node of either cluster, and says where to start it' {
        foreach ($case in @(@('AZN-01', 'node', 'AZL-NEW', 'AZL-NEW'), @('AZL-N2', 'silent', '', 'AZL-OLD'), @('OTHER', 'node', 'AZL-OLD', 'AZL-OLD'),
                @('AZL-N2', 'none', '', ''), @('OTHER', 'node', 'SQL-CLUSTER', ''))) {
            Reset-HVYesWorld
            $env:COMPUTERNAME = $case[0]
            $global:HVYesHere = @{ State = $case[1]; Name = $case[2]; Why = '' }
            Mock Get-LocalClusterState { $global:HVYesHere }
            $global:HVAcross.Mark = @()
            $run = Invoke-HVAcrossRun -Answers 'y'
            $row = @($run.Rows | Where-Object { $_.Id -eq '16.2' })[0]
            if (-not $case[3]) { "$($row.Result)" | Should -Not -Be 'FAIL' -Because (Get-HVAcrossText); continue }
            "$($row.Result)" | Should -Be 'FAIL'
            Get-HVAcrossText | Should -Match "this server is a node of $($case[3]), and a move goes through a server that is a node of neither cluster"
            Get-HVAcrossAsked | Should -Not -Match 'Mark the VMs that move'
        }
        Remove-Variable -Name 'HVYesHere' -Scope Global -ErrorAction SilentlyContinue
    }
}

Describe 'Where a VM is looked for, on a server that is no Hyper-V host' {
    # Given a server without the service of Hyper-V; When a VM is looked for on it and on the nodes; Then this server is not named as one that could
    # not be asked, for no VM can be on it; and Given the service is there and does not answer; Then it is named; So that no VM is held back for
    # nothing, and none is taken for absent that nobody could look for; As measured by the names of those who could not be asked.
    It 'S-ACROSS-143: a server without the Hyper-V service is not one that could not be asked' {
        Reset-HV; Install-HVMocks
        Mock Read-MoveVM { if (-not $Fqdn) { throw 'The Hyper-V service does not answer.' }; @{ Vm = $null; Planned = $false } }
        Mock Test-HyperVServiceThere { $false }
        $node = @{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example' }
        @((Find-MoveVM -Id '11111111-1111-4111-8111-111111111111' -Nodes @($node)).Unread).Count | Should -Be 0
        Mock Test-HyperVServiceThere { $true }
        (Find-MoveVM -Id '11111111-1111-4111-8111-111111111111' -Nodes @($node)).Unread | Should -Be @('this server')
    }
}
