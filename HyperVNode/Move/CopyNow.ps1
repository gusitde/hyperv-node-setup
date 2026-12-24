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

# True when a disk at the source is still what was read for its copy (Copy-MoveFile noted its size and its time after that read). Whoever
# writes to it changes its time. A share can also say an old time for some seconds: when the time differs, the disk is read again, and
# its SHA-256 decides.
function Test-MoveDiskAsRead {
    param($File, [int]$PollSeconds)
    if ((Get-MoveFileLength -Path $File.From) -ne [int64]$File.Bytes) { return $false }
    if ($File.Written -and (Get-MoveFileTime -Path $File.From) -eq $File.Written) { return $true }
    Write-Line 'INFO' "The time of $($File.Leaf) is another one at the source than after its copy: it is read again and compared."
    return (Test-MoveFileAsRead -File $File -PollSeconds $PollSeconds)
}

# Notes in a copy plan what its question is about: the state of the VM and the files of its disks. Both can be others when the answer comes.
function Set-MoveCopyAsked {
    param($Plan, [string]$State)
    $Plan.Asked = @{ State = $State; Disks = @($Plan.Row.files | Where-Object { $_ } | ForEach-Object { "$($_.Path)" }) }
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
    $now = @(Get-MoveDiskFiles -Vm $Vm -Fqdn "$($Plan.From)" | Where-Object { $_ } | ForEach-Object { "$($_.Path)" })
    $new = @($now | Where-Object { $asked.Disks -notcontains $_ })
    $gone = @($asked.Disks | Where-Object { $now -notcontains $_ })
    if ($new.Count + $gone.Count -eq 0) { return '' }
    return ("the disks of $name are not the files any more that its move was asked about (a checkpoint was made or deleted, or a disk was added or " +
        "taken off): they are $($now -join '; ') now")
}

# Why a copy is not its VM any more, as a sentence without its full stop, or '': the VM was started at its source while it was copied, or it
# ran there meanwhile and wrote to a disk. Nothing holds it off for those hours: whoever owns it sees a VM that is off. An error of the
# read goes to the caller: a source that says nothing proves nothing.
function Get-MoveCopyStale {
    param($Plan, $Cfg, [object[]]$List)
    $name = "$($Plan.Row.name)"
    $from = Get-MoveSideText -Plan $Plan -Side 'from'
    $vm = Get-MoveCopyVM -Plan $Plan -Side 'from'
    if (-not $vm) { return "$name is not on $from any more" }
    if ("$($vm.State)" -ne 'Off') { return "$name was started on $from while it was copied (it is $($vm.State) now): what it writes there is not in the copy" }
    foreach ($file in @($List | Where-Object { $_ -and $_.Kind -eq 'disk' })) {
        if (Test-MoveDiskAsRead -File $file -PollSeconds ([int]$Cfg.PollSeconds)) { continue }
        return "$name ran on $from while it was copied: its disk $($file.Source) was written there after it was read, and that is not in the copy"
    }
    return ''
}

# How a person takes the copy of a plan away at its destination: what is registered there first, its folder last.
function Get-MoveCopyDropText {
    param($Plan)
    $run = "Get-VM -Id $(ConvertTo-QuotedLiteral "$($Plan.Row.id)")"
    $there = Get-MoveCopyFqdn -Plan $Plan -Side 'to'
    if ($there) { $run += " -ComputerName $(ConvertTo-QuotedLiteral $there)" }
    return "$run | Remove-VM -Force; then delete the folder $($Plan.Folder)"
}

# After an import that ended with an error: why the files of the copy stay where they are, as sentences, or '' when they can be removed. An
# import can be done although its answer was lost: the copy is a VM there then, on these files, and nobody deletes the disks of a VM.
function Get-MoveCopyThereText {
    param($Plan)
    $name = "$($Plan.Row.name)"
    $to = Get-MoveSideText -Plan $Plan -Side 'to'
    $drop = Get-MoveCopyDropText -Plan $Plan
    try { $vm = Get-MoveCopyVM -Plan $Plan -Side 'to' }
    catch {
        return ("Whether Hyper-V on $to took the copy in all the same could not be read ($((Get-MoveErrorLine $_).TrimEnd('.'))): its files stay in " +
            "$($Plan.Folder). When the list of VMs there shows $name, never start it there. Before the next try: $drop.")
    }
    if (-not $vm) { return '' }
    return ("Hyper-V on $to took the copy in all the same: it is registered there too, $("$($vm.State)".ToLowerInvariant()), and its files stay in " +
        "$($Plan.Folder). Never start it there. Before the next try: $drop.")
}

# Takes the VM off its source once it is registered at the destination: what is registered there only, its files stay. A VM that somebody
# started there since its copy began is not taken off: it is the one with the newer data. Throws when it is on both sides at the end, and
# says which of the two is the VM: who starts the older one, or removes the newer one, loses what was written meanwhile.
function Remove-MoveCopySource {
    param($Plan, $Cfg, $Stop, [object[]]$List)
    $from = Get-MoveSideText -Plan $Plan -Side 'from'
    $to = Get-MoveSideText -Plan $Plan -Side 'to'
    $both = "$($Plan.Row.name) is registered on $to, and it is still on $from"
    $drop = Get-MoveCopyDropText -Plan $Plan
    $said = ''
    try {
        if (-not (Get-MoveCopyVM -Plan $Plan -Side 'from')) { return }
        $newer = Get-MoveCopyStale -Plan $Plan -Cfg $Cfg -List $List
        if (-not $newer) {
            try { Remove-VM -VM $Stop.Vm -Force -ErrorAction Stop; return } catch { $said = (Get-MoveErrorLine $_).TrimEnd('.') }
            if (-not (Get-MoveCopyVM -Plan $Plan -Side 'from')) { return }
            $newer = Get-MoveCopyStale -Plan $Plan -Cfg $Cfg -List $List
        }
    }
    catch {
        throw ("$both, which could not be read any more ($((Get-MoveErrorLine $_).TrimEnd('.'))). Look at it there before one of them is started. If it ran " +
            "there since its copy began, it is the VM, and the copy is taken away: $drop. If it did not, remove it on $from.")
    }
    if ($newer) { throw "$both. $newer. The one on $from is the VM, with the newer data. Never start the one on ${to}, and take it away: $drop." }
    throw "$both, off on both: it could not be taken off there ($said). The copy is the same. Remove it on $from."
}
