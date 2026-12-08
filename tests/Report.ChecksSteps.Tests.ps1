# The sizing report (phase 4), part 3: the findings of the Checks tab about what needs a step or a decision before a move, and the
# standing notes. A role of the cluster is a WARN; the findings for the VM flag compatmode and for an attached ISO.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Report: the findings about the steps before a move' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        $script:Checks = { param($Vms = @(), $Data = $null) if (-not $Data) { $Data = New-HVScanData -Vms $Vms }; return , @(Get-ReportChecks -Data $Data) }
    }

    Context 'decisions first' {
        It 'vendor, compat, compatmode, switch, TPM, ISO, checkpoint, replica and nosize are WARN, each one finding, named by its VM' {
            $flags = 'vendor', 'compat', 'compatmode', 'switch', 'tpm', 'iso', 'checkpoint', 'replica', 'nosize'
            $vms = @(for ($i = 0; $i -lt $flags.Count; $i++) { New-HVScanRow "vm$i" $flags[$i] })
            $c = & $script:Checks $vms
            $want = @(@('Processors', 'another maker'), @('Processors', 'compatibility off'), @('Processors', "cluster's own mode"),
                @('Network', 'switch name this host does not have'), @('Security', 'virtual TPM'), @('Disk', 'ISO attached'), @('Disk', 'have checkpoints'),
                @('Platform', 'Hyper-V Replica'), @('Disk', 'disk size of 1 VM'))
            for ($i = 0; $i -lt $want.Count; $i++) {
                $f = Find-HVScanCheck $c $want[$i][0] $want[$i][1]
                $f.Count | Should -Be 1 -Because $want[$i][1]
                $f[0].level | Should -Be 'WARN'; @($f[0].vms) | Should -Be @("vm$i")
            }
        }
        It 'the compatmode finding says what the mode is and what to do' {
            $c = & $script:Checks @(New-HVScanRow 'C1' 'compatmode')
            $f = (Find-HVScanCheck $c 'Processors' "cluster's own mode")[0]
            $f.title | Should -Be "1 VM(s) have processor compatibility in the cluster's own mode, and this host has another processor model"
            $f.detail | Should -Match 'CommonClusterFeatureSet'
            $f.detail | Should -Match 'Set-VMProcessor -CompatibilityForMigrationMode MinimumFeatureSet'
        }
        It 'the compat finding names this host''s processor model' {
            $data = New-HVScanData -Vms @(New-HVScanRow 'C1' 'compat')
            $data.host.cpuModel = 'Intel(R) Xeon(R) Gold 6430'
            $f = (Find-HVScanCheck (& $script:Checks @() $data) 'Processors' 'compatibility off')[0]
            $f.detail | Should -Match '^This host: Intel\(R\) Xeon\(R\) Gold 6430\.'
        }
        It 'a role of the cluster is a WARN, a VM that is not running is an INFO' {
            $c = & $script:Checks @(New-HVScanRow 'g' 'clustered,off')
            (Find-HVScanCheck $c 'Platform' 'roles of the cluster')[0].level | Should -Be 'WARN'
            (Find-HVScanCheck $c 'Scope' 'are not running')[0].level | Should -Be 'INFO'
        }
        It 'the VLAN IDs of the VMs are one INFO, sorted by number, each once' {
            $vms = @((New-HVScanRow 'a'), (New-HVScanRow 'b'), (New-HVScanRow 'c'), (New-HVScanRow 'h' '' 'host'))
            $vms[0].vlans = '210'; $vms[1].vlans = '126, 210'; $vms[2].vlans = '9'; $vms[3].vlans = '77'
            $f = (Find-HVScanCheck (& $script:Checks $vms) 'Network' 'VLAN IDs')[0]
            $f.level | Should -Be 'INFO'; $f.title | Should -Be 'The VMs use the VLAN IDs 9, 126, 210' -Because 'this host''s own VLAN 77 is not counted'
        }
        It 'no VLAN, no finding about VLANs' {
            (Find-HVScanCheck (& $script:Checks @(New-HVScanRow 'a')) 'Network' 'VLAN').Count | Should -Be 0
        }
        It 'the VMs of this host carry no cluster finding: a flag on a host VM is ignored' {
            $c = & $script:Checks @(New-HVScanRow 'H1' 'tpm,checkpoint,vendor' 'host')
            (Find-HVScanCheck $c 'Security' 'virtual TPM').Count | Should -Be 0
            (Find-HVScanCheck $c 'Disk' 'checkpoints').Count | Should -Be 0
        }
    }

    Context 'the standing notes' {
        It 'always: this host is one server (INFO) and the one-copy reminder (INFO)' {
            $c = & $script:Checks
            (Find-HVScanCheck $c 'Platform' 'This host is one server')[0].level | Should -Be 'INFO'
            (Find-HVScanCheck $c 'After a move' 'One copy only')[0].level | Should -Be 'INFO'
        }
        It 'the licence note is an INFO; on Windows Server Standard it is a WARN about two VMs' {
            $c = & $script:Checks
            $f = (Find-HVScanCheck $c 'Platform' 'Windows Server licences')[0]
            $f.level | Should -Be 'INFO'; $f.title | Should -Be 'Check the Windows Server licences of the VMs that move'
            $data = New-HVScanData
            $data.host.os = 'Windows Server 2022 Standard'
            $s = (Find-HVScanCheck (& $script:Checks @() $data) 'Platform' 'Standard')[0]
            $s.level | Should -Be 'WARN'; $s.title | Should -Be 'This host runs Windows Server Standard: its licence covers two Windows Server VMs'
        }
        It 'the findings come in the order of the tabs: scope, storage, versions, fit, steps, path, reminders last' {
            $c = & $script:Checks @(New-HVScanRow 'a' 'tpm')
            $areas = @($c | ForEach-Object { $_.area })
            [array]::IndexOf($areas, 'Source') | Should -BeLessThan ([array]::IndexOf($areas, 'Version'))
            [array]::IndexOf($areas, 'Version') | Should -BeLessThan ([array]::IndexOf($areas, 'Security'))
            [array]::IndexOf($areas, 'Security') | Should -BeLessThan ([array]::IndexOf($areas, 'Path'))
            $c[-1].area | Should -Be 'Path' -Because 'the path findings close the list'
        }
    }
}
