# Step 17 of chapter 2, task 17.1 for real: what its scripts read on a server, with the forms that the commands of Windows give (S-DOWN-37). A
# script runs here as on one of the servers of the stand-in world, and its answer travels as between two computers. The stand-ins:
# Helpers/Extra.DownCheck.ps1 and Extra.DownCheckMocks.ps1. No test reaches a real server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    Install-HVDownCheckStubs
    # The paths of the first VM of a server as text: what lies there, the path, why it is not known, and whether it is only a setting.
    function script:Get-PathsRead {
        param([string]$Server)
        $answer = Invoke-HVDownCheckOn -Server $Server -Script $script:DownCheckVmRead
        @(@($answer.Vms)[0].Paths | ForEach-Object { "$($_.Kind) | $($_.Path) | $($_.Why) | $($_.Setting)" })
    }
}
AfterAll {
    $names = 'HVWho', 'HVIdrac', 'HVInstall', 'HVNew', 'HVServers', 'HVServerReads', 'HVGuard', 'HVJoin', 'HVDownCheck'
    Remove-Variable -Name $names -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

# Given the commands of Windows with the forms that they really have: a word with a number behind it, a kind without a word, addresses in brackets, checkpoints,
# disks of the server itself, links, a part that fails; When the scripts of 17.1 run on a server; Then each value arrives as the lines need
# it, and a part that failed stands with its reason; So that the stand-in world of the other tests does not hide a wrong read; As measured by
# what each script gives back.
Describe 'Step 17, task 17.1: what is read on a server' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVDownCheck
        Install-HVDownCheckMocks
        $script:W = $global:HVDownCheck
    }

    It 'S-DOWN-37: a cluster names its roles by word and number, its VMs with their ids, and its volumes' {
        $old = $script:W.Clusters['AZL-OLD']
        $old.Roles = @(@('FS-01', 'FileServer', 'AZL-N3'), @('Something', '121', 'AZL-N2'))
        $old.Stopped = @(@{ Name = 'PAYROLL-01'; Number = 4; On = 'AZL-N2'; State = 'Offline' })
        $answer = Invoke-HVDownCheckOn -Server 'AZL-N2' -Script $script:DownCheckClusterRead
        @($answer.Roles | ForEach-Object { "$($_.Name) $($_.Kind) $($_.Number) $($_.State) $($_.Owner)" }) | Should -Be @('FS-01 FileServer 100 Online AZL-N3',
            'Something 121 121 Online AZL-N2', 'PAYROLL-01 VirtualMachine 111 Offline AZL-N2')
        @($answer.Vms | ForEach-Object { "$($_.Id) $($_.Role) $($_.State)" }) | Should -Be @('44444444-4444-4444-8444-444444444444 PAYROLL-01 Offline')
        @($answer.Volumes) | Should -Be @('C:\ClusterStorage\OldVolume_1')
    }

    # Which kinds of a role are a part of the cluster itself: by their number, and by the word where an older Windows gives no number.
    It 'S-DOWN-37: a role is one of the cluster itself by its kind, and by its name only as a service: <Name> <Kind>' -ForEach @(
        @{ Name = 'Cluster Group'; Kind = 'Cluster'; Number = 1; Own = $true }
        @{ Name = 'Cluster Group'; Kind = 'Cluster'; Number = 0; Own = $true }
        @{ Name = 'Available Storage'; Kind = 'AvailableStorage'; Number = 2; Own = $true }
        @{ Name = 'any'; Kind = '124'; Number = 124; Own = $true }
        @{ Name = 'SDDC Group'; Kind = 'Unknown'; Number = 9999; Own = $true }
        @{ Name = 'Azure Local Agent Service'; Kind = 'GenericService'; Number = 108; Own = $true }
        @{ Name = 'Azure Stack HCI Files'; Kind = 'FileServer'; Number = 100; Own = $false }
        @{ Name = 'My Cloud Management'; Kind = 'Unknown'; Number = 9999; Own = $false }
        @{ Name = 'Cloud Management 2'; Kind = 'GenericService'; Number = 108; Own = $false }
        @{ Name = 'Storage of S2D'; Kind = 'InfrastructureFileServer'; Number = 122; Own = $false }
        @{ Name = 'FS-01'; Kind = 'FileServer'; Number = 0; Own = $false }) {
        Test-DownCheckOwnRole -Role @{ Name = $Name; Kind = $Kind; Number = $Number } | Should -Be $Own
    }

    It 'S-DOWN-37: an old server says who it is, what runs on it, and who is connected' {
        $two = $script:W.Servers['AZL-N2']
        $two.Vms = @(New-HVDownCheckVm 'ERP-APP01' 6 -State 'Saved')
        $two.Sessions = @(@{ ClientComputerName = '[fe80::23]'; ClientUserName = 'CORP\AZL-N3$'; NumOpens = [uint64]2 })
        $two.Files = @(@{ Path = 'C:\S\a.log'; ClientComputerName = '[fe80::23]'; ClientUserName = 'CORP\AZL-N3$' })
        $answer = Invoke-HVDownCheckOn -Server 'AZL-N2' -Script $script:DownCheckServerRead
        "$($answer.Name) $($answer.Cluster) $($answer.Tag) $($answer.Windows) $($answer.Build) $($answer.Sku)" | Should -Be ('AZL-N2 AZL-OLD ABC1232 ' +
            'Azure Stack HCI 22H2 20349.2700 406')
        @($answer.Vms | ForEach-Object { "$($_.Id) $($_.Name) $($_.State)" }) | Should -Be @('66666666-6666-4666-8666-666666666666 ERP-APP01 Saved')
        @($answer.Addresses) | Should -Be @('10.10.50.22', 'fe80::22%4', '127.0.0.1', '::1')
        @($answer.Sessions | ForEach-Object { "$($_.From) $($_.Account) $($_.Opens)" }) | Should -Be @('[fe80::23] CORP\AZL-N3$ 2')
        @($answer.Files | ForEach-Object { "$($_.Path) $($_.From) $($_.Account)" }) | Should -Be @('C:\S\a.log [fe80::23] CORP\AZL-N3$')
        $answer.Problems.Count | Should -Be 0
    }

    It 'S-DOWN-37: a part of an old server that cannot be read stands with its reason: <Why>' -ForEach @(
        @{ Why = 'its VMs'; Do = { $Two.Fails['Get-VM'] = "Access is denied.`r`nmore" }; Part = 'Vms'; Want = 'Access is denied' }
        @{ Why = 'its sessions'; Do = { $Two.Fails['Get-SmbSession'] = 'Access is denied.' }; Part = 'Shares'; Want = 'Access is denied' }
        @{ Why = 'its addresses'; Do = { $Two.Fails['Get-NetIPAddress'] = 'No.' }; Part = 'Shares'; Want = 'No' }
        @{ Why = 'Hyper-V without its commands'; Do = { $Two.NoHyperV = 'role' }; Part = 'Vms'
            Want = 'it has Hyper-V, and no commands of Hyper-V to read its VMs with' }
        @{ Why = 'nothing, for it has no Hyper-V'; Do = { $Two.NoHyperV = $true }; Part = 'Vms'; Want = '' }) {
        $Two = $script:W.Servers['AZL-N2']
        . $Do
        $answer = Invoke-HVDownCheckOn -Server 'AZL-N2' -Script $script:DownCheckServerRead
        "$($answer.Problems[$Part])" | Should -Be $Want
        $answer.Problems.Count | Should -Be ([int][bool]$Want)
        $answer.Tag | Should -Be 'ABC1232'
    }

    It 'S-DOWN-37: every path of a VM is read: folders, disks, the disks under them, images, and what each checkpoint has' {
        $vm = New-HVDownCheckVm 'APP-VM-07' 7
        $vm.Generation = 1
        $vm.CheckpointFileLocation = 'D:\Shots'; $vm.SnapshotFileLocation = 'D:\Shots'; $vm.SmartPagingFilePath = 'D:\Paging'
        $vm.Disks = @([pscustomobject]@{ Path = 'C:\ClusterStorage\A\two.avhdx'; DiskNumber = $null }, [pscustomobject]@{ Path = 'Disk 3'; DiskNumber = 3 },
            [pscustomobject]@{ Path = ''; DiskNumber = $null })
        $script:W.Parents['C:\ClusterStorage\A\two.avhdx'] = 'C:\ClusterStorage\A\one.vhdx'
        $script:W.Parents['C:\ClusterStorage\A\one.vhdx'] = '\\AZL-N2\c$\base.vhdx'
        $vm.Dvds = @([pscustomobject]@{ Path = 'D:'; DvdMediaType = 'PassThrough' }, [pscustomobject]@{ Path = 'D:\i.iso'; DvdMediaType = 'ISO' })
        $vm.Floppies = @([pscustomobject]@{ Path = 'D:\f.vfd' }, [pscustomobject]@{ Path = $null })
        $script:W.Servers['AZN-01'].Vms = @($vm)
        $own = @("its configuration | C:\ClusterStorage\UserStorage_1\APP-VM-07 |  | False", 'its checkpoints | D:\Shots |  | True',
            'its paging file | D:\Paging |  | True')
        $drives = @('a disk of it | C:\ClusterStorage\A\two.avhdx |  | False', 'the disk under a disk of it | C:\ClusterStorage\A\one.vhdx |  | False',
            'the disk under a disk of it | \\AZL-N2\c$\base.vhdx |  | False', 'a disk of it |  | it is the disk 3 of the server itself, and no file | False',
            'a disk of it |  | it names no file | False', 'the image in its DVD drive | D:\i.iso |  | False',
            'the image in its floppy drive | D:\f.vfd |  | False')
        Get-PathsRead 'AZN-01' | Should -Be ($own + $drives)
        $vm.Generation = 2
        $vm.Shots = @((New-HVDownCheckVm 'before' 8 'D:\Shots'))
        $all = @(Get-PathsRead 'AZN-01')
        $all | Should -Contain 'its checkpoints | D:\Shots |  | False'
        $all | Should -Contain 'its configuration | D:\Shots\before |  | False'
        $all | Should -Contain 'a disk of a checkpoint of it | D:\Shots\before\Virtual Hard Disks\before.vhdx |  | False'
        @($all | Where-Object { $_ -match 'floppy' }) | Should -BeNullOrEmpty -Because 'only a VM of generation 1 has such a drive'
    }

    It 'S-DOWN-37: a path that nobody can follow says why: <Why>' -ForEach @(
        @{ Why = 'a link on the way'; Do = { $script:W.Links['C:\ClusterStorage\UserStorage_1\APP-VM-01'] = 'SymbolicLink' }
            Want = '\Aits configuration .+ it lies behind the link C:\\.+\\APP-VM-01, and where that leads was not followed \| False\z' }
        @{ Why = 'a link that cannot be read'; Do = { $script:W.Bad['link C:\ClusterStorage\UserStorage_1\APP-VM-01'] = 'Access is denied.' }
            Want = 'whether C:\\ClusterStorage\\UserStorage_1\\APP-VM-01 is a link could not be read \(Access is denied\) \| False\z' }
        @{ Why = 'checkpoints that cannot be read'; Do = { $One.Shots = 'The operation failed.' }
            Want = '\Aits files \|  \| they could not be read \(The operation failed\) \| False\z' }
        @{ Why = 'disks in a ring'; Do = { $script:W.Parents[$One.Disks[0].Path] = $One.Disks[0].Path }
            Want = '\Aa disk of it .+ it stands on more than 64 disks, one on the other \| False\z' }) {
        $One = $script:W.Servers['AZN-01'].Vms[0]
        . $Do
        @(Get-PathsRead 'AZN-01' | Where-Object { $_ -match $Want }).Count | Should -BeGreaterThan 0
    }

    # The folder of a cluster volume is a link by its nature, and a file with a second name lies where it is.
    It 'S-DOWN-37: the folder of a volume and a second name of a file are no links that lead away' {
        $script:W.Links['C:\ClusterStorage\UserStorage_1'] = 'Junction'
        $script:W.Links[$script:W.Servers['AZN-01'].Vms[0].Disks[0].Path] = 'HardLink'
        @(Get-PathsRead 'AZN-01' | Where-Object { $_ -match 'link' }) | Should -BeNullOrEmpty
        (Invoke-HVDownCheckOn -Server 'AZN-01' -Script $script:DownCheckVmRead).Installed | Should -Be '2026-12-17 12:00'
    }

    It 'S-DOWN-37: the drives of this server are those with a letter, each with the way to its disk' {
        $script:W.Servers['HV-NODE-01'].Drives = [ordered]@{ C = 'SATA'; E = 'iSCSI' }
        @(Get-DownCheckDrives | ForEach-Object { "$($_.Letter) $($_.Bus)" }) | Should -Be @('C SATA', 'E iSCSI')
        $script:W.Servers['HV-NODE-01'].Drives = [ordered]@{}
        { Get-DownCheckDrives } | Should -Throw 'Windows named no drive with a letter'
    }

    # Given a name that leads to another server, a server of another cluster, or one whose cluster service does not run; When 17.1 asks it; Then only the server
    # that was meant is taken; As measured by the line T-2, and by a VM that is found on a server which its cluster shows as down.
    It 'S-DOWN-37: an answer counts only from the server that was meant: <Why>' -ForEach @(
        @{ Why = 'the name leads to another server'; Do = { $script:W.Leads['AZL-N3'] = 'AZN-01' }
            Want = '\AAZL-N3 was not read \(the name AZL-N3\.corp\.example leads to the server AZN-01\)' }
        @{ Why = 'it is a server of another cluster'; Do = { $script:W.Servers['AZL-N3'].Cluster = 'AZL-FAR' }
            Want = '\AAZL-N3 was not read \(AZL-N3 is a server of the cluster AZL-FAR, and not of AZL-OLD\)' }
        @{ Why = 'it has no cluster, and another service tag'; Do = { $script:W.Servers['AZL-N3'].Fails['Get-Cluster'] = 'It does not run.'
                $script:W.Servers['AZL-N3'].Tag = 'ABC1238' }
            Want = '\AAZL-N3 was not read \(AZL-N3 answers without a cluster, and nothing proves that it is still the server of AZL-OLD\)' }) {
        . $Do
        Assert-HVDownCheckStop -Run (Invoke-HVDownCheckRun) -Id 'T-2' -Result 'NOT CHECKED' -Want $Want
    }

    It 'S-DOWN-37: a server whose cluster service is stopped is read when it has its service tag' {
        $script:W.Clusters['AZL-OLD'].Nodes['AZL-N3'].State = 'Down'
        $script:W.Servers['AZL-N3'].Fails['Get-Cluster'] = 'The cluster service is not running.'
        $script:W.Servers['AZL-N3'].Vms = @(New-HVDownCheckVm 'ERP-APP01' 6 -State 'Off')
        $run = Invoke-HVDownCheckRun
        Assert-HVDownCheckStop -Run $run -Id 'T-3' -Result 'MISSING' -Want '\Aon AZL-N3: ERP-APP01 \(off\)\z'
        (Get-HVDownCheckLine $run 'T-2').Result | Should -Be 'OK'
        "$($run.Down.Nodes[2].State) $($run.Down.Nodes[2].Read) $($run.Down.Nodes[2].VMs)" | Should -Be 'Down True 1'
    }

    It 'S-DOWN-37: a time of a file is read in each form that the wizard writes: <Text>' -ForEach @(
        @{ Text = '2026-12-20T10:30:00Z'; Want = '2026-12-20 10:30' }, @{ Text = '2026-12-20 11:30 UTC+01:00'; Want = '2026-12-20 10:30' }
        @{ Text = '2026-12-20 10:30 UTC'; Want = '2026-12-20 10:30' }, @{ Text = '2026-12-20 05:00 UTC-05:30'; Want = '2026-12-20 10:30' }
        @{ Text = 'yesterday'; Want = '' }, @{ Text = ''; Want = '' }) {
        $at = ConvertTo-DownCheckTime -Text $Text
        if ($at) { $at = $at.ToString('yyyy-MM-dd HH:mm') }
        "$at" | Should -Be $Want
        $local = [DateTime]::SpecifyKind([DateTime]'2026-12-20T10:30:00', [DateTimeKind]::Local)
        ConvertTo-DownCheckTime -Text '2026-12-20 10:30' | Should -Be $local.ToUniversalTime()
    }
}
