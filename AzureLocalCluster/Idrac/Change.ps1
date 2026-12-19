# What step 14 changes on a server through its iDRAC, and no other part of chapter 2 does: the power of the
# server, the virtual drive that the iDRAC offers it, and the one start from that drive. Each is one request to the
# iDRAC, sent through the sign-in of task 14.1 and only after the question of its task was answered. The calls are
# the ones that are proven on a Dell server with an iDRAC 9. A request that the iDRAC refuses throws, with what
# the iDRAC said.

# Sends one request that changes something, and throws when the iDRAC does not take it. $What says what was
# asked, for the sentence of the failure.
function Send-ChapterTwoIdracChange {
    param($Session, [string]$Method, [string]$Path, $Body, [string]$What)
    $answer = Invoke-IdracRequest -Session $Session -Method $Method -Path $Path -Body $Body
    if ([int]$answer.Status -in 200, 202, 204) { return $answer }
    throw "the iDRAC did not $What ($(Get-IdracSaid -Answer $answer))"
}

# The power of the server now: On or Off, as its iDRAC says it.
function Get-ChapterTwoServerPower {
    param($Session)
    return "$((Get-IdracJson -Session $Session -Path $Session.SystemPath).PowerState)"
}

# Changes the power of the server: GracefulShutdown asks its system to shut down, On starts it, ForceOff switches
# it off without asking its system. ForceOff is for one case alone: an install of this wizard began on the server
# within the last day and has not ended, so what runs there is the installer or a system that is half installed.
# Task 14.3 uses it there, after its own question, and nowhere else.
function Set-ChapterTwoServerPower {
    param($Session, [ValidateSet('On', 'GracefulShutdown', 'ForceOff')][string]$Kind)
    $path = "$($Session.SystemPath)/Actions/ComputerSystem.Reset"
    $null = Send-ChapterTwoIdracChange -Session $Session -Method 'POST' -Path $path -Body @{ ResetType = $Kind } -What "change the power of the server ($Kind)"
}

# Waits until the server has the power that is meant, or the time is up. Returns the power it has at the end.
function Wait-ChapterTwoServerPower {
    param($Session, [string]$Want, [int]$Tries = 60, [int]$Seconds = 10)
    $now = ''
    for ($try = 1; $try -le $Tries; $try++) {
        $now = Get-ChapterTwoServerPower -Session $Session
        if ($now -eq $Want) { return $now }
        if ($try -lt $Tries) { Start-Sleep -Seconds $Seconds }
    }
    return $now
}

# The virtual drive of the iDRAC: @{ Inserted; Image }.
function Get-ChapterTwoMedia {
    param($Session)
    $drive = Get-IdracJson -Session $Session -Path "$($Session.ManagerPath)/VirtualMedia/CD"
    return @{ Inserted = [bool]$drive.Inserted; Image = "$($drive.Image)" }
}

# Offers an image to the server as a virtual drive: the iDRAC reads it from the address that is given. $Seconds:
# how long its answer is waited for, when that is longer than for other requests. An iDRAC that cannot reach the
# address answers only after about two minutes.
function Mount-ChapterTwoMedia {
    param($Session, [string]$Url, [int]$Seconds = 0)
    $path = "$($Session.ManagerPath)/VirtualMedia/CD/Actions/VirtualMedia.InsertMedia"
    $body = @{ Image = $Url; Inserted = $true; WriteProtected = $true }
    $use = $Session
    if ($Seconds -gt 0) { $use = $Session.Clone(); $use.TimeoutMs = 1000 * $Seconds }
    $null = Send-ChapterTwoIdracChange -Session $use -Method 'POST' -Path $path -Body $body -What 'take the image as its virtual drive'
}

# Takes the image out of the virtual drive. An empty drive is left as it is.
function Dismount-ChapterTwoMedia {
    param($Session)
    if (-not (Get-ChapterTwoMedia -Session $Session).Inserted) { return }
    $path = "$($Session.ManagerPath)/VirtualMedia/CD/Actions/VirtualMedia.EjectMedia"
    $null = Send-ChapterTwoIdracChange -Session $Session -Method 'POST' -Path $path -Body @{} -What 'give the image back'
}

# Where the server starts from at its next start: the virtual drive, once (VCD-DVD), or as it always does
# (Normal). On a Dell server the general setting of Redfish for a start from a CD does not reach the virtual
# drive: the iDRAC's own setting does.
function Set-ChapterTwoBootOnce {
    param($Session, [ValidateSet('VCD-DVD', 'Normal')][string]$From)
    $once = @{ 'VCD-DVD' = 'Enabled'; Normal = 'Disabled' }[$From]
    $name = ("$($Session.ManagerPath)" -split '/')[-1]
    $path = "$($Session.ManagerPath)/Oem/Dell/DellAttributes/$name"
    $body = @{ Attributes = @{ 'ServerBoot.1.FirstBootDevice' = $From; 'ServerBoot.1.BootOnce' = $once } }
    $null = Send-ChapterTwoIdracChange -Session $Session -Method 'PATCH' -Path $path -Body $body -What "set the next start of the server ($From)"
}

# Takes a picture of the screen of the server and writes it as a PNG file. Returns $true when a picture came.
# Windows Setup has no remote access: the picture is the one way to see what it shows.
function Save-ChapterTwoScreen {
    param($Session, [string]$Path)
    $ask = "$($Session.ManagerPath)/Oem/Dell/DellLCService/Actions/DellLCService.ExportServerScreenShot"
    $answer = Invoke-IdracRequest -Session $Session -Method 'POST' -Path $ask -Body @{ FileType = 'ServerScreenShot' }
    $picture = "$($answer.Json.ServerScreenShotFile)"
    if ([int]$answer.Status -notin 200, 202 -or -not $picture) { return $false }
    [System.IO.File]::WriteAllBytes($Path, [Convert]::FromBase64String($picture))
    return $true
}
