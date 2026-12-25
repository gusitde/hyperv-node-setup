# Step 16 of chapter 2 for real, when one server stands in both clusters: what the step says and reads of a move that an earlier run left
# open, and of a server that is another one by now (S-ACROSS-119 to -124). The moves themselves: Chapter2.AcrossNamesake.Tests.ps1. The
# stand-ins: Helpers/Extra.Across.ps1, Extra.AcrossCut.ps1 and Extra.AcrossTwin.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Folder = 'C:\ClusterStorage\UserStorage_1\APP-VM-01'
    $script:Disk = "$($script:Folder)\Virtual Hard Disks\APP-VM-01.vhdx"
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: what is said of an open move between two servers of one name' {
    BeforeEach {
        Reset-HVTwin
        $script:Scan = @{ Doubt = ''; Left = @(); From = @{ Name = 'AZL-OLD'; Address = 'AZL-OLD'; Nodes = @() }
            To = @{ Name = 'AZL-NEW'; Address = 'AZL-NEW'; Nodes = @() } }
    }

    # Given an open move of APP-VM-01 from AZL-N3 of AZL-OLD to AZL-N3 of AZL-NEW; When the step says where its old disk files are, or may
    # be, in a line and in the record; Then the place is called 'AZL-N3 of AZL-OLD' each time, also for an entry that does not name the
    # files; So that nobody looks for them on the server of AZL-NEW, whose file of that path is the disk that the VM runs on; As measured by
    # the sentences.
    It 'S-ACROSS-119: each sentence on the old disk files of a move names the cluster that they are on' {
        $now = New-HVTwinOpen -At 'destination' -Nodes 'AZL-N3'
        Get-AcrossOldSaid -Now $now | Should -BeExactly ("Its old disk files may still lie in $($script:Folder) on AZL-N3 of AZL-OLD: look there " +
            'once you have seen the VM work.')
        Get-AcrossLeftResult -Now $now -Kept @() | Should -BeLike "*; its old disk files may still lie in $($script:Folder) on AZL-N3 of AZL-OLD"
        $now.Entry.disks = @($script:Disk)
        $now.OldUse = @{ Vms = @(); Dark = @(); Held = '' }
        $now.Old = @(, @{ Path = $script:Disk; State = 'there' })
        Get-AcrossOldSaid -Now $now | Should -BeExactly ("Its old disk files are still on AZL-N3 of AZL-OLD: $($script:Disk). " +
            'No VM of AZL-OLD uses them. Delete them once you have seen the VM work.')
        Get-AcrossLeftResult -Now $now -Kept @($script:Disk) | Should -BeLike "*; its old disk files stay on AZL-N3 of AZL-OLD: $($script:Disk)"
        $now.Old = @(, @{ Path = $script:Disk; State = 'unread' })
        Get-AcrossOldSaid -Now $now | Should -BeLike "Its old disk files could not be looked at, and may still be on AZL-N3 of AZL-OLD: $($script:Disk). *"
    }

    # Given the same open move, whose copy left files in its folder, or whose VM is on no computer; When the step says what is left of it and
    # what to do, in the lines, at the VM in the list, and on the page; Then each place is named with its cluster; So that a person deletes
    # the part of the copy on the server that has it, and nothing on its namesake; As measured by the sentences.
    It 'S-ACROSS-120: each sentence on the copy of a move names the cluster that it is on' {
        $at = "$($script:Folder) on AZL-N3 of AZL-NEW"
        Get-AcrossLeftFiles -Now (New-HVTwinOpen -Of 'copy') | Should -BeExactly "a part of its copy lies in $at"
        Get-AcrossLeftFiles -Now (New-HVTwinOpen -Of 'unread') | Should -BeExactly "$at could not be looked at for a part of its copy"
        Get-AcrossLeftFiles -Now (New-HVTwinOpen -Of 'unknown' -Say 'why') | Should -BeExactly "files lie in $at, and whose they are is not known: why"
        $copy = New-HVTwinOpen -Of 'copy'
        Get-AcrossLeftGo -Scan $script:Scan -Now $copy | Should -BeExactly ("To move it now: delete the part of its copy in $at first " +
            '(its check stops a move into a folder that holds files), then mark it in the list.')
        $script:Scan.Left = @(, $copy)
        Get-AcrossLeftWarn -Scan $script:Scan -Row @{ id = $script:One } | Should -BeLike 'an earlier run began to move it to AZL-N3 of AZL-NEW on 2026-12-20*'
        $line = Get-AcrossLeftLines -Scan $script:Scan
        "$($line.Requirement)" | Should -BeLike 'The move of APP-VM-01 from AZL-N3 of AZL-OLD to AZL-N3 of AZL-NEW that began on 2026-12-20* has ended'
        $nowhere = New-HVTwinOpen -At 'unclear' -Nodes @()
        @(Get-AcrossLeftFirst -Scan $script:Scan -Now $nowhere) | Should -Be @('It was deleted, or it was moved to a place that this step does not ask. ' +
            "Its files may lie in $($script:Folder) on AZL-N3 of AZL-OLD, or in $at.")
        $twice = New-HVTwinOpen -At 'unclear' -Nodes 'AZL-N3', 'AZL-N3 of AZL-OLD'
        @(Get-AcrossLeftLook -Now $twice) | Should -Be @(
            'Look at each of them before one is started: it was to go from AZL-N3 of AZL-OLD to AZL-N3 of AZL-NEW.')
    }

    # Given a move of APP-VM-01 to AZL-N3 of AZL-NEW that was cut off while it was copied, a part of the copy in its folder there, and AZL-N3
    # of AZL-OLD down, which both clusters show as that server; When the step runs; Then the folder is looked at on the server of AZL-NEW,
    # the part of the copy is named there with its cluster, and the way to go on is said; So that a server that is down does not hide what a
    # move left on its namesake; As measured by the lines.
    It 'S-ACROSS-121: the part of a copy is found on the server that was to take the VM, and not looked for on its namesake' {
        Reset-HVTwinKnown
        Set-HVAcrossCutOff -NoFiles
        $entry = New-HVAcrossStarted
        $entry.toNode = 'AZL-N3'
        Save-HVAcrossMoves -Moves @($entry)
        $global:HVAcross.Folders["AZL-N3 $($script:Folder)"] = @('APP-VM-01.vhdx', "$($script:One).vmcx")
        $global:HVAcross.Mark = @()
        $null = Invoke-HVAcrossRun -Answers 'y'
        $text = Get-HVAcrossText
        $text | Should -Match "a part of its copy lies in $([regex]::Escape($script:Folder)) on AZL-N3 of AZL-NEW" -Because $text
        $text | Should -Match "delete the part of its copy in $([regex]::Escape($script:Folder)) on AZL-N3 of AZL-NEW first"
        $text | Should -Not -Match 'could not be looked at'
    }
}

Describe 'Step 16: a server that is another one by now' {
    # Given AZL-N3 of AZL-OLD that was proven to be a server of AZL-NEW by now; When the VMs of AZL-OLD are asked which files they use; Then
    # the two other nodes are asked, and not that server, and nothing is said to be not known; So that no VM of the new cluster is taken for one
    # that uses an old file; As measured by the servers that were asked.
    It 'S-ACROSS-122: who uses old files is asked on the nodes of that cluster alone' {
        Reset-HVTwinKnown
        $global:HVAcross.Roles['AZL-OLD'] = @{}
        $scan = @{ From = Get-AcrossCluster -Name 'AZL-OLD'; To = Get-AcrossCluster -Name 'AZL-NEW' }
        Set-AcrossNames -Scan $scan
        Set-AcrossNow -Cluster $scan.From -Other $scan.To
        $global:HVUsersOf = @()
        Mock Get-AcrossNodeVms { $global:HVUsersOf += "$Fqdn" }
        $use = Read-AcrossUsers -Cluster $scan.From -Where @{ Unasked = @(); Unread = @() } -Places @($script:Folder)
        @($global:HVUsersOf | Sort-Object) | Should -Be @('azl-n1.corp.example', 'azl-n2.corp.example')
        "$(@($use.Vms).Count) $(@($use.Dark).Count) $($use.Held)" | Should -BeExactly '0 0 '
    }

    # Given AZN-02 of AZL-NEW is down and both clusters name one service tag for it and for AZL-N2 of AZL-OLD, and AZL-N3 of AZL-OLD is down and
    # known by nothing; When the step scans; Then line X-3 stays open for AZL-N3, and says of AZN-02 which server it is by now; and Given the
    # server with that tag is paused in the other cluster, joins it, or is down there too; Then the first is a proof, and the others are none;
    # So that the proof counts whichever way a server went, and an open line hides nothing of what is known; As measured by the line and the node.
    It 'S-ACROSS-123: the proof counts in both directions, and is said in a line that stays open too' {
        Reset-HVTwin -New 'AZN-01', 'AZN-02' -OldTags @{ 'AZL-N2' = 'ABC1232' } -NewTags @{ 'AZN-02' = 'ABC1232' }
        $global:HVAcross.Mark = @()
        Set-HVAcrossState -Node 'AZN-02' -State 'Down'
        $null = Invoke-HVAcrossRun -Answers 'y'
        Get-HVAcrossText | Should -Match ('X-3 NOT CHECKED: AZL-N3 of AZL-OLD: its cluster shows it as down; ' +
            'AZN-02 of AZL-NEW: it is AZL-N2 of AZL-OLD by now: both clusters name the service tag ABC1232 for it')
        Reset-HVTwinKnown -New 'AZN-01'
        $found = foreach ($state in 'Up', 'Paused', 'Joining', 'Down') {
            $node = New-HVTwinNode 'AZL-N3' 'Down'
            Set-AcrossNow -Cluster @{ Name = 'AZL-OLD'; Address = 'AZL-OLD'; Nodes = @(, $node) } -Other @{ Name = 'AZL-NEW'; Address = 'AZL-NEW'
                Nodes = @(, (New-HVTwinNode 'AZN-01' $state)) }
            "${state}: $($node.Now)"
        }
        $found | Should -Be @('Up: AZN-01 of AZL-NEW', 'Paused: AZN-01 of AZL-NEW', 'Joining: ', 'Down: ')
    }

    # Given two clusters with a node of one name; When the step shows the nodes of both as a table; Then each stands there once, with its
    # cluster and the name that its cluster gives it; So that the table reads like the cluster manager of each; As measured by the rows.
    It 'S-ACROSS-124: the table of the nodes holds the name that each cluster gives' {
        Reset-HVTwin
        $scan = @{ From = Get-AcrossCluster -Name 'AZL-OLD'; To = Get-AcrossCluster -Name 'AZL-NEW' }
        Set-AcrossNames -Scan $scan
        @(Get-AcrossNodeRows -Scan $scan | ForEach-Object { "$($_.Cluster) $($_.Node) $($_.State)" }) | Should -Be @(
            'AZL-OLD AZL-N3 Down', 'AZL-OLD AZL-N1 Up', 'AZL-OLD AZL-N2 Up', 'AZL-NEW AZL-N3 Up')
    }
}
