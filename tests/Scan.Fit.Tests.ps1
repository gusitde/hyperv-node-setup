# The scan (phase 3), part 5: how the chosen VMs fill this host: the rules of Get-FitSummary one by one. A shown percent is
# rounded UP to one decimal and $null when its base is unknown; a level is judged on the raw shares with an allowance of 1e-9; a
# host that could not be read is not judged (nothing fits); the worst case of dynamic memory is capped at what the host can give;
# the count goes on after a VM that does not fit; ties go by the lower-case id.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Scan: the rules of the fit' {
    BeforeEach {
        $script:HostCap = [pscustomobject]@{ known = $true; logical = 16; memoryGB = 64 }
        $script:Volume = @{ sizeGB = 1000; freeGB = 800 }
        $script:HostVMs = @([pscustomobject]@{ memNeedGB = 8; cpu = 2 })
        $script:Vm = {
            param([string]$Id, [double]$Mem = 1, [int]$Cpu = 1, $Used = 1, [bool]$Dynamic = $false, [double]$Max = 0)
            if ($Max -le 0) { $Max = $Mem }
            return [pscustomobject]@{ id = $Id; memNeedGB = $Mem; cpu = $Cpu; usedGB = $Used; diskGB = $Used; dynamic = $Dynamic; memMaxGB = $Max }
        }
        $script:Sum = {
            param($Incoming, $Cap = $script:HostCap, $Vol = $script:Volume, $HostVMs = $script:HostVMs)
            return (Get-FitSummary -HostCap $Cap -Volume $Vol -HostVMs $HostVMs -Incoming @($Incoming) -Policy $script:FitPolicy)
        }
    }

    Context 'Get-ShownPercent: rounded up to one decimal, $null when the whole is not known' {
        It 'part <Part> of <Whole> is shown as <Want>' -ForEach @(
            @{ Part = 73; Whole = 56; Want = 130.4 }, @{ Part = 80; Whole = 100; Want = 80 }, @{ Part = 80.001; Whole = 100; Want = 80.1 }
            @{ Part = 85; Whole = 56; Want = 151.8 }, @{ Part = 100.01; Whole = 100; Want = 100.1 }, @{ Part = 1; Whole = 3; Want = 33.4 }
            @{ Part = 0; Whole = 100; Want = 0 }, @{ Part = -5; Whole = 100; Want = 0 }, @{ Part = 770; Whole = 1000; Want = 77 }
        ) { "$(Get-ShownPercent -Part $Part -Whole $Whole)" | Should -Be "$Want" }
        It 'no whole, no percent: $null for 0 and for less than 0' {
            Get-ShownPercent -Part 5 -Whole 0 | Should -BeNullOrEmpty
            Get-ShownPercent -Part 5 -Whole -1 | Should -BeNullOrEmpty
        }
        It 'a figure over a limit never reads as the limit: 80.001 % is not shown as 80' {
            (Get-ShownPercent -Part 80.001 -Whole 100) | Should -BeGreaterThan 80
        }
    }

    Context 'Get-FitLevel: PASS up to the comfortable share, WARN up to the whole, FAIL over it, with an allowance of 1e-9' {
        It 'used <Used> of <Whole> at comfort 0.8 is <Want>' -ForEach @(
            @{ Used = 50; Whole = 100; Want = 'PASS' }, @{ Used = 80; Whole = 100; Want = 'PASS' }, @{ Used = 80.001; Whole = 100; Want = 'WARN' }
            @{ Used = 100; Whole = 100; Want = 'WARN' }, @{ Used = 100.0000000001; Whole = 100; Want = 'WARN' }
            @{ Used = 100.001; Whole = 100; Want = 'FAIL' }, @{ Used = 5; Whole = 0; Want = 'UNKNOWN' }, @{ Used = 5; Whole = -2; Want = 'UNKNOWN' }
        ) { Get-FitLevel -Used $Used -Whole $Whole -Comfort 0.8 | Should -Be $Want }
        It 'a rounding error of the sum does not tip the level: 0.1 + 0.7 of 1.0 at comfort 0.8 stays PASS' {
            Get-FitLevel -Used (0.1 + 0.7) -Whole 1.0 -Comfort 0.8 | Should -Be 'PASS'
        }
    }

    Context 'a host that could not be read is not judged' {
        It 'the hardware is not known: memory is unknown, nothing fits, the shown figures are still worked out' {
            $cap = [pscustomobject]@{ known = $false; logical = 16; memoryGB = 64 }
            $f = & $script:Sum (& $script:Vm 'a') $cap
            $f.judged | Should -BeFalse; @($f.unknown) | Should -Be @('memory')
            $f.fitsAll | Should -BeFalse; $f.fitCount | Should -Be 0; $f.limit | Should -BeExactly ''
        }
        It 'zero memory, zero processors, no data volume: all three are named, every percent is $null, the ratio is $null' {
            $cap = [pscustomobject]@{ known = $true; logical = 0; memoryGB = 0 }
            $f = & $script:Sum (& $script:Vm 'u' 1 1 $null) $cap @{ sizeGB = 0; freeGB = 0 } @()
            $f.judged | Should -BeFalse; @($f.unknown) | Should -Be @('memory', 'processors', 'data volume')
            $f.memPercent | Should -BeNullOrEmpty; $f.memWorstPercent | Should -BeNullOrEmpty
            $f.diskPercent | Should -BeNullOrEmpty; $f.diskWorstPercent | Should -BeNullOrEmpty; $f.cpuRatio | Should -BeNullOrEmpty
            $f.memLevel | Should -Be 'UNKNOWN'; $f.diskLevel | Should -Be 'UNKNOWN'; $f.cpuLevel | Should -Be 'UNKNOWN'
        }
        It 'only the data volume is unknown: it is named alone, and a VM that would fit does not fit' {
            $f = & $script:Sum (& $script:Vm 's' 1 1 1) $script:HostCap @{ sizeGB = 0; freeGB = 0 }
            @($f.unknown) | Should -Be @('data volume'); $f.fitCount | Should -Be 0; $f.fitsAll | Should -BeFalse
        }
        It 'only the processors are unknown: they are named alone' {
            $cap = [pscustomobject]@{ known = $true; logical = 0; memoryGB = 64 }
            @((& $script:Sum (& $script:Vm 's') $cap).unknown) | Should -Be @('processors')
        }
        It 'a host that is read has no unknown and is judged' {
            $f = & $script:Sum (& $script:Vm 's')
            $f.judged | Should -BeTrue; @($f.unknown).Count | Should -Be 0
        }
        It 'the memory below the reserve of the host: usable 0, no memory percent, the level unknown' {
            $cap = [pscustomobject]@{ known = $true; logical = 16; memoryGB = 6 }
            $f = & $script:Sum (& $script:Vm 's') $cap
            $f.memUsableGB | Should -Be 0; $f.memPercent | Should -BeNullOrEmpty; $f.memLevel | Should -Be 'UNKNOWN'
        }
    }

    Context 'the count of VMs that fit' {
        It 'a fit that holds: fitsAll, all count, no limit' {
            $f = & $script:Sum (& $script:Vm 'S' 4 2 20)
            $f.fitsAll | Should -BeTrue; $f.fitCount | Should -Be 1; $f.limit | Should -BeExactly ''
        }
        It 'the limit is the disk, or the processors, when that runs out first' {
            $f = & $script:Sum (& $script:Vm 'Big' 1 1 700)
            $f.limit | Should -Be 'disk'; $f.fitCount | Should -Be 0; $f.fitsAll | Should -BeFalse
            $f2 = & $script:Sum (& $script:Vm 'Cpu' 1 63 1)
            $f2.limit | Should -Be 'processors'; $f2.cpuRatio | Should -Be 4.06; $f2.cpuLevel | Should -Be 'WARN'
        }
        It 'a VM that does not fit is skipped and the count goes on; the limit is what stopped the first one' {
            # caps: memory 44.8, host 8. R 10, Q 20 fit (38). P (30, score 0.67) does not (68). S (no memory, 55 vCPU, score 0.86) does.
            $inc = @((& $script:Vm 'r' 10 1 1), (& $script:Vm 'q' 20 1 1), (& $script:Vm 'p' 30 1 1), (& $script:Vm 's' 0 55 1))
            $f = & $script:Sum $inc
            $f.fitCount | Should -Be 3; $f.limit | Should -Be 'memory'; $f.fitsAll | Should -BeFalse
        }
        It 'equal shares: the count is the same whichever comes first; one of three of the same size fits' {
            $inc = @((& $script:Vm 'z' 20 1 1), (& $script:Vm 'a' 20 1 1), (& $script:Vm 'm' 20 1 1))
            # memory cap 44.8, host 8: one VM 28, a second 48 > 44.8
            (& $script:Sum $inc).fitCount | Should -Be 1
        }
        It 'the first resource that stopped a VM is the limit: memory is looked at before disk, disk before processors' {
            $f = & $script:Sum @((& $script:Vm 'x' 40 100 900))
            $f.limit | Should -Be 'memory'
            $g = & $script:Sum @((& $script:Vm 'y' 1 100 900))
            $g.limit | Should -Be 'disk'
        }
        It 'a VM exactly at the comfortable memory still fits (an allowance of 1e-9)' {
            (& $script:Sum @((& $script:Vm 'x' 36.8 1 1))).fitCount | Should -Be 1
            (& $script:Sum @((& $script:Vm 'x' 36.81 1 1))).fitCount | Should -Be 0
        }
    }

    Context 'Get-FitOrder: the smallest first, ties by the lower-case id' {
        It 'equal shares go by the id in lower case, not by the case of its letters' {
            $caps = @{ Mem = 44.8; Cpu = 64; Disk = 800 }
            $inc = @((& $script:Vm 'C-3'), (& $script:Vm 'a-1'), (& $script:Vm 'B-2'))
            @(Get-FitOrder -Incoming $inc -Caps $caps | ForEach-Object { $_.Id }) | Should -Be @('a-1', 'b-2', 'c-3')
        }
        It 'the largest share of memory, processors and disk is the score; a smaller one comes first' {
            $caps = @{ Mem = 40; Cpu = 40; Disk = 400 }
            $inc = @((& $script:Vm 'mem' 20 1 1), (& $script:Vm 'cpu' 1 30 1), (& $script:Vm 'dsk' 1 1 340), (& $script:Vm 'small' 1 1 1))
            @(Get-FitOrder -Incoming $inc -Caps $caps | ForEach-Object { $_.Vm.id }) | Should -Be @('small', 'mem', 'cpu', 'dsk')
        }
        It 'a disk size that is not known counts as 0 GB in the order' {
            $o = @(Get-FitOrder -Incoming @((& $script:Vm 'u' 1 1 $null)) -Caps @{ Mem = 40; Cpu = 40; Disk = 400 })
            $o[0].Disk | Should -Be 0
        }
        It 'a resource with no cap at all makes the VM the last: its share is 1e9' {
            $o = @(Get-FitOrder -Incoming @((& $script:Vm 'a'), (& $script:Vm 'b')) -Caps @{ Mem = 0; Cpu = 40; Disk = 400 })
            $o[0].Score | Should -Be 1e9
        }
    }
}
