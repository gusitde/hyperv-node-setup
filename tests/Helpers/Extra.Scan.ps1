# Helpers of the tests of the scan (phase 3) and the sizing report (phase 4). ASCII only. Fictional names only.
# Install-HVMocksExtraScan comes after Install-HVMocks in BeforeEach; Initialize-HVScanWorld after Reset-HV.

# A VM row as the checks read it: side, name, flags, vlans, counted.
function global:New-HVScanRow {
    param([string]$Name = 'VM', [string]$Flags = '', [string]$Side = 'cluster', [bool]$Counted = $true)
    return [pscustomobject]@{ side = $Side; name = $Name; flags = $Flags; vlans = ''; counted = $Counted }
}

# The fit record of a report, all levels PASS and judged, with the keys changed that $Over names.
function global:New-HVScanFit {
    param([hashtable]$Over = @{})
    $fit = [ordered]@{ vms = 3; memUsableGB = 56; memHostGB = 8; memIncomingGB = 10; memPercent = 50.0; memWorstPercent = 60.0
        cpuLogical = 16; cpuHost = 2; cpuIncoming = 3; cpuRatio = 0.31; diskSizeGB = 1000; diskUsedNowGB = 200
        diskIncomingGB = 5; diskIncomingMaxGB = 6; diskPercent = 20.5; diskWorstPercent = 21; fitsAll = $true; fitCount = 3
        limit = ''; judged = $true; unknown = @(); memLevel = 'PASS'; diskLevel = 'PASS'; cpuLevel = 'PASS'; noSize = 0 }
    foreach ($k in $Over.Keys) { $fit[$k] = $Over[$k] }
    return $fit
}

# The data object of a report with a cluster, as Get-ReportChecks reads it; every part can be replaced.
function global:New-HVScanData {
    param([object[]]$Vms = @(), [object[]]$Nodes = @(), $Cluster = $null, $Fit = $null, $Path = $null, $Inbound = $null, $Meta = $null)
    if (-not $Cluster) {
        $storage = @{ known = $false; unhealthy = @(); jobs = 0; virtualDisks = 0 }
        $Cluster = @{ name = 'AZL-OLD'; error = ''; storage = $storage; missingNodes = 0 }
    }
    if (-not $Fit) { $Fit = New-HVScanFit }
    if (-not $Path) { $Path = @{ measured = $false; error = ''; linkGbps = 25 } }
    if (-not $Meta) { $Meta = @{ account = 'CORP\hvadmin'; accountBlock = '' } }
    $policy = @{ comfortPercent = 80; cpuRatio = 4; hostReserveGB = 8; assumedLinkPercent = 30 }
    $hostPart = @{ versions = @('10.0'); cpuModel = 'Xeon'; switches = @('ExtSwitch'); inbound = $Inbound; os = '' }
    return @{ vms = $Vms; nodes = $Nodes; host = $hostPart; cluster = $Cluster; fit = $Fit; path = $Path; policy = $policy; meta = $Meta }
}

# The findings of a report data object that carry an area and a title that matches.
function global:Find-HVScanCheck {
    param($Checks, [string]$Area, [string]$Match)
    return , @($Checks | Where-Object { $_.area -eq $Area -and $_.title -match $Match })
}

# The data of the report page as written to the page: the JSON inside the report file.
function global:Get-HVSavedReport {
    $file = Join-Path (Get-HVFolder) 'HyperV-Node.report.html'
    $html = Get-Content -LiteralPath $file -Raw
    $json = [regex]::Match($html, '(?s)<script id="report-data" type="application/json">(.*?)</script>').Groups[1].Value
    return ($json | ConvertFrom-Json)
}

# The world of the scan: a finished host with a data volume V: of 4000 GB free, 32 logical processors, 256 GB,
# its test VM, the cluster AZL-OLD and VMs on its three nodes (one of them a VM of the platform itself).
function global:Initialize-HVScanWorld {
    $W = $global:HVWorld
    Add-HVCluster -W $W
    Set-HVLinkDone -W $W
    $W.Volumes['V'] | Add-Member -NotePropertyName SizeRemaining -NotePropertyValue ([int64]4000GB) -Force
    $W.Cpus = 32; $W.Ram = [int64]256GB
    $W.HostVMs = @((New-HVClusterVm -Name 'VM01' -State 'Off' -MemGB 8 -DiskGB 127 -UsedGB 11 -Clustered $false -Dir 'V:\Hyper-V'))
    $W.Nodes['azl-n1.corp.example'].VMs = @(
        (New-HVClusterVm -Name 'APP-SQL01' -Cpu 16 -MemGB 128 -DiskGB 1200 -UsedGB 820 -Vlan 210),
        (New-HVClusterVm -Name 'APP-WEB01' -Cpu 4 -MemGB 16 -DiskGB 200 -UsedGB 96 -Vlan 210),
        (New-HVClusterVm -Name 'azl-old-arcbridge-control-plane-0-7f3c' -Cpu 4 -MemGB 16 -DiskGB 100 -UsedGB 42 -Version '11.0'))
    $W.Nodes['azl-n2.corp.example'].VMs = @(
        (New-HVClusterVm -Name 'ERP-APP01' -Cpu 8 -MemGB 64 -DiskGB 500 -UsedGB 310 -Version '9.9'),
        (New-HVClusterVm -Name 'DYN01' -Cpu 8 -MemGB 32 -DiskGB 400 -UsedGB 205 -Dynamic $true -MaxGB 64 -AssignedGB 38))
    $W.Nodes['azl-n3.corp.example'].VMs = @(
        (New-HVClusterVm -Name 'GPU01' -Cpu 4 -MemGB 16 -DiskGB 100 -UsedGB 30 -Devices 1),
        (New-HVClusterVm -Name 'FS01' -Cpu 4 -MemGB 16 -DiskGB 2400 -UsedGB 1730 -Snaps 2 -Compat $false -Tpm $true -Switch 'Legacy' -State 'Off'))
}

# The mocks that the scan tests add to Install-HVMocks: the folders of the transfer test (a drive letter or a share holds no old test file)
# and the processor of a VM with its compatibility mode (property TestCompatMode of the VM, '' when not set).
function global:Install-HVMocksExtraScan {
    Mock Get-ChildItem { Add-HVCall 'Get-ChildItem' } -ParameterFilter { "$LiteralPath" -match '^([A-Za-z]:\\|\\\\)' }
    Mock Get-VMProcessor {
        Add-HVCall 'Get-VMProcessor'
        $mode = ''
        if ($VM -and $VM.PSObject.Properties['TestCompatMode']) { $mode = $VM.TestCompatMode }
        if ($VM -and $VM.PSObject.Properties['TestCompat'] -and $null -eq $VM.TestCompat) { throw 'cannot read the processor' }
        $on = $global:HVWorld.ProcCompat
        if ($VM -and $VM.PSObject.Properties['TestCompat']) { $on = $VM.TestCompat }
        [pscustomobject]@{ CompatibilityForMigrationEnabled = $on; CompatibilityForMigrationMode = $mode }
    }
}

# The calls that read a server: CIM queries, VM lists and the host's Hyper-V settings.
function global:Get-HVReadCalls {
    return @($global:HVCalls | Where-Object { $_ -in @('Get-CimInstance', 'Get-VM', 'Get-VMHost') })
}

# Phase 3 on the world of the scan, with the answer n to the transfer test (or the answers queued before): returns its exit code.
# -HostOnly: no cluster name, so the cluster step is left out.
function global:Invoke-HVTestScan {
    param([switch]$HostOnly)
    $extra = @{ MigrationNetwork = '10.10.50.0/24'; DriveLetter = 'V' }
    if (-not $HostOnly) { $extra.ClusterName = 'AZL-OLD' }
    Clear-HVRun
    return (Get-HVExit (Invoke-PhaseScan -Cfg (New-HVCfg -Extra $extra)))
}

# Phase 4 on the saved scan: returns its exit code.
function global:Invoke-HVTestReport {
    Clear-HVRun
    return (Get-HVExit (Invoke-PhaseReport -Cfg (New-HVCfg -Extra @{ ClusterName = 'AZL-OLD'; DriveLetter = 'V' })))
}

# The saved scan file as an object (the JSON of HyperV-Node.scan.json), and a way to write it back changed.
function global:Read-HVScanJson {
    return (Get-Content -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.scan.json') -Raw | ConvertFrom-Json)
}
function global:Write-HVScanJson {
    param($Json)
    ConvertTo-Json -InputObject $Json -Depth 8 | Set-Content -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.scan.json') -Encoding UTF8
}

# The transfer test that runs but does not work: Measure-TransferPath answers "not measured" with this reason.
function global:Install-HVBrokenTransfer {
    param([string]$Reason)
    $global:HVBrokenReason = $Reason
    Mock Measure-TransferPath {
        Add-HVCall 'Measure-TransferPath'
        $r = [ordered]@{ measured = $false; node = $NodeName; sizeMB = 1024; diskWriteMBps = 0; uploadMBps = 0; downloadMBps = 0 }
        $r.error = $global:HVBrokenReason; $r.direct = $true; $r.capped = $false
        return $r
    }
}
