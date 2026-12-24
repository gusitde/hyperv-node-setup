# Step 17 of chapter 2, task 17.1 for real: what must hold before the old cluster is given up (S-DOWN-01, S-DOWN-03, S-DOWN-14). Every run
# is task 17.1 as step 17 runs it. The stand-ins: Helpers/Extra.DownCheck.ps1 and Extra.DownCheckMocks.ps1. No test reaches a real server.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    Install-HVDownCheckStubs
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVNew', 'HVServers', 'HVServerReads', 'HVGuard', 'HVJoin', 'HVDownCheck'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 17, task 17.1: the old cluster is empty, and nobody needs it' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVDownCheck
        Install-HVDownCheckMocks
        $script:W = $global:HVDownCheck
    }

    # Given old clusters of which each has one thing wrong: a kind that cannot be read, one whose Windows was raised without the solution, a VM of the
    # customer on it, a server that does not answer; When 17.1 reads each of them; Then the step ends each time and names the
    # reason; So that a cluster is never called empty while a part of it was not seen or not understood; As measured by STOP with
    # the name of the cluster and exit code 1, the line with its reason, and no call that changes anything.
    It 'S-DOWN-01: the step ends at an old cluster when <Why>' -ForEach @(
        @{ Why = 'its kind cannot be read'; Id = 'T-1'; Result = 'NOT CHECKED'; Want = 'what kind of cluster AZL-OLD is could not be read: Access is denied'
            Do = { $script:W.Clusters['AZL-OLD'].Fails.System = 'Access is denied.' } }
        @{ Why = 'its Windows was raised and no solution is on it'; Id = 'T-1'; Result = 'MISSING'
            Want = 'AZL-N2 runs Azure Stack HCI 23H2, build 25398\.1189; .+: its Windows was raised, and no Azure Local system is on it'
            Do = { Set-HVDownCheckWindows '23H2' '25398.1189' } }
        @{ Why = 'only one server has the new Windows'; Id = 'T-1'; Result = 'MISSING'; Want = 'an upgrade of its Windows was begun and has not ended'
            Do = { Set-HVDownCheckWindows '23H2' '25398.1189' -On 'AZL-N3' } }
        @{ Why = 'it is a cluster of Windows Server'; Id = 'T-1'; Result = 'MISSING'; Want = 'Not all of that is an edition of Azure Stack HCI or Azure Local'
            Do = { $script:W.Servers['AZL-N3'].Sku = [uint32]8 } }
        @{ Why = 'its Windows and its system do not fit'; Id = 'T-1'; Result = 'NOT CHECKED'; Want = 'the two do not fit each other'
            Do = { $script:W.Clusters['AZL-OLD'].System.Version = '10.2411.3.2' } }
        @{ Why = 'a VM of the customer is on it'; Id = 'T-3'; Result = 'MISSING'; Want = '\Aon AZL-N3: ERP-APP01 \(running\)\z'
            Do = { $script:W.Servers['AZL-N3'].Vms = @(New-HVDownCheckVm 'ERP-APP01' 6) } }
        @{ Why = 'a server of it does not answer'; Id = 'T-2'; Result = 'NOT CHECKED'
            Want = 'AZL-N3 was not read \(it is down and does not answer\), and no server of AZL-NEW that was read has its service tag ABC1233'
            Do = { $script:W.Servers['AZL-N3'].On = $false; $script:W.Clusters['AZL-OLD'].Nodes['AZL-N3'].State = 'Down' } }
        @{ Why = 'the service tag of the server that is down is not in the new cluster'; Id = 'T-2'; Result = 'NOT CHECKED'
            Want = 'AZL-N1 was not read \(it is down and does not answer\), and no server of AZL-NEW that was read has its service tag ABC1231'
            Do = { $script:W.Servers['AZN-01'].Tag = 'ABC1239' } }
        @{ Why = 'the server that is in the new cluster is not down in the old one'; Id = 'T-2'; Result = 'NOT CHECKED'
            Want = 'a server of AZL-NEW has its service tag ABC1231, and AZL-OLD still shows it as Up'
            Do = { $script:W.Clusters['AZL-OLD'].Nodes['AZL-N1'].State = 'Up' } }) {
        . $Do
        $run = Invoke-HVDownCheckRun
        Assert-HVDownCheckStop -Run $run -Id $Id -Result $Result -Want $Want
        ($global:HVPrompts -join ' ') | Should -Not -Match 'the old name|name of the VM' -Because 'no typed word takes such a reason away'
    }

    # Given an old cluster of the older kind, and one that was deployed from Azure, whose first server is down because it is AZN-01 by now;
    # When 17.1 reads it; Then every line is OK and the kind is told; So that the one silence that is explained does not end the
    # step; As measured by the row, exit code 0, and what the run keeps for the tasks after this one.
    It 'S-DOWN-01: with only the server silent that is in the new cluster by now, the step goes on: <Kind>' -ForEach @(
        @{ Kind = '22H2'; Do = { }; Want = 'AZL-OLD is of the older kind, before 23H2: AZL-N2 runs Azure Stack HCI 22H2, build 20349\.2700' }
        @{ Kind = 'azure'; Want = 'AZL-OLD is an Azure Local system of version 10\.2411\.3\.2, managed from Azure'
            Do = { Set-HVDownCheckWindows '23H2' '25398.1189'; $script:W.Clusters['AZL-OLD'].System.Version = '10.2411.3.2' } }) {
        . $Do
        $run = Invoke-HVDownCheckRun
        $run.Exit | Should -Be 0
        $run.Row.Result | Should -Be 'OK'
        $run.Row.Detail | Should -Be 'AZL-OLD holds no VM; 4 of 4 VMs are found on AZL-NEW or on this server; 12 of 12 lines are OK'
        (Get-HVDownCheckLine $run 'T-1').Found | Should -Match $Want
        (Get-HVDownCheckLine $run 'T-2').Found | Should -Be ('read: AZL-N2, AZL-N3; AZL-N1 is down, and it is AZN-01 of AZL-NEW by now: ' +
            'the service tag ABC1231 was read there')
        $down = $run.Down
        @($down.Name, $down.Place, $down.Node, $down.Kind) | Should -Be @('AZL-OLD', 'OU=Old,DC=corp,DC=example', 'AZL-N2.corp.example', $Kind)
        @($down.Nodes | ForEach-Object { "$($_.Name) $($_.Fqdn) $($_.Tag) $($_.State) $($_.VMs) $($_.Read) $($_.InNew)" }) | Should -Be @(
            'AZL-N1 AZL-N1.corp.example ABC1231 Down -1 False True', 'AZL-N2 AZL-N2.corp.example ABC1232 Up 0 True False',
            'AZL-N3 AZL-N3.corp.example ABC1233 Up 0 True False')
        @($down.Vms | ForEach-Object { "$($_.Name) $($_.Where) $($_.On)" } | Sort-Object) | Should -Be @(
            'APP-VM-01 new AZN-01', 'APP-VM-02 new AZN-01', 'APP-VM-03 loaner HV-NODE-01', 'PAYROLL-01 new AZN-01')
        $down.New.Name | Should -Be 'AZL-NEW'
        @($down.New.Lines).Count | Should -Be 6
        @($global:HVConsole -split "`r?`n" | Where-Object { $_.Length -gt 104 -and $_ -notmatch 'checked: ' }) | Should -BeNullOrEmpty
        @(Get-HVChangeCalls) | Should -BeNullOrEmpty
    }

    # Given a VM that a move record and the scan name, and that is on no server; When 17.1 has asked every place; Then the VM is named with the lists that
    # know it and the step ends, until its name is typed; So that no VM is lost because a record said that it had moved; As
    # measured by the name in the output, by a wrong word that leaves the stop, and by the row and Given after the right one.
    It 'S-DOWN-03: a VM that is found nowhere ends the step until its name is typed' {
        $script:W.Servers['AZN-01'].Vms = @($script:W.Servers['AZN-01'].Vms | Where-Object { $_.Name -ne 'PAYROLL-01' })
        $run = Invoke-HVDownCheckRun -Answers '', 'PAYROLL'
        Assert-HVDownCheckStop -Run $run -Id 'T-5' -Result 'MISSING' -Want ('\APAYROLL-01 is found nowhere by its id 44444444-4444-4444-8444-444444444444 ' +
            '\(named by the scan of step 3, the record of step 16; step 16 moved it, or began to, from AZL-N2 to AZN-01\)\z')
        $global:HVPrompts[1] | Should -Be '  Type the name of the VM (PAYROLL-01) to do it (anything else: not done)'
        Get-HVDownCheckSaid | Should -Match 'It is not on this server, not on AZL-NEW and not on AZL-OLD\.'
        $run.Down.Given.Count | Should -Be 0
        $run = Invoke-HVDownCheckRun -Answers '', 'payroll-01'
        $run.Exit | Should -Be 0
        $run.Row.Detail | Should -Be ('AZL-OLD holds no VM; 3 of 4 VMs are found on AZL-NEW or on this server, 1 given up by name; ' +
            '12 of 12 lines are OK')
        (Get-HVDownCheckLine $run 'T-5').Found | Should -Match ('\A3 of 4 VM\(s\) are found: .+; PAYROLL-01 was given up by .+, ' +
            '20\d\d-\d\d-\d\dT\d\d:\d\d:\d\dZ\z')
        @($run.Down.Given.Keys) | Should -Be @('PAYROLL-01')
        @($run.Down.Vms | Where-Object { $_.Name -eq 'PAYROLL-01' })[0].Where | Should -Be 'given up'
    }

    # Given a VM that is not found while one server of the old cluster refuses the session; When 17.1 looks for it; Then it is not called nowhere,
    # and nobody is asked to give it up; So that a place that could not be asked never passes for an empty one; As measured by
    # NOT CHECKED with the name and the reason, and by the one question of the run.
    It 'S-DOWN-03: a VM that is not found while a place cannot be asked reads NOT CHECKED' {
        $script:W.Servers['AZN-01'].Vms = @($script:W.Servers['AZN-01'].Vms | Where-Object { $_.Name -ne 'PAYROLL-01' })
        $script:W.Servers['AZL-N3'].Fails.server = 'Access is denied.'
        $run = Invoke-HVDownCheckRun
        Assert-HVDownCheckStop -Run $run -Id 'T-5' -Result 'NOT CHECKED' -Want ('\Anot found, and not every place could be asked ' +
            '\(AZL-N3 was not read \(Access is denied\)\): PAYROLL-01\z')
        $global:HVPrompts.Count | Should -Be 1
        @($run.Down.Vms | Where-Object { $_.Name -eq 'PAYROLL-01' })[0].Where | Should -Be ''
    }

    # Given a move of either record that began and did not end; When 17.1 reads the records; Then the move is named with its VM and the step ends;
    # So that nothing is erased while a VM is half here and half there; As measured by line T-6 and the exit code.
    It 'S-DOWN-03: a move that has not ended ends the step: <Why>' -ForEach @(
        @{ Why = 'step 16 says started'; Want = 'step 16 has not ended the move of PAYROLL-01 from AZL-N2 to AZN-01, begun 2026-12-21T09:00:00Z'
            Do = { Set-HVDownCheckMoves -Moves (New-HVDownCheckMove 'PAYROLL-01' 4 -Result 'started') } }
        @{ Why = 'step 5 removed the role, and no more'; Want = "step 5 has not ended the move of APP-VM-03 from AZL-N2 to HV-NODE-01, .+'role removed'"
            Do = { $null = Set-HVMoveProof -NoProof -Moves @(New-HVCatchUpMove 'APP-VM-03' '33333333-3333-4333-8333-333333333333' -Result 'role removed') } }) {
        . $Do
        Assert-HVDownCheckStop -Run (Invoke-HVDownCheckRun) -Id 'T-6' -Result 'MISSING' -Want $Want
    }

    # Given a scan that is younger than the first move, or holds fewer servers than the old cluster has; When 17.1 judges it; Then the scan is
    # named with its date and its servers and the step ends, and with the names from before the first move in a file the next run goes on and
    # looks for each of them; So that a VM which left before the scan is not forgotten; As measured by line T-9, and by a VM of the file
    # that no other list names: found nowhere, it ends the step in T-5.
    It 'S-DOWN-03: a scan that does not count is named, and a file of earlier names takes its place: <Why>' -ForEach @(
        @{ Why = 'it is younger than the first move'; Do = { Set-HVDownCheckScan -At '2026-12-22 08:00 UTC+01:00' }
            Want = 'the scan of 2026-12-22 08:00 UTC\+01:00 holds the VMs of AZL-N1, AZL-N2, AZL-N3, and it is not older than the first move' }
        @{ Why = 'it holds fewer servers'; Do = { Set-HVDownCheckScan -Nodes 'AZL-N2', 'AZL-N3' }
            Want = 'the scan of 2026-12-19 18:00 UTC\+01:00 holds the VMs of AZL-N2, AZL-N3, and not those of AZL-N1' }
        @{ Why = 'there is none'; Do = { [System.IO.File]::Delete((Join-Path (Get-HVFolder) 'HyperV-Node.scan.json')) }
            Want = 'there is no scan of AZL-OLD from step 3' }) {
        . $Do
        Assert-HVDownCheckStop -Run (Invoke-HVDownCheckRun) -Id 'T-9' -Result 'MISSING' -Want $Want
        Get-HVDownCheckSaid | Should -Match 'Write the names of all VMs that AZL-OLD had before the first move into .+HyperV-Node\.vms-before\.txt, one '
        Set-HVDownCheckNames 'APP-VM-01', 'APP-VM-03', 'PAYROLL-01'
        Assert-HVDownCheckStop -Run (Invoke-HVDownCheckRun) -Id 'T-9' -Result 'MISSING' -Want 'does not name every VM that left AZL-OLD: APP-VM-02\z'
        Set-HVDownCheckNames 'app-vm-01', 'APP-VM-02', 'APP-VM-03', '', 'PAYROLL-01 '
        $run = Invoke-HVDownCheckRun
        $run.Row.Detail | Should -Be 'AZL-OLD holds no VM; 4 of 4 VMs are found on AZL-NEW or on this server; 12 of 12 lines are OK'
        $said = 'names 4 VM\(s\) from before the first move\. That these are all is the word of a person\. The scan does not count: '
        (Get-HVDownCheckLine $run 'T-9').Found | Should -Match "$said$Want"
        Set-HVDownCheckNames 'APP-VM-01', 'APP-VM-02', 'APP-VM-03', 'PAYROLL-01', 'ERP-APP01'
        $lost = '\AERP-APP01 is found nowhere \(named by the file of earlier names\)\z'
        Assert-HVDownCheckStop -Run (Invoke-HVDownCheckRun) -Id 'T-5' -Result 'MISSING' -Want $lost
    }

    # Given that every VM is found, and one of them has a file on the old cluster, or one that nobody can follow; When 17.1 reads the paths of every
    # VM; Then the step ends and names the VM and the path; So that no running VM loses a disk with the old cluster; As
    # measured by STOP with both, for a disk under another, a checkpoint, an image in a drive and a configuration, on the new cluster and on
    # this server; MISSING for a path that is known to be wrong, NOT CHECKED for one that cannot be judged.
    It 'S-DOWN-14: a VM that still needs a file elsewhere ends the step: <Why>' -ForEach @(
        @{ Why = 'the disk under its disk'; Result = 'MISSING'; Want = 'APP-VM-01 on AZN-01: the disk under a disk of it .+\\base\.vhdx: it lies on no volume'
            Do = { $script:W.Parents[$One.Disks[0].Path] = 'C:\ClusterStorage\OldVolume_1\Base\base.vhdx' } }
        @{ Why = 'a checkpoint'; Result = 'MISSING'; Want = 'the disk under a disk of a checkpoint of it \\\\AZL-N2\\c\$\\a\.vhdx: it lies on AZL-OLD'
            Do = { $One.Shots = @((New-HVDownCheckVm 'APP-VM-01' 1)); $One.Shots[0].Disks[0].Path = 'C:\ClusterStorage\UserStorage_1\s.avhdx'
                $script:W.Parents['C:\ClusterStorage\UserStorage_1\s.avhdx'] = '\\AZL-N2\c$\a.vhdx' } }
        @{ Why = 'an image by an address'; Result = 'MISSING'; Want = 'the image in its DVD drive \\\\10\.10\.50\.23\\iso\\w\.iso: it lies on AZL-OLD'
            Do = { $One.Dvds = @([pscustomobject]@{ Path = '\\10.10.50.23\iso\w.iso'; DvdMediaType = 'ISO' }) } }
        @{ Why = 'its configuration'; Result = 'MISSING'; Want = 'APP-VM-01 on AZN-01: its configuration C:\\VMs\\APP-VM-01: it lies on no volume of AZL-NEW'
            Do = { $One.ConfigurationLocation = 'C:\VMs\APP-VM-01' } }
        @{ Why = 'a drive of a share'; Result = 'MISSING'; Want = 'APP-VM-03 on HV-NODE-01: a disk of it Z:\\b\.vhdx: Z: is no drive of this server itself'
            Do = { $Two.Disks[0].Path = 'Z:\b.vhdx' } }
        @{ Why = 'any other share'; Result = 'NOT CHECKED'; Want = 'a disk of it \\\\nas-01\\v\\b\.vhdx: it lies on a share of nas-01, and whose files these'
            Do = { $Two.Disks[0].Path = '\\nas-01\v\b.vhdx' } }
        @{ Why = 'a disk that cannot be read'; Result = 'NOT CHECKED'; Want = 'whether it stands on another disk could not be read \(The file is in use\)'
            Do = { $script:W.Bad[$One.Disks[0].Path] = 'The file is in use.' } }
        @{ Why = 'a disk without a file'; Result = 'NOT CHECKED'; Want = 'APP-VM-01 on AZN-01, not read: a disk of it: it is the disk 7 of the server itself'
            Do = { $One.Disks = @([pscustomobject]@{ Path = 'Disk 7'; DiskNumber = 7 }) } }
        @{ Why = 'a folder that is a link'; Result = 'NOT CHECKED'; Want = 'it lies behind the link V:\\VMs, and where that leads was not followed'
            Do = { $script:W.Links['V:\VMs'] = 'Junction' } }
        @{ Why = 'a drive that comes over the network'; Result = 'NOT CHECKED'; Want = 'V: is reached over the network \(iSCSI\)'
            Do = { $script:W.Servers['HV-NODE-01'].Drives.V = 'iSCSI' } }) {
        $One = $script:W.Servers['AZN-01'].Vms[0]
        $Two = $script:W.Servers['HV-NODE-01'].Vms[0]
        . $Do
        Assert-HVDownCheckStop -Run (Invoke-HVDownCheckRun) -Id 'T-7' -Result $Result -Want $Want
    }

    # Given VMs with a checkpoint, a disk that stands on another, an image in a drive and folders with odd names, all on volumes of the new cluster or on
    # drives of this server; When 17.1 reads the paths; Then nothing holds the step back; So that nobody learns to pass over a line that cries for
    # nothing; As measured by line T-7 and the row OK.
    It 'S-DOWN-14: files that all lie on the new cluster or on this server are OK' {
        $one = $script:W.Servers['AZN-01'].Vms[0]
        $two = $script:W.Servers['HV-NODE-01'].Vms[0]
        $one.Shots = @((New-HVDownCheckVm 'APP-VM-01' 1))
        $one.Shots[0].Disks[0].Path = '\\?\C:\ClusterStorage\UserStorage_1\two  spaces [1]\s.avhdx'
        $script:W.Parents['C:\ClusterStorage\UserStorage_1\two  spaces [1]\s.avhdx'] = 'c:\clusterstorage\userstorage_1\Base\base.vhdx'
        $one.Dvds = @([pscustomobject]@{ Path = ''; DvdMediaType = 'None' }, [pscustomobject]@{ Path = 'D:'; DvdMediaType = 'PassThrough' })
        $two.Dvds = @([pscustomobject]@{ Path = 'V:\ISO\azl-ab.iso'; DvdMediaType = 'ISO' })
        $two.Disks[0].Path = 'C:\root.vhdx'
        $run = Invoke-HVDownCheckRun
        $run.Row.Result | Should -Be 'OK'
        (Get-HVDownCheckLine $run 'T-7').Found | Should -Be ('5 VM(s) on AZL-NEW and on this server were read, with every disk, checkpoint and image: ' +
            'all lie on volumes of AZL-NEW or on drives of this server')
        $paths = @($run.Down.Vms | Where-Object { $_.Name -eq 'APP-VM-01' })[0].Paths
        $paths | Should -Contain 'C:\ClusterStorage\UserStorage_1\two  spaces [1]\s.avhdx'
        $paths | Should -Contain 'c:\clusterstorage\userstorage_1\Base\base.vhdx'
    }

    # Given a file of the old cluster that a computer outside it has open; When 17.1 reads what is open there; Then the step ends and names the
    # computer, the account and the file; So that nobody works on a file that is erased; As measured by STOP and line T-8.
    It 'S-DOWN-14: a file that a computer outside the old cluster has open ends the step' {
        $file = @{ Path = 'C:\ClusterStorage\OldVolume_1\ISO\w.iso'; ClientComputerName = '10.10.50.77'; ClientUserName = 'CORP\bob' }
        $script:W.Servers['AZL-N3'].Files = @($file)
        Assert-HVDownCheckStop -Run (Invoke-HVDownCheckRun) -Id 'T-8' -Result 'MISSING' `
            -Want '\A10\.10\.50\.77 \(CORP\\bob\) has open on AZL-N3: 1 file\(s\): C:\\ClusterStorage\\OldVolume_1\\ISO\\w\.iso\z'
    }
}
