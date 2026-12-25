# The move by copy: the run. The order keeps a VM whole at every moment: what can be known before
# is checked before, then the VM is shut down, its files are copied and compared, it is registered
# at the destination with the identity it had (Hyper-V reads the copied configuration in place),
# and only then is it taken off the source and its old files removed, or kept there when the run
# asked for that (Move/Keep.ps1). When anything fails before it is imported there, the planned VM
# that Hyper-V made of the copy is discarded (Move/CopyUndo.ps1), the copies are removed, the VM is
# started again where it was, and nothing was moved. What Hyper-V answers to an import in place was
# read on real servers: the folders of the VM are taken over by themselves, each disk must be
# pointed to its copy (message 40010), and a network card arrives unconnected.

# The computer of one side of a plan (from, to): its full name, or '' for this server. In a direct
# plan both sides are other computers.
function Get-MoveCopyFqdn {
    param($Plan, [string]$Side)
    if ($Side -ne 'to') { return "$($Plan.From)" }
    if ("$($Plan.From)" -and -not $Plan.Direct) { return '' }
    return "$($Plan.To)"
}

# The VM of one side of a plan (from, to), read now, or $null.
function Get-MoveCopyVM {
    param($Plan, [string]$Side)
    return (Get-MoveVM -Id "$($Plan.Row.id)" -Fqdn (Get-MoveCopyFqdn -Plan $Plan -Side $Side))
}

# Waits until the VM of one side shows a state, for at most the minutes of the setting
# GuestStopMinutes. Returns $true when it does.
function Wait-MoveCopyState {
    param($Plan, [string]$Side, [string]$State, $Cfg)
    $wait = @{ Read = { "$((Get-MoveCopyVM -Plan $Plan -Side $Side).State)" }; Done = { param($s) "$($s[0])" -eq $State }
        Seconds = 60 * [int]$Cfg.GuestStopMinutes; PollSeconds = [int]$Cfg.PollSeconds }
    return ("$(@(Wait-ForValue @wait)[0])" -eq $State)
}

# The shut-down service of a VM, by the end of its id in Hyper-V: the same on every server and in
# every language of Windows (its name is not).
$script:MoveShutdownService = '9F8233AC-BE49-4C79-8EE3-E7E1985B2077'

# True when the VM takes a shut-down from outside now: its shut-down service is on and answers
# (Hyper-V's own word for its state, Ok, not a text in the language of Windows). An error of the
# read goes to the caller.
function Test-MoveCopyShutdown {
    param($Vm)
    $all = @(Get-VMIntegrationService -VM $Vm -ErrorAction Stop)
    $mine = { "$($_.Id)".EndsWith($script:MoveShutdownService, [System.StringComparison]::OrdinalIgnoreCase) }
    $service = @($all | Where-Object $mine) | Select-Object -First 1
    return [bool]($service -and $service.Enabled -and "$($service.PrimaryOperationalStatus)" -eq 'Ok')
}

# True when the VM of a plan runs and takes no shut-down from outside: a move by copy can then only
# turn it off. When that cannot be read, $false: the move task reads it again and says so.
function Test-MoveCopyHard {
    param($Plan)
    if ("$($Plan.Vm.State)" -ne 'Running') { return $false }
    try { return (-not (Test-MoveCopyShutdown -Vm $Plan.Vm)) } catch { return $false }
}

# Sends the shut-down to a VM ($Soft), or turns it off. Returns '' or what Hyper-V said against it,
# as a sentence that starts with a blank.
function Send-MoveCopyStop {
    param($Vm, [string]$Name, [bool]$Soft)
    try {
        if ($Soft) { Write-Line 'INFO' "Shutting $Name down by its own shut-down ..."; Stop-VM -VM $Vm -Force -ErrorAction Stop }
        else { Write-Line 'INFO' "Turning $Name off ..."; Stop-VM -VM $Vm -TurnOff -Force -ErrorAction Stop }
        return ''
    }
    catch { return " Hyper-V said: $((Get-MoveErrorLine $_).TrimEnd('.'))." }
}

# Shuts the VM down at its source and waits until it is off. A VM that is off stays so. A VM that
# takes a shut-down from outside is shut down that way; one that does not is turned off, and only
# when the move task said so and got the typed word yes (Plan.Hard; $Run.Off then says 'turned off',
# for the lines of a copy that is broken off). Returns @{ Vm; Ran; Beat }: the VM as it is now,
# whether it ran, and the heartbeat it gave while it ran. Throws, with nothing moved, when it is in
# another state or does not go off.
function Stop-MoveCopyVM {
    param($Plan, $Cfg, [hashtable]$Run = @{})
    $name = "$($Plan.Row.name)"
    $vm = Get-MoveCopyVM -Plan $Plan -Side 'from'
    if (-not $vm) { throw "$name is not on $(Get-MoveSideText -Plan $Plan -Side 'from') any more. Nothing was moved." }
    if ("$($vm.State)" -eq 'Off') { return @{ Vm = $vm; Ran = $false; Beat = '' } }
    if ("$($vm.State)" -ne 'Running') { throw "$name is $($vm.State): a move by copy takes a VM that runs or is off. Nothing was moved." }
    $beat = "$($vm.Heartbeat)"
    $soft = Test-MoveCopyShutdown -Vm $vm
    if (-not $soft -and -not $Plan.Hard) {
        throw "$name takes no shut-down from outside now, and this task did not ask to turn it off. Nothing was moved: choose the move again."
    }
    if (-not $soft) { $Run.Off = 'turned off' }
    $said = Send-MoveCopyStop -Vm $vm -Name $name -Soft $soft
    if ($said -and "$((Get-MoveCopyVM -Plan $Plan -Side 'from').State)" -eq 'Running') { throw "$name could not be shut down.$said Nothing was moved." }
    if (-not (Wait-MoveCopyState -Plan $Plan -Side 'from' -State 'Off' -Cfg $Cfg)) {
        $now = "$((Get-MoveCopyVM -Plan $Plan -Side 'from').State)"
        throw ("$name is not off after $($Cfg.GuestStopMinutes) minutes (it is $now).$said Nothing was moved. It may still go off by itself: " +
            'look at it, and start it again or choose the move again.')
    }
    return @{ Vm = (Get-MoveCopyVM -Plan $Plan -Side 'from'); Ran = $true; Beat = $beat }
}

# Points every disk of Hyper-V's report to its copy.
function Set-MoveCopyDisks {
    param($Plan, $Report, [object[]]$List)
    foreach ($drive in @(Get-VMHardDiskDrive -VM $Report.VM -ErrorAction Stop | Where-Object { "$($_.Path)" })) {
        $leaf = [System.IO.Path]::GetFileName("$($drive.Path)")
        $copied = @($List | Where-Object { $_.Kind -eq 'disk' -and $_.Leaf -eq $leaf })
        if ($copied.Count -ne 1) { throw "the disk $($drive.Path) of the copied VM was not copied" }
        $there = [System.IO.Path]::Combine("$($Plan.Folder)", 'Virtual Hard Disks', $leaf)
        Set-VMHardDiskDrive -VMHardDiskDrive $drive -Path $there -ErrorAction Stop
    }
}

# Registers the copied VM at the destination, in place and with its identity: Hyper-V reads the
# copied configuration, the report is repaired (disks; cards: Move/CopyCards.ps1), Hyper-V reads it
# again, and anything it still objects to stops the import. Returns the VM. Throws with Hyper-V's own words
# (a failed register that names a delete: Get-MoveRegisterError).
function Import-MoveCopy {
    param($Plan, [object[]]$List)
    $where = @{}
    $there = Get-MoveCopyFqdn -Plan $Plan -Side 'to'
    if ($there) { $where['ComputerName'] = $there }
    $leaf = "$(@($List | Where-Object { $_.Kind -eq 'configuration' -and $_.Leaf -like '*.vmcx' })[0].Leaf)"
    $config = [System.IO.Path]::Combine("$($Plan.Folder)", 'Virtual Machines', $leaf)
    try { $report = Compare-VM @where -Path $config -Register -ErrorAction Stop }
    catch { throw (Get-MoveRegisterError -Plan $Plan -Problem $_) }
    Set-MoveCopyDisks -Plan $Plan -Report $report -List $List
    Connect-MoveCopyCards -Plan $Plan -Report $report
    $again = Compare-VM -CompatibilityReport $report -ErrorAction Stop
    $left = @($again.Incompatibilities | Where-Object { $_ } | ForEach-Object { Get-MoveReportText -Entry $_ })
    if ($left.Count -gt 0) { throw "Hyper-V on $(Get-MoveSideText -Plan $Plan -Side 'to') does not take the copy: $($left -join '; ')" }
    return (Import-VM -CompatibilityReport $again -ErrorAction Stop)
}

# Starts the VM at the destination and, when it gave a heartbeat before, waits for it to give one
# again. A VM that does not answer in time is said with a WARN: it is registered and started.
function Start-MoveCopyVM {
    param($Plan, $Cfg, [string]$Beat)
    $name = "$($Plan.Row.name)"
    Start-VM -VM (Get-MoveCopyVM -Plan $Plan -Side 'to') -ErrorAction Stop
    if ($Beat -notlike 'Ok*') { Write-Line 'INFO' "$name is started (it gave no heartbeat before the move, so none is waited for)."; return }
    Write-Line 'INFO' "$name is started: waiting for it to answer (heartbeat) ..."
    $wait = @{ Read = { "$((Get-MoveCopyVM -Plan $Plan -Side 'to').Heartbeat)" }; Done = { param($h) "$($h[0])" -like 'Ok*' }
        Seconds = 60 * [int]$Cfg.GuestStopMinutes; PollSeconds = [int]$Cfg.PollSeconds }
    $now = "$(@(Wait-ForValue @wait)[0])"
    if ($now -like 'Ok*') { Write-Line 'OK' "$name answers again (heartbeat $now)."; return }
    Write-Line 'WARN' "$name is started, but it gave no heartbeat within $($Cfg.GuestStopMinutes) minutes (now: $now): look at its screen."
}

# Removes the old disk files at the source after the typed yes and looks for each of them again
# (Get-MoveFileNow). Returns @{ There; Unread }: the files that are still there, and those that could
# not be looked at any more. A node that stops answering must never read as files that are gone.
function Remove-MoveOldFiles {
    param($Plan, [object[]]$Old)
    $left = @{ There = @(); Unread = @() }
    foreach ($file in @($Old)) {
        Remove-Item -LiteralPath $file.From -Force -ErrorAction SilentlyContinue
        $now = Get-MoveFileNow -Fqdn (Get-MoveCopyFqdn -Plan $Plan -Side 'from') -Path "$($file.Source)"
        if ($now.State -eq 'there') { $left.There += $file }
        if ($now.State -eq 'unread') { $left.Unread += $file }
    }
    return $left
}

# The old disk files at the source, once the VM is the copy: kept and named when the run asked for
# it (Plan.Keep: Write-MoveKept; the compare of the copies is the same either way); else removed
# when each copy was read back and is the same file (the setting CopyVerify says hash); left where
# they are, and named, when the copies were compared by their size only. A file that is still there,
# or that could not be looked at, stays in the plan (Plan.Kept), so that the record and the migration
# report name it after a yes too.
function Remove-MoveCopyOld {
    param($Plan, $Cfg, [object[]]$List)
    $from = Get-MoveSideText -Plan $Plan -Side 'from'
    $old = @($List | Where-Object { $_.Kind -eq 'disk' })
    if ($Plan.Keep) { Write-MoveKept -Plan $Plan -Old $old; return }
    if ("$($Cfg.CopyVerify)" -eq 'size') {
        Write-Line 'WARN' ("The old disk files on $from are left where they are, because the copies were compared by their size only: " +
            "$(@($old | ForEach-Object { $_.Source }) -join '; '). $(Get-MoveKeptLater -Plan $Plan -Old $old)")
        return
    }
    $left = Remove-MoveOldFiles -Plan $Plan -Old $old
    Set-MovePlanKept -Plan $Plan -List @($left.There + $left.Unread)
    if ($left.There.Count + $left.Unread.Count -eq 0) { Write-Line 'INFO' "The old disk files on $from are removed: the VM is the copy now."; return }
    $lines = @(@{ Files = $left.There; Said = 'could not be removed' }
        @{ Files = $left.Unread; Said = "could not be looked at after their removal ($from did not answer), so they may still be there" })
    foreach ($line in @($lines | Where-Object { $_.Files.Count -gt 0 })) {
        Write-Line 'WARN' ("The old disk files on $from $($line.Said): $(@($line.Files | ForEach-Object { $_.Source }) -join '; '). " +
            "They are not used any more. $(Get-MoveKeptLater -Plan $Plan -Old $line.Files)")
    }
}

# After the VM is registered at the destination: it is taken off the source (Remove-MoveCopySource: the
# copy at the destination is the VM now), started again when it ran before, and its old disk files
# at the source are removed, or kept when the run asked for it (Remove-MoveCopyOld). The files are
# noted in the plan as soon as the VM is off its source, whatever the run answered: they are a second
# copy from then on, also when the VM does not start at the destination.
function Complete-MoveCopy {
    param($Plan, $Cfg, $Stop, [object[]]$List)
    $name = "$($Plan.Row.name)"
    $from = Get-MoveSideText -Plan $Plan -Side 'from'
    Remove-MoveCopySource -Plan $Plan -Cfg $Cfg -Stop $Stop -List $List
    Set-MovePlanKept -Plan $Plan -List $List
    try { if ($Stop.Ran) { Start-MoveCopyVM -Plan $Plan -Cfg $Cfg -Beat $Stop.Beat } }
    catch {
        throw ("$name is on $(Get-MoveSideText -Plan $Plan -Side 'to') now, with its copied files, but it did not start there " +
            "($(Get-MoveErrorLine $_)). Its old disk files are still on $from.")
    }
    Remove-MoveCopyOld -Plan $Plan -Cfg $Cfg -List $List
}

# Before the VM is shut down: what can be known now is checked now, so that no VM is shut down for
# a move that cannot be made, then a planned VM of its id at the destination is said and only
# discarded after a yes (Confirm-MoveCopyPlanned), and last the VM is still the one that the question
# was about (Get-MoveCopyChanged). Returns the files to copy. Throws with nothing moved.
function Get-MoveCopyReady {
    param($Plan, $Cfg)
    $vm = Get-MoveCopyVM -Plan $Plan -Side 'from'
    if (-not $vm) { throw "$($Plan.Row.name) is not on $(Get-MoveSideText -Plan $Plan -Side 'from') any more. Nothing was moved." }
    try { $list = @(Get-MoveCopyList -Plan $Plan -ConfigFolder "$($vm.ConfigurationLocation)") }
    catch { throw "$((Get-MoveErrorLine $_).TrimEnd('.')). Nothing was moved." }
    Assert-MoveFolderNow -Plan $Plan
    Confirm-MoveCopyPlanned -Plan $Plan -Cfg $Cfg
    $since = Get-MoveCopyChanged -Plan $Plan -Vm (Get-MoveCopyVM -Plan $Plan -Side 'from')
    if ($since) { throw "$since. Nothing was moved: choose the move again." }
    return $list
}

# The tasks of a move by copy once its mark is written: the shut-down, the copy, a look at the source (a VM that was
# started there meanwhile, or got a checkpoint, is not the copy any more: Get-MoveCopyStale), the registration at
# the destination, and the end at the source. $Run.Stage says how far it got (for the lines of a copy
# that is broken off). Returns the seconds from its shut-down until it was started again (or
# registered, for a VM that was off). Throws when it fails; up to the registration nothing was
# moved, and the error says what was put back ($Run.Error, $Run.Undo: Hyper-V's line, what was put back).
# $Run.Sum holds what the copy came to (Copy-MoveFiles).
function Invoke-MoveCopySteps {
    param($Plan, $Cfg, [object[]]$List, $Run)
    $watch = [System.Diagnostics.Stopwatch]::StartNew()
    $stop = Stop-MoveCopyVM -Plan $Plan -Cfg $Cfg -Run $Run
    $name = "$($Plan.Row.name)"
    $Run.Stage = 'copying'
    try {
        Write-Line 'INFO' "The copy of $name to $(Get-MoveSideText -Plan $Plan -Side 'to') starts now. Leave this window open until it has ended."
        Write-Line 'INFO' ("Nobody may start $name on $(Get-MoveSideText -Plan $Plan -Side 'from') or make a checkpoint of it there meanwhile: the move " +
            'would end with nothing moved.')
        Write-Line 'INFO' 'Do not click into this window: Windows holds the copy while text is marked in it. Esc lets it go on.'
        $Run.Sum = Copy-MoveFiles -List $List -Cfg $Cfg
        $stale = Get-MoveCopyStale -Plan $Plan -Cfg $Cfg -List $List
        if ($stale) { throw $stale }
        $Run.Stage = 'importing'
        $null = Import-MoveCopy -Plan $Plan -List $List
    }
    catch {
        $Run.Error = (Get-MoveErrorLine $_).TrimEnd('.')
        $Run.Undo = Undo-MoveCopy -Plan $Plan -Cfg $Cfg -Stop $stop -List $List -Importing:($Run.Stage -eq 'importing')
        throw "$($Run.Error). $($Run.Undo)"
    }
    $Run.Stage = 'imported'
    Complete-MoveCopy -Plan $Plan -Cfg $Cfg -Stop $stop -List $List
    return [int]$watch.Elapsed.TotalSeconds
}

# How far a move by copy got when it ended with an error, as the record of the moves says it.
$script:MoveCopyEndAt = @{ stopping = 'while it was shut down for its copy'; copying = 'while its files were copied'
    importing = 'while Hyper-V took in the copy (its registration and import)'; imported = 'after the copy was imported' }

# The result of the mark of a copy that ended with an error: how far it got, what was put back, and
# the error last (the record keeps 300 characters of it).
function Get-MoveCopyEndText {
    param($Run, $Problem)
    $line = "$($Run.Error)"
    if (-not $line) { $line = (Get-MoveErrorLine $Problem).TrimEnd('.') }
    $undo = ''
    if ($Run.Undo) { $undo = " $($Run.Undo)" }
    return "ended with an error $($script:MoveCopyEndAt["$($Run.Stage)"]).$undo The error: $line"
}

# Moves the VM of a copy plan (Invoke-MoveCopySteps). Its mark goes into the record first and is
# read back (Plan.Record; when that fails nothing is changed), and it is closed when the move ends,
# however it ends. A copy that is broken off (the window closes, or Ctrl+C: no catch runs then, only
# the finally) leaves its mark open and says in two lines where the VM and the files are.
function Invoke-VMCopyMove {
    param($Plan, $Cfg)
    $list = @(Get-MoveCopyReady -Plan $Plan -Cfg $Cfg)
    $mark = New-MoveCopyMark -Plan $Plan -List $list
    if ($Plan.Record) { Save-MoveCopyMark -Record $Plan.Record -Mark $mark }
    Write-Line 'INFO' (Get-MoveCopyBreakText -Plan $Plan)
    $run = @{ Stage = 'stopping'; Ended = $false; Error = ''; Undo = ''; Off = 'shut down' }
    try {
        $seconds = Invoke-MoveCopySteps -Plan $Plan -Cfg $Cfg -List $list -Run $run
        $run.Ended = $true
        Close-MoveCopyMark -Record $Plan.Record -Mark $mark -Result 'moved'
        return $seconds
    }
    catch {
        $run.Ended = $true
        Close-MoveCopyMark -Record $Plan.Record -Mark $mark -Result (Get-MoveCopyEndText -Run $run -Problem $_)
        throw
    }
    finally { if (-not $run.Ended) { Write-MoveCopyBroken -Plan $Plan -Mark $mark -Stage $run.Stage -Off $run.Off -List $list } }
}
