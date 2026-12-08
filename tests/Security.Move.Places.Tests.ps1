# Security of phase 5: the places on the cluster. A volume of the cluster whose path is hostile is never offered and nothing is built from it; a volume whose
# name is hostile is moved to by its path, and the name is shown cleaned (also in the line that says why a volume is not offered). A quote in a path is
# a part of the path: the folder under it reaches Move-VM as one value and the Command line holds it doubled in one quoted constant. A refusal changes
# nothing. ASCII only: a special character is built from its number.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'Helpers/Extra.MoveHostile.ps1')
    $names = Get-HVHostileNames
    $kinds = @($names.GetEnumerator() | ForEach-Object { @{ Label = $_.Key; Name = $_.Value } })
    $badPaths = [ordered]@{
        'a parent part' = 'C:\ClusterStorage\..\Windows'; 'a control character' = 'C:\ClusterStorage\Vol' + [char]0x1B + 'x'
        'a share' = '\\evil\share\x'; 'a reordering character' = 'C:\ClusterStorage\Vol' + [char]0x202E + 'x'
        '241 characters' = 'C:\' + ('a' * 238); 'a device name' = 'C:\ClusterStorage\CON'; 'a wildcard' = 'C:\ClusterStorage\Vol*'
    }
    $paths = @($badPaths.GetEnumerator() | ForEach-Object { @{ Label = $_.Key; Path = $_.Value } })
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Six = @('Remove-ClusterGroup', 'Add-ClusterVirtualMachineRole', 'Move-VM', 'Connect-VMNetworkAdapter', 'Disconnect-VMNetworkAdapter',
        'Install-WindowsFeature')
}
AfterAll { Restore-HVEnvironment }

Describe 'A volume whose path is <Label>: it is not offered and nothing is built from it' -ForEach $paths {
    BeforeEach {
        $script:Cfg = Initialize-HVHostile
        $null = Add-HVHostileVm -W $global:HVWorld -Name 'APP-NEW01' -Where 'host'
        Clear-HVMoveVolumes -W $global:HVWorld
        Add-HVMoveVolume -W $global:HVWorld -Name 'Cluster Virtual Disk (Bad_1)' -Path $Path -FreeGB 2000 -SizeGB 4000
    }

    It 'with a good volume next to it: the good one is taken, the move goes there, the console says why the other is not offered' {
        Add-HVMoveVolume -W $global:HVWorld -Name 'Cluster Virtual Disk (Good_2)' -Path 'C:\ClusterStorage\Volume2' -FreeGB 2000 -SizeGB 4000
        $run = Invoke-HVHostileRun -Cfg $script:Cfg -Answers @('3', '1')
        $run.Code | Should -Be 0
        $call = @($run.Calls | Where-Object { $_.Name -eq 'Move-VM' })
        $call.Count | Should -Be 1
        $call[0].Args.DestinationStoragePath | Should -BeExactly 'C:\ClusterStorage\Volume2\APP-NEW01'
        @($run.Console | Where-Object { $_ -match 'not offered: the cluster names a path for it that is not a plain drive path\.$' }).Count | Should -Be 1
        Get-HVUnsafeLines -Console $run.Console | Should -Be @()
        $run.Changes | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole')
    }
    It 'as the only volume: FAIL, nothing is moved, no changing command at all' {
        $run = Invoke-HVHostileRun -Cfg $script:Cfg -Answers @('3', '1')
        $run.Code | Should -Be 1
        @($run.Console | Where-Object { $_ -match '^  FAIL  The cluster has no workload volume: create one first' }).Count | Should -Be 1
        $run.Changes | Should -Be @()
        @($run.Calls | Where-Object { $_.Name -in $script:Six }).Count | Should -Be 0
        Get-HVUnsafeLines -Console $run.Console | Should -Be @()
        @((Get-HVMoveWhere -Id "$((Get-HVMoveVmOn -W $global:HVWorld -Where 'host' -Name 'APP-NEW01').VMId)")).Count | Should -Be 1
    }
}

Describe 'A volume with a quote in its path, and a volume named with a control character' {
    BeforeEach {
        $script:Cfg = Initialize-HVHostile
        $null = Add-HVHostileVm -W $global:HVWorld -Name 'APP-NEW01' -Where 'host'
        Clear-HVMoveVolumes -W $global:HVWorld
    }
    It 'a quote in the path is allowed by the rule of paths: the folder is under it, and the Command line holds it doubled in one constant' {
        $path = "C:\ClusterStorage\Vol';calc;'"
        Add-HVMoveVolume -W $global:HVWorld -Name 'Cluster Virtual Disk (Quote_1)' -Path $path -FreeGB 2000 -SizeGB 4000
        $run = Invoke-HVHostileRun -Cfg $script:Cfg -Answers @('3', '1')
        $run.Code | Should -Be 0
        $folder = "$path\APP-NEW01"
        @($run.Calls | Where-Object { $_.Name -eq 'Move-VM' })[0].Args.DestinationStoragePath | Should -BeExactly $folder
        foreach ($line in $run.Commands) { (Get-HVCommandTree -Text $line).Errors.Count | Should -Be 0 -Because $line }
        $go = @($run.Commands | Where-Object { $_ -match 'Move-VM ' })
        $go.Count | Should -Be 1
        @(Get-HVParameterValues -Text $go[0] -Command 'Compare-VM' -Parameter 'DestinationStoragePath') | Should -Be @($folder)
    }
    It 'a volume whose name carries a control character is moved to by its path; the console shows no such character' {
        $name = 'Cluster Virtual Disk (' + [char]0x1B + '[2J' + [char]0x07 + ')'
        Add-HVMoveVolume -W $global:HVWorld -Name $name -Path 'C:\ClusterStorage\Volume3' -FreeGB 2000 -SizeGB 4000
        $run = Invoke-HVHostileRun -Cfg $script:Cfg -Answers @('3', '1')
        $run.Code | Should -Be 0
        @($run.Calls | Where-Object { $_.Name -eq 'Move-VM' })[0].Args.DestinationStoragePath | Should -BeExactly 'C:\ClusterStorage\Volume3\APP-NEW01'
        Get-HVUnsafeLines -Console $run.Console | Should -Be @()
    }
}


Describe 'A volume named <Label>: the VM goes to it by its path; the name is shown cleaned' -ForEach $kinds {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $null = Add-HVHostileVm -W $global:HVWorld -Name 'APP-NEW01' -Where 'host'
        Clear-HVMoveVolumes -W $global:HVWorld
        Add-HVMoveVolume -W $global:HVWorld -Name "$Name Cluster Virtual Disk (Good_3)" -Path 'C:\ClusterStorage\Volume3' -FreeGB 2000 -SizeGB 4000
        $infra = "$Name Cluster Virtual Disk (Infrastructure_1)"
        Add-HVMoveVolume -W $global:HVWorld -Name $infra -Path 'C:\ClusterStorage\Infrastructure_1' -FreeGB 300 -SizeGB 500
        $script:Clean = Get-HVCleanName -Name $Name
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('3', '1')
    }
    It 'the volume of Azure Local itself is not offered, with a line that names it cleaned; the other volume is taken' {
        $script:Run.Code | Should -Be 0
        $text = "The volume $($script:Clean) Cluster Virtual Disk (Infrastructure_1) is not offered: it is Azure Local's own volume"
        @($script:Run.Console | Where-Object { $_ -match ('^  INFO  ' + [regex]::Escape($text)) }).Count | Should -Be 1
        $call = @($script:Run.Calls | Where-Object { $_.Name -eq 'Move-VM' })
        $call.Count | Should -Be 1
        $call[0].Args.DestinationStoragePath | Should -BeExactly 'C:\ClusterStorage\Volume3\APP-NEW01'
    }
    It 'the name is in no command, nothing else changed, the VM is on the node only, and the console shows no control or reordering character' {
        $script:Run.Changes | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole')
        foreach ($line in $script:Run.Commands) { (Get-HVCommandTree -Text $line).Errors.Count | Should -Be 0 -Because $line }
        @($script:Run.Commands | Where-Object { $_ -match [regex]::Escape($Name) }).Count | Should -Be 0
        $vm = Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1' -Name 'APP-NEW01'
        @(Get-HVMoveWhere -Id "$($vm.VMId)").Count | Should -Be 1
        Get-HVUnsafeLines -Console $script:Run.Console | Should -Be @()
        $script:Run.Remote | Should -Be 0
    }
}

Describe 'A volume whose path is 233 characters: the folder of a VM under it would be longer than 240 characters' {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $vm = Add-HVHostileVm -W $global:HVWorld -Name 'APP-NEW01' -Where 'host'
        Clear-HVMoveVolumes -W $global:HVWorld
        $path = 'C:\ClusterStorage\' + ('v' * 215)
        Add-HVMoveVolume -W $global:HVWorld -Name 'Cluster Virtual Disk (Long_1)' -Path $path -FreeGB 2000 -SizeGB 4000
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('3', '1')
        $script:Id = "$($vm.VMId)"
    }
    It 'no folder can be named: the move is refused by the check, and no changing command runs' {
        $script:Run.Code | Should -Be 1
        @($script:Run.Console | Where-Object { $_ -match '^  FAIL  no folder at the destination could be named for it$' }).Count | Should -Be 1
        $script:Run.Changes | Should -Be @()
        @($script:Run.Calls | Where-Object { $_.Name -in $script:Six }).Count | Should -Be 0
        @(Get-HVMoveWhere -Id $script:Id)[0].Where | Should -BeExactly 'host'
        Get-HVUnsafeLines -Console $script:Run.Console | Should -Be @()
    }
}
