# The record of the RAID drives that were deleted here: HyperV-Node.raid.json, next to the script.
# It keeps what each deleted drive was, with every disk of it as it was then. A disk that was not
# in good health in a deleted drive is not offered for a new RAID drive, also when it reads healthy
# again later: a disk that fell out of a RAID drive once is not to carry the next one. It is known
# by its serial number; where the iDRAC names none, by its controller and bay (a new disk in that
# bay is then left out too, until its entry is taken out of the record).

function Get-RaidRecordPath {
    return (Get-OutputPath -Name 'HyperV-Node.raid.json')
}

# Reads the record. Returns @{ Error; Deleted }: Error says why a record that is there could not be
# read (no RAID drive is made then, so that no left-out disk slips in).
function Read-RaidRecord {
    $path = Get-RaidRecordPath
    $out = @{ Error = ''; Deleted = @() }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $out }
    try { $read = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
    catch { $out.Error = "the record $path cannot be read ($(("$($_.Exception.Message)" -split "`r?`n")[0]))"; return $out }
    $out.Deleted = @($read.Deleted | Where-Object { $_ })
    return $out
}

# The key under which a disk is left out: its serial number, or its controller and bay where the
# iDRAC names no serial number.
function Get-RaidDiskKey {
    param([string]$Serial, [string]$Controller, $Bay)
    if ("$Serial".Trim()) { return "serial $("$Serial".Trim())" }
    return "bay $Controller $Bay"
}

# The disks the record leaves out, as key -> why: every disk of a deleted drive that was not in
# good health in it (its health not OK, or not Online in the drive).
function Get-RaidLeftOut {
    param($Record)
    $out = @{}
    foreach ($drive in @($Record.Deleted)) {
        foreach ($d in @($drive.Disks | Where-Object { $_ -and ("$($_.Health)" -ne 'OK' -or "$($_.Raid)" -ne 'Online') })) {
            $key = Get-RaidDiskKey -Serial "$($d.Serial)" -Controller "$($drive.Controller)" -Bay $d.Bay
            $out[$key] = "left out: it was $($d.Health), $($d.Raid) in RAID drive $($drive.Number) '$($drive.Name)', deleted here $($drive.At)"
        }
    }
    return $out
}

# Why the record leaves a disk out, or ''.
function Get-RaidLeftOutWhy {
    param($Disk, [hashtable]$LeftOut)
    $key = Get-RaidDiskKey -Serial $Disk.Serial -Controller $Disk.Controller -Bay $Disk.Bay
    if ($LeftOut.ContainsKey($key)) { return $LeftOut[$key] }
    return ''
}

# One disk as the record keeps it.
function ConvertTo-RaidRecordDisk {
    param($Disk)
    return [ordered]@{ Bay = $Disk.Bay; Serial = $Disk.Serial; Model = $Disk.Model; Bytes = $Disk.Bytes; Health = $Disk.Health; Raid = $Disk.Raid }
}

# Adds a deleted RAID drive to the record: what it was, and every disk of it as it was. Returns the
# bays of its disks that are left out from now on.
function Add-RaidRecordDeleted {
    param($Volume, [object[]]$Disks)
    $record = Read-RaidRecord
    if ($record.Error) { throw $record.Error }
    $entry = [ordered]@{ At = (Get-TimeStamp); Controller = $Volume.Controller; Number = $Volume.Number; Name = $Volume.Name; Level = $Volume.Level
        Bytes = $Volume.Bytes; Health = $Volume.Health; Raid = $Volume.Raid; Disks = @($Disks | ForEach-Object { ConvertTo-RaidRecordDisk $_ }) }
    $note = 'Written by Setup-HyperVNode.ps1: the RAID drives deleted here. A disk that was not OK and Online in one of them is not offered ' +
        'for a new RAID drive. After such a disk was replaced by a new one, take the entry of its deleted drive out.'
    $all = [ordered]@{ _note = $note; Deleted = @($record.Deleted) + @($entry) }
    $all | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Get-RaidRecordPath) -Encoding UTF8 -ErrorAction Stop
    return @($Disks | Where-Object { $_.Health -ne 'OK' -or $_.Raid -ne 'Online' } | ForEach-Object { $_.Bay })
}
