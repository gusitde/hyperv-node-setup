# Step 16, one yes for all marked VMs (task 16.4). A list of large VMs moves for days, and nobody sits at the window for four questions a VM. So,
# once this step has moved a VM on the same way (from the same cluster to the same cluster), a person can give one typed yes for the whole list.
# The VMs then move one after the other without a question. That yes covers what the wizard can take back or proves by reading: the shut-down, the
# copy, and the two cluster roles. It never covers the end of old disk files, the start of a VM that was off, turning a VM off that takes no
# shut-down, or the move of a domain controller. The run stops at the first VM that fails, or that does not end as it should.

# How often a VM is started again in such a run when that fails, once a minute: three days (Start-MoveVMAgain). It must not stay off for a
# night because the network was gone for a moment; the run ends after it, so nothing else waits.
$script:AcrossStartTries = 4320

# How many minutes a VM may take to shut down in such a run: six hours. One that installs its updates while it shuts down would else be given up,
# go off a little later by itself, and stay off.
$script:AcrossStopMinutes = 360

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
    param($Scan, [object[]]$Rows)
    $from = "$($Scan.From.Name)"
    $to = "$($Scan.To.Name)"
    $dc = @($Rows | Where-Object { @(Get-AcrossControllerWarn -Scan $Scan -Row $_).Count -gt 0 } | ForEach-Object { "$($_.name)" })
    $found = 'None of these VMs was found to be a domain controller by its name: look yourself.'
    if ($dc.Count -gt 0) { $found = "Domain controllers in this list, by their names: $($dc -join ', '). Look yourself whether there are more." }
    $lines = @('With yes no further question comes. Each VM is checked again as it is then, shut down by its own shut-down when it runs, copied,',
        "compared, registered in $to with a cluster role, and started again when it ran. Then the next one follows.",
        'The run stops at the first VM that fails, or that comes back without its network or its cluster role. The VMs after it stay as they are.',
        'A VM may take six hours to shut down (updates). One that ran and cannot be started again at once is tried again every minute, for days.',
        'Left where they are, for a run of their own: a VM that its check stops, one that is not as this list shows it any more, one that takes no',
        "shut-down from outside, and a domain controller. $found",
        "No old disk file is deleted: all of them stay on $from. A VM that was off stays off, unless an earlier run of this step took it down.",
        'To end the run after the VM that is moving then: press S in this window.')
    if ("$($Scan.Cloud)" -ne 'no') { $lines += @(Get-AcrossAzureWords -Scan $Scan -Name 'none of these VMs') -replace ' was\.$', ' was made in Azure.' }
    return @($lines) + @('Enter: every task is asked for each VM, as before.')
}

# Why the one yes is not offered, as a sentence, or ''. This step has to have moved a VM on this way, well: that first one shows the path, the rights, the
# network and the time with a person at the window. The domain controllers have to be known, for none may move under it. And the sign-in of the account
# must not end by itself in the middle of a night.
function Get-AcrossOneYesNot {
    param($Scan)
    $way = "$($Scan.From.Name) to $($Scan.To.Name)"
    $good = @((Read-AcrossRecord).Moves | Where-Object { "$($_.fromCluster)" -eq "$($Scan.From.Name)" -and "$($_.toCluster)" -eq "$($Scan.To.Name)" -and
            "$($_.result)" -like 'moved*it was away for*' -and "$($_.result)" -notmatch 'WITHOUT|failed|does not answer|still off' })
    if ($good.Count -eq 0 -or -not (Get-AcrossPace -Scan $Scan)) {
        return ("is offered once this step has moved a VM of 1 GB or more from $way, and that VM came back with its network and its cluster role. Until " +
            'then every task is asked for each VM: move one small VM that runs first')
    }
    if (@($Scan.Controllers | Where-Object { $_ }).Count -eq 0) {
        return 'is not offered in this run: the domain controllers of the domain could not be read, and none of them may move under it'
    }
    if (Test-MoveProtectedSid -Sids @(Get-MoveTokenSids)) {
        return 'is not offered to an account in the group Protected Users: Windows ends its sign-in at other servers after four hours'
    }
    return ''
}

# The one question for the whole list, after a table of its VMs: $true after the typed yes. What has to be chosen for the whole run (the switches) is
# asked before it.
function Confirm-AcrossOneYes {
    param($Run, [object[]]$Rows)
    $scan = $Run.Scan
    $not = Get-AcrossOneYesNot -Scan $scan
    if ($not) { Write-Line 'INFO' "One yes for all marked VMs $not."; return $false }
    $Run.Chosen = Select-AcrossSwitches -Scan $scan -Rows $Rows
    $Run.Switched = $true
    Write-Table @(Get-AcrossPlanRows -Scan $scan -Rows $Rows)
    $ask = "Move these $(@($Rows).Count) VM(s) to $($scan.Node.Name) of $($scan.To.Name) one after the other, with no further question?"
    return [bool](Read-TypedYes -Question $ask -Why @(Get-AcrossOneYesWords -Scan $scan -Rows $Rows))
}

# What keeps a VM out of a run that one yes covers, as sentences for its check (task V.1): what that yes was not given for, and what would put a
# question in the middle of the night.
function Get-AcrossOneYesReasons {
    param($Ctx, $Plan)
    if (-not $Ctx.OneYes) { return }
    if ("$($Ctx.Listed)" -ne "$($Ctx.StateBefore)") {
        "it was $($Ctx.Listed) in the list that the one yes was given for, and is $($Ctx.StateBefore) now: somebody works with it"
    }
    if ($Ctx.PlannedHere) {
        "a planned VM of its id is left on $($Ctx.Scan.Node.Name) from an earlier try, and its end is asked for: move it in a run of its own"
    }
    if ($Plan.Hard) {
        ('it runs, and takes no shut-down from outside: it could only be turned off, and the one yes for this run does not cover that. Move it ' +
            'in a run of its own')
    }
    if (@(Get-AcrossControllerWarn -Scan $Ctx.Scan -Row $Ctx.Row).Count -gt 0) {
        ('the directory names it a domain controller: the one yes for this run does not cover it. Move it alone, after the other VMs, while ' +
            'another one runs')
    }
}

# The computers on which a VM is looked for before it is started again (Get-MoveRunsAt): this server, and every node that either cluster shows as up.
function Get-AcrossSearchPlaces {
    param($Scan)
    @{ Name = 'this server'; Fqdn = '' }
    foreach ($node in @(@($Scan.From.Nodes) + @($Scan.To.Nodes) | Where-Object { $_ -and "$($_.Fqdn)" -and -not $_.Gone -and "$($_.State)" -ne 'Down' })) {
        @{ Name = "$($node.Name)"; Fqdn = "$($node.Fqdn)" }
    }
}

# What a run that one yes covers tells the moves: hours for a shut-down, days for a start, no question in between, and a source that is silent is asked
# for half a day.
function Set-AcrossOneYesCfg {
    param($Run)
    $Run.Cfg.StartTries = $script:AcrossStartTries
    $Run.Cfg.StopMinutes = $script:AcrossStopMinutes
    $Run.Cfg.NoQuestion = $true
    $script:MoveSourceAsk.Tries = 2880
}

# In such a run: a VM that is off since an earlier run was cut off, and that was not moved now, is started where it is. Returns the end of its line, or ''.
function Start-AcrossCutOff {
    param($Ctx)
    if (-not (Get-AcrossOffSince -Ctx $Ctx) -or "$($Ctx.StateBefore)" -eq 'Running') { return '' }
    $at = @{ Id = "$($Ctx.Id)"; But = "$($Ctx.Node.Fqdn)"; Tries = 5; Twins = @($Ctx.Plan.Twins) }
    $start = Start-MoveVMAgain -Cfg $Ctx.Cfg -Name "$($Ctx.Name)" @at -Read { Get-MoveVM -Id $Ctx.Id -Fqdn "$($Ctx.Node.Fqdn)" }
    if ($start.Why) { return "; it could NOT be started again there ($($start.Why))" }
    $Ctx.Runs = $true
    return '; it was started again there'
}

# Why no further VM of a run is started, or '': a VM before it failed, or, in a run that one yes covers, one that moved did not end as it should, or
# somebody pressed S in the window.
function Get-AcrossRunStop {
    param($Run)
    if (@($Run.Results | Where-Object { $_.Kind -eq 'failed' }).Count -gt 0) { return 'a VM before it in this run failed' }
    if ($Run.OneYes -and -not "$($Run.Stop)" -and (Read-PendingKeys) -match 's') { $Run.Stop = 'S was pressed in this window' }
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

# Closes the move of a VM (Complete-AcrossVm), and again every minute when a read of it fails on a network that comes and goes: for some minutes with a
# person at the window, for an hour without one. What goes wrong to the last is the result of this VM: the table at the end names it, and every VM
# after it.
function Complete-AcrossVmSurely {
    param($Run, $Ctx, $Flow)
    $tries = 3
    if ($Run.OneYes) { $tries = 60 }
    for ($i = 1; $i -le $tries; $i++) {
        try { Complete-AcrossVm -Run $Run -Ctx $Ctx -Flow $Flow; return } catch { $why = (Get-MoveErrorLine $_).TrimEnd('.') }
        if ($i -eq 1) { Write-Line 'WARN' "What became of $($Ctx.Name) could not be read: $why. It is read again every minute, $tries times at most." }
        if ($i -lt $tries) { Start-Sleep -Seconds 60 }
    }
    $said = "where it is, whether it runs and whether it has its cluster role could not be read ($why): look for it before anything else is done with it"
    $text = (@((Get-AcrossFlowWord -Rows @($Flow.Rows)), $said) | Where-Object { $_ }) -join '; '
    Add-AcrossResult -Run $Run -Name $Ctx.Name -On '?' -Kind 'failed' -Text $text
}
