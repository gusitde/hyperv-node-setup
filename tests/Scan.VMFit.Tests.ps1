# The scan (phase 3), part 3: one VM of the cluster against this host: Set-VMFit with its blockers (what stops the VM) and its
# notes (what needs a step first). A VM of the platform itself is a NOTE, not a blocker (movable, but not counted); a VM larger than
# this host is a blocker 'toobig'; the VM flag 'compatmode'.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Scan: Set-VMFit marks one VM against this host' {
    BeforeEach {
        $script:HostCap = @{ known = $true; cpuVendor = 'GenuineIntel'; cpuId = 'Intel64 Family 6 Model 143'; logical = 32; memoryGB = 256 }
        $script:NodeCap = @{ known = $true; cpuVendor = 'GenuineIntel'; cpuId = 'Intel64 Family 6 Model 85' }
        $script:Versions = @('9.0', '10.0')
        $script:Fit = {
            param($over)
            $v = [ordered]@{ version = '10.0'; platform = $false; passThrough = 0; devices = 0; sharedDisk = $false; switches = 'ExtSwitch'
                compat = $true; compatMode = ''; tpm = $false; iso = 0; checkpoints = 0; replication = ''; usedGB = 10; running = $true
                state = 'Running'; dynamic = $false; clustered = $false; cpu = 4; memNeedGB = 16; flags = ''; blockers = ''; movable = $true
                counted = $true; otherSide = '' }
            foreach ($k in $over.Keys) { $v[$k] = $over[$k] }
            $vm = [pscustomobject]$v
            Set-VMFit -Vm $vm -HostCap $script:HostCap -HostVersions $script:Versions -HostSwitches @('ExtSwitch') -Node $script:NodeCap
            return $vm
        }
        $script:Has = { param($vm, $flag) return (@($vm.flags -split ',') -contains $flag) }
    }

    Context 'what stops a VM' {
        It 'a plain VM: no flag, movable, counted, otherSide ok' {
            $v = & $script:Fit @{}
            $v.flags | Should -BeExactly ''; $v.blockers | Should -BeExactly ''; $v.movable | Should -BeTrue
            $v.counted | Should -BeTrue; $v.otherSide | Should -Be 'ok'
        }
        It 'blocker <Flag>: <Why>' -ForEach @(
            @{ Flag = 'version'; Over = @{ version = '12.0' }; Why = 'configuration version 12.0 does not run on this host' }
            @{ Flag = 'passthrough'; Over = @{ passThrough = 1 }; Why = 'pass-through disk' }
            @{ Flag = 'device'; Over = @{ devices = 1 }; Why = 'assigned device or GPU partition' }
            @{ Flag = 'shared'; Over = @{ sharedDisk = $true }; Why = 'shared virtual disk' }
            @{ Flag = 'toobig'; Over = @{ cpu = 33 }; Why = '33 virtual processors, more than the 32 logical processors of this host' }
            @{ Flag = 'toobig'; Over = @{ memNeedGB = 249 }; Why = 'needs 249 GB of memory, more than this host can give' }
        ) {
            $v = & $script:Fit $Over
            & $script:Has $v $Flag | Should -BeTrue
            $v.blockers | Should -Match $Why
            $v.movable | Should -BeFalse; $v.counted | Should -BeFalse
        }
        It 'a VM of the platform itself is a note, not a blocker: movable, not counted, no blocker text' {
            $v = & $script:Fit @{ platform = $true }
            & $script:Has $v 'platform' | Should -BeTrue
            $v.movable | Should -BeTrue; $v.counted | Should -BeFalse; $v.blockers | Should -BeExactly ''
            $v.otherSide | Should -Be 'looks like a VM of Azure Local itself (Arc resource bridge or AKS): left out of the fit'
        }
        It 'the size of a VM is judged against this host: exactly the processors and exactly the usable memory still fit' {
            $v = & $script:Fit @{ cpu = 32; memNeedGB = 248 }
            & $script:Has $v 'toobig' | Should -BeFalse -Because '256 GB less the 8 GB the host keeps is 248 GB'
            $v.movable | Should -BeTrue
        }
        It 'a host that could not be read: the size of a VM is not judged' {
            $script:HostCap.known = $false
            $v = & $script:Fit @{ cpu = 500; memNeedGB = 9000 }
            & $script:Has $v 'toobig' | Should -BeFalse
            $v.movable | Should -BeTrue
        }
        It 'a host without a figure for its processors or memory: that size is not judged' {
            $script:HostCap.logical = 0; $script:HostCap.memoryGB = 0
            (& $script:Fit @{ cpu = 500; memNeedGB = 9000 }).movable | Should -BeTrue
        }
        It 'without a list of versions of the host no VM is stopped by its version' {
            $script:Versions = @()
            (& $script:Fit @{ version = '99.0' }).movable | Should -BeTrue
        }
    }

    Context 'what needs a step first' {
        It 'a flag without a blocker: <Flag>' -ForEach @(
            @{ Flag = 'switch'; Over = @{ switches = 'Legacy' } }, @{ Flag = 'tpm'; Over = @{ tpm = $true } }
            @{ Flag = 'iso'; Over = @{ iso = 1 } }, @{ Flag = 'checkpoint'; Over = @{ checkpoints = 2 } }
            @{ Flag = 'replica'; Over = @{ replication = 'Replicating' } }, @{ Flag = 'nosize'; Over = @{ usedGB = $null } }
            @{ Flag = 'off'; Over = @{ running = $false } }, @{ Flag = 'dynamic'; Over = @{ dynamic = $true } }
            @{ Flag = 'clustered'; Over = @{ clustered = $true } }, @{ Flag = 'compat'; Over = @{ compat = $false } }
            @{ Flag = 'saved'; Over = @{ running = $false; state = 'Saved' } }
        ) {
            $v = & $script:Fit $Over
            & $script:Has $v $Flag | Should -BeTrue
            $v.blockers | Should -BeExactly ''; $v.movable | Should -BeTrue; $v.counted | Should -BeTrue
            if ($Flag -notin 'off', 'dynamic', 'clustered', 'saved') { $v.otherSide | Should -Not -Be 'ok' }
            else { $v.otherSide | Should -Be 'ok' -Because 'a flag without a note leaves the other-side column ok' }
        }
        It 'compat is a flag only when the CPU id differs and compat is off (not when it is null or the CPU is the same)' {
            (& $script:Fit @{ compat = $null }).flags | Should -Not -Match 'compat'
            $script:NodeCap.cpuId = $script:HostCap.cpuId
            (& $script:Fit @{ compat = $false }).flags | Should -Not -Match 'compat'
        }
        It 'another processor maker is the vendor flag (and not compat)' {
            $script:NodeCap.cpuVendor = 'AuthenticAMD'
            $v = & $script:Fit @{ compat = $false }
            & $script:Has $v 'vendor' | Should -BeTrue; & $script:Has $v 'compat' | Should -BeFalse
            $v.otherSide | Should -Match 'other processor maker'
        }
        It 'a node that could not be read: no note about the processors' {
            $script:NodeCap.known = $false
            (& $script:Fit @{ compat = $false }).flags | Should -Not -Match 'compat|vendor'
        }
        It 'two switches, one missing: one switch flag only; several flags join with commas, notes with semicolons' {
            $v = & $script:Fit @{ switches = 'ExtSwitch; A; B'; tpm = $true; running = $false }
            @($v.flags -split ',' | Where-Object { $_ -eq 'switch' }).Count | Should -Be 1
            $v.flags | Should -Be 'switch,tpm,off'
            $v.otherSide | Should -Be "no switch 'A' on this host; no switch 'B' on this host; virtual TPM: its key protector must be on this host first"
        }
        It 'the flags of a blocker come before the notes and the state flags, each once' {
            $v = & $script:Fit @{ passThrough = 1; tpm = $true; running = $false; dynamic = $true; clustered = $true }
            $v.flags | Should -Be 'passthrough,tpm,off,dynamic,clustered'
        }
    }

    Context 'the compatibility mode of the cluster (flag compatmode)' {
        It 'mode CommonClusterFeatureSet, compatibility on, another processor model: the flag compatmode, a note and no blocker' {
            $v = & $script:Fit @{ compatMode = 'CommonClusterFeatureSet' }
            & $script:Has $v 'compatmode' | Should -BeTrue; & $script:Has $v 'compat' | Should -BeFalse
            $v.movable | Should -BeTrue; $v.counted | Should -BeTrue; $v.blockers | Should -BeExactly ''
            $v.otherSide | Should -Match "^processor compatibility follows the cluster's own processors, which differ from this host's"
        }
        It 'the same processor model: no flag' {
            $script:NodeCap.cpuId = $script:HostCap.cpuId
            (& $script:Fit @{ compatMode = 'CommonClusterFeatureSet' }).flags | Should -Not -Match 'compat'
        }
        It 'another mode (MinimumFeatureSet) or none: no flag' {
            (& $script:Fit @{ compatMode = 'MinimumFeatureSet' }).flags | Should -Not -Match 'compat'
            (& $script:Fit @{ compatMode = '' }).flags | Should -Not -Match 'compat'
        }
        It 'compatibility off wins over the mode: the flag compat, not compatmode' {
            $v = & $script:Fit @{ compat = $false; compatMode = 'CommonClusterFeatureSet' }
            & $script:Has $v 'compat' | Should -BeTrue; & $script:Has $v 'compatmode' | Should -BeFalse
        }
        It 'another processor maker wins over the mode: the flag vendor only' {
            $script:NodeCap.cpuVendor = 'AuthenticAMD'
            $v = & $script:Fit @{ compatMode = 'CommonClusterFeatureSet' }
            $v.flags | Should -Be 'vendor'
        }
    }
}
