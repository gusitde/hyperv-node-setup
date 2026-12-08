# The saved scan (HyperV-Node.scan.json): phase 3 writes it, phase 4 reads it. Save-ScanFile then Read-ScanFile gives back the shapes
# phase 4 works with: this host's side, the cluster, the nodes, the volumes, the VM rows as objects, the path. A missing file, a broken
# file and an incomplete file each give their own sentence.

BeforeAll { . (Join-Path $PSScriptRoot 'Helpers/Load.ps1') }
AfterAll { Restore-HVEnvironment }

Describe 'The saved scan' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraScan
        Initialize-HVScanWorld
        $script:File = Get-ScanFilePath
        $script:Put = { param([string]$Text) [System.IO.File]::WriteAllText($script:File, $Text) }
    }

    Context 'Save-ScanFile and Read-ScanFile: the shapes that phase 4 works with' {
        BeforeEach {
            Invoke-HVTestScan | Should -Be 0
            $script:Read = Read-ScanFile
        }
        It 'the file is next to the answers file; nothing is wrong with it' {
            $script:File | Should -Be (Join-Path (Get-HVFolder) 'HyperV-Node.scan.json')
            Test-Path -LiteralPath $script:File | Should -BeTrue
            $script:Read.Error | Should -BeExactly ''; $script:Read.File | Should -Be $script:File
        }
        It 'meta: the script version, the time, the account and the account block, as an ordered table' {
            $m = $script:Read.Meta
            $m | Should -BeOfType [System.Collections.Specialized.OrderedDictionary]
            @($m.Keys) -join ',' | Should -Be 'script,scannedAt,account,accountBlock'
            $m.account | Should -Be 'CORP\hvadmin'
        }
        It 'this host''s side: name, versions and switches as lists, the volume, the hardware, what a move into it needs, its VM rows' {
            $h = $script:Read.HostSide
            $h.Name | Should -Be 'HV-NODE-01'
            @($h.Versions) | Should -Be @('8.0', '9.0', '10.0', '11.0', '12.0'); @($h.Switches) | Should -Be @('ExtSwitch')
            $h.Volume.letter | Should -Be 'V'; $h.Volume.sizeGB | Should -Be 6519.3; $h.Volume.freeGB | Should -Be 4000
            $h.Cap.known | Should -BeTrue; $h.Cap.logical | Should -Be 32; $h.Cap.memoryGB | Should -Be 256; $h.Cap.cpuVendor | Should -Be 'GenuineIntel'
            $h.Inbound.migrationOn | Should -BeTrue; $h.Inbound.port6600 | Should -Be 'open'
            @($h.Rows).Count | Should -Be 1; $h.Rows[0].name | Should -Be 'VM01'
        }
        It 'a list of one stays a list: a host with a single switch has Switches as an array' {
            $script:Read.HostSide.Switches -is [array] | Should -BeTrue
            @($script:Read.HostSide.Switches).Count | Should -Be 1
        }
        It 'the VM rows stay objects with their properties, as the scan made them (the "side" tells a row from a record)' {
            $r = $script:Read.HostSide.Rows[0]
            $r | Should -BeOfType [System.Management.Automation.PSCustomObject]
            $r.side | Should -Be 'host'; $r.usedGB | Should -Be 11; $r.memNeedGB | Should -Be 8.09; $r.counted | Should -BeTrue
            $c = @($script:Read.Scan.Rows | Where-Object { $_.name -eq 'APP-SQL01' })[0]
            $c.side | Should -Be 'cluster'; $c.cpu | Should -Be 16; $c.vlans | Should -Be '210'
        }
        It 'the cluster, its nodes and its volumes: records are ordered tables, lists are lists' {
            $s = $script:Read.Scan
            $s.Code | Should -Be 0; $s.Cluster.name | Should -Be 'AZL-OLD'; $s.Cluster.storage.known | Should -BeTrue
            $s.Cluster.storage.unhealthy -is [array] | Should -BeTrue
            @($s.Nodes).Count | Should -Be 3; @($s.Rows).Count | Should -Be 7; @($s.Volumes).Count | Should -Be 1
            $s.Nodes[0] | Should -BeOfType [System.Collections.Specialized.OrderedDictionary]
            $s.Nodes[0].name | Should -Be 'AZL-N1'; $s.Nodes[0].scanned | Should -BeTrue; $s.Nodes[0].logical | Should -Be 96
            @($s.Nodes[0].versions) | Should -Be @('8.0', '9.0', '10.0', '11.0')
            $s.Volumes[0].name | Should -Be 'C:\ClusterStorage\Vol1'
        }
        It 'the path: an ordered table, not measured, the link speed and the settings of live migration' {
            $p = $script:Read.Path
            $p | Should -BeOfType [System.Collections.Specialized.OrderedDictionary]
            $p.measured | Should -BeFalse; $p.linkGbps | Should -Be 25; $p.option | Should -Be 'SMB'
        }
    }

    Context 'Save-ScanFile' {
        It 'a folder that cannot be written: FAIL with the path and the reason, and no path comes back' {
            Mock Get-OutputPath { Join-Path (Join-Path (Get-HVFolder) 'no-folder-here') $Name }
            Save-ScanFile -Record ([ordered]@{ meta = @{ a = 1 } }) | Should -BeExactly ''
            (Get-HVLineMatch '^FAIL The scan could not be saved in .*no-folder-here.HyperV-Node\.scan\.json \(').Count | Should -Be 1
        }
        It 'New-ScanRecord: the keys keep their order and the account block comes from the account that scanned' {
            Mock Get-AccountDelegationBlock { 'is in the group Protected Users' }
            $hostSide = @{ Name = 'H'; Versions = @('10.0'); Switches = @(); Volume = @{}; Cap = @{}; Inbound = @{}; Rows = @() }
            $scan = @{ Cluster = @{ name = '' }; Nodes = @(); Volumes = @(); Rows = @() }
            $r = New-ScanRecord -HostSide $hostSide -Scan $scan -Path @{ measured = $false }
            @($r.Keys) -join ',' | Should -Be 'meta,host,cluster,nodes,volumes,vms,path'
            @($r.host.Keys) -join ',' | Should -Be 'name,versions,switches,volume,cap,inbound,vms'
            $r.meta.accountBlock | Should -Be 'is in the group Protected Users'; $r.meta.account | Should -Be 'CORP\hvadmin'
        }
    }

    Context 'Read-ScanFile: each trouble has its own sentence' {
        It 'no file: there is no saved scan yet, choose phase 3 first' {
            $r = Read-ScanFile
            $r.Error | Should -Be 'there is no saved scan yet: choose phase 3 first'
        }
        It 'a file that is not JSON: it cannot be read, choose phase 3 again' {
            & $script:Put 'this is { not json'
            (Read-ScanFile).Error | Should -Be "the saved scan $($script:File) cannot be read: choose phase 3 again"
        }
        It 'an empty file: it holds none of the parts, so it is not complete' {
            & $script:Put ''
            (Read-ScanFile).Error | Should -Be "the saved scan $($script:File) is not complete: choose phase 3 again"
        }
        It 'a file that misses a part (<Name>): it is not complete, choose phase 3 again' -ForEach @(
            @{ Name = 'meta'; Json = '{ "host": { "name": "H" }, "path": { "measured": false } }' }
            @{ Name = 'host'; Json = '{ "meta": { "script": "1" }, "path": { "measured": false } }' }
            @{ Name = 'path'; Json = '{ "meta": { "script": "1" }, "host": { "name": "H" } }' }
            @{ Name = 'everything'; Json = '{ "other": 1 }' }
        ) {
            & $script:Put $Json
            (Read-ScanFile).Error | Should -Be "the saved scan $($script:File) is not complete: choose phase 3 again"
        }
        It 'a file with the three parts is read, a cluster-less scan too' {
            $none = '"cluster": { "name": "" }, "nodes": [], "volumes": [], "vms": []'
            $parts = '"meta": { "script": "1" }, "host": { "name": "H", "versions": ["10.0"], "vms": [] }, "path": { "measured": false }'
            & $script:Put ('{ ' + $parts + ', ' + $none + ' }')
            $r = Read-ScanFile
            $r.Error | Should -BeExactly ''; $r.HostSide.Name | Should -Be 'H'; @($r.Scan.Nodes).Count | Should -Be 0; @($r.Scan.Rows).Count | Should -Be 0
        }
    }

    Context 'ConvertTo-Record' {
        It 'an object with a "side" stays an object; any other object becomes an ordered table, with its inner records' {
            $json = '{ "a": { "b": [ { "side": "host", "n": 1 }, { "c": 2 } ], "d": [] }, "e": 5 }' | ConvertFrom-Json
            $r = ConvertTo-Record -Value $json
            $r | Should -BeOfType [System.Collections.Specialized.OrderedDictionary]
            $r.a.b[0] | Should -BeOfType [System.Management.Automation.PSCustomObject]; $r.a.b[0].n | Should -Be 1
            $r.a.b[1] | Should -BeOfType [System.Collections.Specialized.OrderedDictionary]; $r.a.b[1].c | Should -Be 2
            ($r.a.d -is [array]) | Should -BeTrue; @($r.a.d).Count | Should -Be 0; $r.e | Should -Be 5
        }
    }
}
