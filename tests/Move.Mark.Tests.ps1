# The marking of VMs for a move (HyperVNode/Move/Critical.ps1, Move/Budget.ps1, Move/Pick.ps1, Wizard/VmDialog.ps1): the list holds
# every VM; only a critical finding keeps a VM from being marked, and such a VM is still listed with its reason; a warning does not;
# as VMs are marked their disks, memory and processors are added up against this server, and a mark that would overfill it is refused;
# the processors of the two sides do not stop a move by copy. The scenarios S-MARK-1 to S-MARK-13, one case each, named after its id.
# Given is the set-up, When the action, Then and As measured by the assertions. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # One VM of the list. -Set: fields that differ from a plain running VM with 40 GB on disk, 8 GB of memory and 2 virtual processors.
    function global:New-HVMarkRow {
        param([string]$Name, [hashtable]$Set = @{})
        $row = [ordered]@{ name = $Name; id = [guid]::NewGuid().ToString(); computer = 'AZL-N1'; state = 'Running'; running = $true; usedGB = 40
            memNeedGB = 8; cpu = 2; switches = 'ExtSwitch'; clustered = $true; version = '10.0'; passThrough = 0; devices = 0; sharedDisk = $false
            statusOk = $true; status = 'Operating normally'; cards = @(); factsWhy = @(); files = @() }
        foreach ($key in $Set.Keys) { $row[$key] = $Set[$key] }
        if ($row.state -ne 'Running') { $row.running = $false }
        return [pscustomobject]$row
    }
    # This server as the destination: 500 GB free on the data volume, 64 GB of free memory, the versions it runs, no VM of its own.
    function global:New-HVMarkTarget {
        param($FreeGB = 500, $FreeMemoryGB = 64)
        return @{ Side = 'host'; Label = 'HV-NODE-01'; Versions = @('9.0', '10.0'); FreeGB = $FreeGB; FreeMemoryGB = $FreeMemoryGB; Rows = @(); Unread = @()
            Unhealthy = @(); Stops = @(); Limit = '' }
    }
    # What this server has for the sums: 16 logical processors, 4 virtual processors that run here already, 4 for each logical one.
    function global:New-HVMarkBudget {
        param($FreeGB = 500, $FreeMemoryGB = 64)
        return @{ FreeGB = $FreeGB; FreeMemoryGB = $FreeMemoryGB; Logical = 16; CpuNow = 4; CpuWhy = ''; Ratio = 4 }
    }
}
AfterAll {
    foreach ($name in 'New-HVMarkRow', 'New-HVMarkTarget', 'New-HVMarkBudget') { Remove-Item -Path "function:global:$name" -ErrorAction SilentlyContinue }
    Remove-Variable -Name HVMarkCpu -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'What keeps a VM from being marked, and what only warns' {
    BeforeEach { Reset-HV; Install-HVMocks }

    It 'S-MARK-1: only a critical finding keeps a VM out: <Label>' -ForEach @(
        @{ Label = 'a pass-through disk'; Set = @{ passThrough = 1 }; Open = ''; Like = 'it has a pass-through disk*' }
        @{ Label = 'an assigned device'; Set = @{ devices = 1 }; Open = ''; Like = 'it has an assigned device or a GPU partition*' }
        @{ Label = 'a shared virtual disk'; Set = @{ sharedDisk = $true }; Open = ''; Like = 'it has a shared virtual disk*' }
        @{ Label = 'a version this server does not run'; Set = @{ version = '12.0' }; Open = ''; Like = 'its configuration version 12.0 does not run on*' }
        @{ Label = 'a VM of Azure Local itself'; Set = @{ name = 'azl-old-arcbridge-control-plane-0-7f3c'; platform = $true }; Open = ''
            Like = '*Azure Local itself*' }
        @{ Label = 'an entry that an earlier run left open'; Set = @{}; Open = 'an earlier run left it half done'; Like = 'an earlier run left it half done' }
        @{ Label = 'disks larger than what is free'; Set = @{ usedGB = 600 }; Open = ''; Like = 'too little free space on*' }
        @{ Label = 'more memory than is free'; Set = @{ memNeedGB = 80 }; Open = ''; Like = 'too little free memory on*' }
    ) {
        $row = New-HVMarkRow -Name 'APP01' -Set $Set
        $target = New-HVMarkTarget
        $all = @(@($Open) + @(Get-MoveVMBlockers -Row $row -Target $target) + @(Get-MoveRoomBlockers -Row $row -Target $target) | Where-Object { $_ })
        $parts = Split-MoveReasons -Row $row -Target $target -Open $Open -All $all
        @($parts.Critical).Count | Should -Be 1
        $parts.Critical[0] | Should -BeLike $Like
        @($parts.Warn).Count | Should -Be 0
    }

    It 'S-MARK-2: a warning keeps no VM out: <Label>' -ForEach @(
        @{ Label = 'an ISO'; Set = @{ iso = 1 }; Like = 'an ISO is attached*' }
        @{ Label = 'a virtual TPM'; Set = @{ tpm = $true }; Like = 'it has a virtual TPM*' }
        @{ Label = 'Hyper-V Replica'; Set = @{ replication = 'Primary' }; Like = 'Hyper-V Replica is set up for it*' }
        @{ Label = 'a state that is neither running nor off'; Set = @{ state = 'Saved' }; Like = 'its state is Saved*' }
        @{ Label = 'a fact that could not be read'; Set = @{ factsWhy = @('the cards of it could not be read on AZL-N1: access is denied') }
            Like = 'the cards of it could not be read*' }
    ) {
        $row = New-HVMarkRow -Name 'APP02' -Set $Set
        $all = @(Get-MoveVMBlockers -Row $row -Target (New-HVMarkTarget))
        $parts = Split-MoveReasons -Row $row -Target (New-HVMarkTarget) -All $all
        @($parts.Critical).Count | Should -Be 0 -Because 'the reasons to block are the critical ones, not the warnings'
        @($parts.Warn).Count | Should -Be 1
        $parts.Warn[0] | Should -BeLike $Like
        $out = @{ Can = @(); Cannot = @(); Warn = @() }
        Add-MoveListRow -Out $out -Row $row -Parts $parts
        @($out.Can).Count | Should -Be 1
        @($out.Warn).Count | Should -Be 1
        @($out.Cannot).Count | Should -Be 0
    }
}

Describe 'The marked VMs are added up against this server' {
    BeforeEach { Reset-HV; Install-HVMocks }

    It 'S-MARK-3: the sums: disks with their margin, the memory and the processors of the running VMs only' {
        $rows = @((New-HVMarkRow -Name 'A' -Set @{ usedGB = 100 }), (New-HVMarkRow -Name 'B' -Set @{ usedGB = 60; memNeedGB = 16; cpu = 4 }),
            (New-HVMarkRow -Name 'C' -Set @{ usedGB = 20; state = 'Off' }), (New-HVMarkRow -Name 'D' -Set @{ usedGB = $null; state = 'Off' }))
        $sum = Get-MoveBudgetSum -Rows $rows
        $sum.Count | Should -Be 4
        $sum.DiskGB | Should -Be 199 -Because '(100 + 60 + 20) x 1.05 + 10'
        $sum.MemoryGB | Should -Be 26 -Because '8 + 16 of the two that run, + 2; a VM that is off takes no memory'
        $sum.Cpu | Should -Be 6
        $sum.NoSize | Should -Be 1
        $none = Get-MoveBudgetSum -Rows @()
        @($none.DiskGB, $none.MemoryGB, $none.Cpu) | Should -Be @(0, 0, 0)
        (Get-MoveBudgetSum -Rows @(New-HVMarkRow -Name 'E' -Set @{ usedGB = 0 })).DiskGB | Should -Be 10 -Because 'one VM is judged as its own check judges it'
        $text = Get-MoveBudgetText -Budget (New-HVMarkBudget) -Sum $sum
        $text | Should -Be ('Marked: 4. Disks: 199.0 of 500.0 GB free. Memory of the running ones: 26.0 of 64.0 GB free. ' +
            'Virtual processors: 6 marked and 4 that run here, of at most 64. 1 marked VM(s) have no known disk size and are not in the disk sum.')
    }

    It 'S-MARK-4: a mark that would overfill the data volume is refused with the figures, and taken once another is unmarked' {
        $can = @((New-HVMarkRow -Name 'BIG1' -Set @{ usedGB = 250; state = 'Off' }), (New-HVMarkRow -Name 'BIG2' -Set @{ usedGB = 220; state = 'Off' }),
            (New-HVMarkRow -Name 'SMALL' -Set @{ usedGB = 30; state = 'Off' }))
        $guard = New-MoveMarkGuard -Can $can -Budget (New-HVMarkBudget -FreeGB 500)
        (Get-MoveMarkAnswer -Guard $guard -Index 0 -Marked @()).Allow | Should -BeTrue
        $no = Get-MoveMarkAnswer -Guard $guard -Index 1 -Marked @(0)
        $no.Allow | Should -BeFalse
        $no.Text | Should -Be ('BIG2 is not marked: with it, the disks of the marked VMs need 503.5 GB and the data volume has 500.0 GB free. ' +
            'Unmark another VM first, or move it in a second run.')
        (Get-MoveMarkAnswer -Guard $guard -Index 2 -Marked @(0)).Allow | Should -BeTrue -Because '250 and 30 with their margin are 304 GB'
        (Get-MoveMarkAnswer -Guard $guard -Index 1 -Marked @()).Allow | Should -BeTrue -Because 'with BIG1 unmarked, BIG2 fits'
        Get-MoveMarkStatus -Guard $guard -Marked @(0, 2) | Should -BeLike 'Marked: 2. Disks: 304.0 of 500.0 GB free.*'
    }

    It 'S-MARK-5: the memory of the running VMs is added up, and a mark that would need more than is free is refused' {
        $can = @((New-HVMarkRow -Name 'M1' -Set @{ memNeedGB = 32 }), (New-HVMarkRow -Name 'M2' -Set @{ memNeedGB = 32 }),
            (New-HVMarkRow -Name 'OFF' -Set @{ memNeedGB = 32; state = 'Off' }))
        $guard = New-MoveMarkGuard -Can $can -Budget (New-HVMarkBudget -FreeMemoryGB 64)
        $no = Get-MoveMarkAnswer -Guard $guard -Index 1 -Marked @(0)
        $no.Allow | Should -BeFalse
        $no.Text | Should -BeLike 'M2 is not marked: with it, the marked VMs that run need 66.0 GB of memory and 64.0 GB are free.*'
        (Get-MoveMarkAnswer -Guard $guard -Index 2 -Marked @(0)).Allow | Should -BeTrue -Because 'a VM that is off is moved off and takes no memory'
    }

    It 'S-MARK-6: the virtual processors of the running VMs are added to those that run here, and the limit is the report''s figure' {
        $can = @((New-HVMarkRow -Name 'C1' -Set @{ cpu = 32 }), (New-HVMarkRow -Name 'C2' -Set @{ cpu = 32 }), (New-HVMarkRow -Name 'C3' -Set @{ cpu = 28 }))
        $guard = New-MoveMarkGuard -Can $can -Budget (New-HVMarkBudget)
        $fits = Get-MoveMarkAnswer -Guard $guard -Index 2 -Marked @(0)
        $fits.Allow | Should -BeTrue -Because '32 + 28 + 4 that run here are 64, the limit of 16 logical processors'
        $no = Get-MoveMarkAnswer -Guard $guard -Index 1 -Marked @(0)
        $no.Allow | Should -BeFalse
        $no.Text | Should -BeLike ('C2 is not marked: with it, the marked VMs that run have 64 virtual processors, 4 run here already, and this server ' +
            'takes 64 (4 for each of its 16 logical processors).*')
        Mock Get-MoveHostCpu { @{ Logical = 8; Now = 6 } }
        $made = New-MoveBudget -Target (New-HVMarkTarget)
        @($made.Logical, $made.CpuNow, $made.FreeGB, $made.FreeMemoryGB) | Should -Be @(8, 6, 500, 64)
        $made.Ratio | Should -Be ([double]$script:FitPolicy.CpuRatio) -Because 'the figure is the one of the report, not a number of its own'
    }

    It 'S-MARK-7: what could not be read is not added up, and the line says so' {
        Mock Get-MoveHostCpu { throw 'access is denied' }
        $budget = New-MoveBudget -Target (New-HVMarkTarget -FreeGB $null -FreeMemoryGB $null)
        $huge = New-HVMarkRow -Name 'X1' -Set @{ usedGB = 9000; memNeedGB = 900; cpu = 900 }
        $guard = New-MoveMarkGuard -Can @($huge) -Budget $budget
        $taken = Get-MoveMarkAnswer -Guard $guard -Index 0 -Marked @()
        $taken.Allow | Should -BeTrue -Because 'a figure that was not read stops no mark: the check of the VM reads it again'
        Get-MoveMarkStatus -Guard $guard -Marked @(0) | Should -Be ('Marked: 1. Disks: not added up (the free space of the data volume could not be read). ' +
            'Memory: not added up (the free memory could not be read). Processors: not added up (access is denied).')
    }

    It 'S-MARK-13: a server that already runs more virtual processors than it takes still takes a VM that is off, and refuses one that runs' {
        Mock Get-MoveHostCpu { @{ Logical = 4; Now = 20 } }
        $can = @((New-HVMarkRow -Name 'OFF1' -Set @{ cpu = 8; state = 'Off' }), (New-HVMarkRow -Name 'RUN1'))
        $guard = New-MoveMarkGuard -Can $can -Budget (New-MoveBudget -Target (New-HVMarkTarget))
        (Get-MoveMarkAnswer -Guard $guard -Index 0 -Marked @()).Allow | Should -BeTrue -Because 'a VM that is off adds no processors'
        Get-MoveMarkStatus -Guard $guard -Marked @(0) | Should -BeLike '*Virtual processors: 0 marked and 20 that run here, of at most 16.'
        $no = Get-MoveMarkAnswer -Guard $guard -Index 1 -Marked @(0)
        $no.Allow | Should -BeFalse -Because 'a VM that runs adds its processors to a server that is over its figure already'
        $no.Text | Should -BeLike ('RUN1 is not marked: with it, the marked VMs that run have 2 virtual processors, 20 run here already, and ' +
            'this server takes 16 (4 for each of its 4 logical processors).*')
    }
}

Describe 'The list to mark holds every VM' {
    BeforeEach { Reset-HV; Install-HVMocks }

    It 'S-MARK-8: every VM is a line: the ones that can be marked first, a warned one with its warning, a blocked one last with its reason' {
        $ok = New-HVMarkRow -Name 'APP-OK'
        $iso = New-HVMarkRow -Name 'APP-ISO'
        $pass = New-HVMarkRow -Name 'APP-PASS'
        $guard = New-MoveMarkGuard -Can @($ok, $iso) -Warn @(@{ Row = $iso; Why = @('an ISO is attached: eject it first', 'a second warning') }) `
            -Blocked @(@{ Row = $pass; Why = @('it has a pass-through disk: a physical disk does not travel with a VM') })
        @($guard.Rows | ForEach-Object { $_.name }) | Should -Be @('APP-OK', 'APP-ISO', 'APP-PASS')
        $guard.CanCount | Should -Be 2
        $guard.Lines[0] | Should -Not -Match '\['
        $guard.Lines[1] | Should -Match '^APP-ISO .+\[warning: an ISO is attached: eject it first\]$'
        $last = '^APP-PASS .+\[cannot be marked: it has a pass-through disk: a physical disk does not travel with a VM\]$'
        $guard.Lines[2] | Should -Match $last
        @($guard.Off.Keys) | Should -Be @(2)
        $no = Get-MoveMarkAnswer -Guard $guard -Index 2 -Marked @()
        $no.Allow | Should -BeFalse
        $no.Text | Should -Be 'APP-PASS cannot be marked: it has a pass-through disk: a physical disk does not travel with a VM'
        (Get-MoveMarkAnswer -Guard $guard -Index 1 -Marked @(0)).Allow | Should -BeTrue -Because 'a warning keeps no VM out'
        Get-MoveMarkStatus -Guard $guard -Marked @(0, 1) | Should -Be 'Marked: 2 of 2 that can be marked.'
    }

    It 'S-MARK-9: in the window a refused mark is taken back and the line says why; a mark that fits shows the sums and turns OK on' {
        Add-Type -AssemblyName System.Windows.Forms
        $checked = [System.Windows.Forms.CheckState]::Checked
        $clear = [System.Windows.Forms.CheckState]::Unchecked
        $can = @((New-HVMarkRow -Name 'W1' -Set @{ usedGB = 300; state = 'Off' }), (New-HVMarkRow -Name 'W2' -Set @{ usedGB = 300; state = 'Off' }))
        $guard = New-MoveMarkGuard -Can $can -Budget (New-HVMarkBudget -FreeGB 500)
        $ui = @{ Status = [pscustomobject]@{ Text = ''; ForeColor = $null }; Ok = [pscustomobject]@{ Enabled = $false } }
        $state = @{ Guard = $guard; Ui = $ui }
        $first = [pscustomobject]@{ Index = 0; NewValue = $checked; CurrentValue = $clear }
        Set-VmDialogCheck -State $state -Src ([pscustomobject]@{ CheckedIndices = @() }) -Arg $first
        $first.NewValue | Should -Be $checked
        $ui.Ok.Enabled | Should -BeTrue
        $ui.Status.Text | Should -BeLike 'Marked: 1. Disks: 325.0 of 500.0 GB free.*'
        $second = [pscustomobject]@{ Index = 1; NewValue = $checked; CurrentValue = $clear }
        Set-VmDialogCheck -State $state -Src ([pscustomobject]@{ CheckedIndices = @(0) }) -Arg $second
        $second.NewValue | Should -Be $clear -Because 'the mark is taken back'
        $ui.Status.Text | Should -BeLike 'W2 is not marked: with it, the disks of the marked VMs need 640.0 GB and the data volume has 500.0 GB free.*'
        $off = [pscustomobject]@{ Index = 0; NewValue = $clear; CurrentValue = $checked }
        Set-VmDialogCheck -State $state -Src ([pscustomobject]@{ CheckedIndices = @(0) }) -Arg $off
        $ui.Ok.Enabled | Should -BeFalse -Because 'nothing is marked any more'
        $ui.Status.Text | Should -BeLike 'Marked: 0.*'
    }
}

Describe 'The marking in a flow, on a server without a window' {
    It 'S-MARK-10: a warned VM can be marked and its own check stops it; a VM with a critical finding is listed and is not marked' {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'A-ISO' -Vm @{ Iso = 'C:\iso\a.iso' }
        $null = Add-HVInVm -Name 'B-PASS' -Vm @{ Extra = @{ Pass = 1 } }
        Invoke-HVIn -Marks @('2', '1') -Answers @('y', 'y', 'y') | Should -Be 1
        @(Get-HVLineMatch '^WARN B-PASS cannot be marked: it has a pass-through disk: a physical disk does not travel with a VM$').Count | Should -Be 1
        @(Get-HVConsoleMatch '^\s+\[.\] 1\s+A-ISO .+\[warning: an ISO is attached').Count | Should -BeGreaterThan 0
        @(Get-HVConsoleMatch '^\s+\[.\] 2\s+B-PASS .+\[cannot be marked: it has a pass-through disk').Count | Should -BeGreaterThan 0
        (Test-HVInOrder @('VMS THAT CAN MOVE', 'CAN BE MARKED, WITH A WARNING', 'CANNOT MOVE AS THEY ARE', 'Mark the VMs to move')) | Should -BeTrue
        (Get-HVInLines 'INFO' 'A-ISO on AZL-N1: an ISO is attached').Count | Should -Be 1
        $stop = 'an ISO is attached: Hyper-V stops the move with error 0xC03A0014: eject it first'
        (Get-HVInLines 'FAIL' $stop).Count | Should -Be 1 -Because 'its own check judges it'
        Assert-HVInNoChange
    }

    It 'S-MARK-11: the sums stop a mark in the console list too: the VM that fits moves, the one that would overfill the volume stays' {
        $null = Initialize-HVIn
        Clear-HVInVms
        $null = Add-HVInVm -Name 'S1' -Vm @{ State = 'Off'; Extra = @{ UsedGB = 60 } }
        $null = Add-HVInVm -Name 'S2' -Vm @{ State = 'Off'; Extra = @{ UsedGB = 60 } }
        $global:HVWorld.Volumes['V'] | Add-Member -NotePropertyName SizeRemaining -NotePropertyValue ([int64]120GB) -Force
        Invoke-HVIn -Marks @('1', '2') -Answers @('y', 'y', 'y') | Should -Be 0
        $no = '^WARN S2 is not marked: with it, the disks of the marked VMs need 136\.0 GB and the data volume has 120\.0 GB free\. '
        @(Get-HVLineMatch $no).Count | Should -Be 1
        @(Get-HVConsoleMatch 'Marked: 1\. Disks: 73\.0 of 120\.0 GB free\.').Count | Should -BeGreaterThan 0
        Assert-HVInArrived -Name 'S1' -State 'Off'
        Assert-HVInStays -Name 'S2'
    }
}

Describe 'The processors and a move by copy' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $global:HVMarkCpu = 'not asked'
        Mock Get-MoveRunCpu { @{ Name = 'a computer'; Vendor = 'GenuineIntel'; Id = 'Family 6 Model 85' } }
        Mock Get-MoveBlockers { $global:HVMarkCpu = $Cpu; @() }
    }

    It 'S-MARK-12: a move by copy shuts the VM down and starts it again: the processors are judged for a live pair only' {
        $row = New-HVMarkRow -Name 'RUN01'
        $run = @{ Nodes = @(@{ Name = 'AZL-N1'; Fqdn = 'azl-n1.corp.example'; TwoEditions = $true }); Record = @{} }
        $null = Get-MoveInReasons -Run $run -Row $row -Target (New-HVMarkTarget)
        $global:HVMarkCpu | Should -BeNullOrEmpty -Because 'the list of a move by copy does not judge the processors'
        $run.Nodes[0].TwoEditions = $false
        $null = Get-MoveInReasons -Run $run -Row $row -Target (New-HVMarkTarget)
        $global:HVMarkCpu.From.Id | Should -Be 'Family 6 Model 85' -Because 'between servers of one edition the live move depends on them'
        foreach ($name in 'Find-MoveVM', 'Get-ClusterNodeNow', 'Get-MoveKeptBlocker') { Mock $name { $null } }
        Mock Get-NodeFolderFiles { @{ State = 'none'; Files = @() } }
        Mock Get-MoveCheckTrust { @() }
        $checkRun = @{ Nodes = @(); Live = 'yes'; ClusterAddress = 'azl-old'; Record = @{}; Cpu = @{} }
        $ctx = @{ Run = $checkRun; Id = $row.id; Row = $row; Target = (New-HVMarkTarget); Plan = @{ Folder = 'V:\Hyper-V\RUN01' }
            Node = @{ Name = 'AZL-N1'; TwoEditions = $true } }
        $global:HVMarkCpu = 'not asked'
        $null = Get-MoveCheckReasons -Ctx $ctx -FromNode $ctx.Node -ToNode $null -FolderFqdn ''
        $global:HVMarkCpu | Should -BeNullOrEmpty -Because 'the check of the VM does not judge them either'
        $ctx.Node.TwoEditions = $false
        $null = Get-MoveCheckReasons -Ctx $ctx -FromNode $ctx.Node -ToNode $null -FolderFqdn ''
        $global:HVMarkCpu.To.Id | Should -Be 'Family 6 Model 85'
    }
}
