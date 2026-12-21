# Task 10.5: the waves of the plan page, made from where task 10.3 placed each VM in this run ($Plan.Placed,
# Plan/Place.ps1). The rule (S-PLAN-1 to S-PLAN-3): first the VMs that go to the new cluster, then the VMs that go to
# the loaner, each wave the largest first; then each domain controller alone, in a wave of its own, one at a time,
# last, in the same order (the new cluster first, the largest first). A domain controller is told by its name, as the
# directory of the domain names its controllers. A move carries a VM whole: a wave holds whole VMs. Nothing here
# reads a server.

# True when the directory names a VM as a domain controller: its name, up to the first dot, is the name of one of
# them, up to its first dot, in any case. The directory names its controllers by their full names (dc01.corp.example).
function Test-PlanController {
    param([string]$Name, [string[]]$Controllers)
    $label = ("$Name" -split '\.')[0]
    return (@($Controllers | Where-Object { ("$_" -split '\.')[0] -ieq $label }).Count -gt 0)
}

# Placed VMs, the largest first: by the memory that each takes where it goes (none while it is off), then by what its
# disks hold, then by name.
function Get-PlanLargestFirst {
    param([object[]]$Entries)
    $memory = @{ Expression = { [double](Get-PlanNeed -Row $_.Row).Memory }; Descending = $true }
    $disk = @{ Expression = { [double](Get-PlanNeed -Row $_.Row).Disk }; Descending = $true }
    $name = @{ Expression = { "$($_.Row.name)" }; Descending = $false }
    return @($Entries | Where-Object { $_ } | Sort-Object -Property $memory, $disk, $name)
}

# Placed VMs in the order of the waves: those that go to the new cluster, then those that go to the loaner, each the
# largest first.
function Get-PlanWaveOrder {
    param([object[]]$Entries)
    $new = @(Get-PlanLargestFirst -Entries @($Entries | Where-Object { "$($_.Side)" -eq 'new' }))
    return @($new + @(Get-PlanLargestFirst -Entries @($Entries | Where-Object { "$($_.Side)" -ne 'new' })))
}

# One wave as its entries: the wave, the place of each VM in it and how many it holds, the VM, where it goes in words
# (the new cluster or the loaner, with the name of its server), and whether it is a domain controller.
function Get-PlanWaveEntries {
    param([object[]]$Group, [int]$Wave, [bool]$Controller)
    $words = @{ new = 'the new cluster'; loaner = 'the loaner' }
    $list = @($Group | Where-Object { $_ })
    for ($i = 0; $i -lt $list.Count; $i++) {
        $one = $list[$i]
        @{ Wave = $Wave; Order = $i + 1; Count = $list.Count; Row = $one.Row; Controller = $Controller
            Goes = "$($words["$($one.Side)"]) ($($one.To))" }
    }
}

# The waves of the placed VMs, as one list in their order: the wave of the new cluster, the wave of the loaner (a
# side without a VM makes no wave), then one wave for each domain controller.
function Get-PlanWaves {
    param([object[]]$Placed, [string[]]$Controllers)
    $all = @($Placed | Where-Object { $_ })
    $dcs = @($all | Where-Object { Test-PlanController -Name "$($_.Row.name)" -Controllers $Controllers })
    $out = @(); $wave = 0
    foreach ($side in 'new', 'loaner') {
        $group = @(Get-PlanLargestFirst -Entries @($all | Where-Object { "$($_.Side)" -eq $side -and $dcs -notcontains $_ }))
        if ($group.Count -eq 0) { continue }
        $wave++
        $out += @(Get-PlanWaveEntries -Group $group -Wave $wave -Controller $false)
    }
    foreach ($one in @(Get-PlanWaveOrder -Entries $dcs)) {
        $wave++
        $out += @(Get-PlanWaveEntries -Group @($one) -Wave $wave -Controller $true)
    }
    return $out
}
