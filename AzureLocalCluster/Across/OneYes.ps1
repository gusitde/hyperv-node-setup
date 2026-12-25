# Step 16, one yes for all marked VMs (task 16.4). A list of large VMs moves for days, and nobody sits at the window for four questions a VM. So,
# once this step has moved a VM on the same way (from the same cluster to the same cluster), a person can give one typed yes for the whole list.
# The VMs then move one after the other without a question. That yes covers what the wizard can take back or proves by reading: the shut-down, the
# copy, and the two cluster roles. It never covers the end of old disk files, the start of a VM that was off, turning a VM off that takes no
# shut-down, or the move of a domain controller. The run stops at the first VM that fails, or that does not end as it should.

# When each marked VM is off, and for how long, as rows: from the pace of the moves so far (Get-AcrossPace), one after the other from now on. After
# a VM whose size could not be read no time is told.
function Get-AcrossPlanRows {
    param($Scan, [object[]]$Rows)
    $pace = Get-AcrossPace -Scan $Scan
    $at = Get-Date
    foreach ($row in @($Rows | Where-Object { $_ })) {
        $begins = 'not known'
        if ($at) { $begins = $at.ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture) }
        $size = 'not read'
        if ($null -ne $row.usedGB) { $size = Format-GB $row.usedGB }
        [pscustomobject][ordered]@{ VM = "$($row.name)"; 'Now on' = "$($row.computer)"; State = "$($row.state)"; 'On disk' = $size
            'Off from about' = $begins; 'For' = (Get-AcrossTimeText -Pace $pace -GB $row.usedGB) }
        if ($at -and $pace -and $null -ne $row.usedGB) { $at = $at.AddSeconds((Get-AcrossTimeOf -Pace $pace -GB $row.usedGB)) } else { $at = $null }
    }
}

# What the one yes means, as the lines under its question.
function Get-AcrossOneYesWords {
    param($Scan)
    $from = "$($Scan.From.Name)"
    $to = "$($Scan.To.Name)"
    $lines = @('With yes no further question comes. Each VM is checked again as it is then, shut down by its own shut-down when it runs, copied,',
        "compared, registered in $to with a cluster role, and started again when it ran. Then the next one follows.",
        'The run stops at the first VM that fails, or that comes back without its network or its cluster role. The VMs after it stay as they are.',
        'A VM that its own check stops is left where it is, and the next one follows. So is a domain controller, and a VM that takes no shut-down',
        'from outside: they move in a run of their own.',
        "No old disk file is deleted: all of them stay on $from. A VM that was off stays off.")
    if ("$($Scan.Cloud)" -ne 'no') { $lines += @(Get-AcrossAzureWords -Scan $Scan -Name 'none of these VMs') -replace ' was\.$', ' was made in Azure.' }
    return @($lines) + @('Enter: every task is asked for each VM, as before.')
}

# The one question for the whole list, after a table of its VMs: $true after the typed yes. It is offered once this step has moved a VM on this way:
# the first one shows the path, the rights, the network and the time with a person at the window.
function Confirm-AcrossOneYes {
    param($Run, [object[]]$Rows)
    $scan = $Run.Scan
    if (-not (Get-AcrossPace -Scan $scan)) {
        Write-Line 'INFO' ("One yes for all marked VMs is offered once this step has moved a VM of 1 GB or more from $($scan.From.Name) to " +
            "$($scan.To.Name). Until then every task is asked for each VM: move one small VM first.")
        return $false
    }
    Write-Table @(Get-AcrossPlanRows -Scan $scan -Rows $Rows)
    $ask = "Move these $(@($Rows).Count) VM(s) to $($scan.Node.Name) of $($scan.To.Name) one after the other, with no further question?"
    return [bool](Read-TypedYes -Question $ask -Why @(Get-AcrossOneYesWords -Scan $scan))
}

# What keeps a VM out of a run that one yes covers, as sentences for its check (task V.1).
function Get-AcrossOneYesReasons {
    param($Ctx, $Plan)
    if (-not $Ctx.OneYes) { return }
    if ($Plan.Hard) {
        ('it runs, and takes no shut-down from outside: it could only be turned off, and the one yes for this run does not cover that. Move it ' +
            'in a run of its own')
    }
    if (@(Get-AcrossControllerWarn -Scan $Ctx.Scan -Row $Ctx.Row).Count -gt 0) {
        ('the directory names it a domain controller: the one yes for this run does not cover it. Move it alone, after the other VMs, while ' +
            'another one runs')
    }
}

# Why no further VM of a run is started, or '': a VM before it failed, or, in a run that one yes covers, one that moved did not end as it should.
function Get-AcrossRunStop {
    param($Run)
    if (@($Run.Results | Where-Object { $_.Kind -eq 'failed' }).Count -gt 0) { return 'a VM before it in this run failed' }
    return "$($Run.Stop)"
}

# Keeps why a run that one yes covers ends after this VM: it is on its new node without its cluster role or without its network. The next one
# could end the same way, and nobody is at the window.
function Set-AcrossRunStop {
    param($Run, $Ctx)
    if (-not $Run.OneYes -or -not $Ctx.Moved) { return }
    if (-not $Ctx.CareOn) { $Run.Stop = "$($Ctx.Name) before it has no cluster role in $($Run.Scan.To.Name)" }
    if ("$($Ctx.NetLost)") { $Run.Stop = "$($Ctx.Name) before it came back without its network" }
}
