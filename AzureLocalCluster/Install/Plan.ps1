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
    $typed = "$(Read-Answer '  The path of the install image')".Trim().Trim('"')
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
# saved. It is kept for this run alone: the later steps of the entry sign in to the new system with it.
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

# What the parameters file says of the server that is installed: @{ Name; Tag; Address; Prefix; Gateway; Dns;
# TimeZone; Image }. Throws, with the step that asks it, when a value is not there.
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
    if ($missing.Count -gt 0) { throw "the parameters file does not hold what the install needs ($($missing -join ', ')): step 22.2 asks it" }
    return $plan
}
