# Step 5, a move by copy and the old disk files at the source after the typed yes (HyperVNode/Move/CopyOld.ps1; S-KEEP-12 to S-KEEP-14): another VM
# of that side uses one of them, nobody can say whether one does, or the VM does not answer at its new place. The files are real files in the
# temp folder of the test (Helpers/Extra.MoveKeep.ps1). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Id = '0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d'
    # The two sides: the VMs of each computer ('' = this server) with the disk of each and the disks that it stands on. APP-VM-01 itself is off
    # its source already.
    function script:Set-OldWorld {
        param([hashtable]$Vms = @{})
        Initialize-HVKeep
        $global:HVStay = @{ Vms = $Vms; Asked = 0; Beat = ''; Down = $false }
        Mock Get-MoveVM { }
        Mock Get-VM {
            $global:HVStay.Asked++
            if ($global:HVStay.Down) { throw 'The RPC server is unavailable.' }
            @($global:HVStay.Vms["$ComputerName"] | Where-Object { $_ })
        }
        Mock Get-VMSnapshot { }
        Mock Get-MoveDiskFiles { @{ Path = "$($Vm.Disk)"; Parents = @($Vm.Parents) } }
        Mock Remove-VM { }
        Mock Start-VM { }
    }
    function script:New-OldVm {
        param([string]$Disk, [string[]]$Parents = @())
        return [pscustomobject]@{ Name = 'APP-CLONE-02'; VMId = $script:Id; State = 'Off'; Disk = $Disk; Parents = $Parents }
    }
    # The end of a move of APP-VM-01 after the typed yes: from AZL-N1 to this server, or from this server to AZL-N1. Returns the plan; what its old
    # files are then stays in $script:Files (a size, or 'gone').
    function script:Complete-OldMove {
        param([switch]$FromHere, [scriptblock]$Change = { }, [string]$Beat = '')
        $plan = New-HVKeepPlan -Keep $false
        if ($FromHere) { $plan.From = ''; $plan.FromLabel = ''; $plan.To = $global:HVKeepNode; $plan.ToLabel = 'AZL-N1' }
        . $Change
        $list = @(New-HVKeepList -Plan $plan)
        $cfg = @{ CopyVerify = 'hash'; GuestStopMinutes = 0; PollSeconds = 1 }
        Complete-MoveCopy -Plan $plan -Cfg $cfg -Stop @{ Vm = $null; Ran = $true; Beat = $Beat } -List $list
        $size = { if ([System.IO.File]::Exists($_.From)) { "$([System.IO.File]::ReadAllBytes($_.From).Length)" } else { 'gone' } }
        $script:Files = @($list | ForEach-Object $size)
        return $plan
    }
    # How often the line came that says that every VM of one side is read before an old file is deleted.
    function script:Get-OldAsked {
        param([string]$Where)
        $line = "INFO Reading the disks of every VM of $Where now: an old disk file of APP-VM-01 is deleted only when no other VM uses it."
        return @($global:HVLines | Where-Object { $_ -eq $line }).Count
    }
    # The WARN line of old files that stay after a yes, for a reason and the name of the source.
    function script:Get-OldLine {
        param([string]$Why, [string]$From = 'AZL-N1')
        return ("WARN The old disk files on $From are left where they are, because ${Why}: $($global:HVKeepDisks -join '; '). The record of the moves names " +
            "them: 'Remove the old files that earlier moves kept' on the page of step 5 removes them once the VM is seen working.")
    }
}
AfterAll { Remove-Variable -Name HVStay -Scope Global -ErrorAction SilentlyContinue; Restore-HVEnvironment }

Describe 'The old disk files after the typed yes' {
    # Given a run that got the typed yes to delete the old disk files; When APP-VM-01 has moved from a node of the cluster, and another VM there, which is
    # off, uses its old disk as a disk of its own, written with other letters, or as the disk that its own one stands on; when it has moved from
    # this server and a VM here stands on its disk; and when no other VM uses it; Then no old file is deleted in the first three cases, one
    # WARN line names the VM, the file and the files that stay, the record names them, and a line before said that every VM there is read; and in
    # the last one both are deleted; So that a yes to the disks of one VM never costs another VM its disk; As measured by the files, the two
    # lines, and what the plan keeps for the record.
    It 'S-KEEP-12: after the typed yes, an old disk that another VM uses is not deleted, and the line names that VM' {
        $why = 'the VM APP-CLONE-02 uses {0}, as a disk of its own or as the one that its disk stands on'
        $other = 'C:\ClusterStorage\Volume1\APP-CLONE-02\APP-CLONE-02.vhdx'
        $own = New-OldVm -Disk $global:HVKeepDisks[1].ToUpperInvariant()
        $clone = New-OldVm -Disk $other -Parents @($global:HVKeepDisks[0])
        foreach ($case in @(@('azl-n2.corp.example', $own, 'APP-VM-01-data.vhdx', $false), @('azl-n1.corp.example', $clone, 'APP-VM-01.vhdx', $false),
                @('', $clone, 'APP-VM-01.vhdx', $true))) {
            Set-OldWorld -Vms @{ $case[0] = @($case[1]) }
            $plan = Complete-OldMove -FromHere:$case[3]
            $script:Files | Should -Be @('2048', '2048')
            $line = Get-OldLine -Why ($why -f $case[2]) -From $(if ($case[3]) { 'this server' } else { 'AZL-N1' })
            @($global:HVLines | Where-Object { $_ -eq $line }).Count | Should -Be 1 -Because "$($global:HVLines -join ' / ')"
            @($plan.Kept) | Should -Be $global:HVKeepDisks
            Get-OldAsked -Where $(if ($case[3]) { 'this server' } else { 'every node of the cluster' }) | Should -Be 1
        }
        foreach ($here in $false, $true) {
            Set-OldWorld -Vms @{ '' = @(New-OldVm -Disk $other); 'azl-n2.corp.example' = @(New-OldVm -Disk $other) }
            $plan = Complete-OldMove -FromHere:$here
            $script:Files | Should -Be @('gone', 'gone')
            @($plan.Kept).Count | Should -Be 0
            $global:HVStay.Asked | Should -Be $(if ($here) { 1 } else { 2 })
        }
    }

    # Given the same yes; When a node of the cluster is not used by step 5 now, the VMs of a node cannot be read, no node can be asked at all, or the
    # cluster has a role whose VM no node shows; Then no old file is deleted, and the line says what could not be asked; and When the VM is the
    # test VM of the proof, which the wizard made itself in this run; Then no VM is asked, and its old files go; So that a missing answer is
    # never taken for "nobody uses it"; As measured by the files, the line and the questions to the servers.
    It 'S-KEEP-13: when not every VM of the source side can be asked, no old disk file is deleted' {
        $unread = 'whether another VM uses them could not be read ({0})'
        $hidden = "AZL-OLD has 1 role(s) whose VM none of its nodes shows: 'APP-STOPPED'. A role that is stopped hides its VM: start it, or look at its " +
            'disks yourself'
        foreach ($case in @(@({ $plan.Run.Others = @(@{ Name = 'AZL-N3' }) }, 'the VMs on AZL-N3 could not be asked whether one of them uses these files'),
                @({ $global:HVStay.Down = $true }, ($unread -f 'The RPC server is unavailable')),
                @({ $plan.Run = $null }, ($unread -f 'no node of the cluster can be asked')),
                @({ Mock Get-ClusterHiddenVMs { @{ Role = 'APP-STOPPED' } } }, ($unread -f $hidden)))) {
            Set-OldWorld
            $plan = Complete-OldMove -Change $case[0]
            $script:Files | Should -Be @('2048', '2048')
            @($global:HVLines | Where-Object { $_ -eq (Get-OldLine -Why $case[1]) }).Count | Should -Be 1 -Because "$($global:HVLines -join ' / ')"
            @($plan.Kept) | Should -Be $global:HVKeepDisks
        }
        Set-OldWorld
        $null = Complete-OldMove -Change { $plan.Run.Proving = $true; $global:HVStay.Down = $true }
        $script:Files | Should -Be @('gone', 'gone')
        $global:HVStay.Asked | Should -Be 0
    }

    # Given the same yes, and a VM that answered (heartbeat) before its move; When it does not answer at its new place in time; Then its old files stay,
    # and the line says why; and When it answers there, or gave no heartbeat before the move either; Then they are deleted; So that the way
    # back is not deleted while nobody knows whether the VM works at its new place; As measured by the files, the lines and the questions.
    It 'S-KEEP-14: the old disk files of a VM that does not answer at its new place are not deleted' {
        $deaf = Get-OldLine -Why 'APP-VM-01 answered before the move and does not answer at its new place yet'
        foreach ($case in @(@('OkApplicationsHealthy', 'NoContact', @('2048', '2048'), 1),
                @('OkApplicationsHealthy', 'OkApplicationsUnknown', @('gone', 'gone'), 0), @('', 'NoContact', @('gone', 'gone'), 0))) {
            Set-OldWorld
            $global:HVStay.Beat = $case[1]
            Mock Get-MoveCopyVM { if ($Side -eq 'to') { [pscustomobject]@{ Name = 'APP-VM-01'; State = 'Running'; Heartbeat = $global:HVStay.Beat } } }
            $plan = Complete-OldMove -Beat $case[0]
            $script:Files | Should -Be $case[2]
            @($global:HVLines | Where-Object { $_ -eq $deaf }).Count | Should -Be $case[3] -Because "$($global:HVLines -join ' / ')"
            @($plan.Kept).Count | Should -Be (2 * $case[3])
            $global:HVStay.Asked | Should -Be (2 - 2 * $case[3])
        }
        Set-OldWorld
        Mock Get-MoveCopyVM { }
        "$(Start-MoveCopyVM -Plan (New-HVKeepPlan) -Cfg @{ GuestStopMinutes = 0; PollSeconds = 1 } -Beat '')" | Should -Be ''
    }
}
