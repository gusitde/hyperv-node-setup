# Task CU.4: the VMs on this server. The record of step 5 says which of them came from a cluster: those wait here for the new one, also
# when their last move did not end. The others are named and left to the person at the console. Not counted are the test VM of step 1, and
# the VMs that step 5 made to prove its path. A VM that stands on the old cluster too is named: one of the two is not in use. Everything
# here reads.

# Whether a VM of this server is one that the wizard made for a test.
function Test-CatchUpOwnTest {
    param($Row, $Cfg, $Record)
    if ("$($Cfg.VMName)" -and "$($Row.name)" -eq "$($Cfg.VMName)") { return $true }
    $first = @($Record.Moves | Where-Object { "$($_.id)" -eq "$(ConvertTo-MoveId -Id "$($Row.id)")" })
    return ($first.Count -gt 0 -and @($first | Where-Object { -not $_.test }).Count -eq 0)
}

# The VMs of this server that stand on the old cluster too, by the id: @{ Name; Id; On } each.
function Get-CatchUpTwins {
    param([object[]]$Rows, $Old)
    foreach ($row in @($Rows | Where-Object { $_ })) {
        $id = ConvertTo-MoveId -Id "$($row.id)"
        $there = @($Old.Rows | Where-Object { $_ -and $id -and (ConvertTo-MoveId -Id "$($_.id)") -eq $id })[0]
        if ($there) { @{ Name = "$($row.name)"; Id = "$($row.id)"; On = "$($there.computer)" } }
    }
}

# The VMs of this server: @{ Why; Known; Came; Others; Open; Twins }. Why: they could not be read. Known is $false when the record of
# step 5 cannot be used: nobody knows then where a VM came from, and every one stands in Others. Open: the names of those whose last
# move did not end; they belong to the VMs that came.
function Get-CatchUpHere {
    param($Ctx)
    $record = $Ctx.CatchUp.Own.Moves
    $here = @{ Why = ''; Known = ($record.State -in 'ok', 'none'); Came = @(); Others = @(); Open = @(); Twins = @() }
    if (-not (Get-Command -Name Get-VM -ErrorAction SilentlyContinue)) {
        $here.Why = 'the commands of Hyper-V are not on this server (step 1 installs them)'
        return $here
    }
    try { $rows = @(Get-MoveRows -Fqdn '' -Side 'host' -Label "$env:COMPUTERNAME") }
    catch { $here.Why = Get-CatchUpWhy -Problem $_; return $here }
    $left = @(Get-MoveLeft -Record $record | Where-Object { $_ } | ForEach-Object { "$($_.id)" })
    foreach ($row in $rows) {
        if (Test-CatchUpOwnTest -Row $row -Cfg $Ctx.Cfg -Record $record) { continue }
        $open = ($left -contains (ConvertTo-MoveId -Id "$($row.id)"))
        if ($open) { $here.Open += "$($row.name)" }
        if ($open -or (Get-MoveOrigin -Record $record -Id "$($row.id)")) { $here.Came += $row } else { $here.Others += $row }
    }
    $here.Twins = @(Get-CatchUpTwins -Rows $rows -Old $Ctx.CatchUp.Old)
    return $here
}

# VMs of this server as rows of a table.
function Get-CatchUpHereRows {
    param([object[]]$Rows, [string]$From)
    foreach ($vm in @($Rows | Where-Object { $_ })) {
        $size = 'not read'
        if ($null -ne $vm.usedGB) { $size = Format-GB $vm.usedGB }
        [pscustomobject][ordered]@{ VM = "$($vm.name)"; State = "$($vm.state)"; Memory = (Format-GB $vm.memNeedGB); 'On disk' = $size; 'Came from' = $From }
    }
}

# What the VMs of this server are, in sentences without their full stops.
function Get-CatchUpHereSaid {
    param($Here)
    $names = { param($rows) Get-FirewallFew -Items @($rows | ForEach-Object { "$($_.name)" }) -Show 6 }
    if ($Here.Came.Count -gt 0) { "$($Here.Came.Count) came from a cluster and wait here: $(& $names $Here.Came)" }
    if ($Here.Others.Count -gt 0) { "Not brought by this wizard, and yours to decide: $(& $names $Here.Others)" }
    if ($Here.Came.Count + $Here.Others.Count -eq 0) { 'no VM is here' }
    foreach ($name in $Here.Open) { "The last move of $name did not end: step 5 says what is left of it" }
}

# K-3: the VMs of this server are read, and it is known where each came from. A VM that stands on both sides makes it MISSING.
function Get-CatchUpHereLine {
    param($Here, $Record)
    $line = @{ Id = 'K-3'; Text = 'The VMs of this server are read, and where each came from' }
    $again = 'Set right what the reason says, then choose C again.'
    if ($Here.Why) { return (Get-CatchUpLine @line -Result 'NOT CHECKED' -Found "they could not be read: $($Here.Why)" -Do $again) }
    if (-not $Here.Known -and $Here.Others.Count -gt 0) {
        $names = Get-FirewallFew -Items @($Here.Others | ForEach-Object { "$($_.name)" }) -Show 6
        $found = "$($Here.Others.Count) VM(s) are here, and the record of step 5 cannot be used: $names"
        return (Get-CatchUpLine @line -Result 'NOT CHECKED' -Found $found -Do "Put a good copy of $($Record.Path) in its place, then choose C again.")
    }
    $said = @(Get-CatchUpHereSaid -Here $Here)
    $twins = @($Here.Twins | ForEach-Object { "$($_.Name) is here and on $($_.On)" })
    if ($twins.Count -gt 0) {
        $do = 'Find out which of the two is in use, and take the other one off by hand, before either of them moves.'
        return (Get-CatchUpLine @line -Result 'MISSING' -Found (@("One VM stands on both sides: $($twins -join '; ')") + $said -join '. ') -Do $do)
    }
    $unsized = "$(Get-CatchUpUnsized -Rows (@($Here.Came) + @($Here.Others)))"
    if ($unsized) { return (Get-CatchUpLine @line -Result 'NOT CHECKED' -Found "$($said -join '. '); $unsized" -Do 'Read them again: choose C once more.') }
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
