# Task CU.4: the VMs on this server. The record of step 5 says which of them came from a cluster: those wait here for the new one. The
# others are named and left to the person at the console. Not counted are the test VM of step 1, and the VMs that step 5 made to prove
# its path. Everything here reads.

# Whether a VM of this server is one that the wizard made for a test.
function Test-CatchUpOwnTest {
    param($Row, $Cfg, $Record)
    if ("$($Cfg.VMName)" -and "$($Row.name)" -eq "$($Cfg.VMName)") { return $true }
    $first = @($Record.Moves | Where-Object { "$($_.id)" -eq "$(ConvertTo-MoveId -Id "$($Row.id)")" })
    return ($first.Count -gt 0 -and @($first | Where-Object { -not $_.test }).Count -eq 0)
}

# The VMs of this server: @{ Why; Known; Came; Others }. Why: they could not be read. Known is $false when the record of step 5 cannot
# be used: nobody knows then where a VM came from, and every one stands in Others.
function Get-CatchUpHere {
    param($Ctx)
    $record = $Ctx.CatchUp.Own.Moves
    $here = @{ Why = ''; Known = ($record.State -in 'ok', 'none'); Came = @(); Others = @() }
    if (-not (Get-Command -Name Get-VM -ErrorAction SilentlyContinue)) { return $here }
    try { $rows = @(Get-MoveRows -Fqdn '' -Side 'host' -Label "$env:COMPUTERNAME") }
    catch { $here.Why = Get-CatchUpWhy -Problem $_; return $here }
    foreach ($row in $rows) {
        if (Test-CatchUpOwnTest -Row $row -Cfg $Ctx.Cfg -Record $record) { continue }
        if (Get-MoveOrigin -Record $record -Id "$($row.id)") { $here.Came += $row } else { $here.Others += $row }
    }
    return $here
}

# VMs of this server as rows of a table.
function Get-CatchUpHereRows {
    param([object[]]$Rows, [string]$From)
    foreach ($vm in @($Rows | Where-Object { $_ })) {
        [pscustomobject][ordered]@{ VM = "$($vm.name)"; State = "$($vm.state)"; Memory = (Format-GB $vm.memNeedGB)
            'On disk' = (Format-GB $vm.usedGB); 'Came from' = $From }
    }
}

# K-3: the VMs of this server are read, and it is known where each came from.
function Get-CatchUpHereLine {
    param($Here, $Record)
    $line = @{ Id = 'K-3'; Text = 'The VMs of this server are read, and where each came from' }
    $names = { param($rows) Get-FirewallFew -Items @($rows | ForEach-Object { "$($_.name)" }) -Show 6 }
    if ($Here.Why) {
        return (Get-CatchUpLine @line -Result 'NOT CHECKED' -Found "they could not be read: $($Here.Why)" -Do 'Read them again: choose C once more.')
    }
    if (-not $Here.Known -and $Here.Others.Count -gt 0) {
        $found = "$($Here.Others.Count) VM(s) are here, and the record of step 5 cannot be used: $(& $names $Here.Others)"
        return (Get-CatchUpLine @line -Result 'NOT CHECKED' -Found $found -Do "Put a good copy of $($Record.Path) in its place, then choose C again.")
    }
    $said = @()
    if ($Here.Came.Count -gt 0) { $said += "$($Here.Came.Count) came from a cluster and wait here: $(& $names $Here.Came)" }
    if ($Here.Others.Count -gt 0) { $said += "Not brought by this wizard, and yours to decide: $(& $names $Here.Others)" }
    if ($said.Count -eq 0) { $said += 'no VM is here' }
    return (Get-CatchUpLine @line -Result 'OK' -Found ($said -join '. '))
}

# The work of the task: the VMs, a table of them, and the line.
function Read-CatchUpHere {
    param($Ctx, $Step)
    $here = Get-CatchUpHere -Ctx $Ctx
    $Ctx.CatchUp.Here = $here
    Write-Table @(@(Get-CatchUpHereRows -Rows $here.Came -From 'a cluster (step 5)') + @(Get-CatchUpHereRows -Rows $here.Others -From 'not noted'))
    $line = Get-CatchUpHereLine -Here $here -Record $Ctx.CatchUp.Own.Moves
    Write-CatchUpLines -Ctx $Ctx -Step $Step -Lines @($line)
    $Step.Data.Said = "$($here.Came.Count) VM(s) came from a cluster and wait here; $($here.Others.Count) other(s) are here"
    if ($here.Why) { $Step.Data.Said = 'the VMs of this server could not be read' }
}
