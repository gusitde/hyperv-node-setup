# Task 10.5: the waves of the plan page, made from where task 10.3 placed each VM in this run ($Plan.Placed,
# Plan/Place.ps1). The rule, as it was approved (S-PLAN-1, S-PLAN-3): wave 1 is the VMs that go to the new cluster,
# wave 2 the VMs that go to the loaner, each wave the largest first; then each domain controller alone, in a wave of
# its own, one at a time, last. The numbers are fixed: the waves of the domain controllers begin at 3, and a side
# without a VM leaves its number unused. Settled here, and said on the page: "the largest first" is the order of gate
# B in the same step (the memory that a VM takes where it goes, none while it is off; then what its disks hold), then
# the name by its characters, so that the order is the same in every run, every language of Windows and every
# PowerShell; the domain controllers come in that order too, those that go to the new cluster first. A domain
# controller is told by its name, as the directory of the domain names its controllers. Nothing here reads a server.

# True when the directory names a VM as a domain controller: its name, up to the first dot, is the name of one of
# them, up to its first dot, in any case. The directory names its controllers by their full names (dc01.corp.example).
function Test-PlanController {
    param([string]$Name, [string[]]$Controllers)
    $label = ("$Name" -split '\.')[0]
    return (@($Controllers | Where-Object { ("$_" -split '\.')[0] -ieq $label }).Count -gt 0)
}

# A name as a key that sorts by its characters alone: the number of each character, in four hex digits. A sort by
# the name itself follows the language of Windows, and Windows PowerShell 5.1 and PowerShell 7 do not agree on a
# hyphen. $Fold: a capital counts as its small letter.
function Get-PlanNameKey {
    param([string]$Name, [switch]$Fold)
    $text = "$Name"
    if ($Fold) { $text = $text.ToLowerInvariant() }
    return (@($text.ToCharArray() | ForEach-Object { '{0:x4}' -f [int]$_ }) -join '')
}

# Names in the order of their characters: capitals as small letters first, then as they are.
function Get-PlanNameOrder {
    param([string[]]$Names)
    return @($Names | Where-Object { $_ } | Sort-Object -Property { Get-PlanNameKey -Name "$_" -Fold }, { Get-PlanNameKey -Name "$_" })
}

# Placed VMs, the largest first: by the memory that each takes where it goes (none while it is off), then by what its
# disks hold, then by name (Get-PlanNameKey).
function Get-PlanLargestFirst {
    param([object[]]$Entries)
    $memory = @{ Expression = { [double](Get-PlanNeed -Row $_.Row).Memory }; Descending = $true }
    $disk = @{ Expression = { [double](Get-PlanNeed -Row $_.Row).Disk }; Descending = $true }
    $name = @{ Expression = { Get-PlanNameKey -Name "$($_.Row.name)" -Fold }; Descending = $false }
    $exact = @{ Expression = { Get-PlanNameKey -Name "$($_.Row.name)" }; Descending = $false }
    return @($Entries | Where-Object { $_ } | Sort-Object -Property $memory, $disk, $name, $exact)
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

# The waves of the placed VMs, as one list in their order: wave 1 (the new cluster), wave 2 (the loaner), then from
# wave 3 on one wave for each domain controller, those that go to the new cluster first.
function Get-PlanWaves {
    param([object[]]$Placed, [string[]]$Controllers)
    $all = @($Placed | Where-Object { $_ })
    $dcs = @($all | Where-Object { Test-PlanController -Name "$($_.Row.name)" -Controllers $Controllers })
    $out = @()
    $wave = 0
    foreach ($side in 'new', 'loaner') {
        $wave++
        $group = @(Get-PlanLargestFirst -Entries @($all | Where-Object { "$($_.Side)" -eq $side -and $dcs -notcontains $_ }))
        $out += @(Get-PlanWaveEntries -Group $group -Wave $wave -Controller $false)
    }
    foreach ($side in 'new', 'loaner') {
        foreach ($one in @(Get-PlanLargestFirst -Entries @($dcs | Where-Object { "$($_.Side)" -eq $side }))) {
            $wave++
            $out += @(Get-PlanWaveEntries -Group @($one) -Wave $wave -Controller $true)
        }
    }
    return $out
}
