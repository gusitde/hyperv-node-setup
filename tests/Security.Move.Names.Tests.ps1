# Security of phase 5: a VM named by an attacker (the name is data from the cluster or from this server: a quote and a command, a control
# character, a character that reorders text, a parent path, a device name, 200 characters, a curved quote). For each name one VM goes from
# a node to this server (flow I) and then back (flow O, with the record), and a fresh VM goes from this server to the cluster. Each run proves
# three things: what was shown (the console shows no control or reordering character and names the VM cleaned), which changing commands ran
# (counted with the call log of the world, with their values), and where the VM is afterwards (both sides, and the record read back).
# The folder is the VM's id or a safe name and stays under the place that was chosen; the value reached each command as one parameter value;
# the product never opens a remote session. ASCII only: a special character is built from its number.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'Helpers/Extra.MoveHostile.ps1')
    $names = Get-HVHostileNames
    $unsafe = '[\x00-\x1F\x7F-\x9F\u202A-\u202E\u2066-\u2069]'
    $kinds = @($names.GetEnumerator() | ForEach-Object { @{ Label = $_.Key; Name = $_.Value; Leaf = 'id'; Unsafe = ($_.Value -match $unsafe) } })
    $kinds += @{ Label = 'an ordinary name'; Name = 'APP-WEB01'; Leaf = 'name'; Unsafe = $false }
    $kinds += @{ Label = 'a name with spaces and brackets'; Name = 'db 02 (old)'; Leaf = 'name'; Unsafe = $false }
    $kinds += @{ Label = 'a dot at the end'; Name = 'vm.'; Leaf = 'id'; Unsafe = $false }
    $kinds += @{ Label = 'a space at the end'; Name = 'vm '; Leaf = 'id'; Unsafe = $false }
    $kinds += @{ Label = 'a device name with an extension'; Name = 'nul.vhdx'; Leaf = 'id'; Unsafe = $false }
    $kinds += @{ Label = 'a dot first'; Name = '.vm'; Leaf = 'id'; Unsafe = $false }
    $kinds += @{ Label = 'a colon'; Name = 'C:x'; Leaf = 'id'; Unsafe = $false }
    $kinds += @{ Label = '81 characters'; Name = ('a' * 81); Leaf = 'id'; Unsafe = $false }
    $kinds += @{ Label = '80 characters'; Name = ('a' * 80); Leaf = 'name'; Unsafe = $false }
    $unsafeKinds = @($kinds | Where-Object { $_.Unsafe })
    $testKinds = @($kinds | Where-Object { $_.Name -ne 'APP-WEB01' })
    $nodeKinds = @($names.GetEnumerator() | ForEach-Object { @{ Label = $_.Key; Name = $_.Value; Refused = ($_.Value -ne 'CON') } })
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Allowed = @('GET-VM', 'COMPARE-VM', 'MOVE-VM', 'REMOVE-CLUSTERGROUP', 'ADD-CLUSTERVIRTUALMACHINEROLE')
}
AfterAll { Restore-HVEnvironment }

Describe 'A VM named <Label> goes from a node to this server and back' -ForEach $kinds {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $vm = Add-HVHostileVm -W $global:HVWorld -Name $Name -Where 'azl-n1'
        $script:Id = "$($vm.VMId)"
        $script:Clean = Get-HVCleanName -Name $Name
        $script:In = Invoke-HVHostileRun -Cfg $cfg -Answers @('2')
        $script:WhereIn = @(Get-HVMoveWhere -Id $script:Id)
        $script:RecordIn = Read-MoveRecord
        $script:Out = Invoke-HVHostileRun -Cfg $cfg -Answers @('3', '1', '1')
        $script:WhereOut = @(Get-HVMoveWhere -Id $script:Id)
        $script:RecordOut = Read-MoveRecord
    }

    It 'flow I moved it: exit 0; the role was removed once and the VM moved once, nothing else changed' {
        $script:In.Code | Should -Be 0
        $script:In.Changes | Should -Be @('Remove-ClusterGroup', 'Move-VM')
        $script:In.Remote | Should -Be 0
    }
    It 'the role was removed by the VM id, as one value, from the cluster of the settings' {
        $call = @($script:In.Calls | Where-Object { $_.Name -eq 'Remove-ClusterGroup' })
        $call.Count | Should -Be 1
        "$($call[0].Args.VMId)" | Should -BeExactly $script:Id
        $call[0].Args.Cluster | Should -BeExactly 'azl-old.corp.example'
        "$($call[0].Args.Name)" | Should -BeExactly '' -Because 'a role is taken by the id of its VM, never by a name'
    }
    It 'the folder on this server is <Leaf> of the VM, under Hyper-V''s folder of the settings, and it reached Move-VM as one value' {
        $call = @($script:In.Calls | Where-Object { $_.Name -eq 'Move-VM' })
        $call.Count | Should -Be 1
        $leaf = $(if ($Leaf -eq 'id') { $script:Id } else { $Name })
        $call[0].Args.DestinationStoragePath | Should -BeExactly "V:\Hyper-V\$leaf"
        "$($call[0].Args.Id)" | Should -BeExactly $script:Id
        $call[0].Args.DestinationHost | Should -BeExactly 'hv-node-01.corp.example'
    }
    It 'the VM is on this server and on no node afterwards, and the record says so' {
        $script:WhereIn.Count | Should -Be 1
        $script:WhereIn[0].Where | Should -BeExactly 'host'
        $script:RecordIn.State | Should -Be 'ok'
        $entry = @($script:RecordIn.Moves)
        $entry.Count | Should -Be 1
        $entry[0].id | Should -BeExactly $script:Id
        $entry[0].way | Should -Be 'to this server'
        $entry[0].result | Should -Be 'moved'
        $entry[0].vm | Should -BeExactly $script:Clean -Because 'the record keeps the name as the console shows it'
        $entry[0].group.name | Should -BeExactly $script:Clean
    }
    It 'the console names the VM cleaned: each control or reordering character is a question mark' {
        @($script:In.Console | Where-Object { $_ -match [regex]::Escape("reads $($script:Clean) again by its id") }).Count | Should -Be 1
        @($script:Out.Console | Where-Object { $_ -match [regex]::Escape("reads $($script:Clean) again by its id") }).Count | Should -Be 1
        @($script:In.Console | Where-Object { $_ -match [regex]::Escape("INFO  $($script:Clean) moves from AZL-N1") }).Count | Should -Be 1
    }
    It 'the console shows no control character and no character that reorders text, in the whole run' {
        Get-HVUnsafeLines -Console $script:In.Console | Should -Be @()
        Get-HVUnsafeLines -Console $script:Out.Console | Should -Be @()
    }
    It 'the Command lines of flow I hold the VM by its id: they parse, call only the commands of the move, and never hold the name' {
        $script:In.Commands.Count | Should -BeGreaterThan 2
        foreach ($line in $script:In.Commands) {
            $tree = Get-HVCommandTree -Text $line
            $tree.Errors.Count | Should -Be 0 -Because $line
            @($tree.Commands | Where-Object { $script:Allowed -notcontains $_ }).Count | Should -Be 0 -Because $line
            $tree.Expandable.Count | Should -Be 0 -Because $line
            if ($Leaf -eq 'id') { @($tree.Strings | Where-Object { $_.Contains($Name) }).Count | Should -Be 0 -Because $line }
        }
    }
    It 'flow O moved it back: exit 0; the VM moved once and was given its role once, nothing else changed' {
        $script:Out.Code | Should -Be 0
        $script:Out.Changes | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole')
        $script:Out.Remote | Should -Be 0
        $script:WhereOut.Count | Should -Be 1
        $script:WhereOut[0].Where | Should -BeExactly 'azl-n1.corp.example'
    }
    It 'it went back to the folder it came from on the volume, as one value; the node is a full name from the link' {
        $call = @($script:Out.Calls | Where-Object { $_.Name -eq 'Move-VM' })
        $call.Count | Should -Be 1
        $call[0].Args.DestinationStoragePath | Should -BeExactly 'C:\ClusterStorage\Volume1\HOSTILE-VM'
        $call[0].Args.DestinationHost | Should -BeExactly 'azl-n1.corp.example'
    }
    It 'the role got its old name as one value, and the Command line holds it as one quoted constant' {
        $call = @($script:Out.Calls | Where-Object { $_.Name -eq 'Add-ClusterVirtualMachineRole' })
        $call.Count | Should -Be 1
        "$($call[0].Args.Name)" | Should -BeExactly $script:Clean
        "$($call[0].Args.VMId)" | Should -BeExactly $script:Id
        $line = @($script:Out.Commands | Where-Object { $_ -match '^Add-ClusterVirtualMachineRole ' })
        $line.Count | Should -Be 1
        @(Get-HVParameterValues -Text $line[0] -Command 'Add-ClusterVirtualMachineRole' -Parameter 'Name') | Should -Be @($script:Clean)
        @(Get-HVParameterValues -Text $line[0] -Command 'Add-ClusterVirtualMachineRole' -Parameter 'VMId') | Should -Be @($script:Id)
        @(Get-HVParameterValues -Text $line[0] -Command 'Add-ClusterVirtualMachineRole' -Parameter 'Cluster') | Should -Be @('azl-old.corp.example')
    }
    It 'the record read back after both runs: the way back is the latest entry, role made' {
        $entries = @($script:RecordOut.Moves)
        $entries.Count | Should -Be 2
        $entries[1].way | Should -Be 'to the cluster'
        $entries[1].result | Should -Be 'role made'
        $entries[1].id | Should -BeExactly $script:Id
        $entries[1].folder | Should -BeExactly 'C:\ClusterStorage\Volume1\HOSTILE-VM'
    }
}

Describe 'A new VM named <Label> goes from this server to the cluster' -ForEach $kinds {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $vm = Add-HVHostileVm -W $global:HVWorld -Name $Name -Where 'host'
        $script:Id = "$($vm.VMId)"
        $script:Clean = Get-HVCleanName -Name $Name
        $script:Out = Invoke-HVHostileRun -Cfg $cfg -Answers @('3', '1', '1')
        $script:Where = @(Get-HVMoveWhere -Id $script:Id)
        $script:Record = Read-MoveRecord
    }

    It 'the VM moved once and was given a role once, nothing else changed; no remote session' {
        $script:Out.Code | Should -Be 0
        $script:Out.Changes | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole')
        $script:Out.Remote | Should -Be 0
    }
    It 'the folder on the cluster volume that was chosen is <Leaf> of the VM, and it reached Move-VM as one value' {
        $call = @($script:Out.Calls | Where-Object { $_.Name -eq 'Move-VM' })
        $call.Count | Should -Be 1
        $leaf = $(if ($Leaf -eq 'id') { $script:Id } else { $Name })
        $call[0].Args.DestinationStoragePath | Should -BeExactly "C:\ClusterStorage\Volume1\$leaf"
        $call[0].Args.DestinationStoragePath | Should -Not -Match '\.\.'
        "$($call[0].Args.Id)" | Should -BeExactly $script:Id
    }
    It 'the cluster made the role without a name from here: the Command line has the id and no -Name' {
        $call = @($script:Out.Calls | Where-Object { $_.Name -eq 'Add-ClusterVirtualMachineRole' })
        $call.Count | Should -Be 1
        "$($call[0].Args.Name)" | Should -BeExactly ''
        $line = @($script:Out.Commands | Where-Object { $_ -match '^Add-ClusterVirtualMachineRole ' })
        $line | Should -Be @("Add-ClusterVirtualMachineRole -Cluster 'azl-old.corp.example' -VMId '$($script:Id)'")
    }
    It 'the VM is on the node and nowhere else; the record names it cleaned, with the folder' {
        $script:Where.Count | Should -Be 1
        $script:Where[0].Where | Should -BeExactly 'azl-n1.corp.example'
        $entry = @($script:Record.Moves)
        $entry.Count | Should -Be 1
        $entry[0].vm | Should -BeExactly $script:Clean
        $entry[0].result | Should -Be 'role made'
        $entry[0].folder | Should -BeExactly $script:Out.Calls.Where({ $_.Name -eq 'Move-VM' })[0].Args.DestinationStoragePath
    }
    It 'the console shows no control character and no character that reorders text, in the whole run' {
        Get-HVUnsafeLines -Console $script:Out.Console | Should -Be @()
    }
    It 'every Command line parses, calls only the commands of the move, and holds no hostile name' {
        $script:Out.Commands.Count | Should -BeGreaterThan 1
        foreach ($line in $script:Out.Commands) {
            $tree = Get-HVCommandTree -Text $line
            $tree.Errors.Count | Should -Be 0 -Because $line
            @($tree.Commands | Where-Object { $script:Allowed -notcontains $_ }).Count | Should -Be 0 -Because $line
            if ($Leaf -eq 'id') { @($tree.Strings | Where-Object { $_.Contains($Name) }).Count | Should -Be 0 -Because $line }
        }
    }
}

Describe 'A VM named <Label>: the title of its flow in the console' -ForEach $unsafeKinds {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $null = Add-HVHostileVm -W $global:HVWorld -Name $Name -Where 'azl-n1'
        $script:In = Invoke-HVHostileRun -Cfg $cfg -Answers @('2')
        $script:Clean = Get-HVCleanName -Name $Name
    }
    It 'flow I shows the title "Move <name> to this server" without a control or reordering character' {
        $script:In.Code | Should -Be 0
        Get-HVUnsafeLines -Console $script:In.Console | Should -Be @()
        @($script:In.Console | Where-Object { $_ -eq "  Move $($script:Clean) to this server" }).Count | Should -Be 1
    }
}

Describe 'A new VM named <Label> and the title of the flow that moves it to the cluster' -ForEach $unsafeKinds {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $null = Add-HVHostileVm -W $global:HVWorld -Name $Name -Where 'host'
        $script:Out = Invoke-HVHostileRun -Cfg $cfg -Answers @('3', '1', '1')
        $script:Clean = Get-HVCleanName -Name $Name
    }
    It 'flow O shows the title "Move <name> to the cluster" without a control or reordering character' {
        $script:Out.Code | Should -Be 0
        Get-HVUnsafeLines -Console $script:Out.Console | Should -Be @()
        @($script:Out.Console | Where-Object { $_ -eq "  Move $($script:Clean) to the cluster" }).Count | Should -Be 1
    }
}

Describe 'A node or a cluster named <Label>: the link is refused, nothing is changed' -ForEach $nodeKinds {
    BeforeAll {
        $cfg = Initialize-HVHostile
        Install-HVMocksRealFindCluster
        $global:HVWorld.Cluster.Nodes[0].Name = $Name
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('2')
    }
    It 'exit 1 with one FAIL line that names the link, no changing command, no question, no remote session' {
        $script:Run.Code | Should -Be 1
        @($script:Run.Console | Where-Object { $_ -match '^  FAIL ' }).Count | Should -Be 1
        @($script:Run.Console | Where-Object { $_ -match '^  FAIL  The link with AZL-OLD: ' }).Count | Should -Be 1
        $script:Run.Changes | Should -Be @()
        $script:Run.Calls | Where-Object { $_.Name -in 'Move-VM', 'Remove-ClusterGroup', 'Add-ClusterVirtualMachineRole' } | Should -Be $null
        @($global:HVPrompts).Count | Should -Be 0
        $script:Run.Remote | Should -Be 0
    }
    It 'the line says why (no computer name, or no account of that name), shows it clean and cut short, and no page of the phase follows' {
        $why = $(if ($Refused) { 'is not a computer name' } else { 'no computer account named CON was found' })
        @($script:Run.Console | Where-Object { $_ -match $why }).Count | Should -Be 1
        Get-HVUnsafeLines -Console $script:Run.Console | Should -Be @()
        @($script:Run.Console | Where-Object { $_ -match 'a{61}' }).Count | Should -Be 0
        @($script:Run.Console | Where-Object { $_ -match '^==== STATE' }).Count | Should -Be 0
    }
}

Describe 'A cluster whose full name carries <Label>: the link is refused, nothing is changed' -ForEach @($nodeKinds | Where-Object { $_.Refused }) {
    BeforeAll {
        $cfg = Initialize-HVHostile
        Install-HVMocksRealFindCluster
        $global:HVWorld.Cluster.Fqdn = 'azl-old.corp.example' + $Name
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('2')
    }
    It 'exit 1, one FAIL line that is clean, no changing command, no remote session' {
        $script:Run.Code | Should -Be 1
        @($script:Run.Console | Where-Object { $_ -match '^  FAIL  The link with AZL-OLD: ' }).Count | Should -Be 1
        Get-HVUnsafeLines -Console $script:Run.Console | Should -Be @()
        $script:Run.Changes | Should -Be @()
        $script:Run.Remote | Should -Be 0
    }
}

Describe 'A test VM named <Label>: it is proven to the node and back' -ForEach $testKinds {
    BeforeAll {
        $cfg = Initialize-HVHostile -Extra @{ VMName = $Name }
        Install-HVOldProof
        $vm = Get-HVMoveVmOn -W $global:HVWorld -Where 'host' -Name 'VM01'
        $vm.Name = $Name; $vm.State = 'Off'
        $script:Off = Invoke-HVHostileRun -Cfg $cfg -Answers @('1', '1', '1')
        $vm.State = 'Running'
        $script:Id = "$($vm.VMId)"
        $script:Clean = Get-HVCleanName -Name $Name
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('1', '1', '1')
    }
    It 'a test VM that is off is refused with the command that starts it, the name as one quoted constant; nothing changed' {
        $script:Off.Code | Should -Be 3
        $script:Off.Changes | Should -Be @()
        $line = @($script:Off.Console | Where-Object { $_ -match '^  FAIL .*Start-VM -Name' })
        $line.Count | Should -Be 1
        $command = ($line[0] -replace '^.*(Start-VM -Name .*?); it needs no operating system.*$', '$1')
        @(Get-HVParameterValues -Text $command -Command 'Start-VM' -Parameter 'Name') | Should -Be @($script:Clean)
    }
    It 'the proof ran: the VM went to the node and came back, the role was made and taken away, nothing else changed' {
        $script:Run.Code | Should -Be 0
        $script:Run.Changes | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole', 'Remove-ClusterGroup', 'Move-VM')
        $script:Run.Remote | Should -Be 0
        @(Get-HVMoveWhere -Id $script:Id).Count | Should -Be 1
        @(Get-HVMoveWhere -Id $script:Id)[0].Where | Should -BeExactly 'host'
    }
    It 'the way there is the folder <Leaf> of the VM under HVNode-PathTest on the volume, the way back the folder it had, each as one value' {
        $calls = @($script:Run.Calls | Where-Object { $_.Name -eq 'Move-VM' })
        $calls.Count | Should -Be 2
        $leaf = $(if ($Leaf -eq 'id') { $script:Id } else { $Name })
        $calls[0].Args.DestinationStoragePath | Should -BeExactly "C:\ClusterStorage\Volume1\HVNode-PathTest\$leaf"
        $calls[1].Args.DestinationStoragePath | Should -BeExactly 'V:\Hyper-V\VM01'
        @((Read-MoveRecord).Proof.cluster) | Should -Be @('AZL-OLD')
    }
    It 'every Command line parses and holds no hostile name; the console shows no control or reordering character' {
        foreach ($line in $script:Run.Commands) {
            $tree = Get-HVCommandTree -Text $line
            $tree.Errors.Count | Should -Be 0 -Because $line
            if ($Leaf -eq 'id') { @($tree.Strings | Where-Object { $_.Contains($Name) }).Count | Should -Be 0 -Because $line }
        }
        Get-HVUnsafeLines -Console $script:Run.Console | Should -Be @()
    }
}
