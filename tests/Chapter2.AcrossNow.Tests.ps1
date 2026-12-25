# Step 16 of chapter 2 for real: what is read again before a VM is touched, an order whose answer was lost, a size that nobody could
# read, and VMs that do not all fit together (S-ACROSS-105 to -108, -137, S-PACE-8). The stand-ins: Helpers/Extra.Across.ps1. Fictional
# names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    function script:Reset-NowWorld { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks; Install-NowMocks }
    # The disks of a VM as the stand-in world has them now: the row that a run holds stays as it was read.
    function script:Install-NowMocks {
        Mock Get-MoveDiskFiles { @(@($global:HVAcross.Rows | Where-Object { "$($_.id)" -eq "$($Vm.VMId)" })[0].files) }
    }
    # The VM is another one from now on: the world gets a changed copy of its row.
    function global:Set-HVNowVm {
        param([string]$Name, [hashtable]$With)
        $global:HVAcross.Rows = @(foreach ($row in $global:HVAcross.Rows) {
                if ($row.name -ne $Name) { $row; continue }
                $new = $row.PSObject.Copy()
                foreach ($key in $With.Keys) { $new.$key = $With[$key] }
                $new
            })
    }
    # The cluster carries out the order to remove the role, or does not ($global:HVNowDone), and its answer is lost.
    function script:Set-NowLostAnswer {
        param([bool]$Done)
        $global:HVNowDone = $Done
        Mock Remove-ClusterVMGroup {
            [void]$global:HVAcross.Calls.Add("role-off $Cluster $Id")
            if ($global:HVNowDone) { $global:HVAcross.Roles[(Get-HVAcrossKey -Cluster $Cluster)].Remove($Id) }
            throw 'The RPC server is unavailable. (Exception from HRESULT: 0x800706BA)'
        }
    }
    # After the order to remove a role nobody can read the roles of a cluster any more.
    function script:Set-NowNoRoles {
        Mock Get-MoveRoleState {
            if (@($global:HVAcross.Calls | Where-Object { "$_" -like 'role-off *' }).Count) { return @{ State = 'unknown'; Group = $null; Why = 'no answer.' } }
            Get-HVAcrossRole -Cluster $Cluster -Id $Id
        }
    }
    function script:Get-NowCalls { param([string]$Like) return @($global:HVAcross.Calls | Where-Object { "$_" -like $Like }) }
    # What happens while the question of the move waits for its answer: right before the move reads the VM once more.
    function script:Set-NowMeanwhile {
        param([string]$Name, [hashtable]$With)
        $global:HVNowSet = @{ Name = $Name; With = $With }
        Mock Get-MoveCopyReady { Set-HVNowVm -Name $global:HVNowSet.Name -With $global:HVNowSet.With; @(@{ Kind = 'disk'; Leaf = 'x.vhdx' }) }
    }
}
AfterAll {
    Remove-Item -LiteralPath 'Function:\Set-HVNowVm' -ErrorAction SilentlyContinue
    Remove-Variable -Name HVAcross, HVNowDone, HVNowSet -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: an order whose answer was lost' {
    BeforeEach { Reset-NowWorld }

    # Given the cluster removes the role of APP-VM-01, and its answer is lost; When task V.2 ends with that error; Then the VM is not copied,
    # the run says that it is without the care of AZL-OLD, and task R.1 puts it back; and Given the cluster did not carry the order out; Then
    # the role is still there, and nothing is asked; and Given the roles cannot be read after the order; Then the run says that nobody knows
    # it, what a VM without a role means and where to look, and the VM counts as failed; and Given the cluster confirmed the order, and its
    # roles cannot be read after that; Then the role is known to be gone, and task R.1 puts it back; So that no VM stands without its
    # cluster's care unseen; As measured by the roles of AZL-OLD, the calls, the lines and the results of the run.
    It 'S-ACROSS-105: a role that was removed although the order failed is put back, and one that nobody can read is said' {
        Set-NowLostAnswer -Done $true
        $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y'
        $text = Get-HVAcrossText
        $text | Should -Match 'WARN APP-VM-01 is on AZL-N1 WITHOUT the care of AZL-OLD: ' -Because $text
        @($global:HVAcross.Roles['AZL-OLD'].Keys) | Should -Be @($script:One)
        @(Get-NowCalls -Like 'copy *').Count | Should -Be 0
        @(Get-HVAcrossResults)[0] | Should -Match 'task V\.2 failed: The RPC server is unavailable.*; it is back under the care of AZL-OLD'

        Reset-NowWorld
        Set-NowLostAnswer -Done $false
        $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y'
        $text = Get-HVAcrossText
        $text | Should -Not -Match 'WITHOUT the care|still cares for it'
        @(Get-NowCalls -Like 'role-on *').Count + @(Get-NowCalls -Like 'copy *').Count | Should -Be 0
        @($global:HVAcross.Roles['AZL-OLD'].Keys) | Should -Be @($script:One)

        Reset-NowWorld
        Set-NowLostAnswer -Done $true
        Set-NowNoRoles
        $run = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y'
        $text = Get-HVAcrossText
        $text | Should -Match ('WARN APP-VM-01 is on AZL-N1; whether AZL-OLD still cares for it is not known: task V\.2 ordered the removal of its role, ' +
            'and its roles could not be read after that \(no answer\)\. Look for its role in the cluster: without one AZL-OLD does not start it again ')
        @(Get-HVAcrossResults)[0] | Should -Match 'whether AZL-OLD still cares for it is not known'
        $run.Exit | Should -Not -Be 0

        Reset-NowWorld
        Set-NowNoRoles
        $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y'
        $text = Get-HVAcrossText
        $text | Should -Match 'WARN APP-VM-01 is on AZL-N1 WITHOUT the care of AZL-OLD: ' -Because $text
        $text | Should -Not -Match 'still cares for it is not known'
        @(Get-NowCalls -Like 'role-on *').Count | Should -Be 1
        @(Get-NowCalls -Like 'copy *').Count | Should -Be 0
    }
}

Describe 'Step 16: the VM is read once more before it is touched' {
    BeforeEach { Reset-NowWorld }

    # Given APP-VM-02 was off when task V.1 read it, and its owner starts it while the question of task V.3 waits; When the question is
    # answered with yes; Then the VM is not shut down and not copied, the row says in which state it was and is, and nothing was moved; So
    # that nobody's work is cut off by an answer about a VM that was off; As measured by the calls, the row and where the VM is.
    It 'S-ACROSS-106: a VM that was off when its move was asked about, and runs now, is left alone' {
        $global:HVAcross.Mark = @('APP-VM-02')
        Set-NowMeanwhile -Name 'APP-VM-02' -With @{ state = 'Running'; running = $true }
        $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'y'
        @(Get-NowCalls -Like 'copy *').Count | Should -Be 0
        Get-HVAcrossText | Should -Match 'APP-VM-02 was Off when its move was asked about, and is Running now\. Nothing was moved\.'
        @($global:HVAcross.Rows | Where-Object { $_.name -eq 'APP-VM-02' })[0].computer | Should -Be 'AZL-N2'
    }

    # Given somebody makes a checkpoint of APP-VM-01 while the question of task V.3 waits, so that it writes to another file; When the
    # question is answered with yes; Then the VM is not shut down and not copied, the row names the files that it has now, and the VM gets
    # its cluster role back; So that no copy is made from files that the VM does not use any more; As measured by the calls, the row and
    # the roles of AZL-OLD.
    It 'S-ACROSS-107: a VM whose disks are other files than its move was asked about is left alone' {
        $new = 'C:\ClusterStorage\UserStorage_1\APP-VM-01\Virtual Hard Disks\APP-VM-01_0F1E.avhdx'
        Set-NowMeanwhile -Name 'APP-VM-01' -With @{ files = @(@{ Path = $new; Parents = @() }); checkpoints = 1 }
        $null = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'y'
        @(Get-NowCalls -Like 'copy *').Count | Should -Be 0
        $text = Get-HVAcrossText
        $text | Should -Match 'the disks of APP-VM-01 are not the files any more that its move was asked about \(a checkpoint was made or deleted, or'
        $text | Should -Match "$([regex]::Escape("they are $new now. Nothing was moved."))"
        @($global:HVAcross.Roles['AZL-OLD'].Keys) | Should -Be @($script:One)
    }
}

Describe 'Step 16: a size that nobody could read' {
    BeforeEach { Reset-NowWorld; $global:HVAcross.Mark = @() }

    # Given the size of the disks of APP-VM-01 could not be read; When the scan adds up what the VMs need; Then line X-7 is NOT CHECKED and
    # names that VM although the rest fits; and Given the rest alone does not fit; Then the line is MISSING, and names it as well; So that
    # nobody begins a move of many VMs because a sum with a hole in it was called enough; As measured by the line.
    It 'S-ACROSS-108: the room is not called enough while the size of a VM is not known' {
        @($global:HVAcross.Rows)[0].usedGB = $null
        $null = Invoke-HVAcrossRun -Answers 'y'
        $blind = '; the size of APP-VM-01 could not be read, and it is not in this sum'
        $text = Get-HVAcrossText
        $text | Should -Match "WARN X-7 NOT CHECKED: .*2 VM\(s\) need 20 GB; 500 GB are free$blind\. Run the scan again\."
        Reset-NowWorld
        $global:HVAcross.Mark = @()
        # each of the other two fits alone, and both together do not
        $third = New-HVAcrossRow -Name 'APP-VM-03' -Id '33333333-3333-4333-8333-333333333333' -On 'AZL-N2' -State 'Off' -UsedGB 300 -Clustered $false
        $global:HVAcross.Rows = @($global:HVAcross.Rows) + @($third)
        @($global:HVAcross.Rows)[0].usedGB = $null
        @($global:HVAcross.Rows)[1].usedGB = 300
        $null = Invoke-HVAcrossRun -Answers 'y'
        Get-HVAcrossText | Should -Match "X-7 MISSING: .*3 VM\(s\) need 600 GB; 500 GB are free$blind\. Not all of them fit together"
    }

    # Given three VMs that each fit on the volume and do not all fit there together; When the marked one moves; Then line X-7 still warns, the
    # row of the scan says that not all of them fit, and it is no gap: the step is done, and the first page marks it so; and Given the size of
    # a VM was not read; Then the scan has a gap, as before; So that a step whose marked VMs have all moved does not read as not complete
    # because of VMs that nobody marked; As measured by the line, the rows, the exit code and the mark of step 16.
    It 'S-ACROSS-137: VMs that do not all fit together are a warning, and the step is done when the marked ones have moved' {
        Reset-NowWorld
        $third = New-HVAcrossRow -Name 'APP-VM-03' -Id '33333333-3333-4333-8333-333333333333' -On 'AZL-N2' -State 'Off' -UsedGB 300 -Clustered $false
        $global:HVAcross.Rows = @($global:HVAcross.Rows) + @($third)
        @($global:HVAcross.Rows)[1].usedGB = 300
        $run = Invoke-HVAcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        $text = Get-HVAcrossText
        $text | Should -Match 'WARN X-7 MISSING: .*3 VM\(s\) need 620 GB; 500 GB are free\. Not all of them fit together'
        $text | Should -Match 'OK checked: read: .* can move, .*; not all of them fit there together \(X-7\)'
        $text | Should -Not -Match 'not OK: '
        @($run.Rows | ForEach-Object { "$($_.Id) $($_.Result)" }) | Should -Be @('16.2 OK', '16.3 OK', '16.4 OK')
        $run.Exit | Should -Be 0
        Save-PhaseResult -Phase 16 -Code $run.Exit
        @(Get-FirstPageEntries -State (Read-PhaseState))[15].Mark | Should -Be 'done'
        $lines = @(@{ Id = 'X-7'; Result = 'OK' }, @{ Id = 'X-8'; Result = 'MISSING' })
        $scan = @{ Target = 'x'; From = @{ Name = 'AZL-OLD'; Nodes = @() }; To = @{ Name = 'AZL-NEW'; Nodes = @() }; Rows = @(1); Node = @{ Name = 'AZN-01' }
            Volume = @{ Path = 'x' }; List = @{ Can = @(1); Cannot = @() }; Left = @(); Doubt = '' }
        $check = Test-AcrossScanStep -Step @{ Data = @{ Scan = $scan; Lines = $lines } }
        "$($check.Gaps) $($check.Text)" | Should -Match '^False .*; not all of them fit there together \(X-8\)' -Because 'the memory is such a sum too'
        Reset-NowWorld
        $null = Invoke-HVAcrossRun -Answers 'y'
        Get-HVAcrossText | Should -Match '(?<!WARN )OK X-7 ' -Because 'a sum that fits is no warning'
        $global:HVAcross.Mark = @()
        @($global:HVAcross.Rows)[0].usedGB = $null
        @((Invoke-HVAcrossRun -Answers 'y').Rows)[0].Result | Should -Be 'GAPS'
        Get-HVAcrossText | Should -Match 'not OK: X-7 NOT CHECKED'
    }

    # Given VMs on AZL-OLD; When the list of task 16.4 is opened and left without a mark, or When no VM can move as it is; Then the step has
    # gaps, and is not done; and Given only Azure Local's own VM is left there; When the step runs; Then it is done, for nothing is left to
    # move; So that the first page never says that VMs moved because somebody looked at the list; As measured by the rows, the exit code and
    # the mark.
    It 'S-ACROSS-140: a list that was left without a mark is no move, as long as a VM is there' {
        $own = New-HVAcrossRow -Name "$('a' * 40)-control-plane-0-0c290c5b" -Id '99999999-9999-4999-8999-999999999999' -On 'AZL-N1' -UsedGB 20
        $own.platform = $true
        $held = New-HVAcrossRow -Name 'APP-control-plane-1' -Id '88888888-8888-4888-8888-888888888888' -On 'AZL-N1' -UsedGB 20
        $held.platform = $true
        foreach ($case in @{ Rows = '16.2 OK, 16.3 OK, 16.4 GAPS'; Exit = 1; Mark = 'stopped' },
            @{ Only = $held; Rows = '16.2 GAPS, 16.3 OK, 16.4 SKIP'; Exit = 1; Mark = 'stopped' },
            @{ Only = $own; Rows = '16.2 OK, 16.3 OK, 16.4 SKIP'; Exit = 0; Mark = 'done' }) {
            Reset-NowWorld
            $global:HVAcross.Mark = @()
            if ($case.Only) { $global:HVAcross.Roles['AZL-OLD'] = @{}; $global:HVAcross.Rows = @($case.Only) }
            $run = Invoke-HVAcrossRun -Answers 'y'
            @($run.Rows | ForEach-Object { "$($_.Id) $($_.Result)" }) -join ', ' | Should -Be $case.Rows -Because (Get-HVAcrossText)
            $run.Exit | Should -Be $case.Exit
            Save-PhaseResult -Phase 16 -Code $run.Exit
            @(Get-FirstPageEntries -State (Read-PhaseState))[15].Mark | Should -Be $case.Mark
        }
    }

    # Given moves on this way were measured, and the size of APP-VM-01 could not be read; When the scan tells the time; Then the time of
    # APP-VM-02 is told, and APP-VM-01 is named as one whose time is not; the page says the same; and Given no size could be read; Then no
    # time is told at all; So that no VM of unknown size counts as one that takes no time; As measured by the lines and the page.
    It 'S-PACE-8: a VM whose size could not be read is named, and is in no time' {
        $move = [ordered]@{ id = [guid]::NewGuid().ToString(); name = 'SRV-OLD'; fromCluster = 'AZL-OLD'; fromNode = 'AZL-N1'; fromFolder = 'x'
            toCluster = 'AZL-NEW'; toNode = 'AZN-01'; toFolder = 'y'; startedAt = '2026-12-20T10:00:00Z'; endedAt = '2026-12-20T11:00:00Z'
            result = 'moved by copy'; state = 'Running'; role = ''; seconds = 630; bytes = [int64]30GB; copySeconds = 600; disks = @(); kept = @()
            group = $null }
        Save-HVAcrossMoves -Moves @($move)
        @($global:HVAcross.Rows)[0].usedGB = $null
        $null = Invoke-HVAcrossRun -Answers 'y'
        $text = Get-HVAcrossText
        $text | Should -Match 'The 1 VM\(s\) that can move have 20 GB on disk\. One after the other, their moves take about 8 min\.'
        $text | Should -Match 'The size of APP-VM-01 could not be read: the time of that move is not told\.'
        $html = [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.cluster-move.html')) -replace '<[^>]+>', ' ' -replace '\s+', ' '
        $html | Should -Match 'APP-VM-01 AZL-N1 Running 4 GB \? not known: its size could not be read'
        $scan = @{ From = @{ Name = 'AZL-OLD' }; To = @{ Name = 'AZL-NEW' } }
        $said = @(Get-AcrossPaceSaid -Scan $scan -Rows @($global:HVAcross.Rows)[0] -Word 'can move')
        $said | Should -Be @('The size of APP-VM-01 could not be read: the time of that move is not told.')
    }
}
