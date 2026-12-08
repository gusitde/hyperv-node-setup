# The scan (phase 3), part 7: the sums under the fit: the worst case of dynamic memory, the VMs without a readable disk size, the
# disk that can outgrow its volume, the processor ratio.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Scan: the sums of the fit' {
    BeforeEach {
        $script:HostCap = [pscustomobject]@{ known = $true; logical = 16; memoryGB = 64 }
        $script:Volume = @{ sizeGB = 1000; freeGB = 800 }
        $script:HostVMs = @([pscustomobject]@{ memNeedGB = 8; cpu = 2 })
        $script:Vm = {
            param([string]$Id, [double]$Mem = 1, [int]$Cpu = 1, $Used = 1, $Disk = $null, [bool]$Dynamic = $false, [double]$Max = 0)
            if ($Max -le 0) { $Max = $Mem }
            if ($null -eq $Disk) { $Disk = $Used }
            return [pscustomobject]@{ id = $Id; memNeedGB = $Mem; cpu = $Cpu; usedGB = $Used; diskGB = $Disk; dynamic = $Dynamic; memMaxGB = $Max }
        }
        $script:Sum = {
            param($Incoming, $Vol = $script:Volume)
            $list = @($Incoming | Where-Object { $null -ne $_ })
            return (Get-FitSummary -HostCap $script:HostCap -Volume $Vol -HostVMs $script:HostVMs -Incoming $list -Policy $script:FitPolicy)
        }
    }

    Context 'Get-VMWorstMemoryGB: the memory a VM can grow to, never more than the host can give' {
        It 'a VM with static memory: its need, whatever its maximum says' {
            Get-VMWorstMemoryGB -Vm ([pscustomobject]@{ memNeedGB = 10; dynamic = $false; memMaxGB = 40 }) -Usable 56 | Should -Be 10
        }
        It 'dynamic memory: the maximum when it is more than the need' {
            Get-VMWorstMemoryGB -Vm ([pscustomobject]@{ memNeedGB = 20; dynamic = $true; memMaxGB = 32 }) -Usable 56 | Should -Be 32
        }
        It 'dynamic memory with a maximum of 1 TB (the default): cut to what the host can give' {
            Get-VMWorstMemoryGB -Vm ([pscustomobject]@{ memNeedGB = 20; dynamic = $true; memMaxGB = 1024 }) -Usable 56 | Should -Be 56
        }
        It 'a VM whose need is more than the host can give: its need, not less' {
            Get-VMWorstMemoryGB -Vm ([pscustomobject]@{ memNeedGB = 60; dynamic = $true; memMaxGB = 1024 }) -Usable 56 | Should -Be 60
        }
        It 'a host with nothing usable: no cut' {
            Get-VMWorstMemoryGB -Vm ([pscustomobject]@{ memNeedGB = 20; dynamic = $true; memMaxGB = 1024 }) -Usable 0 | Should -Be 1024
        }
        It 'in the summary: the worst percent of a 1 TB maximum is the whole usable memory, 100 x (8 + 56) / 56 = 114.3' {
            $f = & $script:Sum @((& $script:Vm 'd' 20 1 1 $null $true 1024))
            $f.memWorstPercent | Should -Be 114.3; $f.memPercent | Should -Be 50
        }
    }

    Context 'Get-FitTotals' {
        It 'the sums of this host and of the incoming VMs, in GB; the usable memory is what the reserve leaves' {
            $inc = @((& $script:Vm 'a' 10 4 100 200), (& $script:Vm 'b' 20 8 50 100))
            $t = Get-FitTotals -HostCap $script:HostCap -Volume $script:Volume -HostVMs $script:HostVMs -Incoming $inc -Policy $script:FitPolicy
            $t.Usable | Should -Be 56; $t.MemHost | Should -Be 8; $t.CpuHost | Should -Be 2; $t.MemIn | Should -Be 30; $t.CpuIn | Should -Be 12
            $t.DiskIn | Should -Be 150; $t.DiskMax | Should -Be 300; $t.UsedNow | Should -Be 200; $t.Size | Should -Be 1000; $t.NoSize | Should -Be 0
        }
        It 'free space above the size of the volume does not give negative use' {
            $t = Get-FitTotals -HostCap $script:HostCap -Volume @{ sizeGB = 100; freeGB = 150 } -HostVMs @() -Incoming @() -Policy $script:FitPolicy
            $t.UsedNow | Should -Be 0
        }
        It 'a memory below the reserve: usable is 0, not negative' {
            $cap = [pscustomobject]@{ known = $true; logical = 16; memoryGB = 4 }
            (Get-FitTotals -HostCap $cap -Volume $script:Volume -HostVMs @() -Incoming @() -Policy $script:FitPolicy).Usable | Should -Be 0
        }
    }

    Context 'VMs without a readable disk size' {
        It 'noSize counts them and their disks are missing from the sums' {
            $f = & $script:Sum @((& $script:Vm 'a' 4 2 100 200), (& $script:Vm 'u' 4 2 $null))
            $f.noSize | Should -Be 1; $f.diskIncomingGB | Should -Be 100; $f.diskIncomingMaxGB | Should -Be 200; $f.vms | Should -Be 2
        }
        It 'none without a size: noSize is 0' {
            (& $script:Sum @((& $script:Vm 'a' 4 2 100))).noSize | Should -Be 0
        }
    }

    Context 'the three levels' {
        It 'disk: within the comfortable share but the virtual disks can outgrow the volume: WARN' {
            $f = & $script:Sum @((& $script:Vm 'g' 1 1 100 900))
            $f.diskPercent | Should -Be 30; $f.diskWorstPercent | Should -Be 110; $f.diskLevel | Should -Be 'WARN'
        }
        It 'disk: the virtual disks can grow exactly to the volume: PASS' {
            (& $script:Sum @((& $script:Vm 'g' 1 1 100 800))).diskLevel | Should -Be 'PASS'
        }
        It 'disk: over the comfortable share: WARN; over the whole volume: FAIL' {
            (& $script:Sum @((& $script:Vm 'g' 1 1 650 650))).diskLevel | Should -Be 'WARN'
            (& $script:Sum @((& $script:Vm 'g' 1 1 850 850))).diskLevel | Should -Be 'FAIL'
        }
        It 'memory: PASS under the comfortable share, WARN over it, FAIL over the whole' {
            (& $script:Sum @((& $script:Vm 'g' 36 1 1))).memLevel | Should -Be 'PASS'
            (& $script:Sum @((& $script:Vm 'g' 40 1 1))).memLevel | Should -Be 'WARN'
            (& $script:Sum @((& $script:Vm 'g' 49 1 1))).memLevel | Should -Be 'FAIL'
        }
        It 'processors: WARN only over the ratio of 4 to 1 (64 virtual processors on 16 logical ones is still PASS)' {
            $pass = & $script:Sum @((& $script:Vm 'g' 1 62 1))
            $pass.cpuRatio | Should -Be 4; $pass.cpuLevel | Should -Be 'PASS'
            $warn = & $script:Sum @((& $script:Vm 'g' 1 63 1))
            $warn.cpuRatio | Should -Be 4.06; $warn.cpuLevel | Should -Be 'WARN'
        }
        # With no incoming VM Get-FitOrder returns nothing and Get-FitCount gets -Order $null: it counts no VM and says fitsAll.
        It 'no incoming VM: the host alone, nothing counted, fitsAll' {
            $f = & $script:Sum @()
            $f.vms | Should -Be 0; $f.memPercent | Should -Be 14.3; $f.fitsAll | Should -BeTrue; $f.fitCount | Should -Be 0
        }
    }
}
