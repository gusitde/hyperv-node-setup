# The processor rule of a live move compares what identifies the model of the processors, not their stepping: servers bought at
# different times carry one model in two steppings, and Hyper-V moves a running VM between them. Where the features do differ,
# Hyper-V's own check (Compare-VM) says so. A processor that could not be read, or whose maker or description is not named, never
# passes. ASCII only.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Get-MoveCpuBlockers: the model, not the stepping' {
    BeforeAll {
        $script:Run = [pscustomobject]@{ running = $true; compat = $false; state = 'Running' }
        function script:New-Cpu {
            param([string]$Name, [string]$Id, [string]$Vendor = 'GenuineIntel', [string]$Why = '')
            return @{ Name = $Name; Vendor = $Vendor; Id = $Id; Why = $Why }
        }
    }
    It 'one model in two steppings, compatibility off, running: nothing stops the live move (a case that went wrong once)' {
        $from = New-Cpu -Name 'AZL-N1' -Id 'Intel64 Family 6 Model 143 Stepping 6'
        $to = New-Cpu -Name 'this server' -Id 'Intel64 Family 6 Model 143 Stepping 8'
        @(Get-MoveCpuBlockers -Row $script:Run -From $from -To $to).Count | Should -Be 0
    }
    It 'two models, compatibility off, running: Hyper-V refuses the live move, the full descriptions are named' {
        $from = New-Cpu -Name 'AZL-N1' -Id 'Intel64 Family 6 Model 85 Stepping 7'
        $to = New-Cpu -Name 'this server' -Id 'Intel64 Family 6 Model 143 Stepping 8'
        $why = @(Get-MoveCpuBlockers -Row $script:Run -From $from -To $to)
        $why.Count | Should -Be 1
        $why[0] | Should -BeLike ('its processor compatibility is off, and the processors of AZL-N1 and this server differ (Intel64 Family 6 Model 85 ' +
            'Stepping 7; Intel64 Family 6 Model 143 Stepping 8): Hyper-V refuses the live move.*')
    }
    It 'a processor that could not be read: the move stops with the first line' {
        $from = New-Cpu -Name 'AZL-N1' -Id '' -Vendor '' -Why 'RPC unavailable'
        $to = New-Cpu -Name 'this server' -Id 'Intel64 Family 6 Model 143 Stepping 8'
        @(Get-MoveCpuBlockers -Row $script:Run -From $from -To $to) | Should -Be @('the processors could not be read on AZL-N1: RPC unavailable')
    }
    It 'a side without a description or without a maker and no error: not known, so it stops the move as one not read' {
        $want = 'the processors could not be read on AZL-N1: Windows named no maker or no description of its processor'
        $to = New-Cpu -Name 'this server' -Id 'Intel64 Family 6 Model 143 Stepping 8'
        @(Get-MoveCpuBlockers -Row $script:Run -From (New-Cpu -Name 'AZL-N1' -Id '') -To $to) | Should -Be @($want)
        @(Get-MoveCpuBlockers -Row $script:Run -From (New-Cpu -Name 'AZL-N1' -Id 'Intel64 Family 6 Model 143' -Vendor '') -To $to) | Should -Be @($want)
    }
    It 'Get-MoveCpuModel: the stepping at the end is left out, anything else stays' {
        Get-MoveCpuModel 'Intel64 Family 6 Model 85 Stepping 7' | Should -Be 'Intel64 Family 6 Model 85'
        Get-MoveCpuModel 'AMD64 Family 25 Model 1 Stepping 1' | Should -Be 'AMD64 Family 25 Model 1'
        Get-MoveCpuModel 'Some CPU' | Should -Be 'Some CPU'
    }
}

Describe 'Get-MoveProcessor: a description or a maker that Windows does not name' {
    BeforeEach { Initialize-HVMoveTest }
    It 'an empty description: Why says so, the processor is not known' {
        Mock Get-CimInstance { [pscustomobject]@{ Manufacturer = 'GenuineIntel'; Description = ' ' } } -ParameterFilter { $ClassName -eq 'Win32_Processor' }
        (Get-MoveProcessor -Fqdn 'azl-n1.corp.example').Why | Should -Be 'Windows named no maker or no description of its processor'
    }
}

Describe 'Flow O: a running VM between one processor model in two steppings' {
    BeforeEach { Initialize-HVOut }
    It 'with processor compatibility off it is moved live: no processor sentence stops it' {
        $global:HVWorld.Nodes['azl-n1.corp.example'].Cap.CpuId = 'Intel64 Family 6 Model 143 Stepping 6'
        (Get-HVOutVm -Name 'APP-NEW01').TestCompat = $false
        Invoke-HVOutRun -Answers @('1', '1', 'y', 'y', 'y') | Should -Be 0
        Get-HVOutSaid 'processors of this server and AZL-N1 differ' | Should -Be 0
        Assert-HVOutChanges @{ 'Move-VM' = 1; 'Add-ClusterVirtualMachineRole' = 1 }
        Assert-HVOutWhere @{ 'APP-NEW01' = 'azl-n1.corp.example'; 'APP-OFF01' = 'host' }
    }
}
