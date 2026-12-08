# The destination folder of a move (phase 5): a folder or a junction that is made after the check of the move,
# and a folder INSIDE the destination folder. Hyper-V puts the configuration of the VM into <folder>\Virtual Machines, so a folder
# there that a user owns, or a junction there, takes the files of the VM as the destination folder itself would. The folder is
# therefore looked at again right before Move-VM, with every folder below it. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Flow I: a folder made by a user after the check of I.1, while the role is removed' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X'
        Mock Remove-ClusterGroup {
            $a = @{ Cluster = $Cluster; VMId = "$VMId"; Name = "$Name"; RemoveResources = [bool]$RemoveResources; Force = [bool]$Force }
            Add-HVMoveCall 'Remove-ClusterGroup' $a
            $global:HVFixSeenFolder = "$((Get-HVInRecord).moves[-1].folder)"
            Remove-HVMoveRole -Name $Name -VMId $VMId -Resources ([bool]$RemoveResources) -Force ([bool]$Force)
            $global:HVWorld.HostFolders['v:\hyper-v\x'] = @()
            Set-HVFixOwner -Path 'V:\Hyper-V\X' -Owner (Get-HVFixBob)
        }
    }
    It 'Move-VM never runs into the folder of bob; step I.4 fails with the owner named, and R.1 puts the role back' {
        $code = Invoke-HVIn -Answers @('y', 'y', 'y', 'y')
        $global:HVFixSeenFolder | Should -Be 'V:\Hyper-V\X'
        Get-HVInCount 'Move-VM' | Should -Be 0
        $text = ('^FAIL Step I\.4 Move failed: the folder at the destination was looked at again right before the move: the folder ' +
            'V:\\Hyper-V\\X on this server is there already and its owner is CORP\\bob, not an administrator: ')
        @(Get-HVLineMatch $text).Count | Should -Be 1
        @(Get-HVLineMatch 'Nothing was moved\.$' | Where-Object { $_ -match 'Step I\.4' }).Count | Should -Be 1
        Get-HVInCount 'Add-ClusterVirtualMachineRole' | Should -Be 1
        (Get-HVInWhere 'X') | Should -Be 'azl-n1'
        $code | Should -Be 3
    }
    It 'a folder made after the check by an administrator, empty: the move goes on into it (the control)' {
        Mock Remove-ClusterGroup {
            $a = @{ Cluster = $Cluster; VMId = "$VMId"; Name = "$Name"; RemoveResources = [bool]$RemoveResources; Force = [bool]$Force }
            Add-HVMoveCall 'Remove-ClusterGroup' $a
            Remove-HVMoveRole -Name $Name -VMId $VMId -Resources ([bool]$RemoveResources) -Force ([bool]$Force)
            $global:HVWorld.HostFolders['v:\hyper-v\x'] = @()
            Set-HVFixOwner -Path 'V:\Hyper-V\X' -Owner (New-HVFixOwner)
        }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        @(Get-HVInCalls 'Move-VM')[0].Args.DestinationStoragePath | Should -Be 'V:\Hyper-V\X'
        Assert-HVInArrived -Name 'X'
    }
}

Describe 'Flow I: a folder inside the destination folder that a user owns' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X'
        $global:HVWorld.HostFolders['v:\hyper-v\x'] = @()
        $global:HVWorld.HostFolders['v:\hyper-v\x\virtual machines'] = @()
        Set-HVFixOwner -Path 'V:\Hyper-V\X' -Owner (New-HVFixOwner)
    }
    It 'bob owns V:\Hyper-V\X\Virtual Machines: the VM is stopped at its check, the folder and its owner are named' {
        Set-HVFixOwner -Path 'V:\Hyper-V\X\Virtual Machines' -Owner (Get-HVFixBob)
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        # The stand-in world names the folders below a folder in lower case (its keys); Windows keeps their case.
        $text = 'the folder V:\Hyper-V\X\virtual machines on this server is there already and its owner is CORP\bob, not an administrator: '
        $text += 'the files of the VM are not put into it. Remove the folder, or have an administrator take it over, then choose it again'
        Assert-HVInRefused -Text $text -Check
        Should -Invoke Get-ItemOwner -ParameterFilter { $Path -eq 'V:\Hyper-V\X\Virtual Machines' }
    }
    It 'the folder inside is the administrators'': the VM is moved into the folder (Hyper-V leaves such folders behind)' {
        Set-HVFixOwner -Path 'V:\Hyper-V\X\Virtual Machines' -Owner (New-HVFixOwner -Name 'NT AUTHORITY\SYSTEM' -Sid 'S-1-5-18')
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        @(Get-HVInCalls 'Move-VM')[0].Args.DestinationStoragePath | Should -Be 'V:\Hyper-V\X'
        Assert-HVInArrived -Name 'X'
    }
    It 'the owner of the folder inside cannot be read: the move stops, an owner that is not known never passes' {
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text 'the owner of the folder V:\Hyper-V\X\virtual machines could not be read on this server: Windows named no owner of it' -Check
    }
}

Describe 'Flow O: a junction inside the destination folder on the node' {
    BeforeEach {
        Initialize-HVOut
        $script:Dir = 'C:\ClusterStorage\Volume1\APP-NEW01'
        $script:Share = '\\azl-n1.corp.example\C$\ClusterStorage\Volume1\APP-NEW01'
        Set-HVMoveFolder -W $global:HVWorld -Where 'azl-n1' -Path "$script:Dir\Virtual Machines" -Files @()
        Set-HVFixOwner -Path $script:Share -Owner (New-HVFixOwner)
        $script:Before = Get-HVOutRecordText
    }
    It 'Virtual Machines inside APP-NEW01 is a junction: nothing is moved, the junction is named' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Links = @('c:\clusterstorage\volume1\app-new01\virtual machines')
        Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y') | Should -Be 1
        Get-HVOutSaid ('^FAIL the folder C:\\ClusterStorage\\Volume1\\APP-NEW01\\Virtual Machines on AZL-N1 is there already and leads ' +
            'elsewhere \(a junction or a link\): Hyper-V would put the files of the VM where it points\. Remove it, then choose it again$') | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        Get-HVOutRecordText | Should -Be $script:Before
        Should -Invoke Get-ItemOwner -Times 0 -Exactly -ParameterFilter { $Path -like '*Virtual Machines*' }
    }
    It 'a plain folder inside, owned by the administrators of the node: the VM is moved into APP-NEW01' {
        Set-HVFixOwner -Path "$script:Share\Virtual Machines" -Owner (New-HVFixOwner)
        Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y') | Should -Be 0
        (Get-HVMoveCalls -Name 'Move-VM')[0].Args.DestinationStoragePath | Should -Be $script:Dir
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
}

Describe 'Get-MoveFolderTrust below the folder of the VM' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
    }
    It 'a folder deep below that a node user owns is found; the folders above it are asked on the way down' {
        Set-HVMoveFolder -W $script:W -Where 'azl-n1' -Path 'C:\ClusterStorage\Volume1\APP\a\b' -Files @()
        $share = '\\azl-n1.corp.example\C$\ClusterStorage\Volume1\APP'
        foreach ($p in @($share, "$share\a")) { Set-HVFixOwner -Path $p -Owner (New-HVFixOwner) }
        Set-HVFixOwner -Path "$share\a\b" -Owner (New-HVFixOwner -Name 'AZL-N1\op' -Sid 'S-1-5-21-9-8-7-1001')
        $found = @(Get-MoveFolderTrust -Fqdn $script:N1 -Path 'C:\ClusterStorage\Volume1\APP' -Root 'C:\ClusterStorage\Volume1')
        $found.Count | Should -Be 1
        $found[0].Path | Should -Be 'C:\ClusterStorage\Volume1\APP\a\b'
        $found[0].Foreign | Should -BeTrue
        $found[0].Owner | Should -Be 'AZL-N1\op'
    }
    It 'a folder below that cannot be listed: the folder could not be looked at, with the first line of the error' {
        Set-HVMoveFolder -W $script:W -Where 'host' -Path 'V:\Hyper-V\X\inner' -Files @()
        Set-HVFixOwner -Path 'V:\Hyper-V\X' -Owner (New-HVFixOwner)
        Mock Get-ChildItem { throw "Access to the path is denied.`nmore" } -ParameterFilter { "$LiteralPath" -eq 'V:\Hyper-V\X' }
        $found = @(Get-MoveFolderTrust -Fqdn '' -Path 'V:\Hyper-V\X' -Root 'V:\Hyper-V')
        $found.Count | Should -Be 1
        @(Get-MoveTrustBlockers -Item $found[0] -At 'this server') |
            Should -Be @('the folder V:\Hyper-V\X could not be looked at on this server: Access to the path is denied.')
    }
}
