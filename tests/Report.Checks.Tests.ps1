# The sizing report (phase 4), part 1: the findings of the Checks tab about the scope, the cluster's storage and what stops a VM as it is
# (Get-ReportChecks). A node that is not scanned or not Up is a WARN under Scope; the platform finding names the VMs of Azure Local itself
# and says that AKS worker VMs of node pools with other names are not recognised.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Report: the findings about the scope and what stops a VM' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        $script:Checks = { param($Data) return , @(Get-ReportChecks -Data $Data) }
        $script:Node = {
            param([string]$Name, [string]$State = 'Up', [bool]$Scanned = $true, [string]$Error = '')
            return @{ name = $Name; state = $State; scanned = $Scanned; error = $Error; port6600 = $true; port445 = $true
                delegationTo = $true; delegationFrom = $true; auth = ''; migrationOn = $true; anyNetwork = $true; networks = @() }
        }
    }

    Context 'the scope' {
        It 'no cluster linked: one INFO Scope line and nothing else' {
            $c = & $script:Checks (New-HVScanData -Cluster @{ name = ''; error = '' })
            $c.Count | Should -Be 1; $c[0].level | Should -Be 'INFO'; $c[0].area | Should -Be 'Scope'
            $c[0].title | Should -Be 'No cluster is linked: only this host was scanned'
            $c[0].detail | Should -Match 'choose phase 2 to name the cluster, then phase 3 to scan it and phase 4 for this report'
        }
        It 'a cluster that could not be read: FAIL Scope with the error' {
            $c = & $script:Checks (New-HVScanData -Cluster @{ name = 'AZL-OLD'; error = 'refused'; storage = @{ known = $false } })
            $f = (Find-HVScanCheck $c 'Scope' 'could not be read')[0]
            $f.level | Should -Be 'FAIL'; $f.detail | Should -Be 'refused'; $f.title | Should -Be 'The cluster could not be read'
        }
        It 'a node that was not scanned and a node that is not Up: WARN Scope each, saying its VMs are missing' {
            $nodes = @((& $script:Node 'N1' 'Up' $false 'WinRM'), (& $script:Node 'N2' 'Down' $false))
            $c = & $script:Checks (New-HVScanData -Nodes $nodes)
            $n1 = (Find-HVScanCheck $c 'Scope' 'N1 could not be scanned')[0]
            $n1.level | Should -Be 'WARN'; $n1.detail | Should -Be 'WinRM'
            $n1.title | Should -Be 'The node N1 could not be scanned: its VMs are missing from this report'
            $n2 = (Find-HVScanCheck $c 'Scope' 'N2 is Down')[0]
            $n2.level | Should -Be 'WARN'; $n2.title | Should -Be 'The node N2 is Down: its VMs are missing from this report'
            $n2.detail | Should -Be 'Scan again when the node is up.'
        }
        It 'a node that is scanned and Up has no scope finding' {
            $c = & $script:Checks (New-HVScanData -Nodes @(& $script:Node 'N1'))
            (Find-HVScanCheck $c 'Scope' 'N1').Count | Should -Be 0
        }
    }

    Context 'the storage of the cluster' {
        It 'storage: unhealthy is WARN, a running job is WARN, healthy is PASS' {
            $s = {
                param($u, $j)
                $storage = @{ known = $true; unhealthy = $u; jobs = $j; virtualDisks = 3 }
                New-HVScanData -Cluster @{ name = 'C'; error = ''; storage = $storage }
            }
            $u = & $script:Checks (& $s @('V1') 0)
            (Find-HVScanCheck $u 'Source' 'not healthy: V1')[0].level | Should -Be 'WARN'
            $j = & $script:Checks (& $s @() 2)
            (Find-HVScanCheck $j 'Source' 'runs 2 storage job')[0].level | Should -Be 'WARN'
            $h = & $script:Checks (& $s @() 0)
            $ok = (Find-HVScanCheck $h 'Source' 'storage is healthy: 3 virtual disk')[0]
            $ok.level | Should -Be 'PASS'; $ok.title | Should -Be "The cluster's storage is healthy: 3 virtual disk(s), no storage job running"
        }
        It 'unhealthy disks and jobs together: one finding, the unhealthy disks named' {
            $storage = @{ known = $true; unhealthy = @('V1', 'V2'); jobs = 2; virtualDisks = 3 }
            $c = & $script:Checks (New-HVScanData -Cluster @{ name = 'C'; error = ''; storage = $storage })
            @($c | Where-Object { $_.area -eq 'Source' }).Count | Should -Be 1
            (Find-HVScanCheck $c 'Source' 'not healthy: V1, V2')[0].level | Should -Be 'WARN'
        }
        It 'a storage that could not be read: INFO' {
            $c = & $script:Checks (New-HVScanData)
            $f = (Find-HVScanCheck $c 'Source' 'could not be read')[0]
            $f.level | Should -Be 'INFO'; $f.title | Should -Be "The health of the cluster's storage could not be read"
        }
    }

    Context 'what stops a VM' {
        It 'what stops a VM: version FAIL, platform WARN, devices FAIL, shared FAIL, too big FAIL; each names its VMs' {
            $vms = @((New-HVScanRow 'V1' 'version'), (New-HVScanRow 'P1' 'platform'), (New-HVScanRow 'D1' 'passthrough'), (New-HVScanRow 'D2' 'device'),
                (New-HVScanRow 'S1' 'shared'), (New-HVScanRow 'T1' 'toobig'))
            $c = & $script:Checks (New-HVScanData -Vms $vms)
            $v = (Find-HVScanCheck $c 'Version' 'configuration version')[0]
            $v.level | Should -Be 'FAIL'; @($v.vms) | Should -Be @('V1')
            $p = (Find-HVScanCheck $c 'Platform' 'look like VMs of Azure Local itself')[0]
            $p.level | Should -Be 'WARN'; @($p.vms) | Should -Be @('P1')
            $p.title | Should -Be '1 VM(s) look like VMs of Azure Local itself (Arc resource bridge, AKS)'
            (Find-HVScanCheck $c 'Devices' 'pass-through')[0].level | Should -Be 'FAIL'
            $s = (Find-HVScanCheck $c 'Devices' 'share a virtual disk')[0]
            $s.level | Should -Be 'FAIL'; @($s.vms) | Should -Be @('S1')
            $t = (Find-HVScanCheck $c 'Fit' 'larger than this host')[0]
            $t.level | Should -Be 'FAIL'; @($t.vms) | Should -Be @('T1'); $t.title | Should -Be '1 VM(s) are larger than this host'
        }
        It 'the platform finding says that AKS worker VMs of node pools with other names are not recognised' {
            $c = & $script:Checks (New-HVScanData -Vms @(New-HVScanRow 'P1' 'platform'))
            $d = (Find-HVScanCheck $c 'Platform' 'look like VMs of Azure Local itself')[0].detail
            $d | Should -Match 'an AKS worker VM of a node pool with another name is not recognised and counts as a workload: untick it in the Workloads tab'
            $d | Should -Match 'left out of the fit'
        }
        It 'one pass-through VM and one device VM: the finding names both VMs, counts 2' {
            $c = & $script:Checks (New-HVScanData -Vms @((New-HVScanRow 'D1' 'passthrough'), (New-HVScanRow 'D2' 'device')))
            $f = (Find-HVScanCheck $c 'Devices' 'pass-through')[0]
            @($f.vms) | Should -Be @('D1', 'D2')
            $f.title | Should -Match '^2 VM\(s\) use a pass-through disk'
        }
        It 'one pass-through VM and several device VMs: every name stands alone' {
            $vms = @((New-HVScanRow 'D1' 'passthrough'), (New-HVScanRow 'D2' 'device'), (New-HVScanRow 'D3' 'device'))
            $f = (Find-HVScanCheck (& $script:Checks (New-HVScanData -Vms $vms)) 'Devices' 'pass-through')[0]
            @($f.vms) | Should -Be @('D1', 'D2', 'D3'); $f.title | Should -Match '^3 VM\(s\)'
        }
        It 'several pass-through VMs and one device VM are listed by name (an array plus a name works)' {
            $vms = @((New-HVScanRow 'D1' 'passthrough'), (New-HVScanRow 'D2' 'passthrough'), (New-HVScanRow 'D3' 'device'))
            $f = (Find-HVScanCheck (& $script:Checks (New-HVScanData -Vms $vms)) 'Devices' 'pass-through')[0]
            @($f.vms) | Should -Be @('D1', 'D2', 'D3'); $f.title | Should -Match '^3 VM\(s\)'
        }
        It 'a VM that carries both flags is named once' {
            $f = (Find-HVScanCheck (& $script:Checks (New-HVScanData -Vms @(New-HVScanRow 'D1' 'passthrough,device'))) 'Devices' 'pass-through')[0]
            @($f.vms) | Should -Be @('D1'); $f.title | Should -Match '^1 VM\(s\)'
        }
    }

    Context 'the configuration versions' {
        It 'every VM runs on the host versions: PASS Version, naming the versions' {
            $f = (Find-HVScanCheck (& $script:Checks (New-HVScanData -Vms @(New-HVScanRow 'OK1' ''))) 'Version' 'Every VM has')[0]
            $f.level | Should -Be 'PASS'; $f.detail | Should -Be 'This host runs the versions 10.0.'
        }
        It 'a VM of the platform itself is not listed as a version failure: it stays with the cluster' {
            $c = & $script:Checks (New-HVScanData -Vms @((New-HVScanRow 'P1' 'version,platform'), (New-HVScanRow 'V1' 'version')))
            $f = (Find-HVScanCheck $c 'Version' 'cannot run')[0]
            @($f.vms) | Should -Be @('V1'); $f.title | Should -Be '1 VM(s) have a configuration version this host cannot run'
        }
        It 'only a VM of the platform has the version: the version finding is a PASS' {
            $c = & $script:Checks (New-HVScanData -Vms @(New-HVScanRow 'P1' 'version,platform'))
            (Find-HVScanCheck $c 'Version' 'Every VM has')[0].level | Should -Be 'PASS'
        }
        It 'no VM of the cluster: no version finding at all' {
            $c = & $script:Checks (New-HVScanData -Vms @(New-HVScanRow 'H1' 'version' 'host'))
            @($c | Where-Object { $_.area -eq 'Version' }).Count | Should -Be 0
        }
    }
}
