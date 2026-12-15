# The fit of the stand-in world of phase 5 and the product code of phase 5: one plain run per flow, every question answered yes, and
# the audit of the commands and parameters that the code calls. These are not the scenario tests: they prove that the code runs on
# the world and the world answers what the code asks. A fault of the product is a test tagged Defect.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:N1 = 'azl-n1.corp.example'
}
AfterAll { Restore-HVEnvironment }

Describe 'the code of phase 5 and the commands of the world' {
    BeforeAll { $script:Audit = Get-HVMoveAudit }
    It 'the audit reads the code: the cluster, move and storage commands are among the calls' {
        $called = @($script:Audit.Called.Keys)
        foreach ($name in 'Compare-VM', 'Move-VM', 'Get-ClusterGroup', 'Remove-ClusterGroup', 'Add-ClusterVirtualMachineRole', 'Get-VM') {
            $called | Should -Contain $name
        }
    }
    It 'every parameter that a call writes out exists on the stub or the real command' {
        $script:Audit.Unknown | Should -BeNullOrEmpty
    }
    It 'every command that the code calls is a command of the module, a stub of the world or a real command' {
        $script:Audit.Missing | Should -BeNullOrEmpty
    }
    It 'phase 5 opens no remote session: no Invoke-Command and no PSSession in its code' {
        @($script:Audit.Remote | Where-Object { $_ -ne 'Invoke-CimMethod' }) | Should -BeNullOrEmpty
        @(Get-HVMoveCimMethods) | Should -Be @('Invoke-MovePlannedDestroy:DestroySystem') -Because 'one method of the WMI service of Hyper-V, in one place'
        (Get-Command -Name Invoke-Command -CommandType Function -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
    }
}

Describe 'the helpers of a run' {
    BeforeEach { Initialize-HVMoveTest }
    It 'the audit names a parameter that a stub does not have, and accepts the common ones and a unique short form' {
        $cmd = Get-Command -Name Move-VM
        @(Get-HVMoveUnknownParams -Command $cmd -Written @{ Bogus = $true; ErrorAction = $true; CompatibilityReport = $true }) | Should -Be @('Bogus')
        @(Get-HVMoveUnknownParams -Command $cmd -Written @{ Compat = $true }) | Should -BeNullOrEmpty
    }
    It 'Clear-HVMoveRun empties the calls and the recorded commands of the run' {
        Add-HVMoveCall -Name 'Move-VM' -Values @{ Id = 'x' }
        Get-HVMoveCalls 'Move-VM' | Should -HaveCount 1
        Clear-HVMoveRun
        Get-HVMoveCalls | Should -BeNullOrEmpty
        Get-HVChangeCalls | Should -BeNullOrEmpty
    }
    It 'Start-HVMovePhase names the cluster of the world in the settings and returns the exit code of the phase' {
        (New-HVMoveCfg).ClusterName | Should -Be 'AZL-OLD'
        Start-HVMovePhase -Choice 4 | Should -Be 2
        $global:HVAnswers.Count | Should -Be 0
    }
    It 'Start-HVMovePhase marks by the keys of the list: key 3 takes the third line' {
        $null = Set-HVMoveProof
        Start-HVMovePhase -Choice 2 -Mark 3 | Should -Be 0
        Get-HVConsoleMatch '^\s+\[x\] 3  APP-DB02 ' | Should -Not -BeNullOrEmpty
        Get-HVConsoleMatch '^  INFO  APP-DB02 \(now on this server, moved in \d\d:\d\d\): moved$' | Should -HaveCount 1
    }
    It 'Read-HVMoveRecord reads the record that the run wrote, and says $null when there is none' {
        Read-HVMoveRecord | Should -BeNullOrEmpty
        $null = Set-HVMoveProof -Care 'skipped'
        (Read-HVMoveRecord).proof.care | Should -Be 'skipped'
    }
}

Describe 'the page: Microsoft and live moves' {
    BeforeAll {
        Initialize-HVMoveTest
        $null = Set-HVMoveProof
        $script:Exit = Start-HVMovePhase -Choice 4
    }
    It 'a run that chooses Back to the first page changes nothing' {
        $script:Exit | Should -Be 2
        Get-HVMoveChanges | Should -BeNullOrEmpty
    }
    It 'the WARN line names what Microsoft supports in each direction' {
        $text = 'Onto Azure Local it supports the move of a VM that is shut down; away from Azure Local it names no supported way at all.'
        Get-HVLineMatch ([regex]::Escape($text)) | Should -Not -BeNullOrEmpty
    }
}

Describe 'flow T: prove the path, every question answered yes' {
    BeforeAll {
        Initialize-HVMoveTest
        # The proof of earlier versions (this server's test VM to a node and back): the wizard still runs it to finish such a trip.
        Install-HVOldProof
        $script:W = $global:HVWorld
        $script:Test = Get-HVMoveVmOn -W $script:W -Where 'host' -Name 'VM01'
        $script:Mac = "$($script:Test.TestNics[0].MacAddress)"
        $script:Exit = Start-HVMovePhase -Choice 1 -Answers @('1', '1')
        $script:Record = Read-HVMoveRecord
    }
    It 'ends with exit code 0 and a table of seven steps that are all OK' {
        $script:Exit | Should -Be 0
        foreach ($id in 'T.1', 'T.2', 'T.3', 'T.4', 'T.5', 'T.6', 'T.7') {
            Get-HVConsoleMatch "(?m)^  $([regex]::Escape($id)) +.+ OK +\d\d:\d\d" | Should -HaveCount 1
        }
    }
    It 'the test VM is back on this server, once, running, in its folder, with its MAC address, and not clustered' {
        $at = @(Get-HVMoveWhere -Id "$($script:Test.VMId)")
        $at.Count | Should -Be 1
        $at[0].Where | Should -Be 'host'
        $vm = $at[0].Vm
        $vm.State | Should -Be 'Running'
        $vm.IsClustered | Should -BeFalse
        $vm.Path | Should -Be 'V:\Hyper-V\VM01'
        "$($vm.TestNics[0].MacAddress)" | Should -Be $script:Mac
        $vm.MoveCount | Should -Be 2
    }
    It 'the cluster has no role for it any more, and the node has nothing of it left' {
        $script:W.ClusterRoles.ContainsKey("$($script:Test.VMId)".ToLower()) | Should -BeFalse
        @(Get-HVMoveList -Where $script:N1 | Where-Object { $_.Name -eq 'VM01' }) | Should -BeNullOrEmpty
    }
    It 'four changing commands, in the order of the steps: move, role made, role removed, move back' {
        Get-HVMoveChanges | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole', 'Remove-ClusterGroup', 'Move-VM')
    }
    It 'each changing command carries the arguments that the step shows' {
        $moves = @(Get-HVMoveCalls 'Move-VM')
        $moves.Count | Should -Be 2
        $moves[0].Args.DestinationHost | Should -Be $script:N1
        $moves[0].Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume1\HVNode-PathTest\VM01'
        $moves[1].Args.DestinationHost | Should -Be 'hv-node-01.corp.example'
        $moves[1].Args.DestinationStoragePath | Should -Be 'V:\Hyper-V\VM01'
        $add = @(Get-HVMoveCalls 'Add-ClusterVirtualMachineRole')
        $add[0].Args.Cluster | Should -Be 'azl-old.corp.example'
        $add[0].Args.VMId | Should -Be "$($script:Test.VMId)"
        $remove = @(Get-HVMoveCalls 'Remove-ClusterGroup')
        $remove[0].Args.RemoveResources | Should -BeTrue
        $remove[0].Args.Force | Should -BeTrue
    }
    It 'the record holds the proof of the path with the cluster care proven, and both trips' {
        $script:Record.proof.cluster | Should -Be 'AZL-OLD'
        $script:Record.proof.node | Should -Be 'AZL-N1'
        $script:Record.proof.care | Should -Be 'proven'
        @($script:Record.moves | ForEach-Object { "$($_.way): $($_.result)" }) | Should -Contain 'test to the cluster: moved'
        @($script:Record.moves | ForEach-Object { "$($_.way): $($_.result)" }) | Should -Contain 'test back: moved'
    }
}

Describe 'flow I: one clustered running VM from the cluster to this server' {
    BeforeAll {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $null = Set-HVMoveProof
        $script:Vm = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-SQL01'
        $script:Mac = "$($script:Vm.TestNics[0].MacAddress)"
        $script:Exit = Start-HVMovePhase -Choice 2 -Mark 1
        $script:Record = Read-HVMoveRecord
    }
    It 'lists the VM first among those that can move, and ends with exit code 0' {
        $script:Exit | Should -Be 0
        Get-HVConsoleMatch '^\s+\[x\] 1  APP-SQL01 ' | Should -Not -BeNullOrEmpty
        Get-HVConsoleMatch '^  INFO  APP-SQL01 \(now on this server, moved in \d\d:\d\d\): moved$' | Should -HaveCount 1
    }
    It 'the VM is on this server once, still running, in its folder, with its MAC address, and not clustered' {
        $at = @(Get-HVMoveWhere -Id "$($script:Vm.VMId)")
        $at.Count | Should -Be 1
        $at[0].Where | Should -Be 'host'
        $at[0].Vm.State | Should -Be 'Running'
        $at[0].Vm.IsClustered | Should -BeFalse
        $at[0].Vm.Path | Should -Be 'V:\Hyper-V\APP-SQL01'
        "$($at[0].Vm.TestNics[0].MacAddress)" | Should -Be $script:Mac
    }
    It 'its cluster role is gone and the node has nothing of it left' {
        $script:W.ClusterRoles.ContainsKey("$($script:Vm.VMId)".ToLower()) | Should -BeFalse
        @(Get-HVMoveList -Where $script:N1 | Where-Object { $_.Name -eq 'APP-SQL01' }) | Should -BeNullOrEmpty
    }
    It 'two changing commands: the role removed first, then the move' {
        Get-HVMoveChanges | Should -Be @('Remove-ClusterGroup', 'Move-VM')
        $remove = @(Get-HVMoveCalls 'Remove-ClusterGroup')[0]
        $remove.Args.VMId | Should -Be "$($script:Vm.VMId)"
        $remove.Args.RemoveResources | Should -BeTrue
        $remove.Args.Force | Should -BeTrue
        $move = @(Get-HVMoveCalls 'Move-VM')[0]
        $move.Args.DestinationHost | Should -Be 'hv-node-01.corp.example'
        $move.Args.DestinationStoragePath | Should -Be 'V:\Hyper-V\APP-SQL01'
    }
    It 'the record keeps the facts of the role for the way back: the entry is moved, with the role name' {
        $entry = @($script:Record.moves | Where-Object { $_.vm -eq 'APP-SQL01' })[-1]
        $entry.way | Should -Be 'to this server'
        $entry.result | Should -Be 'moved'
        $entry.group.name | Should -Be 'APP-SQL01'
        $entry.fromFolder | Should -Be 'C:\ClusterStorage\Volume1\APP-SQL01'
    }
}

Describe 'flow O: that VM back to the cluster and under the cluster care' {
    BeforeAll {
        Initialize-HVMoveTest
        $script:W = $global:HVWorld
        $null = Set-HVMoveProof
        $script:Vm = Get-HVMoveVmOn -W $script:W -Where $script:N1 -Name 'APP-SQL01'
        $script:Mac = "$($script:Vm.TestNics[0].MacAddress)"
        $script:Way = Start-HVMovePhase -Choice 2 -Mark 1
        $script:Exit = Start-HVMovePhase -Choice 3 -Mark 1 -Answers @('1', '1')
        $script:Record = Read-HVMoveRecord
    }
    It 'the run in the other direction before it ended with 0, and this run ends with 0' {
        $script:Way | Should -Be 0
        $script:Exit | Should -Be 0
        Get-HVConsoleMatch '^  INFO  APP-SQL01 \(now on AZL-N1, moved in \d\d:\d\d\): moved$' | Should -HaveCount 1
    }
    It 'the VM is on the node once, running, in the folder it came from, with its MAC address, under the cluster care' {
        $at = @(Get-HVMoveWhere -Id "$($script:Vm.VMId)")
        $at.Count | Should -Be 1
        $at[0].Where | Should -Be $script:N1
        $at[0].Vm.State | Should -Be 'Running'
        $at[0].Vm.IsClustered | Should -BeTrue
        $at[0].Vm.Path | Should -Be 'C:\ClusterStorage\Volume1\APP-SQL01'
        "$($at[0].Vm.TestNics[0].MacAddress)" | Should -Be $script:Mac
    }
    It 'the cluster has a role for it again, Online, with its old name, on the node that holds it' {
        $role = $script:W.ClusterRoles["$($script:Vm.VMId)".ToLower()]
        $role | Should -Not -BeNullOrEmpty
        $role.Name | Should -Be 'APP-SQL01'
        $role.State | Should -Be 'Online'
        $role.Owner | Should -Be 'AZL-N1'
    }
    It 'this server holds nothing of it any more' {
        @(Get-HVMoveList -Where 'host' | Where-Object { $_.Name -eq 'APP-SQL01' }) | Should -BeNullOrEmpty
    }
    It 'two changing commands: the move, then the role made with its old name' {
        Get-HVMoveChanges | Should -Be @('Move-VM', 'Add-ClusterVirtualMachineRole')
        $move = @(Get-HVMoveCalls 'Move-VM')[0]
        $move.Args.DestinationHost | Should -Be $script:N1
        $move.Args.DestinationStoragePath | Should -Be 'C:\ClusterStorage\Volume1\APP-SQL01'
        $add = @(Get-HVMoveCalls 'Add-ClusterVirtualMachineRole')[0]
        $add.Args.Cluster | Should -Be 'azl-old.corp.example'
        $add.Args.Name | Should -Be 'APP-SQL01'
    }
    It 'the record says the way back ended with the cluster role made' {
        $entry = @($script:Record.moves | Where-Object { $_.vm -eq 'APP-SQL01' })[-1]
        $entry.way | Should -Be 'to the cluster'
        $entry.result | Should -Be 'role made'
    }
}
