# Phase 5, flow I (from the cluster to this server), the reads after the steps of a VM are guarded
# (a read that fails says that the VM may be without the cluster's care and where it was last seen, and the end table still comes);
# a VM whose role was removed and that is on one node while another node could not be asked is said to be without the cluster's care;
# a second check (I.3) that fails before anything was changed does not end the list; I.3 names the node its command uses; the test VM
# is told by its id; step I.2 says what is true for a VM that is off. Each test starts from a case that went wrong
# once and shows the fault gone. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'flow I: the end of one VM, with the reads mocked' {
    BeforeEach {
        $script:Lines = New-Object System.Collections.ArrayList
        Mock Write-Line { $null = $script:Lines.Add("$Status $Text") }
        Mock Save-MoveRecord { $true }
        Mock Invoke-MoveFinish { 0 }
        $script:Run = New-HVFixRun -Nodes @($global:HVFixN1, $global:HVFixN2)
        $script:Ctx = New-MoveCtx -Run $script:Run -Way 'to this server' -Row (New-HVFixRow) -Node $global:HVFixN1
        $script:Ctx.Touched = $true
        $script:Ctx.Entry = New-HVFixEntry -Way 'to this server' -Result 'role removed'
        Add-MoveEntry -Record $script:Run.Record -Entry $script:Ctx.Entry
    }
    It 'role removed, the VM on its node, another node not asked: the line says it is without the cluster care, R.1 waits' {
        $script:Ctx.Rows = @([pscustomobject]@{ Id = 'I.3'; Result = 'FAIL'; Detail = 'Hyper-V refuses the move now that the role is gone' })
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N1'); Unread = @('AZL-N2') } }
        Mock Get-MoveVM { [pscustomobject]@{ State = 'Running'; IsClustered = $false } }
        Mock Get-ClusterVMGroup { $null }
        Complete-MoveIn -Run $script:Run -Ctx $script:Ctx
        Should -Invoke Invoke-MoveFinish -Times 0
        $said = "^WARN vm1 is on AZL-N1 WITHOUT the cluster's care: .*AZL-N2 could not be asked.*Start phase 5 again when AZL-N2 answers: it offers"
        @($script:Lines | Where-Object { $_ -match $said }).Count | Should -Be 1
        "$($script:Run.Results[0].Result)" | Should -Match "without the cluster's care$"
        $script:Ctx.Entry.result | Should -Be 'role removed'
    }
    It 'the same with a role that cannot be read: the line says it may be without the cluster care and where it was last seen' {
        $script:Ctx.Rows = @([pscustomobject]@{ Id = 'I.4'; Result = 'FAIL'; Detail = 'the move failed' })
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N1'); Unread = @('AZL-N2') } }
        Mock Get-MoveVM { [pscustomobject]@{ State = 'Running'; IsClustered = $true } }
        Mock Get-ClusterVMGroup { throw 'The RPC server is unavailable.' }
        Complete-MoveIn -Run $script:Run -Ctx $script:Ctx
        @($script:Lines | Where-Object { $_ -match "^WARN vm1 was last seen on AZL-N1, .*it may be WITHOUT the cluster's care" }).Count | Should -Be 1
    }
    It 'a VM that still has its role is not said to be without the cluster care' {
        $script:Ctx.Rows = @([pscustomobject]@{ Id = 'I.2'; Result = 'FAIL'; Detail = 'x' })
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N1'); Unread = @('AZL-N2') } }
        Mock Get-MoveVM { [pscustomobject]@{ State = 'Running'; IsClustered = $true } }
        Mock Get-ClusterVMGroup { [pscustomobject]@{ Name = 'vm1'; State = 'Online'; Owner = 'AZL-N1' } }
        Complete-MoveIn -Run $script:Run -Ctx $script:Ctx
        @($script:Lines | Where-Object { $_ -match "WITHOUT the cluster's care" }).Count | Should -Be 0
    }
    It 'the VM cannot be read on its node after its steps: no error leaves, R.1 is asked, the result is noted' {
        $script:Ctx.Rows = @([pscustomobject]@{ Id = 'I.4'; Result = 'FAIL'; Detail = 'the move failed' })
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N1'); Unread = @() } }
        Mock Get-MoveVM { throw 'The RPC server is unavailable.' }
        Mock Get-ClusterVMGroup { $null }
        { Complete-MoveIn -Run $script:Run -Ctx $script:Ctx } | Should -Not -Throw
        Should -Invoke Invoke-MoveFinish -Times 1
        @($script:Run.Results).Count | Should -Be 1
        "$($script:Run.Results[0].Result)" | Should -Be 'failed at I.4: the move failed; its role was made again'
    }
    It 'neither the VM nor its role can be read after its steps: the line says where it was last seen, the entry stays open' {
        $script:Ctx.Rows = @([pscustomobject]@{ Id = 'I.4'; Result = 'FAIL'; Detail = 'the move failed' })
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N1'); Unread = @() } }
        Mock Get-MoveVM { throw 'The RPC server is unavailable.' }
        Mock Get-ClusterVMGroup { throw 'The cluster service is not running.' }
        { Complete-MoveIn -Run $script:Run -Ctx $script:Ctx } | Should -Not -Throw
        Should -Invoke Invoke-MoveFinish -Times 0
        $said = '^WARN vm1 was last seen on AZL-N1, and whether the cluster cares for it could not be read \(The cluster service is not running\.\): '
        @($script:Lines | Where-Object { $_ -match ($said + "it may be WITHOUT the cluster's care") }).Count | Should -Be 1
        $script:Run.Results[0].Kind | Should -Be 'failed'
        @(Get-MoveLeft -Record $script:Run.Record).Count | Should -Be 1
    }
    It 'flow O, the VM on one node while another was not asked: the line says it is without the cluster care' {
        $ctx = New-MoveCtx -Run $script:Run -Way 'to the cluster' -Row (New-HVFixRow -On 'THIS' -Clustered $false) -Node $global:HVFixN1
        $ctx.Started = $true; $ctx.Moved = $true
        $ctx.Rows = @([pscustomobject]@{ Id = 'O.2'; Result = 'OK'; Detail = '' })
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N1'); Unread = @('AZL-N2') } }
        Mock Get-MoveVM { [pscustomobject]@{ State = 'Running'; IsClustered = $false } }
        Mock Get-ClusterVMGroup { $null }
        Complete-MoveOut -Run $script:Run -Ctx $ctx
        @($script:Lines | Where-Object { $_ -match "^WARN vm1 is on AZL-N1 WITHOUT the cluster's care: " }).Count | Should -Be 1
    }
}

Describe 'flow I: a second check that fails before anything was changed for the VM' {
    BeforeEach {
        $script:Rows = @([pscustomobject]@{ Id = 'I.1'; Result = 'OK'; Detail = 'nothing stops the move' },
            [pscustomobject]@{ Id = 'I.2'; Result = 'SKIP'; Detail = 'it has no cluster role now' },
            [pscustomobject]@{ Id = 'I.3'; Result = 'FAIL'; Detail = 'Hyper-V refuses the move now that the role is gone: x' })
    }
    It 'the outcome is not a failure that ends the list, and the exit is 1, not 3' {
        $out = Get-MoveFlowOutcome -Ctx @{ Rows = $script:Rows; Blocked = @() }
        $out.Kind | Should -Be 'blocked'
        $out.Text | Should -BeLike 'not moved: step I.3 failed before anything was changed: *'
        $run = @{ Results = @(); Ended = '' }
        Add-MoveResult -Run $run -Name 'APP' -Result $out.Text -On 'AZL-N1' -Kind $out.Kind
        $run.Ended | Should -Be ''
        Get-MoveRunExit -Run $run | Should -Be 1
    }
    It 'after its role was removed, the same failure still ends the list with 3' {
        $out = Get-MoveFlowOutcome -Ctx @{ Rows = $script:Rows; Blocked = @(); Touched = $true }
        $out.Kind | Should -Be 'failed'
        $run = @{ Results = @(); Ended = '' }
        Add-MoveResult -Run $run -Name 'APP' -Result $out.Text -On 'AZL-N1' -Kind $out.Kind
        $run.Ended | Should -Be 'APP failed first'
        Get-MoveRunExit -Run $run | Should -Be 3
    }
    It 'I.3 is left out for a VM that had no cluster role at I.1, as I.2 is' {
        $ctx = @{ Node = $global:HVFixN1; Name = 'APP'; Id = $global:HVFixId; Halt = ''; Blocked = @(); Role = @{ State = 'none' }
            ListRow = @{ clustered = $true }; Plan = @{ To = 'hv-node-01.corp.example'; Folder = 'V:\Hyper-V\APP' }; Run = @{} }
        $step = New-MoveRecheckStep -Id 'I.3' -Ctx $ctx
        (& $step.Ready $ctx $step) | Should -Be 'it has no cluster role now'
    }
}

Describe 'flow I: I.3 names the node that its command uses' {
    It 'after I.1 found the VM on another node, the text of I.3 names that node' {
        $ctx = @{ Node = $global:HVFixN1; Name = 'APP'; Id = $global:HVFixId; Halt = ''; Blocked = @(); Role = @{ State = 'role' }
            ListRow = @{ clustered = $true }; Plan = @{ To = 'hv-node-01.corp.example'; Folder = 'V:\Hyper-V\APP' }; Run = @{} }
        $step = New-MoveRecheckStep -Id 'I.3' -Ctx $ctx
        $ctx.Node = $global:HVFixN2
        (& $step.Ready $ctx $step) | Should -Be ''
        ($step.What -join ' ') | Should -Match 'Hyper-V on AZL-N2 shows APP'
        ($step.What -join ' ') | Should -Not -Match 'AZL-N1'
        $step.Command | Should -Match 'azl-n2\.corp\.example'
    }
}

Describe 'the test VM is told by its id, never by its name' {
    It 'a VM of the cluster with the test VM name and another id is not the test VM; the VM of an open trip is' {
        $run = @{ Cfg = @{ VMName = 'VM01' }; Record = @{ Moves = @(); Proof = $null } }
        $here = [pscustomobject]@{ name = 'VM01'; id = '22222222-2222-3333-4444-555555555555' }
        $ids = @(Get-MoveTestIds -Run $run -HostRows @($here))
        Test-MoveIsTestVM -Ids $ids -Row ([pscustomobject]@{ name = 'VM01'; id = '99999999-2222-3333-4444-555555555555' }) | Should -BeFalse
        Test-MoveIsTestVM -Ids $ids -Row $here | Should -BeTrue
        $run.Record.Moves = @(New-HVFixEntry -Way 'test to the cluster' -Result 'moved' -Name 'OTHER')
        Test-MoveIsTestVM -Ids @(Get-MoveTestIds -Run $run -HostRows @()) -Row (New-HVFixRow -Name 'OTHER') | Should -BeTrue
    }
    It 'flow I lists a VM of the cluster that carries the test VM name' {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'VM01' -Node 'azl-n2'
        # It is the only VM, and a VM of its name is on this server: it is listed as one that cannot move, so nothing can be marked.
        $null = Invoke-HVIn -Marks @('Esc')
        $row = @(Get-HVInTable -Column 'Why' | Where-Object { $_.VM -eq 'VM01' -and $_.On -eq 'AZL-N2' })
        $row.Count | Should -Be 1
        $row[0].Why | Should -BeLike '*a VM of the same name (VM01) is on * already*'
    }
}

Describe 'flow I: step I.2 says what is true for the state of the VM' {
    It 'a VM that is off: it stays off on its node, it does not keep running' {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'D' -Node 'azl-n2' -Vm @{ State = 'Off' }
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y') | Should -Be 0
        Get-HVInAt 'The VM itself is not changed: it stays off on AZL-N2.' | Should -BeGreaterThan -1
        Get-HVInAt 'keeps running on AZL-N2' | Should -Be -1
    }
    It 'a VM that runs, with the care proven: it keeps running on its node' {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'X'
        Invoke-HVIn -Marks @('1') -Answers @('y', 'y', 'y') | Should -Be 0
        Get-HVInAt 'The VM itself is not changed and keeps running on AZL-N1.' | Should -BeGreaterThan -1
    }
}
