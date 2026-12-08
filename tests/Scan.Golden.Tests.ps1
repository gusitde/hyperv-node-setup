# The scan (phase 3), part 4: the golden case of the sizing, worked out by hand. Prints the line "MEASURE report figures".
# The assumed rate is 10 Gbps x 119.209 MB/s x 30 % = 357.627 MB/s, and the record has the keys judged, unknown, the three levels,
# noSize and rateExactMBps.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $global:HVMeasure = @{ S5ok = 0; S5n = 0 }
}
AfterAll {
    [Console]::WriteLine("MEASURE report figures: report figures = golden case ($($global:HVMeasure['S5ok']) of $($global:HVMeasure['S5n']))")
    Restore-HVEnvironment
}

Describe 'Scan: the golden case of the sizing' {
    # Hand-computed. Policy: comfort 80 %, CPU ratio 4, host reserve 8 GB.
    # Host: 16 logical processors, 64 GB memory, volume 1000 GB with 800 GB free. Host VMs: 8 GB memory, 2 vCPU.
    # Incoming A: need 10 GB, 4 vCPU, 100 GB used of 200;  B (dynamic, max 32): 20 GB, 8 vCPU, 50 of 100;
    #          C: 30 GB, 16 vCPU, 400 of 500;  D: 5 GB, 2 vCPU, 20 of 40.
    # usable memory = 64 - 8 = 56. memory in = 65, so memPercent = 100 * (8 + 65) / 56 = 130.357 -> shown 130.4 (rounded up).
    # worst memory: A 10, B max 32, C 30, D 5 = 77, so 100 * (8 + 77) / 56 = 151.79 -> 151.8.
    # cpu = (2 + 4 + 8 + 16 + 2) / 16 = 32 / 16 = 2.0.  disk now = 1000 - 800 = 200; in = 570, max 840:
    # disk % = 100 * 770 / 1000 = 77.0; worst = 100 * 1040 / 1000 = 104.0.
    # Levels: memory 73 / 56 = 1.30 is over the whole: FAIL. Disk 770 / 1000 = 0.77 is within 80 %, but 200 + 840 = 1040 > 1000: WARN.
    # Processors 2.0 to 1 is within 4 to 1: PASS.
    # Count: caps memory 56 * 0.8 = 44.8, cpu 16 * 4 = 64, disk 1000 * 0.8 = 800. Largest share of each VM:
    #   D max(5/44.8 = 0.112, 2/64 = 0.031, 20/800 = 0.025) = 0.112;  A 10/44.8 = 0.223;  B 20/44.8 = 0.446;  C 30/44.8 = 0.670.
    # Order D, A, B, C. Start memory 8: D 13, A 23, B 43 (<= 44.8), C 73 > 44.8 -> memory runs out: 3 fit.
    BeforeEach {
        $script:HostCap = [pscustomobject]@{ known = $true; logical = 16; memoryGB = 64 }
        $script:Volume = @{ sizeGB = 1000; freeGB = 800 }
        $script:HostVMs = @([pscustomobject]@{ memNeedGB = 8; cpu = 2 })
        $script:Incoming = @(
            [pscustomobject]@{ id = 'a'; memNeedGB = 10; cpu = 4; usedGB = 100; diskGB = 200; dynamic = $false; memMaxGB = 10 },
            [pscustomobject]@{ id = 'b'; memNeedGB = 20; cpu = 8; usedGB = 50; diskGB = 100; dynamic = $true; memMaxGB = 32 },
            [pscustomobject]@{ id = 'c'; memNeedGB = 30; cpu = 16; usedGB = 400; diskGB = 500; dynamic = $false; memMaxGB = 30 },
            [pscustomobject]@{ id = 'd'; memNeedGB = 5; cpu = 2; usedGB = 20; diskGB = 40; dynamic = $false; memMaxGB = 5 })
    }

    It 'every figure of the hand-computed case (counts toward MEASURE report figures)' {
        $fit = Get-FitSummary -HostCap $script:HostCap -Volume $script:Volume -HostVMs $script:HostVMs -Incoming $script:Incoming -Policy $script:FitPolicy
        $want = [ordered]@{ vms = 4; memUsableGB = 56; memHostGB = 8; memIncomingGB = 65; memPercent = 130.4; memWorstPercent = 151.8; cpuLogical = 16
            cpuHost = 2; cpuIncoming = 30; cpuRatio = 2; diskSizeGB = 1000; diskUsedNowGB = 200; diskIncomingGB = 570; diskIncomingMaxGB = 840
            diskPercent = 77; diskWorstPercent = 104; fitsAll = $false; fitCount = 3; limit = 'memory' }
        foreach ($k in $want.Keys) {
            $global:HVMeasure['S5n']++
            if ("$($fit[$k])" -eq "$($want[$k])") { $global:HVMeasure['S5ok']++ }
            "$($fit[$k])" | Should -Be "$($want[$k])" -Because $k
        }
    }
    It 'the same case: the host was read (judged), the three levels, no VM without a disk size' {
        $fit = Get-FitSummary -HostCap $script:HostCap -Volume $script:Volume -HostVMs $script:HostVMs -Incoming $script:Incoming -Policy $script:FitPolicy
        $fit.judged | Should -BeTrue; @($fit.unknown).Count | Should -Be 0; $fit.noSize | Should -Be 0
        $fit.memLevel | Should -Be 'FAIL'; $fit.diskLevel | Should -Be 'WARN'; $fit.cpuLevel | Should -Be 'PASS'
    }
    It 'the keys of the record keep their order (they become JSON)' {
        $fit = Get-FitSummary -HostCap $script:HostCap -Volume $script:Volume -HostVMs $script:HostVMs -Incoming $script:Incoming -Policy $script:FitPolicy
        @($fit.Keys) -join ',' | Should -Be ('vms,memUsableGB,memHostGB,memIncomingGB,memPercent,memWorstPercent,cpuLogical,cpuHost,cpuIncoming,cpuRatio,' +
            'diskSizeGB,diskUsedNowGB,diskIncomingGB,diskIncomingMaxGB,diskPercent,diskWorstPercent,fitsAll,fitCount,limit,judged,unknown,' +
            'memLevel,diskLevel,cpuLevel,noSize')
    }
    It 'Get-MoveEstimate: measured, assumed and none, hand-computed (counts toward MEASURE report figures)' {
        # data = used 100 + 50 + 400 + 20 = 570, plus the memory of the running VMs: A 10, B 22, D 5 (C is off) = 37 -> 607 GB.
        $inc = @(
            [pscustomobject]@{ usedGB = 100; running = $true; memAssignedGB = 10 }, [pscustomobject]@{ usedGB = 50; running = $true; memAssignedGB = 22 },
            [pscustomobject]@{ usedGB = 400; running = $false; memAssignedGB = 0 }, [pscustomobject]@{ usedGB = 20; running = $true; memAssignedGB = 5 })
        # measured: slower stage = min(download 400, disk 300) = 300 MB/s; x 80 % = 240 MB/s; hours = 607 * 1024 / 240 / 3600 = 0.719 -> 0.7
        $m = Get-MoveEstimate -Incoming $inc -Path @{ measured = $true; downloadMBps = 400; diskWriteMBps = 300; linkGbps = 10 } -Policy $script:FitPolicy
        # assumed: 10 Gbps = 1192.09 MB/s; x 30 % = 357.627 MB/s (shown 357.6); hours = 607 * 1024 / 357.627 / 3600 = 0.483 -> 0.5
        $a = Get-MoveEstimate -Incoming $inc -Path @{ measured = $false; linkGbps = 10 } -Policy $script:FitPolicy
        $n = Get-MoveEstimate -Incoming $inc -Path @{ measured = $false; linkGbps = 0 } -Policy $script:FitPolicy
        $pairs = @(@($m.dataGB, 607), @($m.rateMBps, 240), @($m.basis, 'measured'), @($m.hours, 0.7), @($a.dataGB, 607), @($a.rateMBps, 357.6),
            @($a.basis, 'assumed'), @($a.hours, 0.5), @($n.rateMBps, 0), @($n.basis, 'none'))
        foreach ($p in $pairs) { $global:HVMeasure['S5n']++; if ("$($p[0])" -eq "$($p[1])") { $global:HVMeasure['S5ok']++ } }
        $global:HVMeasure['S5n']++; if ($null -eq $n.hours) { $global:HVMeasure['S5ok']++ }
        foreach ($p in $pairs) { "$($p[0])" | Should -Be "$($p[1])" }
        $n.hours | Should -BeNullOrEmpty
    }
    It 'Get-MoveEstimate: the exact rate is kept unrounded next to the rate shown with one decimal' {
        $inc = @([pscustomobject]@{ usedGB = 100; running = $false; memAssignedGB = 0 })
        $a = Get-MoveEstimate -Incoming $inc -Path @{ measured = $false; linkGbps = 10 } -Policy $script:FitPolicy
        $a.rateExactMBps | Should -Be (10 * 119.209 * 30 / 100)
        $a.rateMBps | Should -Be 357.6
        @($a.Keys) -join ',' | Should -Be 'dataGB,rateMBps,rateExactMBps,basis,hours'
    }
}
