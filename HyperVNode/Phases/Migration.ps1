# Phase 6: the migration report. It is made from the record of the moves that phase 5 keeps and
# from a read of this server: it reads one file and the VMs of this server, and writes one page.
# Nothing is changed, and no other server is touched.

# Step 6.1: the record of the moves becomes the rows of the report.
function Set-MigrationRows {
    param($Ctx)
    $Ctx.Data = Get-MigrationData -Record $Ctx.Record
    $rows = @($Ctx.Data.Rows)
    Write-Line 'INFO' "The record holds $($rows.Count) entry(ies), from $($rows[0].Entry.at) to $($rows[-1].Entry.at)."
    foreach ($row in $rows) {
        $e = $row.Entry
        Write-Line 'INFO' "$($e.at)  $($e.vm): $($e.way), $($e.from) to $($e.to): $($e.result)"
    }
}

function Test-MigrationRows {
    param($Ctx)
    $data = $Ctx.Data
    $good = "$(@($data.Work).Count) move(s) of $(@($data.Vms).Count) workload VM(s) are on record, and $(@($data.Other).Count) entry(ies) that do not say moved"
    return (New-StepCheck -Ok (@($data.Rows).Count -gt 0) -Good $good -Bad 'the record holds no entry that can be read')
}

# Step 6.2: where each VM of the record is on this server now.
function Test-MigrationNow {
    param($Ctx)
    $data = $Ctx.Data
    $good = "$([int]$data.Here) of $([int]$data.Read) VM(s) of the record are on this server now"
    $bad = "this server could not be read ($($data.Unread)): the page says so for each VM"
    return (New-StepCheck -Ok (-not "$($data.Unread)") -Good $good -Bad $bad)
}

# Step 6.3: the page is written and, on a server with a desktop, opened. It is handed to the desktop
# (explorer.exe) to open, as the page of phase 4 is: the browser then runs with the rights of the
# desktop, not with the administrator rights of this window.
function Write-MigrationReport {
    param($Ctx)
    try { $Ctx.Page = Write-MigrationPage -Data $Ctx.Data -Cfg $Ctx.Cfg }
    catch { throw "the page could not be written ($(Get-MoveErrorLine $_))" }
    Write-Line 'OK' "The migration report is in $($Ctx.Page) (open it in a browser; it needs no internet)"
    if ((Test-CanAsk) -and (Test-DesktopDialog)) {
        try { Start-Process -FilePath (Join-Path "$env:SystemRoot" 'explorer.exe') -ArgumentList "`"$($Ctx.Page)`"" } catch { $null = $_ }
    }
}

function Test-MigrationReport {
    param($Ctx)
    $there = [bool]("$($Ctx.Page)" -and (Test-Path -LiteralPath $Ctx.Page -PathType Leaf))
    return (New-StepCheck -Ok $there -Good "the page is there: $($Ctx.Page)" -Bad 'the page is not there')
}

# The steps of phase 6. Step 6.2 may fail and the page is still written: it then says for each VM
# that this server could not be read.
function Get-MigrationSteps {
    $steps = @()
    $one = @{ Id = '6.1'; Name = 'The record'; What = 'reads the record of the moves that phase 5 keeps next to the script: one entry for each move.'
        Why = 'the record says what moved, from where to where, when, how, and how long each VM was away.' }
    $steps += New-FlowStep @one -Action { param($c) Set-MigrationRows -Ctx $c } -Check { param($c) Test-MigrationRows -Ctx $c }
    $two = @{ Id = '6.2'; Name = 'This server now'; OnFail = 'continue'
        What = 'reads each VM of the record on this server: whether it is here, its state, its heartbeat and the size of its disk files.'
        Why = 'the record is a note of what was done; where a VM is now is read, not taken from the note. No other server is asked.' }
    $steps += New-FlowStep @two -Action { param($c) Set-MigrationNow -Data $c.Data } -Check { param($c) Test-MigrationNow -Ctx $c }
    $three = @{ Id = '6.3'; Name = 'Report page'; What = 'writes HyperV-Node.migration.html next to the script: one page, no internet needed.'
        Why = 'the page is the record of the migration that you keep and hand on.' }
    $steps += New-FlowStep @three -Action { param($c) Write-MigrationReport -Ctx $c } -Check { param($c) Test-MigrationReport -Ctx $c }
    return $steps
}

# What stops phase 6 before its steps: a record that cannot be read, a record of another computer,
# or no move on record. Returns $null to go on, else the exit code (1). No page is written then.
function Test-MigrationRecord {
    param($Record)
    $path = "$($Record.Path)"
    if ($Record.State -eq 'broken') {
        Write-Line 'FAIL' "Phase 6: the record of the moves $path cannot be read ($($Record.Why)). No page was written."
        return 1
    }
    if ($Record.State -eq 'other') {
        $who = "$($Record.Computer)"
        if (-not $who) { $who = 'another computer' }
        Write-Line 'FAIL' "Phase 6: the record of the moves $path was written on ${who}: it is not this server's record. No page was written."
        return 1
    }
    if (@($Record.Moves).Count -gt 0) { return $null }
    Write-Line 'INFO' "No move is on record yet ($path): phase 5 moves VMs first. No page was written."
    return 1
}

# Phase 6. Returns the exit code: 0 done, 1 there is no record to report or this server could not be read
# (the page is written all the same and says so), 3 a step failed.
function Invoke-PhaseMigration {
    param($Cfg)
    Write-Title 'Phase 6 - Migration report'
    Write-Explain 'Writes a page about the VMs that phase 5 moved: from where to where, when, how, how long each was away,',
        'and where each is now. It reads the record of the moves and this server. Nothing is changed.'
    $record = Read-MoveRecord
    $stop = Test-MigrationRecord -Record $record
    if ($null -ne $stop) { return [int]$stop }
    $ctx = @{ Exit = $null; Cfg = $Cfg; Record = $record; Data = $null; Page = '' }
    $run = Invoke-FlowSteps -Title 'Phase 6 - Migration report' -Steps (Get-MigrationSteps) -Ctx $ctx
    if ($run.Exit -ne 0) { return $run.Exit }
    if ("$($ctx.Data.Unread)") {
        Write-Line 'WARN' 'Phase 6 wrote the page, but this server could not be read: the page says so for each VM. Nothing was changed.'
        return 1
    }
    Write-Line 'OK' 'Phase 6 is complete. Nothing was moved. Nothing was changed.'
    return 0
}
