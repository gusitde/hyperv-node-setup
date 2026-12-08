# Phase 5, flow O (from this server to the cluster), a VM that flow O left on a node without the
# cluster's care because step O.3 failed, did not run, or its role could not be read, stays open in the record, and the next start of
# phase 5 offers it as 'Finish what was left'; a plain no to O.3 (and O.3 not offered for an older Windows) is warned in the run and
# does not lock the page. A read that fails after the move does not end the phase. Each test starts from a case that went
# wrong once and shows the fault gone. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'flow O: a VM left on a node without the cluster care by a step that failed or did not run is offered again' {
    BeforeEach { Initialize-HVOut }
    It 'O.3 failed: the entry stays moved with the reason, the run says what the next start does, and the next start finishes it' {
        $global:HVWorld.ClusterAddFails = 'the cluster refused the role'
        Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y') | Should -Be 3
        $entry = @(Get-HVOutEntries -Name 'APP-NEW01')[-1]
        $entry.result | Should -Be 'moved'
        $entry.note | Should -Be "without the cluster's care: step O.3 failed: the cluster refused the role"
        $said = "^WARN APP-NEW01 is on AZL-N1 WITHOUT the cluster's care \(step O\.3 failed: the cluster refused the role\): .*"
        (Get-HVLineMatch ($said + "Start phase 5 again: it offers 'Finish what was left' for it\.$")).Count | Should -Be 1
        $global:HVWorld.ClusterAddFails = $null
        Clear-HVMoveRun
        Invoke-HVOutRun -Pick '1' -Answers @('y') | Should -Be 0
        (Get-HVLineMatch "^WARN APP-NEW01 is on AZL-N1 WITHOUT the cluster's care since ").Count | Should -Be 1
        (Get-HVConsoleMatch 'Prove the path: move the test VM').Count | Should -Be 0
        Assert-HVOutChanges @{ 'Add-ClusterVirtualMachineRole' = 1 }
        @(Get-HVOutEntries -Name 'APP-NEW01')[-1].result | Should -Be 'role made'
    }
    It 'O.3 left out because the node drains after the move: the entry stays moved, and the next start shows it and locks the page' {
        Set-HVOutNodeFlip -After 2 -Node 'AZL-N1' -State 'Up' -Drain 'InProgress'
        Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y') | Should -Be 1
        $entry = @(Get-HVOutEntries -Name 'APP-NEW01')[-1]
        $entry.result | Should -Be 'moved'
        $entry.note | Should -Be "without the cluster's care: step O.3 was not offered: AZL-N1 is being drained now"
        Clear-HVMoveRun
        Invoke-HVOutRun -Pick '2' | Should -Be 2
        (Get-HVConsoleMatch "Finish what was left: put APP-NEW01 back under the cluster's care").Count | Should -BeGreaterThan 0
        (Get-HVConsoleMatch 'Move VMs from this server to the cluster').Count | Should -Be 0
    }
}

Describe 'flow O: a plain no to O.3, or O.3 not offered for an older Windows, is warned and does not lock the page' {
    It 'a no at O.3: the entry ends as moved, without the cluster care, and the next start offers the three flows' {
        Initialize-HVOut
        Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'n') | Should -Be 1
        @(Get-HVOutEntries -Name 'APP-NEW01')[-1].result | Should -Be "moved, without the cluster's care: step O.3 was declined"
        (Get-HVLineMatch "^WARN APP-NEW01 is on AZL-N1 WITHOUT the cluster's care \(step O\.3 was declined\): ").Count | Should -Be 1
        (Get-HVLineMatch "Start phase 5 again: it offers 'Finish what was left'").Count | Should -Be 0
        Clear-HVMoveRun
        Invoke-HVOutRun -Pick '4' | Should -Be 2
        (Get-HVConsoleMatch 'Prove the path: move the test VM').Count | Should -BeGreaterThan 0
        (Get-HVConsoleMatch 'Finish what was left').Count | Should -Be 0
    }
    It 'O.3 not offered because this server is older: the entry ends as moved, without the cluster care' {
        Initialize-HVOut -Care 'skipped'
        $global:HVWorld.HostBuild = '20348'
        Invoke-HVOutRun -Answers @('1', '1', 'y', 'y') | Should -Be 1
        @(Get-HVOutEntries -Name 'APP-NEW01')[-1].result | Should -Match "^moved, without the cluster's care: step O\.3 was not offered: this server's"
    }
}

Describe 'flow O: the end of one VM, with the reads mocked' {
    BeforeEach {
        $script:Lines = New-Object System.Collections.ArrayList
        Mock Write-Line { $null = $script:Lines.Add("$Status $Text") }
        Mock Save-MoveRecord { $true }
        $script:Run = New-HVFixRun
        $script:Ctx = New-MoveCtx -Run $script:Run -Way 'to the cluster' -Row (New-HVFixRow -On 'THIS' -Clustered $false) -Node $global:HVFixN1
        $script:Entry = New-HVFixEntry -Way 'to the cluster' -Result 'moved'
        Add-MoveEntry -Record $script:Run.Record -Entry $script:Entry
        $script:Ctx.Entry = $script:Entry; $script:Ctx.Moved = $true; $script:Ctx.Started = $true
    }
    It 'O.3 failed: the entry stays open' {
        $script:Ctx.Rows = @([pscustomobject]@{ Id = 'O.2'; Result = 'OK'; Detail = '' }, [pscustomobject]@{ Id = 'O.3'; Result = 'FAIL'; Detail = 'refused' })
        Mock Get-MoveVM { [pscustomobject]@{ State = 'Running'; IsClustered = $false } }
        Mock Get-ClusterVMGroup { $null }
        Close-MoveOutOnNode -Run $script:Run -Ctx $script:Ctx -Out @{ Kind = 'failed'; Text = 'failed at O.3: refused' } -Node 'AZL-N1'
        @(Get-MoveLeft -Record $script:Run.Record).Count | Should -Be 1
    }
    It 'the role cannot be read: the entry stays open, and the line says it may be without the cluster care and where' {
        $script:Ctx.Rows = @([pscustomobject]@{ Id = 'O.3'; Result = 'OK'; Detail = 'x' })
        Mock Get-MoveVM { [pscustomobject]@{ State = 'Running'; IsClustered = $true } }
        Mock Get-ClusterVMGroup { throw 'The RPC server is unavailable.' }
        Close-MoveOutOnNode -Run $script:Run -Ctx $script:Ctx -Out @{ Kind = 'moved'; Text = 'moved' } -Node 'AZL-N1'
        @(Get-MoveLeft -Record $script:Run.Record).Count | Should -Be 1
        $said = "^WARN vm1 was last seen on AZL-N1, and whether the cluster cares for it could not be read \(The RPC server is unavailable\.\): it may be "
        @($script:Lines | Where-Object { $_ -match ($said + "WITHOUT the cluster's care") }).Count | Should -Be 1
        "$($script:Run.Results[0].Result)" | Should -Be "moved; left on AZL-N1, perhaps without the cluster's care"
    }
    It 'O.3 not reached because O.2 failed: the reason says it did not run (not declined), and the entry stays open' {
        $script:Ctx.Rows = @([pscustomobject]@{ Id = 'O.2'; Result = 'FAIL'; Detail = 'x' }, [pscustomobject]@{ Id = 'O.3'; Result = 'LEFT'; Detail = '' })
        Mock Get-MoveVM { [pscustomobject]@{ State = 'Off'; IsClustered = $false } }
        Mock Get-ClusterVMGroup { $null }
        Close-MoveOutOnNode -Run $script:Run -Ctx $script:Ctx -Out @{ Kind = 'failed'; Text = 'failed at O.2: x' } -Node 'AZL-N1'
        $script:Entry.note | Should -Be "without the cluster's care: step O.3 did not run"
        @(Get-MoveLeft -Record $script:Run.Record).Count | Should -Be 1
    }
    It 'the VM cannot be read on its node after the move (flow O): no error leaves, the result is noted, the role decides' {
        $script:Ctx.Rows = @([pscustomobject]@{ Id = 'O.3'; Result = 'FAIL'; Detail = 'refused' })
        Mock Get-MoveVM { throw 'The RPC server is unavailable.' }
        Mock Get-ClusterVMGroup { $null }
        { Close-MoveOutOnNode -Run $script:Run -Ctx $script:Ctx -Out @{ Kind = 'failed'; Text = 'failed at O.3: refused' } -Node 'AZL-N1' } |
            Should -Not -Throw
        @($script:Run.Results).Count | Should -Be 1
        @($script:Lines | Where-Object { $_ -match "^WARN vm1 is on AZL-N1 WITHOUT the cluster's care \(step O\.3 failed: refused\)" }).Count | Should -Be 1
        @(Get-MoveLeft -Record $script:Run.Record).Count | Should -Be 1
    }
}
