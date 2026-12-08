# Phase 5, the cluster as this server sees it (Move/Remote.ps1, the cluster commands): the tools, the role of a VM with its further
# settings, taking a role away, making one, the shared volumes with the one of Azure Local itself. The commands run ON THIS SERVER with
# -Cluster; phase 5 opens no remote session: every test proves that Invoke-Command was never called. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The cluster commands on this server: Test-ClusterTools and Install-ClusterTools' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        Mock Invoke-Command { throw 'a remote session was used' }
    }
    It 'Test-ClusterTools: true when Get-ClusterGroup is there, false on a server without the feature' {
        Test-ClusterTools | Should -BeTrue
        $script:W.ClusterTools = $false
        Test-ClusterTools | Should -BeFalse
    }
    It 'Install-ClusterTools: Install-WindowsFeature RSAT-Clustering-PowerShell once, no restart asked, the commands exist afterwards' {
        $script:W.ClusterTools = $false
        Clear-HVEngCalls
        Install-ClusterTools | Should -BeFalse
        @(Get-HVMoveCalls 'Install-WindowsFeature').Count | Should -Be 1
        @(Get-HVMoveCalls 'Install-WindowsFeature')[0].Args.Name | Should -Be 'RSAT-Clustering-PowerShell'
        Test-ClusterTools | Should -BeTrue
        @(Get-HVChangeCalls) | Should -Be @('Install-WindowsFeature')
    }
    It 'Install-ClusterTools: a restart that Windows asks for is told: $true' {
        $script:W.ClusterToolsRestart = 'Yes'
        Install-ClusterTools | Should -BeTrue
    }
    It 'Install-ClusterTools: a failure of Windows goes to the caller, and so does a result that is not a success' {
        $script:W.ClusterToolsFail = 'The source files could not be found.'
        { Install-ClusterTools } | Should -Throw '*could not be found*'
        Mock Install-WindowsFeature { [pscustomobject]@{ Success = $false; RestartNeeded = 'No' } }
        { Install-ClusterTools } | Should -Throw 'Install-WindowsFeature RSAT-Clustering-PowerShell did not succeed.'
        Should -Invoke Invoke-Command -Times 0 -Exactly
    }
    It 'a command of the cluster on a server without the feature is "not recognized"' {
        $script:W.ClusterTools = $false
        { Get-ClusterVMGroup -Cluster 'AZL-OLD' -Id ([guid]::NewGuid().ToString()) } | Should -Throw '*not recognized*'
    }
}

Describe 'Get-ClusterObjectName and Test-MoveNotFound' {
    It 'Get-ClusterObjectName: the Name of an object, the text of a string, empty for nothing' {
        Get-ClusterObjectName -Thing $null | Should -Be ''
        Get-ClusterObjectName -Thing 'AZL-N1' | Should -Be 'AZL-N1'
        Get-ClusterObjectName -Thing ([pscustomobject]@{ Name = 'Virtual Machine' }) | Should -Be 'Virtual Machine'
        Get-ClusterObjectName -Thing (New-Object System.Uri 'http://a.example/') | Should -Be 'http://a.example/'
    }
    It 'Test-MoveNotFound: only an error record of the category ObjectNotFound is "not found"' {
        Test-MoveNotFound -Problem (New-HVEngError -Text 'x' -Category 'ObjectNotFound') | Should -BeTrue
        Test-MoveNotFound -Problem (New-HVEngError -Text 'x' -Category 'ConnectionError') | Should -BeFalse
        Test-MoveNotFound -Problem 'ObjectNotFound' | Should -BeFalse
        Test-MoveNotFound -Problem $null | Should -BeFalse
    }
}

Describe 'Get-ClusterVMGroup: the role of a VM' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        Mock Invoke-Command { throw 'a remote session was used' }
        $script:Fat = Add-HVEngVm -Name 'FAT' -NoRole
        Add-HVMoveRole -W $script:W -Vm $script:Fat -Node 'azl-n2' -Group 'FAT role' -Priority 3000 -Preferred @('AZL-N1', 'AZL-N3') `
            -ExtraTypes @('IP Address') -AntiAffinity @('Class A', 'Class B') -Threshold 2 -Period 4 -Failback 'Allow'
    }
    It 'name, state, owner, priority, preferred owners, resource types and the further settings, all read for the VM by its id' {
        $g = Get-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Fat.VMId)"
        $g.Name | Should -Be 'FAT role'
        $g.State | Should -Be 'Online'
        $g.Owner | Should -Be 'AZL-N2'
        $g.Priority | Should -Be 3000
        $g.Preferred | Should -Be @('AZL-N1', 'AZL-N3')
        $g.Types | Should -Be @('Virtual Machine', 'Virtual Machine Configuration', 'IP Address')
        $g.AntiAffinity | Should -Be @('Class A', 'Class B')
        $g.FailoverThreshold | Should -Be '2'
        $g.FailoverPeriod | Should -Be '4'
        $g.AutoFailback | Should -Be 'Allow'
        @(Get-HVMoveCalls 'Get-ClusterGroup')[0].Args.VMId | Should -Be "$($script:Fat.VMId)"
        Get-HVChangeCalls | Should -HaveCount 0
        Should -Invoke Invoke-Command -Times 0 -Exactly
    }
    It 'the resources of another role are not counted: a VM with two plain resources has exactly those two types' {
        $web = Get-HVMoveVmOn -W $script:W -Where 'azl-n1' -Name 'APP-WEB01'
        $g = Get-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($web.VMId)"
        $g.Types | Should -Be @('Virtual Machine', 'Virtual Machine Configuration')
        $g.Preferred.Count | Should -Be 0
        $g.AntiAffinity.Count | Should -Be 0
    }
    It 'no role for the id: $null, for the error of ObjectNotFound and for the answer of nothing' {
        $free = Add-HVEngVm -Name 'FREE' -NoRole
        Get-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($free.VMId)" | Should -BeNullOrEmpty
        $script:W.MoveNotFound = 'empty'
        Get-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($free.VMId)" | Should -BeNullOrEmpty
    }
    It 'any other error goes to the caller: a role that could not be read is never taken as "no role"' {
        $script:W.ClusterReadFails = 'The cluster service does not answer'
        { Get-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Fat.VMId)" } | Should -Throw '*does not answer*'
    }
    It 'a cluster name that is not the cluster of the link throws, as the real command does' {
        { Get-ClusterVMGroup -Cluster 'OTHER' -Id "$($script:Fat.VMId)" } | Should -Throw '*opening cluster*'
    }
    It 'the cluster may be named by its full name' {
        (Get-ClusterVMGroup -Cluster 'azl-old.corp.example' -Id "$($script:Fat.VMId)").Name | Should -Be 'FAT role'
    }
}

Describe 'Remove-ClusterVMGroup and Add-ClusterVMRole: the two commands that change the cluster care of a VM' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        Mock Invoke-Command { throw 'a remote session was used' }
        $script:Web = Get-HVMoveVmOn -W $script:W -Where 'azl-n1' -Name 'APP-WEB01'
        Clear-HVEngCalls
    }
    It 'Remove-ClusterVMGroup: Remove-ClusterGroup with the cluster, the id, -RemoveResources and -Force; the role is gone, the VM stays and runs' {
        Remove-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)"
        $c = @(Get-HVMoveCalls 'Remove-ClusterGroup')
        $c.Count | Should -Be 1
        $c[0].Args.Cluster | Should -Be 'AZL-OLD'
        $c[0].Args.VMId | Should -Be "$($script:Web.VMId)"
        $c[0].Args.RemoveResources | Should -BeTrue
        $c[0].Args.Force | Should -BeTrue
        @(Get-HVChangeCalls) | Should -Be @('Remove-ClusterGroup')
        Get-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)" | Should -BeNullOrEmpty
        $script:Web.State | Should -Be 'Running'
        @(Get-HVMoveWhere -Id "$($script:Web.VMId)")[0].Where | Should -Be 'azl-n1.corp.example'
        Should -Invoke Invoke-Command -Times 0 -Exactly
    }
    It 'Remove-ClusterVMGroup: a refusal of the cluster goes to the caller and the role stays' {
        $script:W.ClusterRemoveFails = 'The group is busy.'
        { Remove-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)" } | Should -Throw '*The group is busy*'
        (Get-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)").Name | Should -Be 'APP-WEB01'
    }
    It 'Remove-ClusterVMGroup: a VM without a role: an error, nothing changes' {
        $free = Add-HVEngVm -Name 'FREE' -NoRole
        { Remove-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($free.VMId)" } | Should -Throw '*not found*'
    }
    It 'Add-ClusterVMRole: without a name the -Name parameter is not passed at all; the cluster makes a role, the VM runs on' {
        Remove-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)"
        Clear-HVEngCalls
        Add-ClusterVMRole -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)"
        $c = @(Get-HVMoveCalls 'Add-ClusterVirtualMachineRole')
        $c.Count | Should -Be 1
        $c[0].Args.Cluster | Should -Be 'AZL-OLD'
        $c[0].Args.VMId | Should -Be "$($script:Web.VMId)"
        $c[0].Args.Name | Should -Be ''
        @(Get-HVChangeCalls) | Should -Be @('Add-ClusterVirtualMachineRole')
        (Get-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)").State | Should -Be 'Online'
    }
    It 'Add-ClusterVMRole: the old name is passed as the value of -Name only, a hostile one too, and the role carries it' {
        Remove-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)"
        Clear-HVEngCalls
        $name = "x'; Remove-Item C:\ -Recurse #"
        Add-ClusterVMRole -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)" -Name $name
        @(Get-HVMoveCalls 'Add-ClusterVirtualMachineRole')[0].Args.Name | Should -Be $name
        (Get-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)").Name | Should -Be $name
        Should -Invoke Invoke-Command -Times 0 -Exactly
    }
    It 'Add-ClusterVMRole: a VM that is not on a node of the cluster, a refusal, and a VM that has a role already: each an error' {
        $test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        { Add-ClusterVMRole -Cluster 'AZL-OLD' -Id "$($test.VMId)" } | Should -Throw '*not found on a node of the cluster*'
        { Add-ClusterVMRole -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)" } | Should -Throw '*clustered already*'
        Remove-ClusterVMGroup -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)"
        $script:W.ClusterAddFails = 'Access is denied.'
        { Add-ClusterVMRole -Cluster 'AZL-OLD' -Id "$($script:Web.VMId)" } | Should -Throw '*Access is denied*'
    }
}

Describe 'Get-ClusterVolumes and ConvertTo-ClusterVolume: the shared volumes with the one of Azure Local itself' {
    BeforeEach {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        Mock Invoke-Command { throw 'a remote session was used' }
    }
    It 'name, the virtual disk named in the parentheses, path, state, free and size in GB, and Infra false for a workload volume' {
        $v = @(Get-ClusterVolumes -Cluster 'AZL-OLD')
        $v.Count | Should -Be 2
        $v[0].Name | Should -Be 'Cluster Virtual Disk (Vol1)'
        $v[0].Disk | Should -Be 'Vol1'
        $v[0].Path | Should -Be 'C:\ClusterStorage\Volume1'
        $v[0].State | Should -Be 'Online'
        $v[0].FreeGB | Should -Be 2600
        $v[0].SizeGB | Should -Be 9000
        $v[0].Infra | Should -BeFalse
        Get-HVChangeCalls | Should -HaveCount 0
    }
    It 'the volume of Azure Local itself is marked Infra, by its path and by its resource name' {
        Add-HVMoveInfraVolume -W $script:W
        $infra = @(Get-ClusterVolumes -Cluster 'AZL-OLD') | Where-Object { $_.Disk -eq 'Infrastructure_1' }
        $infra.Infra | Should -BeTrue
        $infra.Path | Should -Be 'C:\ClusterStorage\Infrastructure_1'
        $byName = ConvertTo-ClusterVolume -Volume ([pscustomobject]@{ Name = 'Cluster Virtual Disk (INFRASTRUCTURE_2)'; State = 'Online'
                SharedVolumeInfo = $null })
        $byName.Infra | Should -BeTrue
        $made = @{ Name = 'Cluster Virtual Disk (Data)'; Path = 'C:\ClusterStorage\infrastructure_12\'; State = 'Online'
            FreeGB = 10; SizeGB = 20 }
        $byPath = ConvertTo-ClusterVolume -Volume (New-HVMoveVolumeObject -V $made)
        $byPath.Infra | Should -BeTrue
        $byPath.Path | Should -Be 'C:\ClusterStorage\infrastructure_12'
    }
    It 'a volume that merely has Infrastructure in its name is not Azure Local own volume' {
        $made = @{ Name = 'Cluster Virtual Disk (Infrastructure_1x)'; Path = 'C:\ClusterStorage\InfrastructureData'; State = 'Online'
            FreeGB = 10; SizeGB = 20 }
        $v = ConvertTo-ClusterVolume -Volume (New-HVMoveVolumeObject -V $made)
        $v.Infra | Should -BeFalse
    }
    It 'a volume that is not Online is listed without touching SharedVolumeInfo: no path, no figures' {
        $off = [pscustomobject]@{ Name = 'Cluster Virtual Disk (Vol3)'; State = 'Offline' }
        $off | Add-Member -MemberType ScriptProperty -Name SharedVolumeInfo -Value { throw 'SharedVolumeInfo must not be touched' }
        $v = ConvertTo-ClusterVolume -Volume $off
        $v.State | Should -Be 'Offline'
        $v.Path | Should -Be ''
        $v.FreeGB | Should -BeNullOrEmpty
        $v.SizeGB | Should -BeNullOrEmpty
        $v.Infra | Should -BeFalse
    }
    It 'an offline volume of the world comes with an empty path; an Online volume without SharedVolumeInfo has no path either' {
        Add-HVMoveVolume -W $script:W -Name 'Cluster Virtual Disk (Vol3)' -Path 'C:\ClusterStorage\Volume3' -State 'Offline'
        $off = @(Get-ClusterVolumes -Cluster 'AZL-OLD') | Where-Object { $_.Disk -eq 'Vol3' }
        $off.State | Should -Be 'Offline'
        $off.Path | Should -Be ''
        $v = ConvertTo-ClusterVolume -Volume ([pscustomobject]@{ Name = 'Cluster Virtual Disk (Vol4)'; State = 'Online'; SharedVolumeInfo = $null })
        $v.Path | Should -Be ''
        $v.FreeGB | Should -BeNullOrEmpty
    }
    It 'a name without parentheses has no virtual disk named' {
        (ConvertTo-ClusterVolume -Volume ([pscustomobject]@{ Name = 'Volume1'; State = 'Offline' })).Disk | Should -Be ''
    }
    It 'an error of the read goes to the caller' {
        $script:W.ClusterReadFails = 'The cluster does not answer.'
        { Get-ClusterVolumes -Cluster 'AZL-OLD' } | Should -Throw '*does not answer*'
        Should -Invoke Invoke-Command -Times 0 -Exactly
    }
}
