# The scan (phase 3), part 6: the data a move carries and the time it takes: Get-VMMoveGB, Get-MoveRate, Get-MoveEstimate.
# 1 Gbps = 119.209 MB/s; the saved state of a saved VM is move data; a measured transfer whose write rate is 0 counts on the network
# rate alone; estimate.rateExactMBps is the unrounded rate and estimate.rateMBps is rounded to one decimal.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Scan: the move estimate' {
    BeforeEach {
        $script:Vm = {
            param($Used = 100, [bool]$Running = $true, [double]$Assigned = 8, [string]$State = '', [double]$Start = 16)
            return [pscustomobject]@{ usedGB = $Used; running = $Running; memAssignedGB = $Assigned; state = $State; memoryGB = $Start }
        }
    }

    Context 'Get-VMMoveGB' {
        It 'a running VM: its disks as they are on disk plus the memory it holds' {
            Get-VMMoveGB -Vm (& $script:Vm 100 $true 8) | Should -Be 108
        }
        It 'a VM that is off: its disks only, whatever memory it was given' {
            Get-VMMoveGB -Vm (& $script:Vm 100 $false 0 'Off' 16) | Should -Be 100
            Get-VMMoveGB -Vm (& $script:Vm 100 $false 6 'Off' 16) | Should -Be 100
        }
        It 'a saved VM: its disks plus its saved state (its start-up memory) as move data' {
            Get-VMMoveGB -Vm (& $script:Vm 100 $false 0 'Saved' 16) | Should -Be 116
        }
        It 'a disk size that is not known adds nothing; the memory of a running VM still counts' {
            Get-VMMoveGB -Vm (& $script:Vm $null $true 8) | Should -Be 8
            Get-VMMoveGB -Vm (& $script:Vm $null $false 0 'Off') | Should -Be 0
        }
    }

    Context 'Get-MoveRate' {
        It 'measured: the slower of the network and the data volume, times the efficiency of a real move (80 %)' {
            $r = Get-MoveRate -Path @{ measured = $true; downloadMBps = 400; diskWriteMBps = 300 } -Policy $script:FitPolicy
            $r.Rate | Should -Be 240; $r.Basis | Should -Be 'measured'
            (Get-MoveRate -Path @{ measured = $true; downloadMBps = 200; diskWriteMBps = 500 } -Policy $script:FitPolicy).Rate | Should -Be 160
        }
        It 'measured with a write rate of 0: the network rate alone' {
            $r = Get-MoveRate -Path @{ measured = $true; downloadMBps = 500; diskWriteMBps = 0 } -Policy $script:FitPolicy
            $r.Rate | Should -Be 400; $r.Basis | Should -Be 'measured'
        }
        It 'not measured: 30 % of the link speed, 1 Gbps being 119.209 MB/s' {
            $r = Get-MoveRate -Path @{ measured = $false; linkGbps = 1 } -Policy $script:FitPolicy
            $r.Rate | Should -Be (119.209 * 30 / 100); $r.Basis | Should -Be 'assumed'
        }
        It 'no measure and no link speed: no rate, basis none' {
            $r = Get-MoveRate -Path @{ measured = $false; linkGbps = 0 } -Policy $script:FitPolicy
            $r.Rate | Should -Be 0; $r.Basis | Should -Be 'none'
        }
        It 'the policy decides: an efficiency of 50 % and an assumed share of 10 %' {
            $policy = @{ RateEfficiency = 50; AssumedLinkPercent = 10 }
            (Get-MoveRate -Path @{ measured = $true; downloadMBps = 400; diskWriteMBps = 0 } -Policy $policy).Rate | Should -Be 200
            (Get-MoveRate -Path @{ measured = $false; linkGbps = 10 } -Policy $policy).Rate | Should -Be (10 * 119.209 / 10)
        }
    }

    Context 'Get-MoveEstimate' {
        It 'the disk write rate is used when it is the slower; 0 is ignored; running VMs add their memory' {
            $inc = @(& $script:Vm 100 $true 8)
            $rate = {
                param($Down, $Write)
                $path = @{ measured = $true; downloadMBps = $Down; diskWriteMBps = $Write }
                (Get-MoveEstimate -Incoming $inc -Path $path -Policy $script:FitPolicy).rateMBps
            }
            & $rate 200 500 | Should -Be 160
            & $rate 500 0 | Should -Be 400
            & $rate 500 100 | Should -Be 80
            (Get-MoveEstimate -Incoming $inc -Path @{ measured = $false; linkGbps = 0 } -Policy $script:FitPolicy).dataGB | Should -Be 108
        }
        It 'no VM: nothing to move and no hours when the rate is there: 0 hours' {
            (Get-MoveEstimate -Incoming @() -Path @{ measured = $false; linkGbps = 10 } -Policy $script:FitPolicy).hours | Should -Be 0
        }
        It 'no rate: the hours are not known' {
            (Get-MoveEstimate -Incoming @((& $script:Vm)) -Path @{ measured = $false; linkGbps = 0 } -Policy $script:FitPolicy).hours | Should -BeNullOrEmpty
        }
        It 'the hours: 3600 GB at 1000 MB/s of rate: 3600 x 1024 / 1000 / 3600 = 1.024 hours, shown as 1.0' {
            $inc = @(& $script:Vm 3600 $false 0 'Off')
            $path = @{ measured = $true; downloadMBps = 1250; diskWriteMBps = 0 }
            $e = Get-MoveEstimate -Incoming $inc -Path $path -Policy $script:FitPolicy
            $e.rateMBps | Should -Be 1000; $e.dataGB | Should -Be 3600; $e.hours | Should -Be 1.0 -Because '3686400 / 1000 / 3600 = 1.024, rounded to 1.0'
        }
        It 'rateMBps is rounded to one decimal; rateExactMBps keeps the rate as it is' {
            $e = Get-MoveEstimate -Incoming @((& $script:Vm)) -Path @{ measured = $true; downloadMBps = 333.33; diskWriteMBps = 0 } -Policy $script:FitPolicy
            $e.rateExactMBps | Should -Be (333.33 * 0.8)
            $e.rateMBps | Should -Be 266.7
            $e.basis | Should -Be 'measured'
        }
        It 'a saved VM and a checkpoint chain add up: the saved state and every parent are move data' {
            $inc = @((& $script:Vm 52 $false 0 'Off'), (& $script:Vm 100 $false 0 'Saved' 16))
            (Get-MoveEstimate -Incoming $inc -Path @{ measured = $false; linkGbps = 0 } -Policy $script:FitPolicy).dataGB | Should -Be 168
        }
    }
}
