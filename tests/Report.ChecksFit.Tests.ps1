# The sizing report (phase 4), part 2: the findings of the Checks tab about how the VMs in the fit fill this host: memory, disk,
# processors, a fit that could not be judged, VMs whose disk size is missing. The level comes from the fit record (memLevel, diskLevel,
# cpuLevel), the title says 'the VMs in the fit' and shows the percent with one decimal ('50.0 %'); a fit that was not judged is a FAIL.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Report: the findings about the fit' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        $script:Checks = { param($Fit, $Vms = @()) return , @(Get-ReportChecks -Data (New-HVScanData -Fit $Fit -Vms $Vms)) }
        $script:Real = {
            param($Vm)
            $cap = [pscustomobject]@{ known = $true; logical = 16; memoryGB = 64 }
            $one = [pscustomobject]@{ id = 'x'; memNeedGB = $Vm.Mem; cpu = $Vm.Cpu; usedGB = $Vm.Disk; diskGB = $Vm.Disk; dynamic = $false; memMaxGB = $Vm.Mem }
            $fit = Get-FitSummary -HostCap $cap -Volume @{ sizeGB = 1000; freeGB = 800 } -HostVMs @([pscustomobject]@{ memNeedGB = 8; cpu = 2 }) `
                -Incoming @($one) -Policy $script:FitPolicy
            return (& $script:Checks $fit)
        }
    }

    Context 'memory, disk and processors' {
        It 'the titles of the three lines, with the figures of the fit' {
            $c = & $script:Checks (New-HVScanFit)
            $m = (Find-HVScanCheck $c 'Memory' '^Memory:')[0]
            $m.title | Should -Be "Memory: the VMs in the fit need 10 GB; with this host's own VMs that is 50.0 % of its 56 GB"
            $m.detail | Should -Be 'Comfortable up to 80 %. The host keeps 8 GB for itself. If every VM with dynamic memory grows to its maximum: 60.0 %.'
            $d = (Find-HVScanCheck $c 'Disk' '^Disk:')[0]
            $d.title | Should -Be 'Disk: the VMs in the fit hold 5 GB on disk; the data volume would be 20.5 % full'
            $d.detail | Should -Be 'Comfortable up to 80 %. Their virtual disks can grow to 6 GB: then the volume would be 21.0 % full.'
            $p = (Find-HVScanCheck $c 'Processors' '^Processors:')[0]
            $p.title | Should -Be 'Processors: 5 virtual processors on 16 logical processors = 0.31 to 1'
            $p.detail | Should -Be 'Comfortable up to 4 to 1. This counts what is assigned, not what is used.'
        }
        It 'the level of each line is the level of the fit record: <Mem> / <Disk> / <Cpu>' -ForEach @(
            @{ Mem = 'PASS'; Disk = 'PASS'; Cpu = 'PASS' }, @{ Mem = 'WARN'; Disk = 'WARN'; Cpu = 'WARN' }, @{ Mem = 'FAIL'; Disk = 'FAIL'; Cpu = 'WARN' }
        ) {
            $c = & $script:Checks (New-HVScanFit @{ memLevel = $Mem; diskLevel = $Disk; cpuLevel = $Cpu })
            (Find-HVScanCheck $c 'Memory' '^Memory:')[0].level | Should -Be $Mem
            (Find-HVScanCheck $c 'Disk' '^Disk:')[0].level | Should -Be $Disk
            (Find-HVScanCheck $c 'Processors' '^Processors:')[0].level | Should -Be $Cpu
        }
        It 'a level that is UNKNOWN gives no line for it' {
            $c = & $script:Checks (New-HVScanFit @{ memLevel = 'UNKNOWN'; diskLevel = 'UNKNOWN'; cpuLevel = 'UNKNOWN' })
            @($c | Where-Object { $_.area -in 'Memory', 'Disk', 'Processors' }).Count | Should -Be 0
        }
        It 'no VM in the fit: no memory, disk or processor line' {
            $c = & $script:Checks (New-HVScanFit @{ vms = 0 })
            @($c | Where-Object { $_.area -in 'Memory', 'Disk', 'Processors' }).Count | Should -Be 0
        }
        It 'the disks can grow past the volume: the title and the detail say so' {
            $c = & $script:Checks (New-HVScanFit @{ diskWorstPercent = 110.3; diskLevel = 'WARN' })
            $d = (Find-HVScanCheck $c 'Disk' '^Disk:')[0]
            $d.title | Should -Be ('Disk: the VMs in the fit hold 5 GB on disk; the data volume would be 20.5 % full, ' +
                'and 110.3 % if their disks grow to full size')
            $d.detail | Should -Match 'That is more than the volume holds, and a full volume pauses every VM on it.$'
        }
        It 'a disk worst case of exactly 100 % is not said to be more than the volume holds' {
            $d = (Find-HVScanCheck (& $script:Checks (New-HVScanFit @{ diskWorstPercent = 100 })) 'Disk' '^Disk:')[0]
            $d.title | Should -Not -Match 'full size'
        }
        It 'a size of 2048 GB is written as 2.00 TB' {
            $d = (Find-HVScanCheck (& $script:Checks (New-HVScanFit @{ diskIncomingGB = 2048; diskIncomingMaxGB = 3072 })) 'Disk' '^Disk:')[0]
            $d.title | Should -Match 'hold 2.00 TB on disk'; $d.detail | Should -Match 'can grow to 3.00 TB'
        }
    }

    Context 'the levels worked out by the fit and shown by the checks' {
        It 'memory 10 GB on 64: PASS; 40 GB: WARN; 49 GB: FAIL (real Get-FitSummary)' {
            (Find-HVScanCheck (& $script:Real @{ Mem = 10; Cpu = 1; Disk = 1 }) 'Memory' '^Memory:')[0].level | Should -Be 'PASS'
            (Find-HVScanCheck (& $script:Real @{ Mem = 40; Cpu = 1; Disk = 1 }) 'Memory' '^Memory:')[0].level | Should -Be 'WARN'
            (Find-HVScanCheck (& $script:Real @{ Mem = 49; Cpu = 1; Disk = 1 }) 'Memory' '^Memory:')[0].level | Should -Be 'FAIL'
        }
        It 'disk 100 GB on a 1000 GB volume with 200 in use: PASS; 650: WARN; 850: FAIL (real Get-FitSummary)' {
            (Find-HVScanCheck (& $script:Real @{ Mem = 1; Cpu = 1; Disk = 100 }) 'Disk' '^Disk:')[0].level | Should -Be 'PASS'
            (Find-HVScanCheck (& $script:Real @{ Mem = 1; Cpu = 1; Disk = 650 }) 'Disk' '^Disk:')[0].level | Should -Be 'WARN'
            (Find-HVScanCheck (& $script:Real @{ Mem = 1; Cpu = 1; Disk = 850 }) 'Disk' '^Disk:')[0].level | Should -Be 'FAIL'
        }
        It 'processors 2 + 3 on 16: PASS; 2 + 63: WARN, shown as 4.06 to 1 (real Get-FitSummary)' {
            (Find-HVScanCheck (& $script:Real @{ Mem = 1; Cpu = 3; Disk = 1 }) 'Processors' '^Processors:')[0].level | Should -Be 'PASS'
            $p = (Find-HVScanCheck (& $script:Real @{ Mem = 1; Cpu = 63; Disk = 1 }) 'Processors' '^Processors:')[0]
            $p.level | Should -Be 'WARN'; $p.title | Should -Match '= 4.06 to 1$'
        }
    }

    Context 'a fit that could not be judged, and VMs without a disk size' {
        It 'the fit was not judged: a FAIL that names what could not be read, and the lines are only for what was read' {
            $c = & $script:Checks (New-HVScanFit @{ judged = $false; unknown = @('memory', 'processors'); memLevel = 'UNKNOWN'; cpuLevel = 'UNKNOWN' })
            $f = (Find-HVScanCheck $c 'Fit' 'cannot be judged')[0]
            $f.level | Should -Be 'FAIL'; $f.title | Should -Be "The fit cannot be judged: this host's memory and processors could not be read"
            $f.detail | Should -Match 'For the data volume: check its drive letter in the settings, then scan again \(phase 3\)'
        }
        It 'a fit that was judged has no such finding' {
            (Find-HVScanCheck (& $script:Checks (New-HVScanFit)) 'Fit' 'cannot be judged').Count | Should -Be 0
        }
        It 'a VM without a disk size: WARN Disk, naming the VM; their disks are missing from the sums' {
            $c = & $script:Checks (New-HVScanFit) @((New-HVScanRow 'U1' 'nosize'), (New-HVScanRow 'U2' 'nosize,off'))
            $f = (Find-HVScanCheck $c 'Disk' 'disk size of 2 VM')[0]
            $f.level | Should -Be 'WARN'; @($f.vms) | Should -Be @('U1', 'U2')
            $f.detail | Should -Be 'Their disks are missing from the sums: the real need is higher.'
        }
    }
}
