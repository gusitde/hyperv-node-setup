# The boot card of a Dell server and the drive that the system is installed on. The card is a BOSS (Boot Optimized
# Storage Solution): it holds two M.2 drives and makes one virtual disk of them, apart from the data drives. That
# virtual disk must be a mirror (RAID 1) of both drives, and whole, before a system is installed on it: a card can
# also hold one drive alone (RAID 0), or two drives that are no virtual disk at all, and a mirror can run on one
# drive after the other failed. None of that is seen from Windows, which shows one disk in every case.
# The iDRAC shows the card as a storage controller that calls itself BOSS, whatever its kind: BOSS-S1 (servers
# from 2018 on, two SATA drives), BOSS-S2, BOSS-N1 (two NVMe drives) and the ones after them. The wizard keeps no
# list of kinds: a card that calls itself BOSS is one. It is read here (Raid/Read.ps1 of the wizard) and never
# changed.

# The boot cards of the server: every storage controller whose model or name holds the word BOSS, each with its
# drives and its virtual disk.
function Get-ChapterTwoBootCards {
    param($Session)
    $list = Get-IdracJson -Session $Session -Path "$($Session.SystemPath)/Storage"
    $cards = @()
    foreach ($path in @(Get-OdataPaths -Links $list.Members)) {
        $page = Get-IdracJson -Session $Session -Path $path
        $first = @($page.StorageControllers) | Select-Object -First 1
        if ("$($first.Model) $($page.Name)" -notmatch '\bBOSS\b') { continue }
        $cards += (Read-RaidController -Session $Session -Path $path)
    }
    return $cards
}

# A size in bytes as whole GB, as the maker of a drive counts them (1 GB = 1000 MB).
function Get-BootSizeText {
    param([int64]$Bytes)
    return "$([int][math]::Round($Bytes / 1e9)) GB"
}

# One drive of a card that is not as it must be, in words: which drive, and what the iDRAC says of it.
function Get-BootDriveText {
    param($Disk)
    $text = "drive $(("$($Disk.Id)" -split ':')[0]) ($($Disk.Model)): health $($Disk.Health)"
    if ($Disk.Predicted) { $text += ', its failure is predicted' }
    return $text
}

# B-5: one boot card, with two drives that are healthy.
function Get-BootCardLine {
    param([object[]]$Cards)
    $none = 'the iDRAC shows no boot card: no storage controller of the server calls itself BOSS'
    $noneDo = 'This wizard installs only onto the mirror of a boot card. Without one, the system drive is yours to build.'
    if ($Cards.Count -eq 0) { return (Get-SettingsLine -Id 'B-5' -Result 'MISSING' -Found $none -Do $noneDo) }
    $names = @($Cards | ForEach-Object { "$($_.Model) ($($_.Id))" }) -join ', '
    $many = @{ Result = 'NOT CHECKED'; Found = "the server has $($Cards.Count) boot cards ($names): which one holds the system is not told here" }
    if ($Cards.Count -gt 1) { return (Get-SettingsLine -Id 'B-5' @many -Do 'Leave one card in the server, or build the system drive yourself.') }
    $card = $Cards[0]
    $disks = @($card.Disks)
    $what = "$($card.Model), firmware $($card.Firmware)"
    $few = @{ Result = 'MISSING'; Found = "$what holds $($disks.Count) drive(s): a mirror needs two" }
    if ($disks.Count -ne 2) { return (Get-SettingsLine -Id 'B-5' @few -Do 'Put two M.2 drives of the same size into the card.') }
    $bad = @($disks | Where-Object { $_.Health -ne 'OK' -or $_.Predicted } | ForEach-Object { Get-BootDriveText -Disk $_ })
    $ill = @{ Result = 'MISSING'; Found = "$($what): $($bad -join '; ')" }
    if ($bad.Count -gt 0) { return (Get-SettingsLine -Id 'B-5' @ill -Do 'Replace that drive and let the card rebuild the mirror before the install.') }
    $sizes = @($disks | ForEach-Object { Get-BootSizeText -Bytes $_.Bytes } | Select-Object -Unique) -join ' and '
    $models = @($disks | ForEach-Object { $_.Model } | Select-Object -Unique) -join ', '
    return (Get-SettingsLine -Id 'B-5' -Result 'OK' -Found "$what, with 2 healthy drives of $sizes ($models)")
}

# What is wrong with the virtual disk of a card as the drive of a system, as @{ Found; Do }, or $null when it is a
# whole mirror of two drives. A state that the iDRAC does not name is judged by the health it names.
function Get-BootMirrorProblem {
    param($Volume)
    $make = 'Make one RAID 1 virtual disk of both drives of the card (System Setup, Device Settings, the BOSS card).'
    $alone = "it is no mirror ($($Volume.Level)): one drive holds the system alone, and its failure takes the server down"
    if ("$($Volume.Level)" -notin 'RAID1', 'Mirrored') { return @{ Found = $alone; Do = "$make That deletes what is on the card." } }
    if (@($Volume.Drives).Count -ne 2) { return @{ Found = "it is made of $(@($Volume.Drives).Count) drive(s), not of two"; Do = $make } }
    $state = "$($Volume.Raid)"
    if (-not $state -and "$($Volume.Health)" -ne 'OK') { $state = "of health $($Volume.Health)" }
    if (-not $state -or $state -eq 'Online') { return $null }
    $found = "it is $state, not whole"
    if (@($Volume.Running).Count -gt 0) { $found += " ($(@($Volume.Running) -join ', '))" }
    return @{ Found = $found; Do = 'Replace the drive that failed, or wait for the rebuild to end: then choose this entry again.' }
}

# B-6: the virtual disk of the card is a mirror (RAID 1) of both drives, and online.
function Get-BootMirrorLine {
    param([object[]]$Cards)
    $noCard = @{ Result = 'NOT CHECKED'; Found = 'there is not one boot card to read it from' }
    if ($Cards.Count -ne 1) { return (Get-SettingsLine -Id 'B-6' @noCard -Do 'Line B-5 says why.') }
    $volumes = @($Cards[0].Volumes)
    $none = @{ Result = 'MISSING'; Found = 'the card holds no virtual disk: its drives are no mirror, and Windows would see them as two disks' }
    $make = 'Make one RAID 1 virtual disk of both drives of the card (System Setup, Device Settings, the BOSS card).'
    if ($volumes.Count -eq 0) { return (Get-SettingsLine -Id 'B-6' @none -Do $make) }
    $v = $volumes[0]
    $what = "$($v.Name): $("$($v.Level)" -replace '\ARAID(\d)', 'RAID $1') of $(@($v.Drives).Count) drive(s), $(Get-BootSizeText -Bytes $v.Bytes)"
    $problem = Get-BootMirrorProblem -Volume $v
    if ($problem) { return (Get-SettingsLine -Id 'B-6' -Result 'MISSING' -Found "$what; $($problem.Found)" -Do $problem.Do) }
    return (Get-SettingsLine -Id 'B-6' -Result 'OK' -Found "$what, online")
}
