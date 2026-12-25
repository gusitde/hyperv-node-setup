# Step 16 of chapter 2 for real, part 16 (S-ACROSS-74, -78, -80 and -82): whose files lie in a folder, from the fourth review of
# 23 December 2026. Files that were the disks of a VM were called the part of a copy that may be deleted, for only the folder of
# the VM's configuration was looked at. The stand-ins: Helpers/Extra.Across.ps1 and Extra.AcrossCut.ps1. Fictional names only.
# ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Folder = 'C:\ClusterStorage\UserStorage_1\APP-VM-01'
    $script:In = [regex]::Escape($script:Folder)
    $script:Disk = "$script:Folder\Virtual Hard Disks\APP-VM-01.vhdx"
    $script:Began = 'An earlier run began to move APP-VM-01 from AZL-N1 to AZN-01 on 2026-12-20T10:00:00Z and did not end\.'
    function script:Reset-Across { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks }
    # Another VM of one of the two clusters, off, with its configuration in a folder of its own, one disk, and what that stands on.
    function script:Add-AcrossOther {
        param([string]$Name, [string]$On, [string]$Path, [string[]]$Parents = @())
        $row = New-HVAcrossRow -Name $Name -Id '99999999-9999-4999-8999-999999999999' -On $On -State 'Off' -Clustered $false
        $row.path = "C:\ClusterStorage\UserStorage_1\Configurations\$Name"
        $row.files = @(@{ Path = $Path; Parents = @($Parents) })
        $global:HVAcross.Rows += $row
    }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: whose the files in the folder of a copy are' {
    BeforeEach { Reset-Across }

    # Given somebody made a new VM from the disk in the folder of a copy that was cut off, or a disk of another VM stands on that
    # disk; When the step scans, and When it checks APP-VM-01; Then both say that the files belong to that VM, and that another
    # volume is to be chosen; none calls them a part of the copy, or says that they may be deleted; and Given APP-VM-01 itself is
    # in the new cluster with its disk there and its configuration in another folder; Then nothing is left of its move; So that
    # nobody deletes the disks of a VM on the word of the wizard; As measured by the lines.
    It 'S-ACROSS-74: the files of a VM are its files, whatever folder they lie in' {
        $lost = 'part of its copy|delete the part|delete them there|delete only'
        foreach ($case in 'disk', 'parent') {
            Reset-Across
            Set-HVAcrossCutOff
            if ($case -eq 'disk') { Add-AcrossOther -Name 'APP-VM-01-NEW' -On 'AZN-01' -Path $script:Disk.ToUpperInvariant() }
            if ($case -eq 'parent') { Add-AcrossOther -Name 'APP-VM-01-NEW' -On 'AZN-01' -Path 'C:\ClusterStorage\UserStorage_1\n.avhdx' -Parents $script:Disk }
            $null = Invoke-HVAcrossRun -Answers '', 'y', 'n'
            $text = Get-HVAcrossText
            $text | Should -Match "INFO The files in $script:In belong to APP-VM-01-NEW on AZN-01: they are no part of a copy\." -Because $case
            $text | Should -Match ("INFO To move it now: choose another volume in task 16\.2 than that of $script:In \(its check stops a move into a folder " +
                'that holds files\), then mark it in the list\.') -Because $case
            $text | Should -Match ('WARN Stops the move: the folder for it on AZN-01 is there already and holds files: APP-VM-01\.vhdx, [^ ]*\.vmcx\. They ' +
                'belong to APP-VM-01-NEW on AZN-01: delete nothing there, and choose another volume in task 16\.2') -Because $case
            $text | Should -Not -Match $lost -Because $case
        }
        Reset-Across
        Set-HVAcrossCutOff
        $global:HVAcross.Mark = @()
        $row = $global:HVAcross.Rows[0]
        $row.computer = 'AZN-01'; $row.path = 'C:\ClusterStorage\UserStorage_2\APP-VM-01'
        $row.state = 'Running'; $row.running = $true; $row.clustered = $true
        $global:HVAcross.Roles['AZL-NEW'] = @{ $script:One = 'APP-VM-01' }
        $null = Invoke-HVAcrossRun
        Get-HVAcrossText | Should -Match "WARN $script:Began It is on AZN-01 now, and nothing else of that move is left: its entry in the record is closed"
        Get-HVAcrossText | Should -Not -Match $lost
    }

    # Given a move of APP-VM-01 was cut off, a later run moved it back and kept its old disk files in that folder; When the step
    # scans, and When it checks APP-VM-01 for its next move; Then the scan does not call these files a part of a copy, and the
    # check says that an earlier move kept them there; So that old files are known for what they are; As measured by the lines.
    It 'S-ACROSS-78: old disk files that a later move kept are no part of a copy' {
        Set-HVAcrossCutOff
        $back = New-HVAcrossStarted -StartedAt '2026-12-21T10:00:00Z' -EndedAt '2026-12-21T11:00:00Z' -Kept $script:Disk -Result 'moved by copy'
        $back.fromCluster = 'AZL-NEW'; $back.fromNode = 'AZN-01'; $back.toCluster = 'AZL-OLD'; $back.toNode = 'AZL-N1'
        Save-HVAcrossMoves -Moves @((New-HVAcrossStarted), $back)
        $row = $global:HVAcross.Rows[0]
        $row.state = 'Running'; $row.running = $true; $row.clustered = $true
        $global:HVAcross.Roles['AZL-OLD'][$script:One] = 'APP-VM-01'
        $global:HVAcross.Folders["AZN-01 $script:Folder"] = @('APP-VM-01.vhdx')
        $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'n'
        Get-HVAcrossText | Should -Match "WARN $script:Began It is on AZL-N1 now, and nothing of that move is left: its entry in the record is closed"
        Get-HVAcrossText | Should -Match ('Stops the move: the folder for it on AZN-01 is there already and holds files: APP-VM-01\.vhdx\. They are old ' +
            'disk files that an earlier move of it kept there: delete them there, then run this step again')
        Get-HVAcrossText | Should -Not -Match 'part of its copy'
    }

    # Given a disk of a VM of the old cluster stands on an old disk file of APP-VM-01, or a node of that cluster does not say
    # which VMs it has; When APP-VM-01 has moved; Then task V.7 is left out and names that VM, or its question names that node;
    # and with neither, the file is deleted after the typed yes; So that the move of one VM does not take the disk of another;
    # As measured by the line, the text of the question and the changes.
    It 'S-ACROSS-80: an old disk file that another VM still uses is not deleted' {
        foreach ($case in 'used', 'silent', 'free') {
            Reset-Across
            if ($case -eq 'used') { Add-AcrossOther -Name 'APP-VM-03' -On 'AZL-N2' -Path 'C:\ClusterStorage\UserStorage_1\d.avhdx' -Parents $script:Disk }
            if ($case -eq 'silent') { Set-HVAcrossState -Node 'AZL-N2' -State 'Paused'; $global:HVAcross.Mute = @('AZL-N2') }
            $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
            $left = 'INFO V\.7 The old disk files: not done, APP-VM-03 on AZL-N2 still uses one of them: the old disk files stay on AZL-N1'
            ((Get-HVAcrossText) -match $left) | Should -Be ($case -eq 'used') -Because $case
            $risk = 'AZL-N2 did not say which VMs it has \(its cluster shows it as paused\): a VM there may still use these files\.'
            ((Get-HVAcrossAsked) -match $risk) | Should -Be ($case -eq 'silent') -Because $case
            @($global:HVAcross.Calls | Where-Object { $_ -like 'delete *' }).Count | Should -Be ([int]($case -ne 'used')) -Because $case
            ((Get-HVAcrossResults) -match "its old disk files stay on AZL-N1: $([regex]::Escape($script:Disk))") | Should -Be ($case -eq 'used') -Because $case
        }
    }
}

Describe 'Step 16: the reads behind these lines' {
    BeforeEach { Reset-HV; Install-HVMocks; Set-HVAcross }

    # Given a node with a VM, a node that does not answer, and a node that was not asked for the VM; When it is read who uses a
    # folder; Then the VM is read with its folder, the places of its checkpoints and of its paging file, its disks and what these
    # stand on, and a disk that only a checkpoint holds; a path counts as in the folder whatever its letters, and a folder
    # whose name only begins alike does not; and the
    # two other nodes are said to be unknown, each with its reason; So that a file is free only when it is known to be; As
    # measured by what the reads return.
    It 'S-ACROSS-82: who uses a folder is read from every VM of every node, and a node that does not say it is named' {
        Mock Get-VM {
            if ($ComputerName -ne 'azn-01.corp.example') { throw 'The RPC server is unavailable.' }
            [pscustomobject]@{ VMId = [guid]'11111111-1111-4111-8111-111111111111'; Name = 'APP-VM-01'; Path = 'C:\V\APP-VM-01'
                SnapshotFileLocation = 'C:\V\Checkpoints'; SmartPagingFilePath = 'C:\V\Paging' }
        }
        Mock Get-MoveDiskFiles { @{ Path = 'C:\V\Disks\a.avhdx'; Parents = @('C:\V\Base\a.vhdx') } }
        Mock Get-VMSnapshot { [pscustomobject]@{ Name = 'before the update' } }
        Mock Get-VMHardDiskDrive { [pscustomobject]@{ Path = 'C:\V\Old\b.vhdx' } } -ParameterFilter { $VMSnapshot }
        Mock Get-VHD { [pscustomobject]@{ Path = $Path; ParentPath = '' } }
        $vm = @(Get-AcrossNodeVms -Fqdn 'azn-01.corp.example')
        $vm.Count | Should -Be 1
        $vm[0].Id | Should -BeExactly $script:One
        $vm[0].Paths | Should -Be @('C:\V\APP-VM-01', 'C:\V\Checkpoints', 'C:\V\Paging', 'C:\V\Disks\a.avhdx', 'C:\V\Base\a.vhdx',
            'C:\V\Old\b.vhdx')
        $nodes = @('AZN-01', 'AZN-02', 'AZN-03' | ForEach-Object { @{ Name = $_; Fqdn = "$($_.ToLowerInvariant()).corp.example" } })
        $where = @{ Unread = @(); Unasked = @(@{ Name = 'AZN-03'; Why = 'its cluster shows it as down' }); Held = @() }
        foreach ($place in 'c:\v\base\', 'C:\V\Disks', 'C:\V\checkpoints', 'C:\V\Paging', 'C:\V\APP-VM-01', 'C:\V\Base\a.vhdx', 'C:\V\Old') {
            $use = Read-AcrossUsers -Cluster @{ Nodes = $nodes } -Where $where -Places $place
            "$($use.Vms.Name) on $($use.Vms.On)" | Should -BeExactly 'APP-VM-01 on AZN-01' -Because $place
        }
        foreach ($place in 'C:\V\Bas', 'C:\V\APP-VM-01-NEW', 'C:\W') {
            $use = Read-AcrossUsers -Cluster @{ Nodes = $nodes } -Where $where -Places $place
            $use.Vms.Count | Should -Be 0 -Because $place
            $use.Dark | Should -Be @('the VMs of AZN-02 could not be read (The RPC server is unavailable)',
                'AZN-03 did not say which VMs it has (its cluster shows it as down)')
        }
        Should -Invoke Get-VM -Times 0 -Exactly -ParameterFilter { $ComputerName -eq 'azn-03.corp.example' }
    }

    # Given one node that is up again since the scan, one that is as it was, and a cluster that does not answer now; When the states
    # are read again; Then only the first node is read anew, the others keep what was read, and nothing fails; So that a node is
    # asked as soon as it can answer; As measured by the nodes afterwards and the reads.
    It 'S-ACROSS-83: a node whose state has changed is read anew, and only that one' {
        $node = { param($name, $state) @{ Name = $name; Fqdn = "$($name.ToLowerInvariant()).corp.example"; State = $state; Why = 'as at the scan' } }
        $scan = @{ From = @{ Address = 'AZL-OLD'; Nodes = @((& $node 'AZL-N1' 'Down'), (& $node 'AZL-N2' 'Up')) }
            To = @{ Address = 'azn-01.corp.example'; Nodes = @(, (& $node 'AZN-01' 'Up')) } }
        Mock Get-ClusterNode {
            if ($Cluster -ne 'AZL-OLD') { throw 'The cluster does not answer.' }
            foreach ($name in 'AZL-N1', 'AZL-N2') { [pscustomobject]@{ Name = $name; State = 'Up' } }
        }
        Mock Get-NodeFacts { @{ Known = $true; Error = '' } }
        Mock Test-TcpPort { $true }
        Read-AcrossStates -Scan $scan
        @($scan.From.Nodes | ForEach-Object { "$($_.Name) $($_.State) '$($_.Why)'" }) | Should -Be @("AZL-N1 Up ''", "AZL-N2 Up 'as at the scan'")
        "$($scan.To.Nodes[0].State) $($scan.To.Nodes[0].Why)" | Should -BeExactly 'Up as at the scan'
        Should -Invoke Get-NodeFacts -Times 1 -Exactly
    }
}
