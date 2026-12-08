# The sizing report (phase 4), part 10: the data object of the page (New-ReportData), the path (New-ReportPath), the marks of the VMs
# against this host and the notes on this host's own VMs. meta.accountBlock is carried into the report data; the node count
# missingNodes is in the cluster part; estimate.rateExactMBps is next to rateMBps.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'Report: the data object of the page' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        $cap = [ordered]@{ known = $true; error = ''; os = 'Windows Server 2022 Datacenter'; build = '20348'; cpuModel = 'Xeon Gold'
            cpuId = 'Intel64 Model 143'; cpuVendor = 'GenuineIntel'; sockets = 2; cores = 32; logical = 32; memoryGB = 256; memoryFreeGB = 128; nicGbps = 25 }
        $inbound = [ordered]@{ migrationOn = $true; anyNetwork = $true; networks = @(); port6600 = 'open'; port445 = 'open' }
        $vmHost = [pscustomobject]@{ MaximumVirtualMachineMigrations = 2; MaximumStorageMigrations = 3; VirtualMachineMigrationPerformanceOption = 'SMB'
            VirtualMachineMigrationAuthenticationType = 'Kerberos' }
        $volume = [ordered]@{ letter = 'V'; label = 'Data'; sizeGB = 1000; freeGB = 800 }
        $hostRow = [pscustomobject]@{ side = 'host'; computer = 'HV-NODE-01'; name = 'VM01'; version = '10.0'; switches = 'ExtSwitch'; memNeedGB = 8; cpu = 2
            usedGB = 11; diskGB = 127; otherSide = ''; counted = $true }
        $script:HostSide = @{ Name = 'HV-NODE-01'; Cap = $cap; VMHost = $vmHost; Versions = @('10.0'); Switches = @('ExtSwitch'); Volume = $volume
            Inbound = $inbound; Rows = @($hostRow) }
        $script:Row = { param($Name, $Node = 'AZL-N1') return [pscustomobject](@{ side = 'cluster'; computer = $Node; name = $Name
            id = "id-$Name"; version = '10.0'; switches = 'ExtSwitch'; platform = $false; passThrough = 0; devices = 0; sharedDisk = $false
            compat = $true; compatMode = ''; tpm = $false; iso = 0
            checkpoints = 0; replication = ''; usedGB = 20; diskGB = 40; running = $true; state = 'Running'; dynamic = $false; clustered = $false; cpu = 2
            memNeedGB = 4; memoryGB = 4; memAssignedGB = 4; memMaxGB = 4; flags = ''; blockers = ''; movable = $true; counted = $true; otherSide = '' }) }
        $nodeCap = @{ known = $true; cpuId = 'Intel64 Model 143'; cpuVendor = 'GenuineIntel'; nicGbps = 10
            versions = @('9.0', '10.0'); switches = @('ExtSwitch', 'Mgmt') }
        $script:Nodes = @(
            ([ordered]@{ name = 'AZL-N1'; scanned = $true } + $nodeCap), ([ordered]@{ name = 'AZL-N2'; scanned = $false; nicGbps = 100 }))
        $script:Scan = @{ Code = 0; Cluster = [ordered]@{ name = 'AZL-OLD'; fqdn = 'azl-old.corp.example'; error = ''; storage = @{ known = $false } }
            Nodes = $script:Nodes; Rows = @((& $script:Row 'A'), (& $script:Row 'B')); Volumes = @(@{ name = 'Vol1' }) }
        $script:Meta = @{ scannedAt = '2026-12-07 10:00'; account = 'CORP\hvadmin'; accountBlock = '' }
        $script:Make = {
            param($Meta = $script:Meta)
            $path = New-ReportPath -HostSide $script:HostSide -Nodes $script:Scan.Nodes
            $parts = @{ Meta = $Meta; HostSide = $script:HostSide; Scan = $script:Scan; Path = $path; Incoming = @($script:Scan.Rows) }
            return (New-ReportData @parts -Policy $script:FitPolicy)
        }
    }

    Context 'New-ReportData' {
        It 'the keys keep their order (they become the JSON of the page)' {
            @((& $script:Make).Keys) -join ',' | Should -Be 'meta,policy,host,cluster,nodes,volumes,vms,path,fit,estimate,checks'
        }
        It 'meta: the version of the script, the time and the account of the scan, and the account block' {
            $d = & $script:Make
            @($d.meta.Keys) -join ',' | Should -Be 'script,scannedAt,account,accountBlock'
            $d.meta.script | Should -Be $script:ScriptVersion; $d.meta.scannedAt | Should -Be '2026-12-07 10:00'; $d.meta.account | Should -Be 'CORP\hvadmin'
            $d.meta.accountBlock | Should -BeExactly ''
        }
        It 'meta.accountBlock is carried into the report data, and a WARN about the account is among the findings when it is set' {
            $meta = @{ scannedAt = 'x'; account = 'CORP\svc'; accountBlock = 'is marked "Account is sensitive and cannot be delegated"' }
            foreach ($n in $script:Scan.Nodes) { $n.delegationTo = $true; $n.delegationFrom = $true }
            $d = & $script:Make $meta
            $d.meta.accountBlock | Should -Be 'is marked "Account is sensitive and cannot be delegated"'
            $f = @($d.checks | Where-Object { $_.title -match '^The account that scanned \(CORP\\svc\)' })
            $f.Count | Should -Be 1; $f[0].level | Should -Be 'WARN'
            @((& $script:Make).checks | Where-Object { $_.title -match 'The account that scanned' }).Count | Should -Be 0
        }
        It 'the policy: the five figures of the policy under their page names' {
            $d = & $script:Make
            @($d.policy.Keys) -join ',' | Should -Be 'comfortPercent,cpuRatio,hostReserveGB,rateEfficiency,assumedLinkPercent'
            $d.policy.comfortPercent | Should -Be 80; $d.policy.cpuRatio | Should -Be 4; $d.policy.hostReserveGB | Should -Be 8
            $d.policy.rateEfficiency | Should -Be 80; $d.policy.assumedLinkPercent | Should -Be 30
        }
        It 'the host: its name, versions, switches and volume, then its hardware, then what a move into it needs' {
            $d = & $script:Make
            @($d.host.Keys)[0..3] -join ',' | Should -Be 'name,versions,switches,volume'
            $d.host.name | Should -Be 'HV-NODE-01'; $d.host.logical | Should -Be 32; $d.host.memoryGB | Should -Be 256
            $d.host.cpuModel | Should -Be 'Xeon Gold'
            @($d.host.Keys)[-1] | Should -Be 'inbound'; $d.host.inbound.port6600 | Should -Be 'open'
        }
        It 'the cluster part holds the number of nodes whose VMs are missing from the scan' {
            $d = & $script:Make
            $d.cluster.name | Should -Be 'AZL-OLD'; $d.cluster.missingNodes | Should -Be 1
            $script:Scan.Nodes[1].scanned = $true
            (& $script:Make).cluster.missingNodes | Should -Be 0
        }
        It 'the VMs: those of the cluster first, then those of this host; the nodes and volumes as they are' {
            $d = & $script:Make
            @($d.vms | ForEach-Object { $_.name }) | Should -Be @('A', 'B', 'VM01')
            @($d.nodes).Count | Should -Be 2; @($d.volumes).Count | Should -Be 1
        }
        It 'the fit and the estimate are worked out from the incoming VMs: 2 VMs, 8 GB + 16 GB of memory, 40 GB on disk' {
            $d = & $script:Make
            $d.fit.vms | Should -Be 2; $d.fit.memIncomingGB | Should -Be 8; $d.fit.diskIncomingGB | Should -Be 40; $d.fit.judged | Should -BeTrue
            $d.estimate.dataGB | Should -Be 48 -Because 'two running VMs: 20 + 4 GB each'
        }
        It 'the estimate holds the unrounded rate next to the rate shown with one decimal' {
            $d = & $script:Make
            $d.estimate.basis | Should -Be 'assumed'
            $d.estimate.rateExactMBps | Should -Be (10 * 119.209 * 30 / 100) -Because 'the slowest link of this host (25) and the scanned node (10)'
            $d.estimate.rateMBps | Should -Be 357.6
        }
        It 'the findings are made last, from the rest of the data' {
            $d = & $script:Make
            @($d.checks).Count | Should -BeGreaterThan 3
            @($d.checks | Where-Object { $_.area -eq 'Path' }).Count | Should -BeGreaterThan 0
        }
    }

    Context 'New-ReportPath' {
        It 'the slowest link of this host and the scanned nodes; a node that was not scanned does not count' {
            $p = New-ReportPath -HostSide $script:HostSide -Nodes $script:Scan.Nodes
            $p.linkGbps | Should -Be 10 -Because 'AZL-N2 has 100 Gbps but was not scanned; AZL-N1 has 10'
        }
        It 'this host has no link speed: the speed of the scanned node' {
            $script:HostSide.Cap.nicGbps = 0
            (New-ReportPath -HostSide $script:HostSide -Nodes $script:Scan.Nodes).linkGbps | Should -Be 10
        }
        It 'the settings of live migration of this host and nothing measured yet; the keys keep their order' {
            $p = New-ReportPath -HostSide $script:HostSide -Nodes @()
            @($p.Keys) -join ',' | Should -Be ('measured,node,sizeMB,diskWriteMBps,uploadMBps,downloadMBps,error,direct,capped,linkGbps,' +
                'maxMigrations,maxStorageMigrations,option,auth')
            $p.measured | Should -BeFalse; $p.linkGbps | Should -Be 25; $p.maxMigrations | Should -Be 2; $p.maxStorageMigrations | Should -Be 3
            $p.option | Should -Be 'SMB'; $p.auth | Should -Be 'Kerberos'
        }
    }

    Context 'the marks of the VMs and the notes on this host''s own VMs' {
        It 'Set-ReportMarks: each VM of the cluster is marked against this host with its own node' {
            $script:Scan.Rows[0].version = '12.0'; $script:Scan.Rows[1].cpu = 40
            Set-ReportMarks -HostSide $script:HostSide -Scan $script:Scan
            $script:Scan.Rows[0].flags | Should -Match 'version'; $script:Scan.Rows[0].movable | Should -BeFalse
            $script:Scan.Rows[1].flags | Should -Match 'toobig'; $script:Scan.Rows[1].counted | Should -BeFalse
        }
        It 'Set-ReportHostNotes: a version or a switch that not every scanned node has' {
            $script:HostSide.Rows[0].version = '11.0'; $script:HostSide.Rows[0].switches = 'ExtSwitch; Legacy'
            Set-ReportHostNotes -HostRows $script:HostSide.Rows -Nodes $script:Scan.Nodes
            $script:HostSide.Rows[0].otherSide | Should -Be "version 11.0 does not run on every node; no switch 'Legacy' on every node"
        }
        It 'Set-ReportHostNotes: all fine is ok; with no scanned node it is a dash' {
            Set-ReportHostNotes -HostRows $script:HostSide.Rows -Nodes $script:Scan.Nodes
            $script:HostSide.Rows[0].otherSide | Should -Be 'ok'
            Set-ReportHostNotes -HostRows $script:HostSide.Rows -Nodes @(@{ name = 'N'; scanned = $false })
            $script:HostSide.Rows[0].otherSide | Should -Be '-'
        }
    }
}
