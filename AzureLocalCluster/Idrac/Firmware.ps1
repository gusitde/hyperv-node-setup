# The firmware of the parts of a server, as its iDRAC lists it: the BIOS, the iDRAC itself, the boot card, every
# network port, the storage controller, the drives. It is read through the sign-in of task 14.1 and kept in a file
# next to the script, per server, by its service tag. Two things are judged: the list could be read, and the servers
# that start a cluster together carry the same firmware on the same parts. That second line is what finds an adapter
# whose firmware is older than its twin's: storage on cables between two servers needs the same firmware on both
# ends, and an adapter whose firmware does not fit the driver can leave a new node without a network port. Nothing
# is updated here: an update changes the server and takes a restart, and gets its own task with its own question.

# The file the lists are kept in.
function Get-ChapterTwoFirmwarePath {
    return (Get-OutputPath 'HyperV-Node.firmware.json')
}

# One installed part as @{ Name; Version; Key }. The name loses what belongs to one port or one drive alone (the
# hardware address of a port, the number of a drive), so that the same part of two servers has the same name. Key is
# what two servers are compared by: Dell's own number of the part when it has one, else the name.
function ConvertTo-FirmwarePart {
    param($Entry)
    $name = ("$($Entry.Name)" -replace '\s+-\s+([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}\z', '' -replace '\ADisk \d+ ', 'Disk ').Trim()
    $id = "$(@($Entry.SoftwareId)[0])".Trim()
    $key = $name
    if ($id -and $id -ne '0') { $key = "id $id" }
    return @{ Name = $name; Version = "$($Entry.Version)".Trim(); Key = $key }
}

# The installed parts of the server behind a session, in name order. An iDRAC that does not give the whole list
# in one answer is asked part by part.
function Get-ChapterTwoFirmware {
    param($Session)
    $list = Get-IdracJson -Session $Session -Path '/redfish/v1/UpdateService/FirmwareInventory?$expand=*($levels=1)'
    $members = @($list.Members | Where-Object { $_ })
    $bare = @($members | Where-Object { -not $_.PSObject.Properties['Name'] })
    if ($bare.Count -gt 0) { $members = @(Get-OdataPaths -Links $members | ForEach-Object { Get-IdracJson -Session $Session -Path $_ }) }
    $installed = @($members | Where-Object { "$($_.Id)" -like 'Installed-*' })
    return @($installed | ForEach-Object { ConvertTo-FirmwarePart -Entry $_ } | Sort-Object { $_.Name }, { $_.Version })
}

# What the file holds: the list of each server by its service tag, as @{ Name; ReadAt; Parts }. Empty when the
# file is not there or cannot be read as what this function wrote. A newer PowerShell hands the time of the read
# on as a date and not as the text that was written: it is turned back, so that it reads the same everywhere.
function Read-ChapterTwoFirmwareFile {
    $all = @{}
    $path = Get-ChapterTwoFirmwarePath
    if (-not [System.IO.File]::Exists($path)) { return $all }
    try { $file = [System.IO.File]::ReadAllText($path) | ConvertFrom-Json -ErrorAction Stop } catch { return $all }
    foreach ($p in @($file.servers.PSObject.Properties)) {
        $parts = @($p.Value.parts | ForEach-Object { @{ Name = "$($_.name)"; Version = "$($_.version)"; Key = "$($_.key)" } })
        $at = $p.Value.readAt
        if ($at -is [DateTime]) { $at = $at.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
        $all["$($p.Name)"] = @{ Name = "$($p.Value.name)"; ReadAt = "$at"; Parts = $parts }
    }
    return $all
}

# Keeps the list of one server in the file, next to the lists of the others. The file holds no password.
function Save-ChapterTwoFirmware {
    param([string]$Tag, [string]$Name, [object[]]$Parts)
    $all = Read-ChapterTwoFirmwareFile
    $all[$Tag] = @{ Name = $Name; ReadAt = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ'); Parts = @($Parts) }
    $servers = [ordered]@{}
    foreach ($tag in @($all.Keys | Sort-Object)) {
        $rows = @($all[$tag].Parts | ForEach-Object { [ordered]@{ name = $_.Name; version = $_.Version; key = $_.Key } })
        $servers[$tag] = [ordered]@{ name = $all[$tag].Name; readAt = $all[$tag].ReadAt; parts = $rows }
    }
    $note = 'The firmware of the parts of each server, by its service tag, as its iDRAC listed it. Task 14.2 writes it. No password is in it.'
    $text = [ordered]@{ _note = $note; servers = $servers } | ConvertTo-Json -Depth 6
    [System.IO.File]::WriteAllText((Get-ChapterTwoFirmwarePath), $text, (New-Object System.Text.UTF8Encoding($false)))
}

# The versions of each part of a list, by its key: @{ key = @{ Name; Versions } }, Versions as one text.
function Get-FirmwareByKey {
    param([object[]]$Parts)
    $by = @{}
    foreach ($group in @($Parts | Group-Object { $_.Key })) {
        $versions = @($group.Group | ForEach-Object { $_.Version } | Sort-Object -Unique) -join ' and '
        $by["$($group.Name)"] = @{ Name = "$($group.Group[0].Name)"; Versions = $versions }
    }
    return $by
}

# The parts that two servers both have, with another firmware on each: as texts "part: here, there".
function Get-FirmwareDifferences {
    param([object[]]$Here, [object[]]$There, [string]$Other)
    $a = Get-FirmwareByKey -Parts $Here
    $b = Get-FirmwareByKey -Parts $There
    $both = @($a.Keys | Where-Object { $b.ContainsKey($_) } | Sort-Object { $a[$_].Name })
    $differ = @($both | Where-Object { $a[$_].Versions -ne $b[$_].Versions })
    return @($differ | ForEach-Object { "$($a[$_].Name): $($a[$_].Versions) here, $($b[$_].Versions) on $Other" })
}

# B-7: the firmware of every part was read, and is kept.
function Get-FirmwareReadLine {
    param([object[]]$Parts)
    $none = @{ Result = 'NOT CHECKED'; Found = 'the iDRAC listed no installed firmware' }
    if ($Parts.Count -eq 0) { return (Get-SettingsLine -Id 'B-7' @none -Do 'Read it on the page of the iDRAC (Maintenance, System Update).') }
    return (Get-SettingsLine -Id 'B-7' -Result 'OK' -Found "$($Parts.Count) parts, kept in the file HyperV-Node.firmware.json")
}

# How many kinds of part two lists share: the comparison is only worth its name when there is one at least.
function Get-FirmwareShared {
    param([object[]]$Here, [object[]]$There)
    $b = Get-FirmwareByKey -Parts $There
    return @((Get-FirmwareByKey -Parts $Here).Keys | Where-Object { $b.ContainsKey($_) }).Count
}

# B-8: the servers that start the cluster together carry the same firmware on the same parts. $Others: the other
# servers of the start as their rows of the parameters. One whose list is not in the file yet is NOT CHECKED, and
# so is a comparison that had nothing to compare: the list of this server is empty, or the two share no part. The
# line says when the list of the other server was read: a list that is kept is as old as its read.
function Get-FirmwareSameLine {
    param([object[]]$Parts, [object[]]$Others, [hashtable]$Kept)
    $mine = @{ Result = 'NOT CHECKED'; Found = 'the firmware of this server is not read, so nothing was compared' }
    if ($Parts.Count -eq 0) { return (Get-SettingsLine -Id 'B-8' @mine -Do 'Line B-7 says why.') }
    $unread = @($Others | Where-Object { -not $Kept.ContainsKey("$($_.serviceTag)") } | ForEach-Object { "$($_.name)" })
    $later = @{ Result = 'NOT CHECKED'; Found = "the firmware of $($unread -join ', ') is not read yet" }
    if ($unread.Count -gt 0) { return (Get-SettingsLine -Id 'B-8' @later -Do 'Choose this step for that server too; then this line is read.') }
    $differ = @($Others | ForEach-Object { Get-FirmwareDifferences -Here $Parts -There $Kept["$($_.serviceTag)"].Parts -Other "$($_.name)" })
    $names = @($Others | ForEach-Object { "$($_.name)" }) -join ', '
    $shared = @($Others | ForEach-Object { Get-FirmwareShared -Here $Parts -There $Kept["$($_.serviceTag)"].Parts } | Sort-Object)[0]
    $apart = @{ Result = 'NOT CHECKED'; Found = "this server shares no kind of part with $names by which their firmware can be compared" }
    if ($shared -eq 0) { return (Get-SettingsLine -Id 'B-8' @apart -Do 'Compare the two lists in the file HyperV-Node.firmware.json by hand.') }
    $when = @($Others | ForEach-Object { "the list of $($_.name) was read $($Kept["$($_.serviceTag)"].ReadAt)" }) -join '; '
    $same = "the $shared kind(s) of part that this server shares with $names carry the same firmware ($when)"
    if ($differ.Count -eq 0) { return (Get-SettingsLine -Id 'B-8' -Result 'OK' -Found $same) }
    $do = 'Bring both servers to the same firmware before the install: an adapter whose firmware does not fit its driver can leave a node without a port.'
    $found = "$($differ.Count) part(s) differ: $(Get-FirewallFew -Items $differ -Show 5) ($when)"
    return (Get-SettingsLine -Id 'B-8' -Result 'MISSING' -Found $found -Do $do)
}

# The lines of the firmware for the server of a sign-in: the read, the table of the parts, the file, and, for a
# cluster that starts with two servers or more, the comparison. A read that fails is NOT CHECKED with the reason.
function Get-FirmwareLines {
    param($Idrac, $File)
    try { $parts = @(Get-ChapterTwoFirmware -Session $Idrac.Session) }
    catch { return (New-ChapterTwoLineUnread -Id 'B-7' -Text $script:SettingsTexts['B-7'] -Problem $_) }
    Write-Table @($parts | ForEach-Object { [pscustomobject]@{ Part = (Get-CablesShort -Text $_.Name -Max 70); Firmware = $_.Version } })
    if ($parts.Count -gt 0) { Save-ChapterTwoFirmware -Tag "$($Idrac.Plan.serviceTag)" -Name "$($Idrac.Plan.name)" -Parts $parts }
    Get-FirmwareReadLine -Parts $parts
    $start = [int]$File.cluster.serversAtStart
    $first = @($File.servers | Where-Object { $_ } | Select-Object -First $start)
    # by the service tag, not by the number of the sign-in: the plan can have changed in another window since then
    $others = @($first | Where-Object { "$($_.serviceTag)" -ne "$($Idrac.Plan.serviceTag)" })
    if ($start -lt 2 -or $others.Count -eq $first.Count) { return }
    Get-FirmwareSameLine -Parts $parts -Others $others -Kept (Read-ChapterTwoFirmwareFile)
}
