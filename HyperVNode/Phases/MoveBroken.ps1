# A move by copy that was broken off: its mark in the record is still open (Move/CopyMark.ps1). The
# first page and the page of phase 5 name each one from what the servers show now: whether the VM is
# registered at its source and in what state, whether a VM of its id is at the destination, and which
# files of the copy lie in its folder there, with their size. A read that fails says so, and nothing
# is offered for that mark. The page of phase 5 then asks, each on its own: to start the VM again at
# its source (only when it is registered there and not at the destination, is off, and ran before
# the move), and to remove the files of the broken copy (the typed word yes; only the files that the
# mark names, only when no VM of the destination side has its configuration or a disk in that
# folder, and each folder only when it is empty afterwards). The mark is closed when nothing is left
# to repair, or when the VM is at the destination alone (the move ended after all).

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

# What the servers show now for a mark: @{ Mark; Sides; Src (the VM at its source, or $null); Dst (a
# VM of its id at the destination, or $null); Files; Why (what could not be read, or '') }.
function Read-MoveBrokenNow {
    param($Mark)
    $s = Get-MoveBrokenSides -Mark $Mark
    $now = @{ Mark = $Mark; Sides = $s; Src = $null; Dst = $null; Files = @(); Why = '' }
    try { $now.Src = Get-MoveVM -Id "$($Mark.id)" -Fqdn $s.From }
    catch { $now.Why = "the VMs of $($s.FromText) could not be read ($(Get-MoveErrorLine $_))"; return $now }
    try { $now.Dst = Get-MoveVM -Id "$($Mark.id)" -Fqdn $s.To }
    catch { $now.Why = "the VMs of $($s.ToText) could not be read ($(Get-MoveErrorLine $_))"; return $now }
    $now.Files = @($Mark.files | Where-Object { $_ } | ForEach-Object { Get-MoveBrokenFile -Fqdn $s.To -Folder "$($Mark.folder)" -File "$_" })
    if (@($now.Files | Where-Object { $_.State -eq 'unread' }).Count -gt 0) { $now.Why = "the files in $($Mark.folder) on $($s.ToText) could not be looked at" }
    return $now
}

# The line of a mark: the copy, and what the servers show now.
function Get-MoveBrokenLine {
    param($Now)
    $m = $Now.Mark; $s = $Now.Sides
    $head = "The move by copy of $($m.vm) to $($s.ToText), begun $($m.at), was broken off"
    if ($Now.Why) { return "${head}: $($Now.Why). Nothing is offered for it until it can be read." }
    $src = "it is not registered on $($s.FromText)"
    if ($Now.Src) { $src = "it is registered on $($s.FromText), $($Now.Src.State) (it was $($m.state) before the move)" }
    $dst = "no VM of its id is on $($s.ToText)"
    if ($Now.Dst) { $dst = "a VM of its id is on $($s.ToText), $($Now.Dst.State)" }
    $there = @($Now.Files | Where-Object { $_.State -eq 'there' })
    $files = "no file of the copy is left in $($m.folder)"
    if ($there.Count -gt 0) {
        $files = "files of the copy in $($m.folder): $(@($there | ForEach-Object { "$($_.Path) ($(Format-MoveFileSize $_.Bytes))" }) -join ', ')"
    }
    return "${head}. Read now: $src; $dst; $files."
}

# The lines of the first page: every copy that began and did not end, read now. Nothing is asked here.
function Write-MoveBrokenLines {
    try { $open = @(Get-MoveCopyOpen -Record (Read-MoveRecord)) } catch { return }
    foreach ($mark in $open) { Write-Line 'WARN' (Get-MoveBrokenLine -Now (Read-MoveBrokenNow -Mark $mark)) }
    if ($open.Count -gt 0) { Write-Line 'INFO' 'Phase 5 offers the repairs of a broken copy.' }
}
