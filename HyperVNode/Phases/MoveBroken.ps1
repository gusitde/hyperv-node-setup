# A move by copy that was broken off: its mark in the record is still open (Move/CopyMark.ps1). The
# first page and the page of step 5 name each one from what the servers show now: whether the VM is
# registered at its source and in what state, whether a VM of its id is at the destination (or only
# a planned VM of its id: the copy, read by Hyper-V and never imported), and which files of the copy
# lie in its folder there, with their size. A read that fails says so, and nothing is offered for
# that mark. The page of step 5 then asks, each on its own: to start the VM again at its source
# (only when it is registered there and not at the destination, is off, and ran before the move),
# and to remove what is left of the broken copy (the typed word yes; first the planned VM of its id
# there, if any, then only the files that the mark names, only when no VM of the destination side
# has its configuration or a disk in that folder, and each folder only when it is empty afterwards).
# The mark is closed when nothing is left to repair, or when the VM is at the destination alone (the
# move ended after all).

# The two sides of a mark: the full name of the source and of the destination ('' = this server),
# and their names as shown.
function Get-MoveBrokenSides {
    param($Mark)
    $label = "$($Mark.nodeLabel)"
    if (-not $label) { $label = "$($Mark.node)" }
    if ("$($Mark.way)" -eq 'to the cluster') { return @{ From = ''; FromText = 'this server'; To = "$($Mark.node)"; ToText = $label } }
    return @{ From = "$($Mark.node)"; FromText = $label; To = ''; ToText = 'this server' }
}

# A path of the destination as this server opens it, and whether its drive can be reached at all.
function Get-MoveBrokenOpen {
    param([string]$Fqdn, [string]$Path)
    $open = ConvertTo-MoveCopyPath -Fqdn $Fqdn -Path $Path
    $drive = ConvertTo-MoveCopyPath -Fqdn $Fqdn -Path $Path.Substring(0, 3)
    if (-not (Test-Path -LiteralPath $drive -ErrorAction Stop)) { throw "$drive cannot be reached" }
    return $open
}

# One file of a mark at the destination, looked at now: @{ Path; Open; State (there, gone, unread); Bytes }.
function Get-MoveBrokenFile {
    param([string]$Fqdn, [string]$Folder, [string]$File)
    $out = @{ Path = "$($Folder.TrimEnd('\'))\$File"; Open = ''; State = 'unread'; Bytes = [int64]0 }
    try {
        $out.Open = Get-MoveBrokenOpen -Fqdn $Fqdn -Path $out.Path
        if (-not (Test-Path -LiteralPath $out.Open -PathType Leaf -ErrorAction Stop)) { $out.State = 'gone'; return $out }
        $out.Bytes = [int64](Get-Item -LiteralPath $out.Open -Force -ErrorAction Stop).Length
        $out.State = 'there'
    }
    catch { $out.State = 'unread' }
    return $out
}

# What the servers show now for a mark: @{ Mark; Sides; Src (the VM at its source, or $null); Role
# (for a VM at its source on a node: its cluster role, Get-MoveRoleState, else $null); Dst (a VM of
# its id at the destination, or $null); Planned (a planned VM of its id is there, and no VM:
# Move/CopyUndo.ps1); Files; Why (what could not be read, or '') }. Flow I takes the role off at
# I.2, before the copy at I.4: the role is read, never guessed. $Cluster is the name
# the cluster commands go to (the run's); without it (the first page) the node of the mark answers.
function Read-MoveBrokenNow {
    param($Mark, [string]$Cluster = '')
    $s = Get-MoveBrokenSides -Mark $Mark
    $now = @{ Mark = $Mark; Sides = $s; Src = $null; Role = $null; Dst = $null; Planned = $false; Files = @(); Why = '' }
    try { $now.Src = Get-MoveVM -Id "$($Mark.id)" -Fqdn $s.From }
    catch { $now.Why = "the VMs of $($s.FromText) could not be read ($(Get-MoveErrorLine $_))"; return $now }
    if ($now.Src -and $s.From) {
        if (-not $Cluster) { $Cluster = $s.From }
        $now.Role = Get-MoveRoleState -Cluster $Cluster -Id "$($Mark.id)" -Vm $now.Src
    }
    try { $now.Dst = Get-MoveVM -Id "$($Mark.id)" -Fqdn $s.To }
    catch { $now.Why = "the VMs of $($s.ToText) could not be read ($(Get-MoveErrorLine $_))"; return $now }
    try { if (-not $now.Dst) { $now.Planned = [bool](Get-MovePlannedVM -Id "$($Mark.id)" -Fqdn $s.To) } }
    catch { $now.Why = "the planned VMs of $($s.ToText) could not be read ($(Get-MoveErrorLine $_))"; return $now }
    $now.Files = @($Mark.files | Where-Object { $_ } | ForEach-Object { Get-MoveBrokenFile -Fqdn $s.To -Folder "$($Mark.folder)" -File "$_" })
    if (@($now.Files | Where-Object { $_.State -eq 'unread' }).Count -gt 0) { $now.Why = "the files in $($Mark.folder) on $($s.ToText) could not be looked at" }
    return $now
}

# What the line of a mark says of the cluster role of a VM at its source on a node ('' for none read).
function Get-MoveBrokenRoleText {
    param($Now)
    $r = $Now.Role
    if (-not $r) { return '' }
    if ($r.State -eq 'role') { return ", with its cluster role '$($r.Group.Name)'" }
    if ($r.State -eq 'unknown') { return ", and its cluster role could not be read ($("$($r.Why)".TrimEnd('.')))" }
    return (", WITHOUT its cluster role (the move took it off before the copy): 'Finish what was left' on the page of step 5 puts the " +
        'role back (task R.1)')
}

# The line of a mark: the copy, and what the servers show now.
function Get-MoveBrokenLine {
    param($Now)
    $m = $Now.Mark; $s = $Now.Sides
    $head = "The move by copy of $($m.vm) to $($s.ToText), begun $($m.at), was broken off"
    if ($Now.Why) { return "${head}: $($Now.Why). Nothing is offered for it until it can be read." }
    $src = "it is not registered on $($s.FromText)"
    if ($Now.Src) { $src = "it is registered on $($s.FromText), $($Now.Src.State) (it was $($m.state) before the move)$(Get-MoveBrokenRoleText -Now $Now)" }
    $dst = "no VM of its id is on $($s.ToText)"
    if ($Now.Dst) { $dst = "a VM of its id is on $($s.ToText), $($Now.Dst.State)" }
    if ($Now.Planned) { $dst = "no VM of its id is on $($s.ToText), but a planned VM of its id is (the copy, read by Hyper-V and never imported)" }
    $there = @($Now.Files | Where-Object { $_.State -eq 'there' })
    $files = "no file of the copy is left in $($m.folder)"
    if ($there.Count -gt 0) {
        $names = @($there | ForEach-Object { "$($_.Path) ($(Format-MoveFileSize $_.Bytes))" }) -join ', '
        $files = "files of the copy in $($m.folder) (a size does not say that a file is whole): $names"
    }
    return "${head}. Read now: $src; $dst; $files."
}

# The command that starts the VM of a mark on one side ($Fqdn: '' = this server), as a person types it.
function Get-MoveBrokenRunText {
    param([string]$Id, [string]$Fqdn)
    $get = "Get-VM -Id $(ConvertTo-QuotedLiteral $Id)"
    if ($Fqdn) { $get += " -ComputerName $(ConvertTo-QuotedLiteral $Fqdn)" }
    return "$get | Start-VM"
}

# The line of a mark whose VM is at the destination alone. One that ran before and is off now was cut off right before its start there: nothing
# else says so, and nobody would start it.
function Write-MoveBrokenEnded {
    param($Now)
    $m = $Now.Mark; $s = $Now.Sides
    $said = "$($m.vm) is on $($s.ToText) alone: the move ended after all, and the record says so now."
    if ("$($m.state)" -ne 'Running' -or "$($Now.Dst.State)" -ne 'Off') { Write-Line 'INFO' $said; return }
    Write-Line 'WARN' "$said It ran before the move and is off now. Start it there: $(Get-MoveBrokenRunText -Id "$($m.id)" -Fqdn $s.To)"
}

# The line of a mark whose VM is registered on both sides: it was cut off between the registration of the copy and the end at the source. Nobody
# started the copy until then, so the one at the source is the VM, unless the copy was started since.
function Get-MoveBrokenBothText {
    param($Now)
    $m = $Now.Mark; $s = $Now.Sides
    $head = "Nothing is offered for $($m.vm): it is registered on both sides. Two copies of one VM must never run."
    if ("$($Now.Dst.State)" -ne 'Off') {
        return ("$head The one on $($s.ToText) was started since (it is $($Now.Dst.State) now). When the one on $($s.FromText) did not run since " +
            "$($m.at), the one on $($s.ToText) is the VM, and the other one is removed on $($s.FromText). When both ran, look at both before one is removed.")
    }
    $drop = Get-MoveDropCommand -Id "$($m.id)" -Fqdn $s.To -Folder "$($m.folder)"
    $said = "$head As long as nobody started the one on $($s.ToText), the one on $($s.FromText) is the VM. Take the copy away: $drop."
    if (-not (Test-MoveBrokenStartDue -Now (@{ Why = ''; Src = $Now.Src; Dst = $null; Mark = $m }))) { return $said }
    return "$said Then start it on $($s.FromText): $(Get-MoveBrokenRunText -Id "$($m.id)" -Fqdn $s.From)"
}

# The lines of the first page: every copy that began and did not end, read now. Nothing is asked here.
function Write-MoveBrokenLines {
    try { $open = @(Get-MoveCopyOpen -Record (Read-MoveRecord)) } catch { return }
    foreach ($mark in $open) { Write-Line 'WARN' (Get-MoveBrokenLine -Now (Read-MoveBrokenNow -Mark $mark)) }
    if ($open.Count -gt 0) { Write-Line 'INFO' 'Step 5 offers the repairs of a broken copy.' }
}
