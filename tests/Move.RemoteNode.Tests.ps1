# Phase 5, what is read on a node (Move/Remote.ps1): a folder through the administrative share (none, empty, files, unread), the free
# memory, the cloud layer's service wssdagent and the state of a node now. Everything is read only; "not found" is never said when the
# share could not be reached. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'ConvertTo-NodeSharePath: a folder of a node as this server reaches it' {
    It '<Label>' -ForEach @(
        @{ Label = 'a full name and a CSV path'; Fqdn = 'azl-n1.corp.example'; Path = 'C:\ClusterStorage\Volume1\x'
            Want = '\\azl-n1.corp.example\C$\ClusterStorage\Volume1\x' }
        @{ Label = 'a short name'; Fqdn = 'azl-n1'; Path = 'C:\a'; Want = '\\azl-n1\C$\a' }
        @{ Label = 'a trailing backslash is dropped'; Fqdn = 'azl-n1.corp.example'; Path = 'C:\a\b\'; Want = '\\azl-n1.corp.example\C$\a\b' }
        @{ Label = 'a drive alone'; Fqdn = 'azl-n1.corp.example'; Path = 'D:\'; Want = '\\azl-n1.corp.example\D$' }
        @{ Label = 'a name with a space is no computer'; Fqdn = 'azl n1'; Path = 'C:\a'; Want = '' }
        @{ Label = 'a name with a path in it is no computer'; Fqdn = 'azl-n1\C$'; Path = 'C:\a'; Want = '' }
        @{ Label = 'an empty name'; Fqdn = ''; Path = 'C:\a'; Want = '' }
        @{ Label = 'a path that is no drive path'; Fqdn = 'azl-n1.corp.example'; Path = 'Volume1\x'; Want = '' }
        @{ Label = 'a UNC path'; Fqdn = 'azl-n1.corp.example'; Path = '\\other\share\x'; Want = '' }
    ) {
        ConvertTo-NodeSharePath -Fqdn $Fqdn -Path $Path | Should -Be $Want
    }
}

Describe 'Get-NodeFolderFiles and Get-NodeFolderState: what a folder is now' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Dir = 'C:\ClusterStorage\Volume1\ghost'
    }
    It 'none: the folder is not there, and the drive answered' {
        $r = Get-NodeFolderFiles -Fqdn $script:N1 -Path $script:Dir
        $r.State | Should -Be 'none'
        @($r.Files).Count | Should -Be 0
        Get-NodeFolderState -Fqdn $script:N1 -Path $script:Dir | Should -Be 'none'
    }
    It 'empty: the folder is there with no file; Hyper-V leaves empty folders behind, and a folder alone does not count' {
        Set-HVMoveFolder -W $script:W -Where 'azl-n1' -Path $script:Dir -Files @()
        Set-HVMoveFolder -W $script:W -Where 'azl-n1' -Path "$($script:Dir)\Snapshots" -Files @()
        (Get-NodeFolderFiles -Fqdn $script:N1 -Path $script:Dir).State | Should -Be 'empty'
        Get-NodeFolderState -Fqdn $script:N1 -Path $script:Dir | Should -Be 'empty'
    }
    It 'files: the names of the files in it, at any depth, at most five by default' {
        Set-HVMoveFolder -W $script:W -Where 'azl-n1' -Path $script:Dir -Files @('a.vhdx', 'b.vhdx')
        Set-HVMoveFolder -W $script:W -Where 'azl-n1' -Path "$($script:Dir)\Snapshots" -Files @('c.avhdx', 'd.avhdx', 'e.avhdx', 'f.avhdx')
        $r = Get-NodeFolderFiles -Fqdn $script:N1 -Path $script:Dir
        $r.State | Should -Be 'files'
        @($r.Files).Count | Should -Be 5
        $r.Files | Should -Contain 'a.vhdx'
        (Get-NodeFolderFiles -Fqdn $script:N1 -Path $script:Dir -Max 2).Files.Count | Should -Be 2
        (Get-NodeFolderFiles -Fqdn $script:N1 -Path $script:Dir -Max 8).Files.Count | Should -Be 6
        Get-NodeFolderState -Fqdn $script:N1 -Path $script:Dir | Should -Be 'files'
    }
    It 'a file only in a folder below is found' {
        Set-HVMoveFolder -W $script:W -Where 'azl-n1' -Path "$($script:Dir)\a\b" -Files @('deep.vhdx')
        $r = Get-NodeFolderFiles -Fqdn $script:N1 -Path $script:Dir
        $r.State | Should -Be 'files'
        $r.Files | Should -Be @('deep.vhdx')
    }
    It 'a folder that leads elsewhere (a junction) is not entered: what is in it is not counted' {
        Set-HVMoveFolder -W $script:W -Where 'azl-n1' -Path "$($script:Dir)\link" -Files @('elsewhere.vhdx')
        $script:W.Nodes[$script:N1].Links = @('c:\clusterstorage\volume1\ghost\link')
        (Get-NodeFolderFiles -Fqdn $script:N1 -Path $script:Dir).State | Should -Be 'empty'
    }
    It 'more than 200 folders: the walk stops and what could not be looked through is not called empty' {
        1..205 | ForEach-Object { Set-HVMoveFolder -W $script:W -Where 'azl-n1' -Path ('{0}\d{1:D3}' -f $script:Dir, $_) -Files @() }
        $r = Get-NodeFolderFiles -Fqdn $script:N1 -Path $script:Dir
        $r.State | Should -Be 'files'
        @($r.Files).Count | Should -Be 0
    }
    It 'unread: the administrative share of the node cannot be read' {
        $script:W.Nodes[$script:N1].ShareFails = 'Access is denied'
        $r = Get-NodeFolderFiles -Fqdn $script:N1 -Path $script:Dir
        $r.State | Should -Be 'unread'
        @($r.Files).Count | Should -Be 0
    }
    It 'unread: the drive of the folder does not answer, so "not there" is never said (it could be an unreachable share)' {
        Get-NodeFolderState -Fqdn $script:N1 -Path 'Z:\ClusterStorage\Volume1\x' | Should -Be 'unread'
    }
    It 'unread: a path that is no safe drive path is never looked at' {
        Get-NodeFolderState -Fqdn $script:N1 -Path 'C:\ClusterStorage\..\Windows' | Should -Be 'unread'
        Get-NodeFolderState -Fqdn $script:N1 -Path 'relative\path' | Should -Be 'unread'
        Get-NodeFolderState -Fqdn 'not a computer' -Path $script:Dir | Should -Be 'unread'
    }
    It 'this server (an empty computer name): the folder is looked at on its own drive' {
        Get-NodeFolderState -Fqdn '' -Path 'V:\Hyper-V\nobody' | Should -Be 'none'
        Set-HVMoveFolder -W $script:W -Where 'host' -Path 'V:\Hyper-V\there' -Files @('x.vhdx')
        $r = Get-NodeFolderFiles -Fqdn '' -Path 'V:\Hyper-V\there'
        $r.State | Should -Be 'files'
        $r.Files | Should -Be @('x.vhdx')
        Get-NodeFolderState -Fqdn '' -Path 'Q:\x' | Should -Be 'unread'
    }
    It 'Find-MoveFolderFiles and Test-FolderHoldsFile: a folder with a file holds one, an empty one does not, a missing one is an error' {
        Set-HVMoveFolder -W $script:W -Where 'azl-n1' -Path $script:Dir -Files @('a.vhdx')
        Set-HVMoveFolder -W $script:W -Where 'azl-n1' -Path 'C:\ClusterStorage\Volume1\void' -Files @()
        $share = '\\azl-n1.corp.example\C$\ClusterStorage\Volume1'
        Test-FolderHoldsFile -Path "$share\ghost" | Should -BeTrue
        Test-FolderHoldsFile -Path "$share\void" | Should -BeFalse
        (Find-MoveFolderFiles -Path "$share\ghost" -Max 5).Cut | Should -BeFalse
        { Test-FolderHoldsFile -Path "$share\absent" } | Should -Throw '*does not exist*'
    }
}

Describe 'Get-NodeFreeMemoryGB, Get-NodeArcAgent and Get-ClusterNodeNow' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
    }
    It 'the free memory of a node and of this server in GB; no error' {
        $n = Get-NodeFreeMemoryGB -Fqdn $script:N1
        $n.GB | Should -Be 96
        $n.Why | Should -Be ''
        (Get-NodeFreeMemoryGB -Fqdn '').GB | Should -Be 128
    }
    It 'a memory that cannot be read is $null with the first line of the error; so is an answer without a figure' {
        $script:W.Nodes[$script:N1].CimThrow = "RPC unavailable`nsecond line"
        $r = Get-NodeFreeMemoryGB -Fqdn $script:N1
        $r.GB | Should -BeNullOrEmpty
        $r.Why | Should -Be 'RPC unavailable'
        Mock Get-CimInstance { [pscustomobject]@{ FreePhysicalMemory = $null } }
        $none = Get-NodeFreeMemoryGB -Fqdn ''
        $none.GB | Should -BeNullOrEmpty
        $none.Why | Should -Be 'Windows gave no figure'
    }
    It 'Get-NodeArcAgent: yes when the service wssdagent is on the node, no when it is not' {
        $script:W.Nodes[$script:N1].Wssd = $true
        (Get-NodeArcAgent -Fqdn $script:N1).State | Should -Be 'yes'
        (Get-NodeArcAgent -Fqdn 'azl-n2.corp.example').State | Should -Be 'no'
    }
    It 'Get-NodeArcAgent: the service is asked by its fixed name on the node, with a filter that holds no name from outside' {
        $null = Get-NodeArcAgent -Fqdn $script:N1
        Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter {
            $ComputerName -eq 'azl-n1.corp.example' -and $ClassName -eq 'Win32_Service' -and $Filter -eq "Name='wssdagent'" }
    }
    It 'Get-NodeArcAgent: a service list that cannot be read is "unread" with the line, never "no"' {
        $script:W.Nodes[$script:N1].CimFails = @{ Win32_Service = "Access denied`nmore" }
        $r = Get-NodeArcAgent -Fqdn $script:N1
        $r.State | Should -Be 'unread'
        $r.Why | Should -Be 'Access denied'
    }
    It 'Get-ClusterNodeNow: a node that is Up and not draining is fit: the answer is empty' {
        Get-ClusterNodeNow -Cluster 'AZL-OLD' -Name 'AZL-N1' | Should -Be ''
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'Get-ClusterNodeNow: <Label>' -ForEach @(
        @{ Label = 'Paused'; Now = @{ State = 'Paused' }; Want = 'AZL-N2 is Paused now' }
        @{ Label = 'Down'; Now = @{ State = 'Down' }; Want = 'AZL-N2 is Down now' }
        @{ Label = 'Joining'; Now = @{ State = 'Joining' }; Want = 'AZL-N2 is Joining now' }
        @{ Label = 'Up and being drained'; Now = @{ Drain = 'InProgress' }; Want = 'AZL-N2 is being drained now' }
    ) {
        $script:W.NodeNow['AZL-N2'] = $Now
        Get-ClusterNodeNow -Cluster 'AZL-OLD' -Name 'AZL-N2' | Should -Be $Want
    }
    It 'Get-ClusterNodeNow: a read that fails, or a node the cluster does not name, is a reason: the node is not fit' {
        $script:W.NodeNowFails = "the cluster service does not answer`nmore"
        Get-ClusterNodeNow -Cluster 'AZL-OLD' -Name 'AZL-N1' | Should -Be 'the state of AZL-N1 could not be read now: the cluster service does not answer'
        $script:W.NodeNowFails = $null
        Get-ClusterNodeNow -Cluster 'AZL-OLD' -Name 'NOBODY' | Should -BeLike 'the state of NOBODY could not be read now: *'
    }
}
