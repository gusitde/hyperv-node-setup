# How much data a move carries and how long it takes.

# 1 Gbps carries 119.209 MB per second in the binary megabytes that Windows and this report use.
$script:MBPerGbps = 119.209

# What one VM adds to the move, in GB: its disks as they are on disk now (with every parent of a
# checkpoint), the memory of a running VM, and the saved state of a saved one.
function Get-VMMoveGB {
    param($Vm)
    $gb = 0.0
    if ($null -ne $Vm.usedGB) { $gb += [double]$Vm.usedGB }
    if ($Vm.running) { $gb += [double]$Vm.memAssignedGB }
    elseif ("$($Vm.state)" -eq 'Saved') { $gb += [double]$Vm.memoryGB }
    return $gb
}

# The rate a move can count on, in MB per second, and where it comes from. Measured: the slower
# of the network and this host's data volume, less the share a real move loses. Not measured: a
# share of the link speed. Returns @{ Rate; Basis }: Basis is measured, assumed or none.
function Get-MoveRate {
    param($Path, $Policy)
    if ($Path.measured) {
        $rate = [double]$Path.downloadMBps
        $write = [double]$Path.diskWriteMBps
        if ($write -gt 0 -and $write -lt $rate) { $rate = $write }
        return @{ Rate = $rate * [double]$Policy.RateEfficiency / 100; Basis = 'measured' }
    }
    if ([double]$Path.linkGbps -gt 0) {
        return @{ Rate = [double]$Path.linkGbps * $script:MBPerGbps * [double]$Policy.AssumedLinkPercent / 100; Basis = 'assumed' }
    }
    return @{ Rate = 0.0; Basis = 'none' }
}

# The data that moves and the time it takes. Its keys keep this order (they become JSON).
function Get-MoveEstimate {
    param([object[]]$Incoming, $Path, $Policy)
    $gb = 0.0
    foreach ($vm in @($Incoming)) { $gb += Get-VMMoveGB -Vm $vm }
    $rate = Get-MoveRate -Path $Path -Policy $Policy
    $hours = $null
    if ($rate.Rate -gt 0) { $hours = [math]::Round(($gb * 1024 / $rate.Rate) / 3600, 1) }
    # rateExactMBps is the rate before rounding: the page works out times for other choices of VMs from it.
    return [ordered]@{ dataGB = [math]::Round($gb, 1); rateMBps = [math]::Round($rate.Rate, 1); rateExactMBps = [double]$rate.Rate
        basis = $rate.Basis; hours = $hours }
}
