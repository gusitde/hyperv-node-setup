# The stand-in world of phase 5 (Move VMs), part 2: the cluster commands with -Cluster, the cluster tools, the folders on a node and
# the reads of the system. The product is not called here.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'the cluster commands, run on this server with -Cluster' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
    }
    It 'answer for the short name and for the full name, any case' {
        @(Get-ClusterGroup -Cluster 'AZL-OLD').Count | Should -Be 4
        @(Get-ClusterGroup -Cluster 'azl-old.corp.example').Count | Should -Be 4
        @(Get-ClusterGroup -Cluster 'azl-old').Count | Should -Be 4
    }
    It 'throw for another cluster name, or without a name' {
        { Get-ClusterGroup -Cluster 'OTHER' } | Should -Throw '*opening cluster*'
        { Get-ClusterGroup } | Should -Throw '*opening cluster*'
        { Remove-ClusterGroup -Cluster 'OTHER' -VMId $script:Web.VMId -RemoveResources -Force } | Should -Throw
        Get-HVChangeCalls | Should -Contain 'Remove-ClusterGroup'
        $script:W.ClusterRoles.ContainsKey("$($script:Web.VMId)".ToLower()) | Should -BeTrue
    }
    It 'Get-ClusterGroup -VMId gives the role of the VM, or nothing' {
        $g = Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId
        $g.Name | Should -Be 'APP-WEB01'
        "$($g.OwnerNode)" | Should -Be 'AZL-N1'
        $g.OwnerNode.Name | Should -Be 'AZL-N1'
        $g.State | Should -Be 'Online'
        $g.Priority | Should -Be 2000
        @(Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Test.VMId -ErrorAction SilentlyContinue).Count | Should -Be 0
        (Get-HVMoveCalls 'Get-ClusterGroup')[0].Args.Cluster | Should -Be 'AZL-OLD'
        (Get-HVMoveCalls 'Get-ClusterGroup')[0].Args.VMId | Should -Be "$($script:Web.VMId)"
    }
    It 'Remove-ClusterGroup takes the role away, the VM stays and keeps running' {
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        @(Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -ErrorAction SilentlyContinue).Count | Should -Be 0
        $script:Web.State | Should -Be 'Running'
        $script:Web.IsClustered | Should -BeFalse
        $call = (Get-HVMoveCalls 'Remove-ClusterGroup')[0].Args
        $call.VMId | Should -Be "$($script:Web.VMId)"
        $call.RemoveResources | Should -BeTrue
        $call.Force | Should -BeTrue
    }
    It 'Remove-ClusterGroup without -Force or without -RemoveResources is refused as the real one would; a missing role throws' {
        { Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources } | Should -Throw '*-Force*'
        { Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -Force } | Should -Throw '*-RemoveResources*'
        { Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Test.VMId -RemoveResources -Force } | Should -Throw '*not found*'
    }
    It 'RoleRemovalStops: the VM is Off afterwards' {
        $script:W.RoleRemovalStops = $true
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        $script:Web.State | Should -Be 'Off'
    }
    It 'Add-ClusterVirtualMachineRole makes a role for a VM on a node; not for one on this server, not twice' {
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        Add-ClusterVirtualMachineRole -Cluster 'AZL-OLD' -VMId $script:Web.VMId
        (Get-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId).Name | Should -Be 'APP-WEB01'
        $script:Web.IsClustered | Should -BeTrue
        { Add-ClusterVirtualMachineRole -Cluster 'AZL-OLD' -VMId $script:Web.VMId } | Should -Throw '*already*'
        { Add-ClusterVirtualMachineRole -Cluster 'AZL-OLD' -VMId $script:Test.VMId } | Should -Throw '*not found on a node*'
        (Get-HVMoveCalls 'Add-ClusterVirtualMachineRole').Count | Should -Be 3
    }
    It 'RoleAddStops, ClusterAddFails, ClusterRemoveFails and ClusterReadFails act as written' {
        $script:W.ClusterRemoveFails = 'remove refused'
        { Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force } | Should -Throw '*remove refused*'
        $script:W.ClusterRemoveFails = ''
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $script:Web.VMId -RemoveResources -Force
        $script:W.RoleAddStops = $true
        Add-ClusterVirtualMachineRole -Cluster 'AZL-OLD' -VMId $script:Web.VMId
        $script:Web.State | Should -Be 'Off'
        $script:W.ClusterAddFails = 'add refused'
        { Add-ClusterVirtualMachineRole -Cluster 'AZL-OLD' -VMId $script:Web.VMId } | Should -Throw '*add refused*'
        $script:W.ClusterReadFails = 'the cluster does not answer'
        { Get-ClusterGroup -Cluster 'AZL-OLD' } | Should -Throw '*does not answer*'
        { Get-ClusterSharedVolume -Cluster 'AZL-OLD' } | Should -Throw '*does not answer*'
    }
    It 'Get-ClusterSharedVolume lists name, state, path and sizes in bytes; Get-ClusterResource the types of every role' {
        $v = @(Get-ClusterSharedVolume -Cluster 'AZL-OLD')
        $v.Count | Should -Be 2
        $v[0].State | Should -Be 'Online'
        $v[0].SharedVolumeInfo[0].FriendlyVolumeName | Should -Be 'C:\ClusterStorage\Volume1'
        $v[0].SharedVolumeInfo[0].Partition.Size | Should -Be ([int64](9000GB))
        $v[0].SharedVolumeInfo[0].Partition.FreeSpace | Should -Be ([int64](2600GB))
        $res = @(Get-ClusterResource -Cluster 'AZL-OLD' | Where-Object { "$($_.OwnerGroup)" -eq 'APP-WEB01' })
        @($res | ForEach-Object { $_.ResourceType }) | Should -Be @('Virtual Machine', 'Virtual Machine Configuration')
    }
    It 'Get-ClusterOwnerNode gives the preferred owners of a group' {
        Add-HVMoveRole -W $script:W -Vm $script:Web -Node $script:N1 -Preferred @('AZL-N2', 'AZL-N3')
        $o = Get-ClusterOwnerNode -Cluster 'AZL-OLD' -Group 'APP-WEB01'
        @($o.OwnerNodes | ForEach-Object { $_.Name }) | Should -Be @('AZL-N2', 'AZL-N3')
        { Get-ClusterOwnerNode -Cluster 'AZL-OLD' -Group 'nobody' } | Should -Throw '*not found*'
    }
    It 'there is no Invoke-Command stub' {
        (Get-Command -Name Invoke-Command -CommandType Function -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
    }
}

Describe 'ClusterTools: a server without the cluster commands' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
    }
    It 'Get-Command finds none, a call throws, and the feature makes them exist' {
        $script:W.ClusterTools = $false
        Get-Command -Name Get-ClusterGroup -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        { Get-ClusterGroup -Cluster 'AZL-OLD' } | Should -Throw '*not recognized*'
        Get-Command -Name Get-VM -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        $r = Install-WindowsFeature -Name 'RSAT-Clustering-PowerShell'
        $r.RestartNeeded | Should -Be 'No'
        $script:W.ClusterTools | Should -BeTrue
        Get-Command -Name Get-ClusterGroup -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
        @(Get-ClusterGroup -Cluster 'AZL-OLD').Count | Should -Be 4
        $script:W.FeatureState | Should -Be 'Installed'
        (Get-HVMoveCalls 'Install-WindowsFeature')[0].Args.Name | Should -Be 'RSAT-Clustering-PowerShell'
    }
    It 'ClusterToolsRestart and ClusterToolsFail; the Hyper-V role answers as before' {
        $script:W.ClusterToolsRestart = 'Yes'
        (Install-WindowsFeature -Name 'RSAT-Clustering-PowerShell').RestartNeeded | Should -Be 'Yes'
        $script:W.ClusterToolsFail = 'the feature source is missing'
        { Install-WindowsFeature -Name 'RSAT-Clustering-PowerShell' } | Should -Throw '*source is missing*'
        $script:W.FeatureState = 'Available'
        $script:W.RestartNeeded = 'Yes'
        (Install-WindowsFeature -Name 'Hyper-V').RestartNeeded | Should -Be 'Yes'
        $script:W.FeatureState | Should -Be 'InstallPending'
    }
}

Describe 'folders on a node through the administrative share, and on this server' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
    }
    It 'a volume and its parents exist; a folder that is not listed does not; a listed one holds files or is empty' {
        $base = "\\$($script:N1)\C`$\ClusterStorage"
        Test-Path -LiteralPath "$base\Volume1" | Should -BeTrue
        Test-Path -LiteralPath "$base" | Should -BeTrue
        Test-Path -LiteralPath "$base\Volume1\Nothing" | Should -BeFalse
        Test-Path -LiteralPath "$base\Volume1\APP-WEB01" | Should -BeTrue
        @(Get-ChildItem -LiteralPath "$base\Volume1\APP-WEB01").Count | Should -Be 1
        Set-HVMoveFolder -W $script:W -Where 'azl-n1' -Path 'C:\ClusterStorage\Volume1\Empty'
        Test-Path -LiteralPath "$base\Volume1\Empty" | Should -BeTrue
        @(Get-ChildItem -LiteralPath "$base\Volume1\Empty").Count | Should -Be 0
        { Get-ChildItem -LiteralPath "$base\Volume1\Nothing" -ErrorAction Stop } | Should -Throw '*does not exist*'
    }
    It 'a parent folder lists the folders below it; another node has its own folders' {
        $base = "\\$($script:N1)\C`$\ClusterStorage\Volume1"
        (@(Get-ChildItem -LiteralPath $base) | ForEach-Object { $_.Name }) | Should -Contain 'APP-WEB01'
        Test-Path -LiteralPath "\\azl-n2.corp.example\C`$\ClusterStorage\Volume1\APP-WEB01" | Should -BeFalse
        Test-Path -LiteralPath "\\nobody.corp.example\C`$\ClusterStorage" | Should -BeFalse
    }
    It 'ShareFails: both reads throw' {
        $script:W.Nodes[$script:N1].ShareFails = 'Access is denied'
        { Test-Path -LiteralPath "\\$($script:N1)\C`$\ClusterStorage\Volume1" } | Should -Throw '*Access is denied*'
        { Get-ChildItem -LiteralPath "\\$($script:N1)\C`$\ClusterStorage\Volume1" } | Should -Throw '*Access is denied*'
    }
    It 'this server: its VM folders and its drive exist, HostFolders lists more' {
        Test-Path -LiteralPath 'V:\Hyper-V\VM01' | Should -BeTrue
        Test-Path -LiteralPath 'V:\Hyper-V' | Should -BeTrue
        Test-Path -LiteralPath 'V:\Hyper-V\Nothing' | Should -BeFalse
        $script:W.HostFolders['v:\hyper-v\nothing'] = @('a.vhdx')
        Test-Path -LiteralPath 'V:\Hyper-V\Nothing' | Should -BeTrue
        @(Get-ChildItem -LiteralPath 'V:\Hyper-V\Nothing').Count | Should -Be 1
    }
}

Describe 'reads of the system: free memory, the service wssdagent' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
    }
    It 'a node answers with its free memory (KB), this server with HostFreeMemGB' {
        $script:W.Nodes[$script:N1].Cap.Free = 40GB
        $os = Get-CimInstance -ComputerName $script:N1 -ClassName Win32_OperatingSystem
        $os.FreePhysicalMemory | Should -Be ([int64](40GB / 1KB))
        $script:W.HostFreeMemGB = 12
        (Get-CimInstance -ClassName Win32_OperatingSystem).FreePhysicalMemory | Should -Be ([int64](12GB / 1KB))
    }
    It 'wssdagent exists only on a node whose key Wssd is set' {
        $f = "Name='wssdagent'"
        @(Get-CimInstance -ComputerName $script:N1 -ClassName Win32_Service -Filter $f).Count | Should -Be 0
        $script:W.Nodes[$script:N1].Wssd = $true
        @(Get-CimInstance -ComputerName $script:N1 -ClassName Win32_Service -Filter $f).Count | Should -Be 1
        @(Get-CimInstance -ComputerName 'azl-n2.corp.example' -ClassName Win32_Service -Filter $f).Count | Should -Be 0
    }
    It 'CimThrow: the free memory and the service of that node cannot be read' {
        $script:W.Nodes[$script:N1].CimThrow = 'The RPC server is unavailable'
        { Get-CimInstance -ComputerName $script:N1 -ClassName Win32_OperatingSystem } | Should -Throw '*RPC*'
        { Get-CimInstance -ComputerName $script:N1 -ClassName Win32_Service -Filter "Name='wssdagent'" } | Should -Throw '*RPC*'
        { Get-CimInstance -ComputerName 'azl-n2.corp.example' -ClassName Win32_OperatingSystem } | Should -Not -Throw
    }
    It 'other reads of the old world answer as before' {
        (Get-CimInstance -ClassName Win32_ComputerSystem).Domain | Should -Be 'corp.example'
        (Get-CimInstance -ClassName MSCluster_Cluster).Name | Should -Be 'AZL-OLD'
    }
}

Describe 'a VM with an ISO, and more than one card' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $script:N1 = 'azl-n1.corp.example'
        $script:Test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        $script:Web = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-WEB01'
    }
    It 'the DVD drive of the VM shows its own ISO; other VMs show the old answer' {
        $vm = New-HVMoveVm -Name 'ISO01' -Iso 'D:\x.iso'
        @(Get-VMDvdDrive -VM $vm | Where-Object { $_.Path }).Count | Should -Be 1
        @(Get-VMDvdDrive -VM $script:Web | Where-Object { $_.Path }).Count | Should -Be 0
    }
    It 'two cards: each is reported on its own and keeps its MAC address through the move' {
        $c1 = New-HVMoveCard -Name 'Net A' -Switch 'ExtSwitch' -Ips @('10.1.1.5')
        $c2 = New-HVMoveCard -Name 'Net B' -Switch 'Legacy' -Dynamic $true
        $vm = New-HVMoveVm -Name 'TWO01' -Cards @($c1, $c2)
        $null = Add-HVMoveVm -W $script:W -Where 'azl-n2' -Vm $vm
        @(Get-VMNetworkAdapter -VM $vm).Count | Should -Be 2
        $r = Compare-VM -VM $vm -DestinationHost $script:N1 -IncludeStorage -DestinationStoragePath 'C:\ClusterStorage\Volume2\TWO01'
        @($r.Incompatibilities).Count | Should -Be 1
        $r.Incompatibilities[0].Source.Name | Should -Be 'Net B'
        Connect-VMNetworkAdapter -VMNetworkAdapter $r.Incompatibilities[0].Source -SwitchName 'ExtSwitch'
        Remove-ClusterGroup -Cluster 'AZL-OLD' -VMId $vm.VMId -RemoveResources -Force
        Move-VM -CompatibilityReport (Compare-VM -CompatibilityReport $r)
        $now = Get-VM -Id $vm.VMId -ComputerName $script:N1
        @($now.TestNics | ForEach-Object { $_.SwitchName }) | Should -Be @('ExtSwitch', 'ExtSwitch')
        $now.TestNics[1].MacAddress | Should -Be $c2.MacAddress
    }
}
