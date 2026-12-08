# What "fits comfortably" means, and the hardware of one computer.

# What "fits comfortably" means. The report lets its reader change every figure.
#   ComfortPercent      memory and disk are comfortable up to this share of what the host can give
#   CpuRatio            virtual processors per logical processor of the host
#   HostReserveGB       memory kept for the host itself (Windows, Hyper-V, agents)
#   RateEfficiency      share of a measured transfer rate that a real move reaches
#   AssumedLinkPercent  share of the link speed taken as the rate when nothing was measured
$script:FitPolicy = @{ ComfortPercent = 80; CpuRatio = 4; HostReserveGB = 8; RateEfficiency = 80; AssumedLinkPercent = 30 }

# The hardware of one computer ('' = this host). Read only.
function Get-ComputerCapacity {
    param([string]$ComputerName)
    $p = @{}
    if ($ComputerName) { $p['ComputerName'] = $ComputerName }
    $c = [ordered]@{
        known = $false; error = ''; os = ''; build = ''; cpuModel = ''; cpuId = ''; cpuVendor = ''
        sockets = 0; cores = 0; logical = 0; memoryGB = 0; memoryFreeGB = 0; nicGbps = 0
    }
    try {
        Add-CapacitySystemFacts -Capacity $c -Target $p
        $c.known = $true
    }
    catch { $c.error = ("$($_.Exception.Message)" -split "`r?`n")[0] }
    try { Add-CapacityLinkSpeed -Capacity $c -Target $p }
    catch { $c.nicGbps = 0 }
    return $c
}

# Reads Windows, the processors and the memory of a computer into its capacity record. $Target
# names the computer for the queries (empty = this host). An error of a query goes to the caller.
function Add-CapacitySystemFacts {
    param($Capacity, $Target)
    $cs = Get-CimInstance @Target -ClassName Win32_ComputerSystem -ErrorAction Stop
    $cpus = @(Get-CimInstance @Target -ClassName Win32_Processor -ErrorAction Stop)
    $os = Get-CimInstance @Target -ClassName Win32_OperatingSystem -ErrorAction Stop
    $Capacity.os = "$($os.Caption)".Trim()
    $Capacity.build = "$($os.BuildNumber)"
    if ($cpus.Count -gt 0) {
        $Capacity.cpuModel = ("$($cpus[0].Name)" -replace '\s+', ' ').Trim()
        $Capacity.cpuId = "$($cpus[0].Description)".Trim()
        $Capacity.cpuVendor = "$($cpus[0].Manufacturer)".Trim()
    }
    $Capacity.sockets = $cpus.Count
    $cores = 0
    foreach ($cpu in $cpus) { $cores += [int]$cpu.NumberOfCores }
    $Capacity.cores = $cores
    $Capacity.logical = [int]$cs.NumberOfLogicalProcessors
    $Capacity.memoryGB = [math]::Round([double]$cs.TotalPhysicalMemory / 1GB, 1)
    $Capacity.memoryFreeGB = [math]::Round([double]$os.FreePhysicalMemory / 1MB, 1)   # FreePhysicalMemory is in KB
}

# Reads the speed of the fastest physical network port that is connected, in Gbps, into the
# capacity record of a computer. An error of the query goes to the caller.
function Add-CapacityLinkSpeed {
    param($Capacity, $Target)
    $top = [double]0
    foreach ($nic in @(Get-CimInstance @Target -Namespace 'root\StandardCimv2' -ClassName MSFT_NetAdapter -ErrorAction Stop)) {
        if ($nic.ConnectorPresent -and -not $nic.Virtual -and "$($nic.MediaConnectState)" -eq '1' -and
            [double]$nic.Speed -gt $top) { $top = [double]$nic.Speed }
    }
    $Capacity.nicGbps = [math]::Round($top / 1e9, 1)
}

# The memory a VM needs on a host: its start-up memory (for dynamic memory: what it holds now, when
# that is more) plus Hyper-V's own share for it (32 MB for the first GB, 8 MB for each further GB).
function Get-VMMemoryNeedGB {
    param($Vm)
    $base = [double]$Vm.memoryGB
    if ($Vm.dynamic -and [double]$Vm.memAssignedGB -gt $base) { $base = [double]$Vm.memAssignedGB }
    $over = (32 + 8 * [math]::Max(0, [math]::Ceiling($base) - 1)) / 1024
    return [math]::Round($base + $over, 2)
}
