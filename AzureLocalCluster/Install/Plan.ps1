# What the install of one server needs to know, and where it comes from: the name, the address and the network
# from the parameters file; the ports of the server from its iDRAC; the image, the address of this server that the
# iDRAC reads from, and the password of the local administrator from the person at the console. What can be
# chosen from a list is chosen from a list.

# The ports of the server as its iDRAC lists them: @{ Id; Text; Mac; Up; Speed }, by their place in the server.
function Get-InstallPorts {
    param($Session)
    $list = Get-IdracJson -Session $Session -Path "$($Session.SystemPath)/EthernetInterfaces?`$expand=*(`$levels=1)"
    $members = @($list.Members | Where-Object { $_ })
    $bare = @($members | Where-Object { -not $_.PSObject.Properties['MACAddress'] })
    if ($bare.Count -gt 0) { $members = @(Get-OdataPaths -Links $members | ForEach-Object { Get-IdracJson -Session $Session -Path $_ }) }
    return @($members | Sort-Object { "$($_.Id)" } | ForEach-Object {
            $text = "$($_.Description)" -replace '\s+Partition \d+\z', ''
            if (-not $text) { $text = "$($_.Id)" }
            @{ Id = "$($_.Id)"; Text = $text; Mac = "$($_.MACAddress)"; Up = ("$($_.LinkStatus)" -eq 'LinkUp'); Speed = [int]$_.SpeedMbps }
        })
}

# Which port of the server is cabled to the management network: chosen from the list of its ports, each with its
# link and its hardware address. The one port whose link is up is proposed.
function Read-InstallPort {
    param([object[]]$Ports)
    if ($Ports.Count -eq 0) { throw 'the iDRAC lists no network port of the server' }
    $options = @($Ports | ForEach-Object {
            $link = 'no link'
            if ($_.Up) { $link = "link up, $($_.Speed) Mbps" }
            "$($_.Text): $link, $($_.Mac)"
        })
    $up = @(0..($Ports.Count - 1) | Where-Object { $Ports[$_].Up })
    $ask = @{ Question = 'Which port of the server is cabled to the management network?'; Options = $options }
    if ($up.Count -eq 1) { $ask.Default = $up[0] }
    $pick = Read-Choice @ask
    if ($pick -lt 0) { throw 'no port was chosen' }
    return $Ports[$pick]
}

# The addresses of this server that another computer can reach.
function Get-InstallOwnAddresses {
    $all = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop | ForEach-Object { "$($_.IPAddress)" })
    return @($all | Where-Object { $_ -notlike '127.*' -and $_ -notlike '169.254.*' } | Sort-Object)
}

# From which address of this server the iDRAC reads the image: told when there is one, chosen when there are more.
function Read-InstallOwnAddress {
    param([string[]]$Addresses)
    if ($Addresses.Count -eq 0) { throw 'this server has no address that another computer can reach' }
    if ($Addresses.Count -eq 1) { return $Addresses[0] }
    $pick = Read-Choice -Question 'From which address of this server does the iDRAC read the install image?' -Options $Addresses
    if ($pick -lt 0) { throw 'no address was chosen' }
    return $Addresses[$pick]
}

# The image files that lie where an image is usually put: next to the script, in C:\Images, and in the Downloads
# folder of the person at the console.
function Get-InstallImageFiles {
    $places = @((Split-Path -Parent (Get-OutputPath 'x')), (Join-Path $env:SystemDrive 'Images'), (Join-Path $env:USERPROFILE 'Downloads'))
    $found = @()
    foreach ($place in @($places | Select-Object -Unique)) {
        if ([System.IO.Directory]::Exists($place)) { $found += @([System.IO.Directory]::GetFiles($place, '*.iso')) }
    }
    return @($found | Sort-Object -Unique)
}

# The install image: the one of the parameters file when that file is there; else chosen from the image files
# that were found, with a last line for a path that is typed.
function Read-InstallImage {
    param([string]$Saved)
    if ($Saved -and [System.IO.File]::Exists($Saved)) { return $Saved }
    if ($Saved) { Write-Line 'WARN' "The parameters name the install image $Saved, and it is not there." }
    $found = @(Get-InstallImageFiles)
    $options = @($found | ForEach-Object { "$_" }) + @('another file: its path is typed')
    $pick = Read-Choice -Question 'Which file is the install image of Azure Local?' -Options $options
    if ($pick -lt 0) { throw 'no install image was chosen' }
    if ($pick -lt $found.Count) { return "$($found[$pick])" }
    $typed = "$(Read-Answer '  The path of the install image, like C:\Images\AzureLocal.iso')".Trim().Trim('"')
    if (-not [System.IO.File]::Exists($typed)) { throw "there is no file $typed" }
    return $typed
}

# Why Azure Local would refuse this password, or '': Microsoft asks for 14 characters or more, with a small
# letter, a capital letter, a digit and another sign.
function Get-InstallSecretProblem {
    param([System.Security.SecureString]$Secret)
    $text = ConvertFrom-GuestSecret -Secret $Secret
    $short = ($text.Length -lt 14)
    $kinds = @(($text -cmatch '[A-Z]'), ($text -cmatch '[a-z]'), ($text -match '\d'), ($text -match '[^A-Za-z0-9]')) | Where-Object { $_ }
    $text = $null
    if ($short) { return 'it is shorter than 14 characters' }
    if (@($kinds).Count -lt 4) { return 'it needs all four of: capital letters, small letters, digits, other signs' }
    return ''
}

# The password of the local administrator of the new system: typed twice, not shown, not written to a log and not
# saved. It is kept for this run alone: the later tasks of the step sign in to the new system with it.
function Read-InstallPassword {
    param([string]$Name)
    Write-Explain @("The local administrator of $Name gets a password. It is typed twice.",
        'It is not shown, not logged and not saved. Keep it: the cluster is formed with it, and every',
        'server of one cluster must have the same. Azure Local wants 14 characters or more, with a capital',
        'letter, a small letter, a digit and another sign.')
    for ($try = 1; $try -le 3; $try++) {
        $one = Read-GuestSecret -Prompt '  Password (it is not shown)'
        if (-not $one -or $one.Length -eq 0) { return $null }
        $why = Get-InstallSecretProblem -Secret $one
        if ($why) { Write-Line 'WARN' "Azure Local would refuse this password: $why."; continue }
        $two = Read-GuestSecret -Prompt '  The same password again'
        if ($two -and (Test-GuestSecretSame -One $one -Other $two)) { return $one }
        Write-Line 'WARN' 'The two passwords are not the same.'
    }
    return $null
}

# The number that the system of a server gives its boot mirror: the one disk whose model says that it is the
# mirror of a boot card (DELLBOSS, DELL BOSS, NVMe Dell BOSS). -1 when the system shows no such disk, or more than one.
function Get-ChapterTwoServerBootDisk {
    param([string]$Server)
    $read = { @(Get-Disk -ErrorAction Stop | ForEach-Object { @{ Number = [int]$_.Number; Model = "$($_.FriendlyName)" } }) }
    $disks = @(Invoke-ChapterTwoOnServer -Server $Server -Script $read)
    $mirrors = @($disks | Where-Object { "$($_.Model)" -match '\A(NVMe )?DELL ?BOSS' })
    if ($mirrors.Count -ne 1) { return -1 }
    return [int]$mirrors[0].Number
}

# What the parameters file keeps of the install, as five lists by the number of the server in the plan: bootDisks
# (the number of its boot mirror), readBefore (under which name its system was read before it was switched off,
# and when), started (when an install of this wizard began on it that has not ended), done (when this wizard
# installed it) and image (from which image file: Install/ImageNote.ps1).
function Get-InstallKept {
    $file = Read-ChapterTwoParameters
    $kept = [ordered]@{}
    foreach ($list in 'bootDisks', 'readBefore', 'started', 'done', 'image', 'version') {
        $kept[$list] = [ordered]@{}
        foreach ($known in @($file.install.$list.PSObject.Properties | Where-Object { $_ })) { $kept[$list][$known.Name] = $known.Value }
    }
    return $kept
}

# Keeps what task 14.3 read of server $Index before it shut it down: that its system answered as $Name and
# carried nothing, and which disk is its boot mirror. A later run, in which that system no longer answers, has it. A
# server that left the plan meanwhile has no number, and nothing is kept of it, here and below.
function Save-InstallServerRead {
    param([string]$Index, [string]$Name, [int]$Disk)
    if (-not $Index) { return }
    $kept = Get-InstallKept
    if ($Disk -ge 0) { $kept.bootDisks["$Index"] = $Disk }
    $kept.readBefore["$Index"] = "$Name, $([DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm')) UTC"
    Save-ChapterTwoParameters -Sections ([ordered]@{ install = $kept })
}

# A time as these notes carry it (2026-12-19 15:33 UTC), or $null for a text that is none.
function ConvertTo-InstallTime {
    param([string]$Note)
    $when = [DateTime]::MinValue
    $style = [System.Globalization.DateTimeStyles]'AssumeUniversal, AdjustToUniversal'
    $text = $Note -replace ' UTC\z', ''
    if ([DateTime]::TryParseExact($text, 'yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture, $style, [ref]$when)) { return $when }
    return $null
}

# When this wizard's install on server $Index began, as a time, when that is less than a day ago; else $null. An
# older note proves nothing any more: somebody may have installed the server by hand since.
function Get-InstallServerStarted {
    param([string]$Index)
    $when = ConvertTo-InstallTime -Note "$((Get-InstallKept).started."$Index")"
    if (-not $when -or ([DateTime]::UtcNow - $when).TotalHours -ge 24 -or $when -gt [DateTime]::UtcNow.AddMinutes(5)) { return $null }
    return $when
}

# Forgets the note of a begun install on server $Index: its system answers, so a system runs there.
function Reset-InstallServerStarted {
    param([string]$Index)
    $kept = Get-InstallKept
    if (-not $kept.started.Contains("$Index")) { return }
    $kept.started.Remove("$Index")
    Save-ChapterTwoParameters -Sections ([ordered]@{ install = $kept })
}

# Notes that this wizard's install on server $Index has begun: Windows Setup reads the system image, so the old
# system is gone from the boot mirror. Until that install ends, what runs on the server is the installer, or a
# system that is half installed: nothing that carries workloads. $Image: from which image, as task 14.4 read it.
function Save-InstallServerStarted {
    param([string]$Index, $Image = $null)
    if (-not $Index) { return }
    $kept = Get-InstallKept
    Set-InstallImageKept -Kept $kept -Index $Index -Image $Image
    $kept.started["$Index"] = "$([DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm')) UTC"
    Save-ChapterTwoParameters -Sections ([ordered]@{ install = $kept })
}

# Notes that server $Index is installed now, and from which image, and forgets what was read of its old system and that an
# install began: the next time that system is read again.
function Save-InstallServerDone {
    param([string]$Index, $Image = $null)
    if (-not $Index) { return }
    $kept = Get-InstallKept
    Set-InstallImageKept -Kept $kept -Index $Index -Image $Image
    $kept.readBefore.Remove("$Index")
    $kept.started.Remove("$Index")
    $kept.done["$Index"] = "$([DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm')) UTC"
    Save-ChapterTwoParameters -Sections ([ordered]@{ install = $kept })
}

# Forgets that this wizard installed server $Index: its system did not start from the mirror of the boot card, so
# the tasks that install it are offered again the next time.
function Reset-InstallServerDone {
    param([string]$Index)
    $kept = Get-InstallKept
    if (-not $kept.done.Contains("$Index")) { return }
    $kept.done.Remove("$Index")
    Save-ChapterTwoParameters -Sections ([ordered]@{ install = $kept })
}

# Why the tasks that install the server are left out, or '': this wizard has installed it, and its new system
# answers at its address. A system that was installed and no longer answers is installed again by these tasks.
function Get-InstallDoneReason {
    param($Ctx)
    $plan = $Ctx.Idrac.Plan
    $done = Invoke-ChapterTwoAlone { "$((Get-InstallKept).done."$(Get-IdracServerNumber -Ctx $Ctx)")" }
    if (-not $done -or -not (Test-InstallAnswers -Address "$($plan.address)")) { return '' }
    return "$($plan.name) was installed by this wizard ($done), and its new system answers at $($plan.address)"
}

# The number of the boot mirror of the server that is installed. What task 14.3 read from its old system in this
# run is taken as it is. Without such a read the number is asked: a number that an earlier run kept is proposed,
# and another one can be typed, because the installer numbers the disks in its own order, and when it refused a
# disk its screen named the disk that is the mirror. The installer checks the number by the model of the disk
# before it writes anything, so a wrong number changes nothing.
function Read-InstallBootDisk {
    param($Ctx)
    if ($null -ne $Ctx.BootDisk -and [int]$Ctx.BootDisk -ge 0) { return [int]$Ctx.BootDisk }
    $kept = Invoke-ChapterTwoAlone { "$((Read-ChapterTwoParameters).install.bootDisks."$(Get-IdracServerNumber -Ctx $Ctx)")" }
    $known = 'Windows shows it with Get-Disk: the disk whose name starts with DELLBOSS.'
    if ($kept -match '\A\d+\z') { $known = "An earlier run read it as disk ${kept}: Enter takes that number." }
    Write-Explain @('The old system of the server was not asked in this run which of its disks is the boot mirror.', $known,
        'When the installer refused a disk, its screen named the disk that is the mirror: type that number. The installer',
        'checks the number before it writes anything: a disk that is not the boot mirror is refused, and nothing changes.')
    $typed = "$(Read-Answer '  The number of the boot mirror disk, the number alone, like 0')".Trim()
    if (-not $typed) { $typed = $kept }
    if ($typed -notmatch '\A\d{1,2}\z') { throw 'the number of the boot mirror disk is not known: nothing was built' }
    return [int]$typed
}

# What the parameters file says of the server that is installed: @{ Name; Tag; Address; Prefix; Gateway; Dns;
# TimeZone; Image }. Throws, with the task that asks it, when a value is not there.
function Get-InstallPlan {
    param($Ctx)
    $file = Read-ChapterTwoParameters
    $server = $Ctx.Idrac.Plan
    $plan = @{ Name = "$($server.name)"; Tag = "$($server.serviceTag)"; Address = "$($server.address)"; Prefix = [int]$file.network.prefixLength
        Gateway = "$($file.network.gateway)"; Dns = @($file.network.dnsServers | ForEach-Object { "$_" }); TimeZone = "$($file.cluster.timeZone)"
        Image = "$($file.cluster.installImage)" }
    $missing = @('Name', 'Tag', 'Address', 'Gateway', 'TimeZone' | Where-Object { -not $plan[$_] })
    if ($plan.Prefix -le 0) { $missing += 'Prefix' }
    if ($plan.Dns.Count -eq 0) { $missing += 'Dns' }
    if ($missing.Count -gt 0) { throw "the parameters file does not hold what the install needs ($($missing -join ', ')): task 9.2 asks it" }
    return $plan
}
