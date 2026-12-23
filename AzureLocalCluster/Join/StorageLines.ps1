# The volumes of a cluster as task 16.7 judges them, and its lines Q-1 to Q-4 (Join/StorageStep.ps1).

# Every volume with its VMs and how it stands. Open: 'server' (it is lost with one server: its copies lie on the drives of one
# server, or it has one copy), 'two' (it stands the loss of one server, and three servers could stand that of two), or ''.
function Get-JoinVolumes {
    param($Look, $Vms)
    foreach ($volume in @($Look.Volumes | Sort-Object { "$($_.Name)" })) {
        $open = ''
        if (@($Look.Nodes).Count -ge 3 -and [int]$volume.Loss -lt 2) { $open = 'two' }
        if ([int]$volume.Loss -lt 1 -or @('', 'PhysicalDisk') -contains "$($volume.Spread)") { $open = 'server' }
        $on = @()
        if ("$($volume.Path)") { $on = @($Vms.On[("$($volume.Path)" -split '\\')[-1]] | Where-Object { $_ }) }
        @{ Name = "$($volume.Name)"; Health = "$($volume.Health)"; Copies = [int]$volume.Copies; Spread = "$($volume.Spread)"; Used = $volume.Used
            Open = $open; Vms = $on }
    }
}

# What is used of a volume, or '?' when it was not read; $Copies: the room that so many copies of it take.
function Get-JoinUsedText {
    param($Volume, [int]$Copies = 1)
    if ($null -eq $Volume.Used) { return '?' }
    return (Format-GB ([long]$Volume.Used * $Copies / 1GB))
}

# The volumes as a table.
function Get-JoinVolumeRows {
    param($Seen)
    foreach ($volume in @($Seen.Volumes)) {
        $lie = 'on different servers'
        if (@('', 'PhysicalDisk') -contains $volume.Spread) { $lie = 'may all be in one server' }
        $safe = 'yes'
        if ($volume.Open -eq 'server') { $safe = 'NO' }
        [pscustomobject][ordered]@{ Volume = $volume.Name; Health = $volume.Health; Copies = $volume.Copies; 'They lie' = $lie
            Used = (Get-JoinUsedText -Volume $volume); 'VMs on it' = @($volume.Vms).Count; 'Keeps its data without one server' = $safe }
    }
}

# A volume that is lost with one server, as a sentence: its VMs, and the room that a new volume needs.
function Get-JoinVolumeText {
    param($Seen, $Volume)
    $on = 'no VM was found on it'
    if (@($Volume.Vms).Count -gt 0) { $on = "on it: $(@($Volume.Vms) -join ', ')" }
    $copies = [math]::Min(3, [math]::Max(2, @($Seen.Look.Nodes).Count))
    $need = Get-JoinUsedText -Volume $Volume -Copies $copies
    return "$($Volume.Name) is NOT PROTECTED AGAINST THE LOSS OF A SERVER ($on; a new volume with $copies copies takes at least $need of the pool)"
}

# One line of the task.
function Get-JoinRestLine {
    param([string]$Id, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $script:JoinStorageTexts[$Id] -Result $Result -Found $Found -Do $Do)
}

# Q-1 and Q-2: at rest, and healthy. A cluster that names no volume was not read.
function Get-JoinRestTwo {
    param($Seen)
    $say = Get-JoinLookText -Look $Seen.Look
    $again = 'Pause and restart no node, and add no other server, until this reads OK. Choose the step again later.'
    if ($Seen.Rest) { Get-JoinRestLine -Id 'Q-1' -Result 'OK' -Found $say }
    else { Get-JoinRestLine -Id 'Q-1' -Result 'MISSING' -Found "after $script:JoinRestHours hours it is not at rest: $say" -Do $again }
    $all = @($Seen.Volumes)
    if ($all.Count -eq 0) { Get-JoinRestLine -Id 'Q-2' -Result 'NOT CHECKED' -Found 'the cluster named no volume' -Do 'Choose the step again.'; return }
    $sick = @($all | Where-Object { $_.Health -ne 'Healthy' } | ForEach-Object { "$($_.Name): $($_.Health)" })
    if ($sick.Count -gt 0) { Get-JoinRestLine -Id 'Q-2' -Result 'MISSING' -Found ($sick -join ', ') -Do $again; return }
    Get-JoinRestLine -Id 'Q-2' -Result 'OK' -Found "$($all.Count) volume(s) are healthy"
}

# Q-3: no volume is lost with one server. With one server alone there is no other place for a copy: said as it is.
function Get-JoinSafeLine {
    param($Seen)
    $all = @($Seen.Volumes)
    if ($all.Count -eq 0) { return (Get-JoinRestLine -Id 'Q-3' -Result 'NOT CHECKED' -Found 'the cluster named no volume' -Do 'Choose the step again.') }
    $open = @($all | Where-Object { $_.Open -eq 'server' })
    if ($open.Count -eq 0) { return (Get-JoinRestLine -Id 'Q-3' -Result 'OK' -Found "$($all.Count) volume(s), each with copies on different servers") }
    $found = @($open | ForEach-Object { Get-JoinVolumeText -Seen $Seen -Volume $_ }) -join '; '
    if (@($Seen.Vms.Unread).Count -gt 0) { $found += "; the VMs of these nodes were not read: $(@($Seen.Vms.Unread) -join '; ')" }
    $do = "The pool has $(Format-GB ($Seen.Look.Free / 1GB)) free. Make a new volume, move the VMs onto it, see that the old one is empty, then remove it."
    if (@($Seen.Look.Nodes).Count -lt 2) { $do = 'The cluster has one server: every volume is lost with it. Keep backups until a second server has joined.' }
    return (Get-JoinRestLine -Id 'Q-3' -Result 'MISSING' -Found $found -Do $do)
}

# The lines of the task. Q-4 only stands for a cluster of three servers or more.
function Get-JoinVolumeLines {
    param($Seen)
    Get-JoinRestTwo -Seen $Seen
    Get-JoinSafeLine -Seen $Seen
    if (@($Seen.Look.Nodes).Count -lt 3) { return }
    $two = @($Seen.Volumes | Where-Object { $_.Open } | ForEach-Object { "$($_.Name)" })
    if (@($Seen.Volumes).Count -gt 0 -and $two.Count -eq 0) { Get-JoinRestLine -Id 'Q-4' -Result 'OK' -Found 'every volume does'; return }
    $do = 'Volumes that the deployment made are adjusted by the system; that can take days. One that was made later stays as it is: line Q-3 says the way.'
    Get-JoinRestLine -Id 'Q-4' -Result 'MISSING' -Found "these do not: $($two -join ', ')" -Do $do
}
