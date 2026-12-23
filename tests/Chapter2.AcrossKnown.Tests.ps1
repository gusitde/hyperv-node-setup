# Step 16 of chapter 2 for real, part 15 (S-ACROSS-72, -73, -76, -79 and -81): what is not known is never taken for "not there",
# from the fourth review of 23 December 2026. A node that was not asked, a role that was stopped and a copy that was never
# imported each leave open where a VM is, and an answer could release that VM all the same. The stand-ins:
# Helpers/Extra.Across.ps1 and Extra.AcrossCut.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:In = [regex]::Escape('C:\ClusterStorage\UserStorage_1\APP-VM-01')
    $script:Began = 'An earlier run began to move APP-VM-01 from AZL-N1 to AZN-01 on 2026-12-20T10:00:00Z and did not end\.'
    # AZL-NEW has two nodes here.
    function script:Reset-Across {
        Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks
        $global:HVAcross.Clusters['AZL-NEW'] = New-HVAcrossCluster -Name 'AZL-NEW' -Nodes 'AZN-01', 'AZN-02'
    }
    # What a run may never do or say of a VM that may be somewhere else too.
    function script:Assert-AcrossKeptBack {
        param([string]$Because)
        Get-HVAcrossText | Should -Not -Match 'Start-VM|To move it now|To leave it on' -Because $Because
        Get-HVAcrossAsked | Should -Not -Match 'settled as it is\?' -Because $Because
        @($global:HVAcross.Calls).Count | Should -Be 0 -Because $Because
        Get-HVAcrossResults | Should -BeExactly 'started' -Because $Because
    }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: a VM of a move that was cut off, and a node that was not asked' {
    BeforeEach { Reset-Across }

    # Given a run was cut off once APP-VM-01 was registered on AZN-02, it runs there, and that node is down or does not answer; When the
    # step runs, whatever is answered; Then it says that nobody knows whether the VM is on AZN-02, and that a node which is gone for
    # good is taken out of its cluster first, does not ask whether the move is settled, does not offer the VM, and changes
    # nothing; and When that node was taken out of its cluster; Then the question comes, and after a yes the VM is moved and
    # started once; So that no answer releases a VM that may run somewhere else, and a dead node holds no VM for ever; As
    # measured by the lines, the questions, the changes and the record.
    It 'S-ACROSS-72: no answer releases a VM while a node was not asked for it' {
        foreach ($state in 'Down', 'Paused') {
            Reset-Across
            Set-HVAcrossCutOff
            $global:HVAcross.Rows += (New-HVAcrossRow -Name 'APP-VM-01' -Id $script:One -On 'AZN-02')
            Set-HVAcrossState -Node 'AZN-02' -State $state
            $global:HVAcross.Mute = @('AZN-02')
            $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'y'
            $text = Get-HVAcrossText
            $dark = "whether it is on AZN-02 is not known \(its cluster shows it as $($state.ToLowerInvariant())\)"
            $text | Should -Match "WARN $script:Began It is on AZL-N1 now: .*$dark" -Because $state
            $text | Should -Match ('Do not start APP-VM-01 before: it may run on one that could not be asked\. A node that is gone for good is taken out ' +
                'of its cluster first: this step asks every node that a cluster names\.') -Because $state
            Assert-AcrossKeptBack -Because $state
        }
        # the node is taken out of its cluster: every node that the cluster names answers
        $global:HVAcross.Clusters['AZL-NEW'] = New-HVAcrossCluster -Name 'AZL-NEW' -Nodes 'AZN-01'
        $global:HVAcross.Rows = @($global:HVAcross.Rows | Where-Object { "$($_.computer)" -ne 'AZN-02' })
        $global:HVAcross.Mute = @()
        $null = Invoke-HVAcrossRun -Answers '', ''
        Get-HVAcrossText | Should -Match "INFO To move it now: delete the part of its copy in $script:In on AZN-01 first"
        Get-HVAcrossAsked | Should -Match 'Is the move of APP-VM-01 that began on 2026-12-20T10:00:00Z settled as it is\?'
        $global:HVAcross.Folders.Clear()
        $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', ''
        @($global:HVAcross.Calls | Where-Object { $_ -like 'copy APP-VM-01 AZL-N1>AZN-01*' }).Count | Should -Be 1
        @($global:HVAcross.Calls | Where-Object { $_ -eq 'start APP-VM-01' }).Count | Should -Be 1
        @(Get-HVAcrossRecord)[0].result | Should -Match '^cut off; settled by an answer: It is on AZL-N1 now'
    }

    # Given APP-VM-01 is registered on AZN-02, its files are in the folder of its copy, and that node does not say which VMs it
    # has; When the step scans, and When that node falls silent between the scan and the check of the VM; Then neither calls
    # these files a part of a copy nor says that they may be deleted: both say that it is not known whose they are, and which
    # node did not say it; and with that node answering, the scan says that they are the VM's own; So that nobody deletes the
    # disks of a VM on the word of the wizard; As measured by the lines.
    It 'S-ACROSS-73: files are called a part of a copy only when every node of that cluster said which VMs it has' {
        $dark = 'AZN-02 did not say which VMs it has \(its cluster shows it as paused\)'
        Set-HVAcrossCutOff
        $global:HVAcross.Rows += (New-HVAcrossRow -Name 'APP-VM-01' -Id $script:One -On 'AZN-02')
        Set-HVAcrossState -Node 'AZN-02' -State 'Paused'
        $global:HVAcross.Mute = @('AZN-02')
        $null = Invoke-HVAcrossRun -Answers 'y'
        Get-HVAcrossText | Should -Match "files lie in $script:In on AZN-01, and whose they are is not known: $dark"
        Get-HVAcrossText | Should -Not -Match 'part of its copy|delete them|delete only'
        $global:HVAcross.Mute = @()
        $null = Invoke-HVAcrossRun -Answers 'y'
        Get-HVAcrossText | Should -Match "WARN $script:Began It is on AZL-N1 and on AZN-02 now"
        Get-HVAcrossText | Should -Match "INFO The files in $script:In belong to the VM that is registered in AZL-NEW: they are no part of a copy\."
        Reset-Across
        Set-HVAcrossCutOff
        Set-HVAcrossState -Node 'AZN-02' -State 'Paused'
        $global:HVAcross.Then = 'silent'
        Mock Get-ClusterNodeNow {
            if ($global:HVAcross.Then) {
                $global:HVAcross.Mute = @('AZN-02')
                $global:HVAcross.Rows += (New-HVAcrossRow -Name 'APP-VM-01' -Id '11111111-1111-4111-8111-111111111111' -On 'AZN-02')
            }
            $global:HVAcross.Then = ''
            ''
        }
        $null = Invoke-HVAcrossRun -Answers '', 'y', 'n'
        Get-HVAcrossText | Should -Match ('WARN Stops the move: the folder for it on AZN-01 is there already and holds files: APP-VM-01\.vhdx, [^ ]*\.vmcx\. ' +
            "Whose they are is not known: $dark\. Delete nothing there")
        Get-HVAcrossText | Should -Not -Match 'delete them there|delete only'
        @($global:HVAcross.Calls | Where-Object { $_ -like 'copy *' }).Count | Should -Be 0
    }
}

Describe 'Step 16: where a VM is, is read as it is now' {
    BeforeAll {
        # What leaves open whether APP-VM-01 is in AZL-NEW too: a role without its VM, a role that could not be read, a planned VM.
        function script:Set-AcrossDoubt {
            param([string]$Is)
            $global:HVAcross.Doubt = $Is
            if ($Is -eq 'role') { $global:HVAcross.Roles['AZL-NEW'] = @{ $script:One = 'PAYROLL' } }
            Mock Get-MoveRoleState {
                if ($global:HVAcross.Doubt -eq 'unread' -and $Cluster -eq 'AZL-NEW') { return @{ State = 'unknown'; Why = 'Access is denied.' } }
                Get-HVAcrossRole -Cluster $Cluster -Id $Id
            }
            Mock Find-MoveVM {
                $where = Find-HVAcrossVm -Id $Id -Nodes $Nodes
                if ($global:HVAcross.Doubt -eq 'planned') { $where.Planned = @('AZN-02') }
                $where
            }
        }
    }
    BeforeEach { Reset-Across }

    # Given AZN-02 is down at the scan and a VM with the id of APP-VM-01 is registered on it; When that node is up again before
    # the check of APP-VM-01; Then the check asks it, finds the second copy, and stops the move; and When a node goes down after
    # the scan; Then the check does not ask it and names it; So that a VM is judged by the nodes as they are when it is moved, and
    # not as they were at the scan; As measured by the reads, the reasons and the changes.
    It 'S-ACROSS-76: the check of a VM asks the nodes that are up now, not those that were up at the scan' {
        $global:HVAcross.Rows += (New-HVAcrossRow -Name 'APP-VM-01' -Id $script:One -On 'AZN-02')
        Set-HVAcrossState -Node 'AZN-02' -State 'Down'
        Mock Get-ClusterNodeNow { Set-HVAcrossState -Node 'AZN-02' -State 'Up'; '' }
        $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y'
        $global:HVAcross.Searched | Should -Contain 'AZN-02'
        Get-HVAcrossText | Should -Match 'WARN Stops the move: its id is found on AZL-N1 and AZN-02: two copies of one VM must never run, so nothing is moved'
        @($global:HVAcross.Calls).Count | Should -Be 0
        Reset-Across
        Mock Get-ClusterNodeNow { Set-HVAcrossState -Node 'AZN-02' -State 'Down'; '' }
        $null = Invoke-HVAcrossRun -Answers '1', 'y', 'y', 'n', 'n'
        Get-HVAcrossText | Should -Match 'OK checked: nothing stops the move of APP-VM-01 .*; not looked at: AZN-02 \(its cluster shows it as down\)'
        $global:HVAcross.Searched | Should -Not -Contain 'AZN-02'
    }

    # Given a cluster has a role for APP-VM-01 and shows the VM on no node, or does not say whether it has one, or a planned VM of
    # it is left on another node than the one that takes it; When the VM is checked, and When the scan reads a move of it that
    # was cut off; Then the check stops the move with that reason; the scan says it, does not offer the VM, and asks nothing; and
    # none of that is said without such a role or copy; So that a VM whose role was stopped is not taken for one that is not there;
    # As measured by the reasons, the lines, the questions and the changes.
    It 'S-ACROSS-79: a role without its VM, a role that could not be read and a planned VM each keep a VM back' {
        $cases = @(@{ Is = 'role'; Says = "AZL-NEW has a cluster role for it \('PAYROLL'\) and shows it on no node: that role is stopped"
                Do = "Look at its role 'PAYROLL' in AZL-NEW first, and do not start APP-VM-01 anywhere else: it is there again once that role is started\." },
            @{ Is = 'unread'; Says = 'whether AZL-NEW has a cluster role for it could not be read \(Access is denied\)'
                Do = 'Start this step again when every computer answers\. Do not start APP-VM-01 before' },
            @{ Is = 'planned'; Says = 'a planned VM of its id is on AZN-02 \(a copy that Hyper-V read and never imported\)\. To discard it: \$s = Get-Cim'
                Do = "To discard the planned VM on AZN-02: \`$s = Get-CimInstance -ComputerName 'azn-02\.corp\.example'" })
        foreach ($case in $cases) {
            foreach ($cut in $false, $true) {
                Reset-Across
                if ($cut) { Set-HVAcrossCutOff -NoFiles }
                Set-AcrossDoubt -Is $case.Is
                $null = Invoke-HVAcrossRun -Answers '1', 'y', 'y', 'n', 'n'
                $because = "$($case.Is) $cut"
                $text = Get-HVAcrossText
                @($global:HVAcross.Calls).Count | Should -Be 0 -Because $because
                if (-not $cut) { $text | Should -Match "WARN Stops the move: $($case.Says)" -Because $because; continue }
                if ($case.Is -ne 'planned') { $text | Should -Match "WARN $script:Began It is on AZL-N1 now: .*$($case.Says)" -Because $because }
                $text | Should -Match "INFO $($case.Do)" -Because $because
                $text | Should -Match 'INFO APP-VM-01 on AZL-N1: a run of this step began to move it .* Look at it before it is moved again' -Because $because
                Get-HVAcrossAsked | Should -Not -Match 'settled as it is\?' -Because $because
            }
        }
        Reset-Across
        Set-AcrossDoubt -Is 'none'
        $null = Invoke-HVAcrossRun -Answers '1', 'y', 'y', 'n', 'n'
        Get-HVAcrossText | Should -Match 'OK checked: nothing stops the move of APP-VM-01'
        Get-HVAcrossText | Should -Not -Match 'on no node: that role|cluster role for it could not|planned VM'
    }

    # Given AZL-N1 says that APP-VM-01 is on it and does not answer a moment later; When the scan reads a move that was cut off; Then
    # task 16.2 does not fail: it says that AZL-N1 could not be asked, does not offer the VM, and asks nothing; So that one read that
    # fails neither ends the scan nor makes a VM look deleted; As measured by the row, the lines and the questions.
    It 'S-ACROSS-81: a node that falls silent between two reads is one that could not be asked' {
        Set-HVAcrossCutOff -NoFiles
        Mock Get-MoveVM -ParameterFilter { $Fqdn -like 'azl-n1*' } { throw 'The RPC server is unavailable.' }
        $run = Invoke-HVAcrossRun -Answers '1', 'y'
        @($run.Rows | Where-Object { $_.Id -eq '16.2' })[0].Result | Should -BeExactly 'GAPS'
        Get-HVAcrossText | Should -Match ("WARN $script:Began It is found neither on this server nor on a usable node now: AZL-N1 could not be asked " +
            'whether it is there\. INFO Start this step again when every computer answers\.')
        Get-HVAcrossText | Should -Not -Match 'It was deleted'
        Assert-AcrossKeptBack -Because 'silent between two reads'
    }
}
