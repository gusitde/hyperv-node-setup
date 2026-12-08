# Phase 5, the place of a VM on the cluster (Move/Place.ps1): the node, the volume, the switch for each switch name the node lacks and
# the folder. Each is chosen by number from what the cluster shows now, never typed; one choice only is taken without a question. A
# node that cannot take a VM from here, and the volume of Azure Local itself, are never offered. Nothing here changes anything. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:Get-Asked { return @($global:HVConsole | Where-Object { $_ -match '^\s+\d+\) ' }) }
}
AfterAll { Restore-HVEnvironment }

Describe 'Select-MoveOne: one thing chosen by number' {
    BeforeEach { Initialize-HVMoveTest }
    It 'nothing to choose from: code 1, nothing is asked' {
        $r = Select-MoveOne -What 'The node' -Question 'Which?' -Values @() -Texts @()
        $r.Code | Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
    }
    It 'one choice only is taken without a question, and an INFO line says so' {
        $r = Select-MoveOne -What 'The node' -Question 'Which?' -Values @('a') -Texts @('Alpha')
        $r.Code | Should -Be 0
        $r.Value | Should -Be 'a'
        $global:HVPrompts.Count | Should -Be 0
        @(Get-HVLineMatch '^INFO The node: Alpha \(the only one, so it is taken without a question\)').Count | Should -Be 1
    }
    It 'more than one: the question with the numbered texts, and the number chosen gives its value' {
        Set-HVAnswers @('2')
        $r = Select-MoveOne -What 'The node' -Question 'Which one?' -Values @('a', 'b', 'c') -Texts @('Alpha', 'Beta', 'Gamma')
        $r.Code | Should -Be 0
        $r.Value | Should -Be 'b'
        @(Get-HVConsoleMatch 'Which one\?').Count | Should -Be 1
        @(Get-HVConsoleMatch '3\) Gamma').Count | Should -Be 1
    }
    It 'no usable answer: code 2 and a plain INFO line that nothing was moved' {
        Set-HVAnswers @('x', 'y', 'z')
        $r = Select-MoveOne -What 'The node' -Question 'Which?' -Values @('a', 'b') -Texts @('Alpha', 'Beta')
        $r.Code | Should -Be 2
        $r.Value | Should -BeNullOrEmpty
        @(Get-HVLineMatch '^INFO No choice was made\. Nothing was moved\.').Count | Should -Be 1
    }
}

Describe 'Select-MoveNode: only nodes that can take a VM from here are offered' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'every node answers on both ports: all three are offered, by name and full name; the number chosen gives the row of the link' {
        Set-HVAnswers @('2')
        $r = Select-MoveNode -Nodes @((Get-HVEngNodes).Usable)
        $r.Code | Should -Be 0
        $r.Value.Name | Should -Be 'AZL-N2'
        @(Get-HVConsoleMatch 'Which node of the cluster\?').Count | Should -Be 1
        @(Get-HVConsoleMatch '1\) AZL-N1 \(azl-n1\.corp\.example\)').Count | Should -Be 1
        @(Get-HVConsoleMatch '3\) AZL-N3 \(azl-n3\.corp\.example\)').Count | Should -Be 1
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'a node whose port 6600 or 445 does not answer is named in an INFO line with the reason and is not in the list' {
        $script:W.Ports['azl-n2.corp.example:6600'] = $false
        Set-HVAnswers @('2')
        $r = Select-MoveNode -Nodes @((Get-HVEngNodes).Usable)
        $r.Value.Name | Should -Be 'AZL-N3'
        $want = '^INFO AZL-N2 is not offered as the destination: it does not answer on TCP 6600 from this server: it cannot take a VM from here\.'
        @(Get-HVLineMatch $want).Count | Should -Be 1
        @(Get-HVConsoleMatch 'AZL-N2 \(azl-n2').Count | Should -Be 0
    }
    It 'one node that can take a VM: taken without a question, with the INFO line' {
        $script:W.Ports['azl-n1.corp.example:445'] = $false
        $script:W.Ports['azl-n3.corp.example:6600'] = $false
        $r = Select-MoveNode -Nodes @((Get-HVEngNodes).Usable)
        $r.Code | Should -Be 0
        $r.Value.Name | Should -Be 'AZL-N2'
        $global:HVPrompts.Count | Should -Be 0
        @(Get-HVLineMatch '^INFO The node: AZL-N2 \(azl-n2\.corp\.example\) \(the only one').Count | Should -Be 1
    }
    It 'no node can take a VM from here: FAIL, code 1, no question' {
        foreach ($n in 'azl-n1', 'azl-n2', 'azl-n3') { $script:W.Ports["$n.corp.example:6600"] = $false }
        $r = Select-MoveNode -Nodes @((Get-HVEngNodes).Usable)
        $r.Code | Should -Be 1
        @(Get-HVLineMatch '^FAIL No node of the cluster can take a VM from here\. Nothing was moved\.').Count | Should -Be 1
        @(Get-HVLineMatch '^INFO AZL-N\d is not offered as the destination').Count | Should -Be 3
        $global:HVPrompts.Count | Should -Be 0
    }
    It 'no nodes at all: FAIL' {
        (Select-MoveNode -Nodes @()).Code | Should -Be 1
    }
}

Describe 'Get-MoveVolumeWhyNot and Select-MoveVolume: the volume of the cluster' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
    }
    It 'Get-MoveVolumeWhyNot: <Label>' -ForEach @(
        @{ Label = 'a workload volume that is Online'; Want = ''
            Volume = @{ Infra = $false; State = 'Online'; Path = 'C:\ClusterStorage\Volume1'; Disk = 'Vol1' } }
        @{ Label = "Azure Local's own volume"; Want = "it is Azure Local's own volume (it keeps Infrastructure_1 for itself)"
            Volume = @{ Infra = $true; State = 'Online'; Path = 'C:\ClusterStorage\Infrastructure_1'; Disk = 'Infrastructure_1' } }
        @{ Label = 'a volume that is not Online'; Want = 'it is Offline, not Online'
            Volume = @{ Infra = $false; State = 'Offline'; Path = ''; Disk = 'Vol3' } }
        @{ Label = 'a path that is no plain drive path'; Want = 'the cluster names a path for it that is not a plain drive path'
            Volume = @{ Infra = $false; State = 'Online'; Path = '\\evil\share'; Disk = 'X' } }
    ) {
        Get-MoveVolumeWhyNot -Volume $Volume | Should -Be $Want
    }
    It 'two workload volumes: both offered with their free space; the number chosen gives the volume with the cluster name; All holds every volume' {
        Set-HVAnswers @('2')
        $r = Select-MoveVolume -Fqdn $script:N1 -Cluster 'AZL-OLD' -Nodes 3
        $r.Code | Should -Be 0
        $r.Value.Path | Should -Be 'C:\ClusterStorage\Volume2'
        $r.Value.Cluster | Should -Be 'AZL-OLD'
        @($r.All).Count | Should -Be 2
        @(Get-HVConsoleMatch 'Which volume of the cluster\?').Count | Should -Be 1
        @(Get-HVConsoleMatch '1\) C:\\ClusterStorage\\Volume1 +2\.54 TB free of 8\.79 TB').Count | Should -Be 1
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'Infrastructure_1 and UserStorage_1: Azure Local own volume is named in an INFO line, never offered; the other is taken without a question' {
        Clear-HVMoveVolumes -W $script:W
        Add-HVMoveInfraVolume -W $script:W
        Add-HVMoveVolume -W $script:W -Name 'Cluster Virtual Disk (UserStorage_1)' -Path 'C:\ClusterStorage\UserStorage_1' -FreeGB 4000 -SizeGB 8000
        $r = Select-MoveVolume -Fqdn $script:N1 -Cluster 'AZL-OLD' -Nodes 3
        $r.Code | Should -Be 0
        $r.Value.Path | Should -Be 'C:\ClusterStorage\UserStorage_1'
        $global:HVPrompts.Count | Should -Be 0
        $want = "^INFO The volume Cluster Virtual Disk \(Infrastructure_1\) is not offered: it is Azure Local's own volume " +
            '\(it keeps Infrastructure_1 for itself\)\.'
        @(Get-HVLineMatch $want).Count | Should -Be 1
        @(Get-HVLineMatch '^INFO The volume: C:\\ClusterStorage\\UserStorage_1 .*\(the only one, so it is taken without a question\)').Count | Should -Be 1
    }
    It 'only Infrastructure_1: it is never taken as the only choice: FAIL says to create a workload volume first, code 1, no question' {
        Clear-HVMoveVolumes -W $script:W
        Add-HVMoveInfraVolume -W $script:W
        $r = Select-MoveVolume -Fqdn $script:N1 -Cluster 'AZL-OLD' -Nodes 3
        $r.Code | Should -Be 1
        $r.Value | Should -BeNullOrEmpty
        $want = '^FAIL The cluster has no workload volume: create one first \(Azure Local keeps Infrastructure_1 for itself\)\. Nothing was moved\.'
        @(Get-HVLineMatch $want).Count | Should -Be 1
        $global:HVPrompts.Count | Should -Be 0
    }
    It 'an offline volume without SharedVolumeInfo is not offered, with its reason, and does not break the list' {
        Add-HVMoveVolume -W $script:W -Name 'Cluster Virtual Disk (Vol3)' -Path 'C:\ClusterStorage\Volume3' -State 'Offline'
        Set-HVAnswers @('1')
        $r = Select-MoveVolume -Fqdn $script:N1 -Cluster 'AZL-OLD' -Nodes 3
        $r.Code | Should -Be 0
        @(Get-HVLineMatch '^INFO The volume Cluster Virtual Disk \(Vol3\) is not offered: it is Offline, not Online\.').Count | Should -Be 1
        @(Get-HVConsoleMatch 'Volume3').Count | Should -Be 0
    }
    It 'a thin volume is shown with the room of its pool; a pool that cannot be read is said in the line of the volume' {
        Clear-HVMoveVolumes -W $script:W
        Add-HVMovePool -W $script:W -SizeGB 20000 -AllocatedGB 15000 -DiskGB 500
        Add-HVMoveVolume -W $script:W -Name 'Cluster Virtual Disk (T1)' -Path 'C:\ClusterStorage\T1' -SizeGB 10000 -FreeGB 8000 -Thin
        Add-HVMoveVolume -W $script:W -Name 'Cluster Virtual Disk (Vol1)' -Path 'C:\ClusterStorage\Volume1' -SizeGB 9000 -FreeGB 2600
        Set-HVAnswers @('1')
        $null = Select-MoveVolume -Fqdn $script:N1 -Cluster 'AZL-OLD' -Nodes 3
        @(Get-HVConsoleMatch 'T1 .*; thin: the storage pool has room for 1\.14 TB of it').Count | Should -Be 1
        $script:W.Nodes[$script:N1].VDiskCimThrow = 'the pool service is stopped'
        Set-HVAnswers @('1')
        $null = Select-MoveVolume -Fqdn $script:N1 -Cluster 'AZL-OLD' -Nodes 3
        @(Get-HVConsoleMatch '\(the storage pool under it could not be read: the pool service is stopped\)').Count | Should -BeGreaterThan 0
    }
    It 'the shared volumes that cannot be read: FAIL with the first line, code 1' {
        $script:W.ClusterReadFails = "The cluster does not answer`nmore"
        $r = Select-MoveVolume -Fqdn $script:N1 -Cluster 'AZL-OLD' -Nodes 3
        $r.Code | Should -Be 1
        @(Get-HVLineMatch '^FAIL The shared volumes of the cluster could not be read \(The cluster does not answer\)\. Nothing was moved\.').Count |
            Should -Be 1
    }
}

Describe 'Select-MoveSwitches: a switch of the node for each switch name that it lacks' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:Node = Get-HVEngNodeRow 'azl-n1'
        $script:Node.Facts.Switches = @('ExtSwitch', 'Other')
    }
    It 'every wanted switch is on the node: nothing is asked, the table is empty' {
        $r = Select-MoveSwitches -Node $script:Node -Wanted @('ExtSwitch', 'Other')
        $r.Code | Should -Be 0
        $r.Value.Count | Should -Be 0
        $global:HVPrompts.Count | Should -Be 0
    }
    It 'a wanted switch that the node lacks: an INFO line, one question, and the table maps the wanted name to the switch chosen' {
        Set-HVAnswers @('2')
        $r = Select-MoveSwitches -Node $script:Node -Wanted @('ExtSwitch', 'Lost')
        $r.Code | Should -Be 0
        $r.Value['Lost'] | Should -Be 'Other'
        @(Get-HVLineMatch "^INFO AZL-N1 has no switch named 'Lost': a card on it needs another switch there\.").Count | Should -Be 1
        @(Get-HVConsoleMatch "Which switch of AZL-N1 for the cards on 'Lost'\?").Count | Should -Be 1
    }
    It 'two switch names that are lacking: two questions, each name has its own switch; a name listed twice is asked once' {
        Set-HVAnswers @('1', '2')
        $r = Select-MoveSwitches -Node $script:Node -Wanted @('LostA', 'LostB', 'LostA')
        $r.Value['LostA'] | Should -Be 'ExtSwitch'
        $r.Value['LostB'] | Should -Be 'Other'
        $global:HVPrompts.Count | Should -Be 2
    }
    It 'a switch of Azure Local itself is never asked for: its cards stay unconnected' {
        $r = Select-MoveSwitches -Node $script:Node -Wanted @('AZSHCI_HOST-IMDS_DO_NOT_MODIFY')
        $r.Code | Should -Be 0
        $r.Value.Count | Should -Be 0
        $global:HVPrompts.Count | Should -Be 0
    }
    It 'a node with one switch: taken without a question, with the INFO line' {
        $script:Node.Facts.Switches = @('OnlyOne')
        $r = Select-MoveSwitches -Node $script:Node -Wanted @('Lost')
        $r.Value['Lost'] | Should -Be 'OnlyOne'
        $global:HVPrompts.Count | Should -Be 0
    }
    It 'a node that shows no switch: FAIL in plain words, code 1' {
        $script:Node.Facts.Switches = @()
        $r = Select-MoveSwitches -Node $script:Node -Wanted @('Lost')
        $r.Code | Should -Be 1
        @(Get-HVLineMatch '^FAIL AZL-N1 shows no virtual switch: a card that needs one cannot be connected there\. Nothing was moved\.').Count | Should -Be 1
    }
    It 'no usable answer: code 2, the choice is not guessed' {
        Set-HVAnswers @('x', 'x', 'x')
        $r = Select-MoveSwitches -Node $script:Node -Wanted @('Lost')
        $r.Code | Should -Be 2
        $r.Value | Should -BeNullOrEmpty
    }
}
