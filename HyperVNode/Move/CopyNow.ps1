# The move by copy: what is read again at the moments on which the data of a VM hang. The question of a move waits for as long as nobody
# answers it, the copy of large disks takes hours, and the answer of a server can be lost on its way. So the VM is read once more before
# its shut-down (is it still the one that was asked about?), its source before the copy is taken in and before the VM is taken off it
# (did somebody start it there meanwhile?), and its destination before an undo removes any file (is the copy a VM there already?).
# Everything here only reads, but Remove-MoveCopySource, which takes the VM off its source.

# The size of a file as it is now, asked of the file itself through an open handle. The size that
# a folder lists can be an old one while a program holds the file open: Hyper-V holds the
# configuration files of a VM, and the run state file of a VM that was just shut down on a node was
# listed with the size it had before (seen on real servers: the move back stopped on it).
function Get-MoveFileLength {
    param([string]$Path)
    $share = [System.IO.FileShare]'ReadWrite, Delete'
    $in = New-Object System.IO.FileStream($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, $share)
    try { return [int64]$in.Length } finally { $in.Close() }
}

# When a file was written last, as its server says it.
function Get-MoveFileTime {
    param([string]$Path)
    return [System.IO.File]::GetLastWriteTimeUtc($Path)
}

# True when a file is still what was read from it: its size now, and its SHA-256 read again.
function Test-MoveFileAsRead {
    param($File, [int]$PollSeconds)
    if ((Get-MoveFileLength -Path $File.From) -ne [int64]$File.Bytes) { return $false }
    $now = Get-MoveFileHash -Path $File.From -What "Reading $($File.Leaf) again" -PollSeconds $PollSeconds -Shared
    return ($now -eq $File.Hash)
}

# True when a disk at the source whose time is another one still holds what was read for its copy: it is read again, and its SHA-256 decides.
# The time that it had before this read is noted then ($File.Written): whoever writes to it during the read, or later, changes it once more.
function Test-MoveDiskAsRead {
    param($File, [int]$PollSeconds)
    Write-Line 'INFO' "The time of $($File.Leaf) is another one at the source than after its copy: it is read again and compared."
    $time = Get-MoveFileTime -Path $File.From
    if (-not (Test-MoveFileAsRead -File $File -PollSeconds $PollSeconds)) { return $false }
    $File.Written = $time
    return $true
}

# Notes in a copy plan what its question is about: the state of the VM and the files of its disks. Both can be others when the answer comes.
function Set-MoveCopyAsked {
    param($Plan, [string]$State)
    $Plan.Asked = @{ State = $State; Disks = @($Plan.Row.files | Where-Object { $_ } | ForEach-Object { "$($_.Path)" }) }
}

# The files of the disks that a VM ($Vm: read now) stands on, as a list in words, when they are not the ones in $Known, and '' when they are.
# Asked both ways: after a checkpoint the VM writes to a new file, and the one that was known keeps its size and its time. -Leaf: the names
# without their folders, for a sentence that is cut when it gets long (Get-MoveErrorLine).
function Get-MoveDisksOther {
    param($Plan, $Vm, [string[]]$Known, [switch]$Leaf)
    $now = @(Get-MoveDiskFiles -Vm $Vm -Fqdn "$($Plan.From)" | Where-Object { $_ } | ForEach-Object { "$($_.Path)" })
    $new = @($now | Where-Object { $Known -notcontains $_ })
    $gone = @($Known | Where-Object { $now -notcontains $_ })
    if ($new.Count + $gone.Count -eq 0) { return '' }
    if ($now.Count -eq 0) { return 'none' }
    if ($Leaf) { $now = @($now | ForEach-Object { $_.Split('\')[-1] }) }
    return ($now -join '; ')
}

# Why a VM ($Vm: read now) is not the one any more that the question of its move was about, as a sentence without its full stop, or '': it
# was started or shut down since, or its disks are other files. A checkpoint does that: the VM writes to a new file from then on, and
# the copy would take the ones that the question knew. An error of the read goes to the caller.
function Get-MoveCopyChanged {
    param($Plan, $Vm)
    $asked = $Plan.Asked
    if (-not $asked) { return '' }
    $name = "$($Plan.Row.name)"
    if (-not $Vm) { return "$name is not on $(Get-MoveSideText -Plan $Plan -Side 'from') any more" }
    if ("$($Vm.State)" -ne $asked.State) { return "$name was $($asked.State) when its move was asked about, and is $($Vm.State) now" }
    $other = Get-MoveDisksOther -Plan $Plan -Vm $Vm -Known @($asked.Disks)
    if (-not $other) { return '' }
    return ("the disks of $name are not the files any more that its move was asked about (a checkpoint was made or deleted, or a disk was added or " +
        "taken off): they are $other now")
}

# How often a source that does not answer is asked again after a copy, and the seconds between: hours of work hang on that one answer. Reads:
# how often its disks are read once more because their time is another one again, until it is said that something there does not leave them alone.
$script:MoveSourceAsk = @{ Tries = 20; Seconds = 15; Reads = 3 }

# What the source of a copy answers to a question ($Ask, which only reads). A server can be silent for a moment (a restart of a service, a network
# that comes back): a question that ends with an error is asked again for some minutes. The last error goes to the caller.
function Get-MoveSourceAnswer {
    param($Plan, [scriptblock]$Ask)
    $long = 'some minutes'
    if ($script:MoveSourceAsk.Tries -gt 100) { $long = "at most $([int]($script:MoveSourceAsk.Tries * $script:MoveSourceAsk.Seconds / 3600)) hours" }
    $wait = "The copy is kept, and the server is asked again for $long."
    for ($try = 1; $try -lt $script:MoveSourceAsk.Tries; $try++) {
        try { return (& $Ask) } catch { $why = (Get-MoveErrorLine $_).TrimEnd('.') }
        if ($try -eq 1) { Write-Line 'WARN' "$(Get-MoveSideText -Plan $Plan -Side 'from') does not answer: $why. $wait" }
        Start-Sleep -Seconds $script:MoveSourceAsk.Seconds
    }
    return (& $Ask)
}

# The VM at its source as it is now, or $null.
function Get-MoveCopySourceNow {
    param($Plan)
    return (Get-MoveSourceAnswer -Plan $Plan -Ask { Get-MoveCopyVM -Plan $Plan -Side 'from' })
}

# One quick look at the source of a copy: @{ Why; Again }. Why says why the copy is not its VM any more (Get-MoveCopyStale), or ''. Again are the
# disks whose time is another one than the one that was noted when they were read: whoever writes to a disk changes its time, but a share
# can also say an old one for some seconds, and only a read of the whole disk tells the two apart. A disk that Hyper-V itself has just put the changes
# of a checkpoint into (Merged: option B of step 16) has no read to be compared with: its size is looked at. An error of a read goes to the caller.
function Read-MoveSourceNow {
    param($Plan, [object[]]$Disks)
    $name = "$($Plan.Row.name)"
    $from = Get-MoveSideText -Plan $Plan -Side 'from'
    $look = @{ Why = ''; Again = @() }
    $vm = Get-MoveCopyVM -Plan $Plan -Side 'from'
    if (-not $vm) { $look.Why = "$name is not on $from any more"; return $look }
    if ("$($vm.State)" -ne 'Off') {
        $look.Why = "$name was started on $from while it was copied (it is $($vm.State) now): what it writes there is not in the copy"
        return $look
    }
    $other = Get-MoveDisksOther -Plan $Plan -Vm $vm -Known @($Disks | ForEach-Object { "$($_.Source)" }) -Leaf
    if ($other) {
        $look.Why = ("$name got a checkpoint on $from while it was copied, or its disks were changed: what was written there since is not in the " +
            "copy. Its disks there now: $other")
        return $look
    }
    foreach ($file in $Disks) {
        if ((Get-MoveFileLength -Path $file.From) -ne [int64]$file.Bytes) { $look.Why = Get-MoveWrittenText -Plan $Plan -File $file; return $look }
        if ($file.Merged) { continue }
        if (-not $file.Written -or (Get-MoveFileTime -Path $file.From) -ne $file.Written) { $look.Again += $file }
    }
    return $look
}

# What is said of a disk that is another one at the source than the one that was copied.
function Get-MoveWrittenText {
    param($Plan, $File)
    return ("$($Plan.Row.name) ran on $(Get-MoveSideText -Plan $Plan -Side 'from') while it was copied: its disk $($File.Source) was written there after " +
        'it was read, and that is not in the copy')
}

# Why a copy is not its VM any more, as a sentence without its full stop, or '': the VM was started at its source while it was copied, it
# ran there meanwhile and wrote to a disk, or it stands on other files now: after a checkpoint it writes to a new one, and the copied disk
# is only its parent. Nothing holds it off for those hours: whoever owns it sees a VM that is off. The read of a large disk takes hours too,
# and what was seen before it is old then: the quick look is made again after it, so that a look that ends with '' has just been made. An
# error of the read goes to the caller: a source that says nothing proves nothing.
function Get-MoveCopyStale {
    param($Plan, $Cfg, [object[]]$List)
    $disks = @($List | Where-Object { $_ -and $_.Kind -eq 'disk' })
    for ($read = 0; $true; $read++) {
        $look = Get-MoveSourceAnswer -Plan $Plan -Ask { Read-MoveSourceNow -Plan $Plan -Disks $disks }
        if ($look.Why -or $look.Again.Count -eq 0) { return $look.Why }
        if ($read -ge $script:MoveSourceAsk.Reads) { break }
        foreach ($file in $look.Again) {
            if (-not (Test-MoveDiskAsRead -File $file -PollSeconds ([int]$Cfg.PollSeconds))) { return (Get-MoveWrittenText -Plan $Plan -File $file) }
        }
    }
    return ("something touches $($look.Again[0].Leaf) on $(Get-MoveSideText -Plan $Plan -Side 'from') again and again: its time was another one after " +
        "each of $($script:MoveSourceAsk.Reads) more reads, so nobody can say that the copy is still the same")
}

# How a person takes a copy away at its destination ($Fqdn: '' = this server): what is registered there first, its folder last.
function Get-MoveDropCommand {
    param([string]$Id, [string]$Fqdn, [string]$Folder)
    $run = "Get-VM -Id $(ConvertTo-QuotedLiteral $Id)"
    if ($Fqdn) { $run += " -ComputerName $(ConvertTo-QuotedLiteral $Fqdn)" }
    return "$run | Remove-VM -Force; then delete the folder $Folder"
}

# The same for the copy of a plan, with its full stop. A VM whose automatic start action is 'always start' starts by itself with its server, the copy
# too: who leaves it registered has two of them after the next restart.
function Get-MoveCopyDropText {
    param($Plan)
    $drop = Get-MoveDropCommand -Id "$($Plan.Row.id)" -Fqdn (Get-MoveCopyFqdn -Plan $Plan -Side 'to') -Folder "$($Plan.Folder)"
    return "$drop.$(Get-MoveCopyAutoText -Plan $Plan -Side 'to')"
}

# What is said of a VM that is on both sides and starts by itself on one of them, with a space in front, or ''. A VM that is started only when it
# ran before (StartIfRunning) stays off.
function Get-MoveCopyAutoText {
    param($Plan, [string]$Side)
    if ("$($Plan.Row.startAction)" -ne 'Start') { return '' }
    return " Do that soon: Hyper-V starts it there by itself with the next start of $(Get-MoveSideText -Plan $Plan -Side $Side)."
}

# After an import that ended with an error: why the files of the copy stay where they are, as sentences, or '' when they can be removed. An
# import can be done although its answer was lost: the copy is a VM there then, on these files, and nobody deletes the disks of a VM. When it
# runs there, somebody has brought it to work: it is the VM from then on, and nobody is told to take it away.
function Get-MoveCopyThereText {
    param($Plan)
    $name = "$($Plan.Row.name)"
    $to = Get-MoveSideText -Plan $Plan -Side 'to'
    $drop = Get-MoveCopyDropText -Plan $Plan
    try { $vm = Get-MoveCopyVM -Plan $Plan -Side 'to' }
    catch {
        return ("Whether Hyper-V on $to took the copy in all the same could not be read ($((Get-MoveErrorLine $_).TrimEnd('.'))): its files stay in " +
            "$($Plan.Folder). When the list of VMs there shows $name, never start it there. Before the next try: $drop")
    }
    if (-not $vm) { return '' }
    if ("$($vm.State)" -eq 'Running') {
        $from = Get-MoveSideText -Plan $Plan -Side 'from'
        return ("The one on $to runs, and it is the VM now, with the newest data: its files stay in $($Plan.Folder). Never start the one on $from. Take " +
            "that one off once you have seen that everything works.$(Get-MoveCopyAutoText -Plan $Plan -Side 'from')")
    }
    return ("Hyper-V on $to took the copy in all the same: it is registered there too, $("$($vm.State)".ToLowerInvariant()), and its files stay in " +
        "$($Plan.Folder). Never start it there. Before the next try: $drop")
}

# What is said when the source cannot be read any more once the copy is registered. $Sent is what came back for the order to take the VM off there:
# before it ('') the VM is still there, and after it nobody knows, for an order can be carried out although its answer is lost.
function Get-MoveCopyUnreadText {
    param($Plan, [string]$Sent, $Problem)
    $from = Get-MoveSideText -Plan $Plan -Side 'from'
    $to = Get-MoveSideText -Plan $Plan -Side 'to'
    $why = (Get-MoveErrorLine $Problem).TrimEnd('.')
    $drop = Get-MoveCopyDropText -Plan $Plan
    if (-not $Sent) {
        return ("$($Plan.Row.name) is registered on $to, and it is still on $from, which could not be read any more ($why). Look at it there before one of " +
            "them is started. If it ran there since its copy began, it is the VM, and the copy is taken away: $drop If it did not, remove it on $from.")
    }
    return ("$($Plan.Row.name) is registered on $to. The order to take it off $from ended with an error ($Sent), and whether it is gone there could not be " +
        "read ($why). Look there before one of them is started. If it is gone, the one on $to is the VM and can be started. If it is there and ran " +
        "since its copy began, that one is the VM, and the copy is taken away: $drop If it is there and did not run, remove it there.")
}

# Takes the VM off its source once it is registered at the destination: what is registered there only, its files stay. A VM that somebody
# started there since its copy began is not taken off: it is the one with the newer data. Throws when it is on both sides at the end, and
# says which of the two is the VM: who starts the older one, or removes the newer one, loses what was written meanwhile.
function Remove-MoveCopySource {
    param($Plan, $Cfg, $Stop, [object[]]$List)
    $from = Get-MoveSideText -Plan $Plan -Side 'from'
    $to = Get-MoveSideText -Plan $Plan -Side 'to'
    $both = "$($Plan.Row.name) is registered on $to, and it is still on $from"
    $said = ''
    try {
        if (-not (Get-MoveCopySourceNow -Plan $Plan)) { return }
        $newer = Get-MoveCopyStale -Plan $Plan -Cfg $Cfg -List $List
        if (-not $newer) {
            try { Remove-VM -VM $Stop.Vm -Force -ErrorAction Stop; return } catch { $said = (Get-MoveErrorLine $_).TrimEnd('.') }
            if (-not (Get-MoveCopySourceNow -Plan $Plan)) { return }
            $newer = Get-MoveCopyStale -Plan $Plan -Cfg $Cfg -List $List
        }
        # the server can still be at work on an order whose answer was lost
        if ($newer -and -not (Get-MoveCopySourceNow -Plan $Plan)) { return }
    }
    catch { throw (Get-MoveCopyUnreadText -Plan $Plan -Sent $said -Problem $_) }
    if ($newer) {
        throw ("$both. $newer. The one on $from is the VM, with the newer data. Never start the one on ${to}, and take it away: " +
            (Get-MoveCopyDropText -Plan $Plan))
    }
    throw ("$both, off on both: it could not be taken off there ($said). The copy is the same. Remove it on $from." +
        (Get-MoveCopyAutoText -Plan $Plan -Side 'from'))
}
