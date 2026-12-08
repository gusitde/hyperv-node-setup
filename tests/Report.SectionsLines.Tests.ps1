# The sizing report (phase 4), part 8: the sizing lines taken from the findings, the two sides in one line each, the findings with
# their counts, and the two VM tables (Report/Sections.ps1).

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Report: the sizing lines, the sides, the findings and the tables' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocksPrinting
        $script:Check = {
            param([string]$Level, [string]$Area, [string]$Title)
            return [ordered]@{ level = $Level; area = $Area; title = $Title; detail = ''; vms = @() }
        }
    }

    Context 'Write-ReportFitLines' {
        It 'memory, disk and processors, one line each: OK for a PASS, the level for a WARN or FAIL, with the comfortable share' {
            $checks = @((& $script:Check 'PASS' 'Memory' 'Memory: 10 GB'), (& $script:Check 'WARN' 'Disk' 'Disk: 700 GB'),
                (& $script:Check 'FAIL' 'Processors' 'Processors: 80 virtual'))
            Write-ReportFitLines -Checks $checks -Policy $script:FitPolicy
            @($global:HVLines) | Should -Be @('OK Memory: 10 GB (comfortable up to 80 %)', 'WARN Disk: 700 GB (comfortable up to 80 %)',
                'FAIL Processors: 80 virtual (comfortable up to 4 to 1)')
        }
        It 'other findings of those areas (a disk size that could not be read) are not lines of the sizing' {
            $checks = @((& $script:Check 'WARN' 'Disk' 'The disk size of 1 VM(s) could not be read'), (& $script:Check 'INFO' 'Memory' 'Memory: 1 GB'))
            Write-ReportFitLines -Checks $checks -Policy $script:FitPolicy
            @($global:HVLines) | Should -Be @('OK Memory: 1 GB (comfortable up to 80 %)')
        }
    }

    Context 'Write-ReportSides' {
        BeforeEach {
            $script:Data = {
                param($Name = 'AZL-OLD', $Error = '')
                $data = New-HVScanData -Vms @((New-HVScanRow 'a'), (New-HVScanRow 'b' '' 'cluster' $false), (New-HVScanRow 'h' '' 'host')) `
                    -Nodes @(@{ scanned = $true }, @{ scanned = $true }, @{ scanned = $false }) -Cluster @{ name = $Name; error = $Error }
                $data.host.logical = 32; $data.host.memoryGB = 256
                $data.host.volume = @{ letter = 'V'; sizeGB = 6519.1; freeGB = 3725.3 }
                return $data
            }
        }
        It 'this host and the cluster, one line each: the VMs, the nodes scanned and the VMs in the fit' {
            Write-ReportSides -Data (& $script:Data)
            @($global:HVLines) | Should -Be @('INFO This host: 32 logical processors, 256 GB memory, V: 6.37 TB (3.64 TB free)',
                'INFO Cluster AZL-OLD: 2 VM(s) on 2 node(s) scanned; 1 are in the fit')
        }
        It 'no cluster, or a cluster that could not be read: this host only' {
            Write-ReportSides -Data (& $script:Data '')
            Write-ReportSides -Data (& $script:Data 'AZL-OLD' 'refused')
            @($global:HVLines).Count | Should -Be 2
            @($global:HVLines | Where-Object { $_ -match 'Cluster' }).Count | Should -Be 0
        }
    }

    Context 'Write-ReportFindings' {
        It 'the findings that stop something, one line each, and the number of findings of each kind' {
            $checks = @((& $script:Check 'FAIL' 'Version' '2 VM(s) have a configuration version this host cannot run'),
                (& $script:Check 'FAIL' 'Memory' 'Memory: too much'), (& $script:Check 'WARN' 'Network' '1 VM(s) use a virtual switch name'),
                (& $script:Check 'PASS' 'Path' 'Constrained delegation is set'), (& $script:Check 'INFO' 'Scope' 'No cluster'),
                (& $script:Check 'INFO' 'Scope' 'Two'))
            Write-ReportFindings -Checks $checks
            @($global:HVLines) | Should -Be @('FAIL Version: 2 VM(s) have a configuration version this host cannot run',
                'INFO Findings: 2 FAIL, 1 WARN, 1 PASS, 2 INFO. The report shows each with what to do.')
        }
        It 'a FAIL of the sizing lines is counted but not repeated as a line (it was written with the sizing)' {
            Write-ReportFindings -Checks @(& $script:Check 'FAIL' 'Disk' 'Disk: full')
            @($global:HVLines) | Should -Be @('INFO Findings: 1 FAIL, 0 WARN, 0 PASS, 0 INFO. The report shows each with what to do.')
        }
    }

    Context 'the VM tables' {
        BeforeEach {
            $script:Row = {
                param($Name, $Used = 10)
                return [pscustomobject]@{ side = 'host'; computer = 'C'; name = $Name; state = 'Running'; version = '10.0'; cpu = 4; memoryGB = 16
                    usedGB = $Used; diskGB = 100; switches = 'ExtSwitch'; vlans = '210'; otherSide = 'ok' }
            }
        }
        It 'a figure that is not known is a question mark' {
            Format-ReportWhole $null | Should -Be '?'; Format-ReportWhole 1234.4 | Should -Be '1,234'
            (ConvertTo-ReportHostLine -Row (& $script:Row 'A' $null)).'On disk GB' | Should -Be '?'
        }
        It 'the line of a host VM and of a cluster VM carry their own columns' {
            $h = ConvertTo-ReportHostLine -Row (& $script:Row 'A')
            @($h.PSObject.Properties.Name) -join ',' | Should -Be 'Name,State,Version,vCPU,Mem GB,On disk GB,Max GB,Switch,VLAN,On the cluster'
            $c = ConvertTo-ReportClusterLine -Row (& $script:Row 'A')
            @($c.PSObject.Properties.Name) -join ',' | Should -Be 'Node,Name,State,Version,vCPU,Mem GB,On disk GB,Max GB,VLAN,On this host'
            $c.Node | Should -Be 'C'; $c.'On this host' | Should -Be 'ok'
        }
        It 'both tables: this host first, then the cluster when it was read; a section with no VM says so' {
            $hostSide = @{ Name = 'HV-NODE-01'; Rows = @(& $script:Row 'A') }
            $scan = @{ Cluster = @{ name = 'AZL-OLD'; error = '' }; Rows = @() }
            Write-ReportVMTables -HostSide $hostSide -Scan $scan
            (Get-HVConsoleMatch '^==== VMS ON THIS HOST \(HV-NODE-01\)').Count | Should -Be 1
            (Get-HVConsoleMatch '^==== VMS ON THE CLUSTER AZL-OLD').Count | Should -Be 1
            @($global:HVLines) | Should -Be @('INFO No VM.')
        }
        It 'a cluster that could not be read, or none: no cluster section' {
            $hostSide = @{ Name = 'HV-NODE-01'; Rows = @() }
            Write-ReportVMTables -HostSide $hostSide -Scan @{ Cluster = @{ name = 'AZL-OLD'; error = 'refused' }; Rows = @() }
            Write-ReportVMTables -HostSide $hostSide -Scan @{ Cluster = @{ name = ''; error = '' }; Rows = @() }
            (Get-HVConsoleMatch 'ON THE CLUSTER').Count | Should -Be 0
            @($global:HVLines).Count | Should -Be 2
        }
    }

    Context 'Write-Table' {
        It 'passes -Property * so that more than ten columns show' {
            $text = Get-HVSourceText
            $m = [regex]::Match($text, '(?s)function Write-Table \{.*?\r?\n\}\r?\n')
            . ([scriptblock]::Create($m.Value.Replace('function Write-Table', 'function Write-TableReal')))
            $o = [pscustomobject][ordered]@{ C1 = 1; C2 = 2; C3 = 3; C4 = 4; C5 = 5; C6 = 6; C7 = 7; C8 = 8; C9 = 9; C10 = 10; C11 = 11; C12 = 12 }
            $global:HVConsole.Clear()
            Write-TableReal -Rows @($o)
            ($global:HVConsole -join "`n") | Should -Match 'C12'
            $m.Value | Should -Match 'Format-Table -Property \* -AutoSize -Wrap'
        }
    }
}
