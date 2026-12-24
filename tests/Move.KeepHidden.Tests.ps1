# Step 5: a file that a VM uses is never taken for an old one that may be deleted (S-KEPTLIST-4 to S-KEPTLIST-8, S-COPYUNDO-8), from
# the review of 23 December 2026. Three things kept such a VM out of sight: its cluster role was stopped, only a checkpoint of it held
# the file, or the cluster volume was offline. The stand-ins: Helpers/Extra.MoveKeep.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Nine = '99999999-9999-4999-8999-999999999999'
    # The roles of the cluster as its resources: each of the type Virtual Machine, for the VM of this id.
    function script:New-KeepRole {
        param([string]$Id)
        $type = [pscustomobject]@{ Name = 'Virtual Machine' }; $group = [pscustomobject]@{ Name = 'APP-VM-09' }; $node = [pscustomobject]@{ Name = 'AZL-N2' }
        [pscustomobject]@{ Name = 'Virtual Machine APP-VM-09'; ResourceType = $type; State = 'Offline'; OwnerGroup = $group; OwnerNode = $node; VmId = $Id }
    }
    function script:Set-KeepRoles {
        param([string[]]$Ids)
        $global:HVKeepRoles = @($Ids | Where-Object { $_ } | ForEach-Object { New-KeepRole -Id $_ })
        Mock Get-ClusterResource { $global:HVKeepRoles }
        Mock Get-ClusterParameter { [pscustomobject]@{ Name = 'VmID'; Value = $InputObject.VmId } }
    }
    # The run of step 5 with the two old disk files of APP-VM-01 on AZL-N1.
    function script:New-KeepRun {
        $run = New-HVKeepRun -Entries @(New-HVKeepEntry)
        $run.Cluster = 'AZL-CLUSTER'; $run.ClusterAddress = 'azl-n1.corp.example'
        return $run
    }
}
AfterAll {
    foreach ($name in 'HVKeepRoles', 'HVKeepVolume') { Remove-Variable -Name $name -Scope Global -ErrorAction SilentlyContinue }
    Restore-HVEnvironment
}

Describe 'Old files that a VM may still use' {
    BeforeEach { Initialize-HVKeep }

    # Given a move that kept old files on AZL-N1, and AZL-CLUSTER has a role for a VM that no node shows (it was stopped), or its
    # roles cannot be read; When the clean-up is chosen; Then the files are not offered, the line names that role and says what to do,
    # or says why the roles are not known, and nothing is asked; and Given a node shows that VM; Then the files are offered as before;
    # So that the disk of a stopped VM is not deleted; As measured by the line, the questions and the files.
    It 'S-KEPTLIST-4: old files are not offered while a role of the cluster hides its VM' {
        $before = @(Add-HVKeepDisks)
        Set-KeepRoles -Ids $script:Nine
        Invoke-MoveKept -Run (New-KeepRun) | Should -Be 1
        $said = '^WARN The old files of APP-VM-01 are not offered: the disks of the VMs on the side of AZL-N1 could not be read \('
        @(Get-HVLineMatch ("${said}AZL-CLUSTER has 1 role\(s\) whose VM none of its nodes shows: 'APP-VM-09'\. A role that is stopped hides its VM: " +
                'start it, or look at its disks yourself\)\. Nothing of them is removed\.$')).Count | Should -Be 1
        Mock Get-ClusterResource { throw 'Access is denied.' }
        Invoke-MoveKept -Run (New-KeepRun) | Should -Be 1
        @(Get-HVLineMatch "${said}Access is denied\)\. Nothing of them is removed\.$").Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
        @(Get-HVKeepState) | Should -Be $before
        Set-KeepRoles -Ids $script:Nine
        $run = New-KeepRun
        Mock Get-VM { [pscustomobject]@{ Name = 'APP-VM-09'; VMId = [guid]'99999999-9999-4999-8999-999999999999'; Disk = 'C:\ClusterStorage\Volume1\n.vhdx' } }
        Set-HVAnswers @('no')
        Invoke-MoveKept -Run $run | Should -Be 2
        @(Get-HVConsoleMatch 'Delete the old disk files of APP-VM-01 on AZL-N1\?').Count | Should -Be 1
    }

    # Given a VM of AZL-N1 no longer has one of the old files as its disk, but a checkpoint of it does; When the clean-up is chosen;
    # Then the files are not offered, for a VM uses that file; So that the way back to that checkpoint stays; As measured by the line.
    It 'S-KEPTLIST-5: a file that only a checkpoint of a VM holds is not an old one' {
        $before = @(Add-HVKeepDisks)
        $run = New-KeepRun
        Mock Get-VM { [pscustomobject]@{ Name = 'APP-VM-09'; VMId = [guid]'99999999-9999-4999-8999-999999999999'; Disk = 'C:\ClusterStorage\Volume1\n.vhdx' } }
        Mock Get-VMSnapshot { [pscustomobject]@{ Name = 'before the update' } }
        Mock Get-VMHardDiskDrive { [pscustomobject]@{ Path = $global:HVKeepDisks[1] } } -ParameterFilter { $VMSnapshot }
        Mock Get-VHD { [pscustomobject]@{ Path = $Path; ParentPath = '' } }
        Invoke-MoveKept -Run $run | Should -Be 1
        @(Get-HVLineMatch '^WARN The old files of APP-VM-01 are not offered: a VM uses .*APP-VM-01-data\.vhdx now').Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
        @(Get-HVKeepState) | Should -Be $before
    }
}

Describe 'What a VM uses, and which VMs no node shows' {
    BeforeEach { Initialize-HVKeep }

    # Given a VM with one disk that stands on another file, a checkpoint that holds that other file, and one that holds a disk which
    # was taken off the VM; When it is read what the VM uses; Then these are its disk with its parent, and the disk of the second
    # checkpoint alone, once each; and When one of them cannot be read; Then the error names the VM; So that nothing it needs is
    # missed, and a disk that is broken is found by the name of its VM; As measured by the answer and the error.
    It 'S-KEPTLIST-6: a VM uses its disks and those of its checkpoints, and a disk that cannot be read names its VM' {
        $vm = [pscustomobject]@{ Name = 'APP-VM-09' }
        Mock Get-MoveDiskFiles { @{ Path = 'C:\V\a.avhdx'; Parents = @('C:\V\a.vhdx') } }
        Mock Get-VMSnapshot { @([pscustomobject]@{ Disks = @('C:\V\a.vhdx') }, [pscustomobject]@{ Disks = @('C:\V\A.VHDX', 'C:\V\old.vhdx') }) }
        Mock Get-VMHardDiskDrive { $VMSnapshot.Disks | ForEach-Object { [pscustomobject]@{ Path = $_ } } } -ParameterFilter { $VMSnapshot }
        Mock Get-VHD { [pscustomobject]@{ Path = $Path; ParentPath = '' } }
        $used = @(Get-MoveUsedFiles -Vm $vm -Fqdn 'azl-n1.corp.example')
        @($used | ForEach-Object { $_.Path }) | Should -Be @('C:\V\a.avhdx', 'C:\V\old.vhdx')
        Should -Invoke Get-VHD -Times 1 -Exactly
        Mock Get-VHD { throw "The system cannot find the file specified.`nAt line 1" }
        { Get-MoveUsedFiles -Vm $vm -Fqdn 'azl-n1.corp.example' } | Should -Throw 'the disks of APP-VM-09: The system cannot find the file specified.'
    }

    # Given a cluster with a role for a VM that a node shows, one for a VM that none shows, and resources of other types; When the
    # hidden VMs are read with the ids that the nodes showed; Then it is the second role alone, with its name, its state and its
    # node; and an id counts whatever its letters; When a resource cannot be read; Then the error goes to the caller; So that a
    # role which is not known is never "none"; As measured by the answer.
    It 'S-KEPTLIST-7: the roles whose VM no node shows are read by the ids of the VMs' {
        $shown = 'aaaaaaaa-1111-4111-8111-111111111111'
        Set-KeepRoles -Ids $shown, $script:Nine
        $other = $global:HVKeepRoles[0].PSObject.Copy()
        $other.ResourceType = [pscustomobject]@{ Name = 'Virtual Machine Configuration' }; $other.VmId = '33333333-3333-4333-8333-333333333333'
        $global:HVKeepRoles += $other
        $hidden = @(Get-ClusterHiddenVMs -Cluster 'AZL-CLUSTER' -Seen $shown.ToUpperInvariant())
        $hidden.Count | Should -Be 1
        "$($hidden[0].Role) $($hidden[0].State) $($hidden[0].Owner)" | Should -BeExactly 'APP-VM-09 Offline AZL-N2'
        @(Get-ClusterHiddenVMs -Cluster 'AZL-CLUSTER' -Seen $shown, $script:Nine).Count | Should -Be 0
        @(Get-ClusterHiddenVMs -Cluster 'AZL-CLUSTER' -Seen @()).Count | Should -Be 2
        Mock Get-ClusterParameter { throw 'The resource is not there any more.' }
        { Get-ClusterHiddenVMs -Cluster 'AZL-CLUSTER' -Seen @() } | Should -Throw '*not there any more*'
    }

    # Given a file or a folder on a cluster volume; When that volume is offline, so that its folder below ClusterStorage is gone too;
    # Then the file is not said to be gone and the folder not to be empty: they could not be looked at; and a path on no cluster
    # volume is looked at as before, with no question for a volume; So that what is offline is not written off; As measured by the
    # answers and the paths that were asked for.
    It 'S-KEPTLIST-8: what lies on a cluster volume that is offline is not known, and never gone' {
        $global:HVKeepVolume = $false
        Mock Test-Path { $global:HVKeepVolume }
        $share = '\\azl-n1.corp.example\C$\ClusterStorage\Volume1'
        foreach ($path in "$share\A\a.vhdx", 'C:\ClusterStorage\Volume1\A\a.vhdx') {
            Test-MoveVolumeThere -Open $path | Should -BeFalse -Because $path
            Test-MovePathGone -Open $path | Should -BeFalse -Because $path
        }
        Should -Invoke Test-Path -Times 2 -Exactly -ParameterFilter { $LiteralPath -eq '\\azl-n1.corp.example\C$\ClusterStorage\Volume1' }
        Should -Invoke Test-Path -Times 2 -Exactly -ParameterFilter { $LiteralPath -eq 'C:\ClusterStorage\Volume1' }
        foreach ($path in 'V:\Hyper-V\A\a.vhdx', '\\azl-n1.corp.example\V$\ClusterStor\A\a.vhdx', 'C:\ClusterStorage') {
            Test-MoveVolumeThere -Open $path | Should -BeTrue -Because $path
        }
        $global:HVKeepVolume = $true
        Test-MoveVolumeThere -Open "$share\A\a.vhdx" | Should -BeTrue
        Initialize-HVMoveTest
        (Get-NodeFolderFiles -Fqdn 'azl-n1.corp.example' -Path 'C:\ClusterStorage\Volume1\ghost').State | Should -BeExactly 'none'
        (Get-NodeFolderFiles -Fqdn 'azl-n1.corp.example' -Path 'C:\ClusterStorage\Volume9\ghost').State | Should -BeExactly 'unread'
    }
}

Describe 'What a broken copy left in a cluster' {
    BeforeEach { Initialize-HVKeep }

    # Given a copy to AZL-N1 was broken off, and AZL-CLUSTER has a role whose VM no node shows, or a checkpoint of a VM holds a disk in
    # the folder of that copy; When it is judged whether the files of the copy may be offered for removal; Then they may not, and the
    # reason names the role, or the VM; and with neither, nothing speaks against it; So that the way of step 5 to clean up after
    # itself never takes the disk of a VM; As measured by the reason.
    It 'S-COPYUNDO-8: the files of a broken copy are not offered while a VM is hidden, or a checkpoint holds one of them' {
        $run = New-KeepRun
        $now = @{ Mark = @{ vm = 'APP-VM-01'; folder = 'C:\ClusterStorage\Volume1\APP-VM-01' }; Sides = @{ To = 'azl-n1.corp.example'; ToText = 'AZL-N1' } }
        Mock Get-VM { [pscustomobject]@{ Name = 'APP-VM-08'; VMId = [guid]'aaaaaaaa-1111-4111-8111-111111111111'; Disk = 'C:\V\n.vhdx'; Path = 'C:\V' } }
        Set-KeepRoles -Ids 'aaaaaaaa-1111-4111-8111-111111111111'
        Get-MoveBrokenUseWhy -Run $run -Now $now | Should -BeExactly ''
        Set-KeepRoles -Ids $script:Nine
        Get-MoveBrokenUseWhy -Run $run -Now $now | Should -BeLike ('the VMs of AZL-N1 could not be read (AZL-CLUSTER has 1 role(s) whose VM ' +
            "none of its nodes shows: 'APP-VM-09'. A role that is stopped hides its VM: *)")
        Set-KeepRoles -Ids @()
        Mock Get-VMSnapshot { [pscustomobject]@{ Name = 'before the update' } }
        Mock Get-VMHardDiskDrive { [pscustomobject]@{ Path = $global:HVKeepDisks[1] } } -ParameterFilter { $VMSnapshot }
        Mock Get-VHD { [pscustomobject]@{ Path = $Path; ParentPath = '' } }
        Get-MoveBrokenUseWhy -Run $run -Now $now | Should -BeExactly 'the VM APP-VM-08 has its configuration or a disk in C:\ClusterStorage\Volume1\APP-VM-01'
    }
}
