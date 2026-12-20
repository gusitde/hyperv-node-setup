# Task 14.8, the drivers of the new system: what Windows found no driver for, and on which driver the network
# adapters and the Intel chipset run. A system from Microsoft's image answers without the maker's drivers, and two
# things then go wrong later: a device without a driver is a network port or a controller that is not there, and
# Azure Local takes no network adapter that runs on the driver that came with Windows (Microsoft's page on the host
# network requirements: its validation stops on one). This version of the wizard installs no driver: it names each
# device and each driver and points to the maker's page; the download and the install are done by hand, and the
# step is chosen again. The read only reads.

# The maker's page with the drivers for Azure Local, by the generation of the server.
$script:NewDriversPage = @{ Address = 'https://dell.github.io/azurestack-docs/docs/hci/supportmatrix/'
    Text = "Dell's support matrix for Azure Local (one page for the 14G, 15G, 16G and 17G servers and their drivers)" }

# The text of line V-7.
$script:NewDriverText = 'No network adapter runs on the driver that came with Windows'

# What Windows says of a device that it cannot run, by its code, in words; and the makers by the id in the device.
$script:NewDriverProblems = @{ 1 = 'it is not set up correctly'; 10 = 'it cannot start'; 18 = 'its driver must be installed again'
    28 = 'no driver is installed'; 31 = 'it does not work properly'; 39 = 'its driver is damaged or missing'
    43 = 'it stopped: it reported a problem'; 52 = 'its driver is not signed' }
$script:NewDriverMakers = @{ '8086' = 'Intel'; '14E4' = 'Broadcom'; '15B3' = 'Mellanox (NVIDIA)'; '1000' = 'Broadcom (LSI)'; '1028' = 'Dell'
    '1077' = 'QLogic (Marvell)' }

# The read, on the new system: the devices in error, the network adapters in a PCI slot, and the Intel chipset by
# the driver its devices run on.
$script:NewDriversRead = {
    $day = { param($d) if ($d) { ([datetime]$d).ToString('yyyy-MM-dd') } else { '' } }
    $bad = @(Get-PnpDevice -Status Error -ErrorAction SilentlyContinue | ForEach-Object {
            @{ Name = "$($_.FriendlyName)"; Class = "$($_.Class)"; Id = "$($_.InstanceId)"; Code = [int]$_.ConfigManagerErrorCode } })
    $signed = @(Get-CimInstance -ClassName Win32_PnPSignedDriver -ErrorAction Stop | Where-Object { "$($_.HardwareID)" -like 'PCI\*' })
    $net = @($signed | Where-Object { "$($_.DeviceClass)" -eq 'NET' } | ForEach-Object {
            @{ Name = "$($_.DeviceName)"; Provider = "$($_.DriverProviderName)"; Version = "$($_.DriverVersion)"; Date = (& $day $_.DriverDate) } })
    $intel = @($signed | Where-Object { "$($_.DeviceClass)" -eq 'SYSTEM' -and "$($_.HardwareID)" -like 'PCI\VEN_8086*' })
    $chip = @($intel | Group-Object -Property DriverProviderName, DriverVersion | ForEach-Object {
            $one = $_.Group[0]
            @{ Provider = "$($one.DriverProviderName)"; Version = "$($one.DriverVersion)"; Date = (& $day $one.DriverDate); Count = [int]$_.Count } })
    @{ Devices = $bad; Adapters = $net; Chipset = $chip }
}

# True for a driver that came with Windows itself, by the name of who gave it.
function Test-NewDriverOfWindows {
    param([string]$Provider)
    return ("$Provider".Trim() -eq 'Microsoft')
}

# What sets a missing driver right, in this version: the maker's page, by hand, and the step again.
function Get-NewDriversDo {
    $page = $script:NewDriversPage
    return "This version installs no driver. $($page.Text) names them: $($page.Address) Download and install them on the server, then choose this step again."
}

# A device in error as a row: its name, what Windows says of it, and whose it is by the id in the device. A code
# that is not a number is said as not read: no code is made up for it.
function Get-NewDeviceRow {
    param($Device)
    $name = "$($Device.Name)"
    if (-not $name) { $name = 'a device without a name' }
    $code = 0
    $known = [int]::TryParse("$($Device.Code)", [ref]$code)
    $says = "$($script:NewDriverProblems[$code])"
    if (-not $known -or -not $says) { $says = 'Windows cannot run it' }
    $shown = "code $code"
    if (-not $known) { $shown = 'its code was not read' }
    $note = ''
    if ("$($Device.Id)" -match 'VEN_([0-9A-Fa-f]{4})&DEV_([0-9A-Fa-f]{4})') {
        $maker = "$($script:NewDriverMakers[$Matches[1].ToUpperInvariant()])"
        $note = "VEN_$($Matches[1].ToUpperInvariant()) DEV_$($Matches[2].ToUpperInvariant())"
        if ($maker) { $note = "$maker, $note" }
    }
    return [pscustomobject]@{ Device = $name; Kind = 'DEVICE IN ERROR'; Driver = "$says ($shown)"; Note = $note }
}

# The rows that the task shows: every device in error, every network adapter, and the Intel chipset by driver.
function Get-NewDriverRows {
    param($Read)
    $rows = @($Read.Devices | Where-Object { $_ } | ForEach-Object { Get-NewDeviceRow -Device $_ })
    $ofWindows = 'the driver that came with Windows'
    foreach ($a in @($Read.Adapters | Where-Object { $_ })) {
        $note = ''
        if (Test-NewDriverOfWindows -Provider "$($a.Provider)") { $note = "$($ofWindows): Azure Local does not take it" }
        $rows += [pscustomobject]@{ Device = "$($a.Name)"; Kind = 'network adapter'; Driver = "$($a.Provider) $($a.Version) of $($a.Date)"; Note = $note }
    }
    foreach ($c in @($Read.Chipset | Where-Object { $_ })) {
        $note = ''
        if (Test-NewDriverOfWindows -Provider "$($c.Provider)") { $note = $ofWindows }
        $rows += [pscustomobject]@{ Device = "Intel chipset: $([int]$c.Count) device(s)"; Kind = 'chipset'
            Driver = "$($c.Provider) $($c.Version) of $($c.Date)"; Note = $note }
    }
    return $rows
}

# V-7: no network adapter runs on the driver that came with Windows. With no adapter found the line is NOT CHECKED:
# an adapter without any driver is a device in error, and line V-5 names it. An adapter that does not say who gave
# its driver is NOT CHECKED too: a driver of its maker was not seen, so the line must not read OK. With both kinds,
# the line reads MISSING and names both: no adapter is left out of it.
function Get-NewDriverLine {
    param($Read)
    $text = $script:NewDriverText
    $all = @($Read.Adapters | Where-Object { $_ })
    $none = @{ Result = 'NOT CHECKED'; Found = 'no network adapter with a driver was found in a PCI slot' }
    if ($all.Count -eq 0) { return (New-ChapterTwoLine -Id 'V-7' -Text $text @none -Do 'Read line V-5: an adapter without a driver is named there.') }
    $old = @($all | Where-Object { Test-NewDriverOfWindows -Provider "$($_.Provider)" } | ForEach-Object { "$($_.Name)" })
    $mute = @($all | Where-Object { -not "$($_.Provider)".Trim() } | ForEach-Object { "$($_.Name)" })
    $unsaid = "$($mute.Count) of $($all.Count) do not say who gave their driver: $(Get-FirewallFew -Items $mute -Show 3)"
    $inbox = "$($old.Count) of $($all.Count) on the driver of Windows itself: $(Get-FirewallFew -Items $old -Show 3)"
    if ($mute.Count -gt 0) { $inbox += "; $unsaid" }
    $fetch = "Azure Local takes no such driver. $(Get-NewDriversDo)"
    if ($old.Count -gt 0) { return (New-ChapterTwoLine -Id 'V-7' -Text $text -Result 'MISSING' -Found $inbox -Do $fetch) }
    $look = 'Read the driver of each on the server itself (Device Manager).'
    if ($mute.Count -gt 0) { return (New-ChapterTwoLine -Id 'V-7' -Text $text -Result 'NOT CHECKED' -Found $unsaid -Do $look) }
    return (New-ChapterTwoLine -Id 'V-7' -Text $text -Result 'OK' -Found "$($all.Count) adapter(s), each on the driver of its maker")
}

# The drivers of the new system, read and shown: the line V-7 is handed back, and the rows are shown as a table. A
# read that fails, or that cannot be turned into the line, gives a line that is NOT CHECKED with the reason, never
# OK: the other lines of the task stand, and the task goes on. When only the table cannot be made, a finding of the
# line stands as it is (a MISSING is never lost) and the reason is said; a line that read OK is not kept on half of
# what was read.
function Get-NewDriversLine {
    param($Server)
    $unread = { param($why) @{ Line = (New-ChapterTwoLineUnread -Id 'V-7' -Text $script:NewDriverText -Problem $why); Rows = @() } }
    try {
        $read = Invoke-ChapterTwoOnNewServer -Server $Server -Script $script:NewDriversRead
        $line = Get-NewDriverLine -Read $read
    }
    catch { return (& $unread $_) }
    try { return @{ Line = $line; Rows = @(Get-NewDriverRows -Read $read) } }
    catch {
        if ("$($line.Result)" -eq 'OK') { return (& $unread $_) }
        $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
        Write-Line 'WARN' "The table of the drivers could not be made ($why): line V-7 stands as it was read."
        return @{ Line = $line; Rows = @() }
    }
}

# The drivers report as a page: the lines about drivers (V-5 and V-7), every row of the table, the maker's page.
function Get-NewDriversPageHtml {
    param($Server, $Lines, $Rows)
    $note = "Where the drivers are: $($script:NewDriversPage.Text), $($script:NewDriversPage.Address) This version of the wizard installs no "
    $note += 'driver: download them there, install them on the server by hand, and choose step 14 again. The page is then written anew.'
    $part = @{ Title = 'The drivers of the new system'; Note = $note; Lines = @($Lines); Rows = @($Rows) }
    $meta = "Read on $((Get-Date).ToString('yyyy-MM-dd HH:mm')) by Setup-HyperVNode $script:ScriptVersion, as $(Get-CurrentAccount). The server: "
    $meta += "$($Server.Name), service tag $($Server.Tag), installed $($Server.Installed) UTC. Nothing was changed."
    return (Get-ReportPageHtml -Page @{ Kind = 'DRIVERS REPORT'; Title = "The drivers of $($Server.Name)"; Meta = $meta } -Parts @($part))
}

# Writes the drivers report, HyperV-Node.drivers-<server>.html next to the script, for the person who fetches the
# drivers. A page that cannot be named, built or written is said as a warning, and the lines of the task stand as
# they are. Returns its path, or ''.
function Write-NewDriversPage {
    param($Server, $Lines, $Rows)
    try {
        $name = Get-ServerReportName -File 'drivers' -Names @("$($Server.Name)", "$($Server.Tag)")
        $path = Write-ReportPage -Name $name -Html (Get-NewDriversPageHtml -Server $Server -Lines $Lines -Rows $Rows)
    }
    catch { Write-Line 'WARN' "The drivers report could not be written: $((("$($_.Exception.Message)" -split "`r?`n")[0]).Trim())"; return '' }
    Write-Line 'OK' "The drivers report is in $path"
    return $path
}
