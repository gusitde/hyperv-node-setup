# The folder that takes the files of a moved VM (phase 5): a folder of its path that is there already must be owned by an
# administrator and must not lead elsewhere (a junction or a link), on this server and on a node through its administrative share.
# A user who may make folders on a data volume could otherwise make the folder of a VM first and own it, or make it a junction.
# The owner that cannot be read stops the move too. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Flow I: the folder here that is there already' {
    BeforeEach {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X'
        $global:HVWorld.HostFolders['v:\hyper-v\x'] = @()
    }
    It 'a folder owned by a user who is no administrator: the VM is not moved into it, and the sentence names the owner' {
        Set-HVFixOwner -Path 'V:\Hyper-V\X' -Owner (Get-HVFixBob)
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        $text = 'the folder V:\Hyper-V\X on this server is there already and its owner is CORP\bob, not an administrator: '
        $text += 'the files of the VM are not put into it. Remove the folder, or have an administrator take it over, then choose it again'
        Assert-HVInRefused -Text $text -Check
    }
    It 'a folder owned by the administrators: the VM is moved into it' {
        Set-HVFixOwner -Path 'V:\Hyper-V\X' -Owner (New-HVFixOwner)
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 0
        Assert-HVInArrived -Name 'X'
        @(Get-HVInCalls 'Move-VM')[0].Args.DestinationStoragePath | Should -Be 'V:\Hyper-V\X'
    }
    It 'a folder whose owner cannot be read: the move stops, an owner that is not known never passes' {
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text 'the owner of the folder V:\Hyper-V\X could not be read on this server: Windows named no owner of it' -Check
    }
    It 'the first line of the error of the read of the owner is said' {
        Mock Get-Acl { throw "Access is denied.`nmore" }
        Invoke-HVIn -Answers @('y', 'y', 'y') | Should -Be 1
        Assert-HVInRefused -Text 'the owner of the folder V:\Hyper-V\X could not be read on this server: Access is denied.' -Check
    }
}

Describe 'A folder made in advance by another user (flow I, APP-WEB01)' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
    }
    It 'Move-VM never runs into V:\Hyper-V\APP-WEB01 owned by CORP\bob, and its owner is asked' {
        Set-HVMoveFolder -W $script:W -Where 'host' -Path 'V:\Hyper-V\APP-WEB01' -Files @()
        Set-HVFixOwner -Path 'V:\Hyper-V\APP-WEB01' -Owner (Get-HVFixBob)
        $null = Set-HVMoveProof -Cluster 'AZL-OLD' -Node 'azl-n1.corp.example' -Care 'proven'
        $global:HVCanReadKey = $true
        Set-HVKeys @('2', 'Enter')
        Set-HVAnswers @('2')
        Set-HVDefaultAnswer 'yes'
        $null = Invoke-PhaseMove -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD' })
        @(Get-HVMoveCalls -Name 'Move-VM' | Where-Object { "$($_.Args.DestinationStoragePath)" -eq 'V:\Hyper-V\APP-WEB01' }).Count | Should -Be 0
        @(Get-HVMoveCalls -Name 'Remove-ClusterGroup').Count | Should -Be 0
        Should -Invoke Get-ItemOwner -ParameterFilter { $Path -eq 'V:\Hyper-V\APP-WEB01' }
        @(Get-HVLineMatch '^FAIL the folder V:\\Hyper-V\\APP-WEB01 on this server is there already and its owner is CORP\\bob').Count | Should -Be 1
    }
}

Describe 'Flow O: the folder on the node, looked at through its administrative share' {
    BeforeEach {
        Initialize-HVOut
        $script:Before = Get-HVOutRecordText
        $script:Dir = 'C:\ClusterStorage\Volume1\APP-NEW01'
        $script:Share = '\\azl-n1.corp.example\C$\ClusterStorage\Volume1\APP-NEW01'
        Set-HVMoveFolder -W $global:HVWorld -Where 'azl-n1' -Path $script:Dir -Files @()
    }
    It 'a folder there owned by a user of the node who is no administrator: nothing is moved' {
        Set-HVFixOwner -Path $script:Share -Owner (New-HVFixOwner -Name 'AZL-N1\op' -Sid 'S-1-5-21-9-8-7-1001')
        Invoke-HVOutRun -Answers @('1', '1', 'y') | Should -Be 1
        Get-HVOutSaid ('^FAIL the folder C:\\ClusterStorage\\Volume1\\APP-NEW01 on AZL-N1 is there already and its owner is AZL-N1\\op, ' +
            'not an administrator: ') | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
        Get-HVOutRecordText | Should -Be $script:Before
    }
    It 'a folder there that is a junction: it leads elsewhere, nothing is moved' {
        Set-HVFixOwner -Path $script:Share -Owner (New-HVFixOwner)
        $global:HVWorld.Nodes['azl-n1.corp.example'].Links = @('c:\clusterstorage\volume1\app-new01')
        Invoke-HVOutRun -Answers @('1', '1', 'y') | Should -Be 1
        Get-HVOutSaid ('^FAIL the folder C:\\ClusterStorage\\Volume1\\APP-NEW01 on AZL-N1 is there already and leads elsewhere \(a junction ' +
            'or a link\): Hyper-V would put the files of the VM where it points\. Remove it, then choose it again$') | Should -Be 1
        Assert-HVOutChanges @{}
        Assert-HVOutWhere @{ 'APP-NEW01' = 'host' }
    }
    It 'a folder there owned by the administrators of the node: the VM is moved into it' {
        Set-HVFixOwner -Path $script:Share -Owner (New-HVFixOwner)
        Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y') | Should -Be 0
        (Get-HVMoveCalls -Name 'Move-VM')[0].Args.DestinationStoragePath | Should -Be $script:Dir
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example' }
    }
}

Describe 'Get-MoveFolderTrust and Get-MoveFolderChain' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
    }
    It 'the chain: every folder below the root, from the top down; a path outside the root starts below its drive' {
        Get-MoveFolderChain -Path 'V:\Hyper-V\a\X' -Root 'V:\Hyper-V' | Should -Be @('V:\Hyper-V\a', 'V:\Hyper-V\a\X')
        Get-MoveFolderChain -Path 'V:\Hyper-V\X\' -Root 'V:\Hyper-V\' | Should -Be @('V:\Hyper-V\X')
        Get-MoveFolderChain -Path 'E:\VMs\X' -Root 'V:\Hyper-V' | Should -Be @('E:\VMs', 'E:\VMs\X')
    }
    It 'a junction above the folder of the VM (a folder of the record deep below the volume): found, and nothing below it is asked' {
        Set-HVMoveFolder -W $script:W -Where 'azl-n1' -Path 'C:\ClusterStorage\Volume1\deep\APP' -Files @()
        $script:W.Nodes[$script:N1].Links = @('c:\clusterstorage\volume1\deep')
        Set-HVFixOwner -Path '\\azl-n1.corp.example\C$\ClusterStorage\Volume1\deep' -Owner (New-HVFixOwner)
        $found = @(Get-MoveFolderTrust -Fqdn $script:N1 -Path 'C:\ClusterStorage\Volume1\deep\APP' -Root 'C:\ClusterStorage\Volume1')
        $found.Count | Should -Be 1
        $found[0].Path | Should -Be 'C:\ClusterStorage\Volume1\deep'
        $found[0].Leads | Should -BeTrue
        Should -Invoke Get-ItemOwner -Times 0 -Exactly -ParameterFilter { $Path -like '*\APP' }
    }
    It 'the root itself is not looked at: a shared volume is a mount point by nature' {
        $script:W.Nodes[$script:N1].Links = @('c:\clusterstorage\volume1')
        @(Get-MoveFolderTrust -Fqdn $script:N1 -Path 'C:\ClusterStorage\Volume1\NEW' -Root 'C:\ClusterStorage\Volume1').Count | Should -Be 0
        Should -Invoke Get-ItemOwner -Times 0 -Exactly
    }
    It 'a share that cannot be read: the folder could not be looked at, never "not there"' {
        $script:W.Nodes[$script:N1].ShareFails = 'access denied to the share'
        $found = @(Get-MoveFolderTrust -Fqdn $script:N1 -Path 'C:\ClusterStorage\Volume1\NEW' -Root 'C:\ClusterStorage\Volume1')
        $found.Count | Should -Be 1
        $found[0].Why | Should -Not -BeNullOrEmpty
        @(Get-MoveTrustBlockers -Item $found[0] -At 'AZL-N1')[0] | Should -BeLike 'the folder C:\ClusterStorage\Volume1\NEW could not be looked at on AZL-N1: *'
    }
    It 'a folder of the path that is not there yet: nothing to say, Hyper-V makes it below the last one that is' {
        @(Get-MoveFolderTrust -Fqdn '' -Path 'V:\Hyper-V\NEW\deeper' -Root 'V:\Hyper-V').Count | Should -Be 0
    }
}
