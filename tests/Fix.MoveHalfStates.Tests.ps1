# Half states of phase 5 as the operator sees them: a VM left without the cluster's care
# while this server's Windows is older than the cluster's, a plain no at O.3 when another node could not be asked at the end, the
# test VM left on a node by a T.2 whose check failed, the test VM of a proof that did not end on a node that cannot be asked, and a
# way back (T.6) that leaves a twin. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    function script:Get-Choices { return @($global:HVConsole | ForEach-Object { if ("$_" -match '^\s+(\d)\) (.+)$') { $Matches[2] } }) }
    $script:Four = @('Prove the path: make a test VM in the cluster and move it to this server', 'Move VMs from the cluster to this server',
        'Move VMs from this server to the cluster', 'Back to the first page')
    # Flow O under the build gap, and APP-NEW01 is Off on the node once Move-VM moved it: the check of O.2 fails there.
    function script:Invoke-GapRun {
        Initialize-HVOut -Care 'skipped'
        $global:HVWorld.HostBuild = '20348'
        Set-HVOutAfterMove {
            foreach ($fqdn in @($global:HVWorld.Nodes.Keys)) {
                foreach ($vm in @($global:HVWorld.Nodes[$fqdn].VMs)) { if ($vm.Name -eq 'APP-NEW01') { $vm.State = 'Off' } }
            }
        }
        return (Invoke-HVOutRun -Answers @('1', '1', 'y', 'y'))
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Under the build gap, a VM that flow O left on a node without the care is never put under it from this server' {
    It 'the check of O.2 fails with the VM on the node: the entry is closed, the WARN names the command for the node, no role is made' {
        Invoke-GapRun | Should -Be 3
        $id = "$((Get-HVOutEntries -Name 'APP-NEW01')[-1].id)"
        $entry = @(Get-HVOutEntries -Name 'APP-NEW01')[-1]
        $why = ("step O.3 did not run; this server's Windows is older than AZL-N1's, and the cluster's care was not proven from here: on " +
            "AZL-N1, run Add-ClusterVirtualMachineRole -VMId '$id'")
        $entry.result | Should -Be "moved, without the cluster's care: $why"
        $warn = "WARN APP-NEW01 is on AZL-N1 WITHOUT the cluster's care ($why): the cluster does not restart it when its node fails, and an " +
            'update run does not take it along'
        @($global:HVLines | Where-Object { $_ -eq $warn }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -match 'Finish what was left' }).Count | Should -Be 0
        @(Get-HVMoveCalls -Name 'Add-ClusterVirtualMachineRole').Count | Should -Be 0
    }
    It 'an open entry of such a VM (a run that ended during the move): the page names the command, offers no Finish, locks nothing' {
        $null = Invoke-GapRun
        $path = Get-HVMoveRecordPath
        $record = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        @($record.moves)[-1].result = 'moving'
        [System.IO.File]::WriteAllText($path, (ConvertTo-Json -InputObject $record -Depth 8))
        $id = "$(@($record.moves)[-1].id)"
        Clear-HVOutRun
        Invoke-HVOutRun -Pick '4' | Should -Be 2
        $warn = ("^WARN APP-NEW01 is on AZL-N1 WITHOUT the cluster's care since .+ \(Off\): the cluster does not restart it when its node " +
            "fails\. This server's Windows is older than AZL-N1's, and the cluster's care was not proven from here: on AZL-N1, run " +
            "Add-ClusterVirtualMachineRole -VMId '$id', then choose phase 5 again\.$")
        @(Get-HVLineMatch $warn).Count | Should -Be 1
        Get-Choices | Should -Be $script:Four
        @(Get-HVMoveCalls -Name 'Add-ClusterVirtualMachineRole').Count | Should -Be 0
        @((Read-HVOutRecord).moves)[-1].result | Should -Be 'moving'
    }
}

Describe 'Flow O: a plain no at O.3, then another node cannot be asked at the end of the VM' {
    BeforeEach {
        $script:Lines = New-Object System.Collections.ArrayList
        Mock Write-Line { $null = $script:Lines.Add("$Status $Text") }
        Mock Save-MoveRecord { $true }
        $script:Run = New-HVFixRun -Nodes @($global:HVFixN1, $global:HVFixN2)
        $script:Ctx = New-MoveCtx -Run $script:Run -Way 'to the cluster' -Row (New-HVFixRow -On 'THIS' -Clustered $false) -Node $global:HVFixN1
        $script:Entry = New-HVFixEntry -Way 'to the cluster' -Result 'moved'
        Add-MoveEntry -Record $script:Run.Record -Entry $script:Entry
        $script:Ctx.Entry = $script:Entry; $script:Ctx.Moved = $true; $script:Ctx.Started = $true
        $script:Ctx.Rows = @([pscustomobject]@{ Id = 'O.2'; Result = 'OK'; Detail = 'x' }, [pscustomobject]@{ Id = 'O.3'; Result = 'SKIP'; Detail = '' },
            [pscustomobject]@{ Id = 'O.4'; Result = 'OK'; Detail = 'x' })
        Mock Find-MoveVM { @{ Here = $false; Nodes = @('AZL-N1'); Unread = @('AZL-N2') } }
        Mock Get-MoveVM { [pscustomobject]@{ State = 'Running'; IsClustered = $false } }
        Mock Get-ClusterVMGroup { $null }
    }
    It 'the WARN gives the no as the reason and promises nothing; the entry is closed as after any plain no' {
        Complete-MoveOut -Run $script:Run -Ctx $script:Ctx
        @(Get-MoveLeft -Record $script:Run.Record).Count | Should -Be 0
        $script:Entry.result | Should -Be "moved, without the cluster's care: step O.3 was declined"
        $script:Entry.note | Should -Be 'vm1 is on AZL-N1; not asked: AZL-N2'
        $warn = ("WARN vm1 is on AZL-N1 WITHOUT the cluster's care (step O.3 was declined): the cluster does not restart it when its node fails, " +
            'and an update run does not take it along')
        @($script:Lines | Where-Object { $_ -eq $warn }).Count | Should -Be 1
        @($script:Lines | Where-Object { $_ -match 'could not be asked, and a second copy|Finish what was left' }).Count | Should -Be 0
        @($script:Lines | Where-Object { $_ -eq 'WARN vm1 is on AZL-N1; not asked: AZL-N2. Look for it before anything else is done with it.' }).Count |
            Should -Be 1
        $script:Run.Results[0].Kind | Should -Be 'failed'
    }
    It 'O.3 failed instead: the entry stays open and the WARN names the node that could not be asked (the control)' {
        $script:Ctx.Rows[1] = [pscustomobject]@{ Id = 'O.3'; Result = 'FAIL'; Detail = 'the cluster refused the role' }
        Complete-MoveOut -Run $script:Run -Ctx $script:Ctx
        @(Get-MoveLeft -Record $script:Run.Record).Count | Should -Be 1
        @($script:Lines | Where-Object { $_ -match "It is not put under the cluster's care now: AZL-N2 could not be asked" }).Count | Should -Be 1
    }
}

Describe 'Flow T: the test VM is left on the node' {
    BeforeEach { Initialize-HVProofTest }
    It 'the check of T.2 fails with the test VM Off on the node: a WARN line says where it is and what brings it back' {
        Set-HVOutAfterMove {
            foreach ($fqdn in @($global:HVWorld.Nodes.Keys)) {
                foreach ($vm in @($global:HVWorld.Nodes[$fqdn].VMs)) { if ($vm.Name -eq 'VM01') { $vm.State = 'Off' } }
            }
        }
        (Invoke-HVProof).Exit | Should -Be 3
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Off'
        @(Get-HVLineMatch "^WARN The test VM is still on AZL-N1: choose 'Prove the path' again to bring it back\.$").Count | Should -Be 1
    }
    It 'the node of a proof that did not end cannot be asked: the page says so, and does not say only that it is not on this server' {
        $one = Invoke-HVProof -Answers @('1', '1', '1', 'y', 'y', 'n', 'n')
        $one.Exit | Should -Be 2
        Get-HVProofPlaces | Should -Contain 'VM01@azl-n1=Running'
        Set-HVFixNoAccess -Fqdn @('azl-n1.corp.example')
        $null = Invoke-HVProof -Answers @('4')
        $warn = ("^WARN The test VM of a proof that did not end is found neither on this server nor on a usable node; not asked: AZL-N1\. " +
            "'Prove the path' goes on once AZL-N1 can be asked\.$")
        @(Get-HVLineMatch $warn).Count | Should -Be 1
        @(Get-HVLineMatch '^INFO The test VM VM01 was not found on this server\.$').Count | Should -Be 0
    }
}

Describe 'Flow T: the way back (T.6) leaves a twin of the test VM on the node' {
    BeforeAll {
        Initialize-HVProofTest
        $global:HVFixMoves = 0
        Set-HVOutAfterMove {
            $global:HVFixMoves = [int]$global:HVFixMoves + 1
            if ($global:HVFixMoves -eq 1) { $global:HVWorld.MoveLeavesTwin = @('VM01') }
        }
        $script:One = Invoke-HVProof
        $script:Lines1 = @($global:HVLines)
        $script:Rec1 = Get-HVProofRecord
        $script:Trip1 = Get-MoveTestTrip -Record (Read-MoveRecord)
        $global:HVWorld.MoveLeavesTwin = @()
        $script:Two = Invoke-HVProof -Answers @('4')
        $script:Lines2 = @($global:HVLines)
    }
    It 'run 1 fails at T.6, and its WARN says that the test VM is a twin' {
        $script:One.Exit | Should -Be 3
        Get-HVProofPlaces | Should -Contain 'VM01@host=Running'
        @(Get-HVProofPlaces | Where-Object { $_ -like 'VM01@azl-n*' }).Count | Should -Be 1
        $twin = '^WARN The test VM is registered on this server and on AZL-N1: a twin\. Two copies of one VM must never run\.$'
        @($script:Lines1 | Where-Object { $_ -match $twin }).Count | Should -Be 1
        @($script:Lines1 | Where-Object { $_ -match "'Prove the path' brings it back" }).Count | Should -Be 0
    }
    It 'the trip stays open: the record has no way back that moved' {
        @($script:Rec1.moves | Where-Object { $_.way -eq 'test back' }).Count | Should -Be 0
        $script:Trip1 | Should -Not -BeNullOrEmpty
    }
    It 'the next page names the twin' {
        $twin = '^WARN The test VM is registered on this server and on AZL-N1: a twin\. Two copies of one VM must never run\.$'
        @($script:Lines2 | Where-Object { $_ -match $twin }).Count | Should -Be 1
        @($script:Lines2 | Where-Object { $_ -match '^INFO The test VM VM01 is on this server\.$' }).Count | Should -Be 0
    }
}
