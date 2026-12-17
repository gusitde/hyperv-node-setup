# The stand-in for the install of a server through its iDRAC (steps 27.3 to 27.5 of chapter 2): the pages of the
# iDRAC that the install reads, what the iDRAC does when a change is sent to it, the server that hands out the
# image, the builder of the image, and the clock. No test reaches a real iDRAC, opens a port, builds an image or
# waits: each of these is replaced. Fictional names only. ASCII only.

# The world of one install: an iDRAC whose server shuts down when asked, four ports of which one has a link, one
# address of this server, a new system that reads the image from the first minute and calls in the third.
function global:Set-HVInstall {
    $ports = @()
    foreach ($n in 1..4) {
        $port = @{ Id = "NIC.Integrated.1-$n-1"; Description = "Integrated NIC 1 Port $n Partition 1"; LinkStatus = 'LinkDown'; SpeedMbps = 0 }
        $port.MACAddress = "02:00:00:00:01:A$n"
        $ports += $port
    }
    $ports[2].LinkStatus = 'LinkUp'
    $ports[2].SpeedMbps = 1000
    $global:HVInstall = @{ Sent = [System.Collections.Generic.List[string]]::new(); Media = @{ Inserted = $false; Image = '' }; Ports = $ports
        ShutsDown = $true; Refuses = ''; Own = @('10.10.50.5'); Typed = @('Pass-word-of-the-test-1', 'Pass-word-of-the-test-1'); TypedAt = 0
        Server = @{ Served = [long]0; Reached = [long]0; Requests = [long]0; Refused = [long]0; LastRefused = ''; Signs = @() }
        Opened = 0; Closed = 0; Allowed = @(); Built = 0; BuildFails = $false; Stage = @{}; Label = ''; Source = ''; File = ''
        Minute = 0; ReadsFrom = 1; SignAt = 3; SignHost = 'AZN-01'; Answers = $true; Screens = 0 }
}

# What the iDRAC does with one change, and what it answers. The power, the virtual drive and the next start are
# kept; a change that the test says the iDRAC refuses is answered with 400.
function global:Set-HVInstallChange {
    param([string]$Method, [string]$Path, $Body)
    $w = $global:HVInstall
    $what = ($Path -split '/')[-1]
    $answer = @{ Status = 204; Json = $null; Location = ''; Token = ''; Text = '' }
    if ($what -eq 'DellLCService.ExportServerScreenShot') {
        $w.Screens++
        $answer.Status = 200
        $answer.Json = [pscustomobject]@{ ServerScreenShotFile = [Convert]::ToBase64String([byte[]](137, 80, 78, 71)) }
        return $answer
    }
    $said = "$($Body.ResetType)$($Body.Image)$($Body.Attributes.'ServerBoot.1.FirstBootDevice')"
    $w.Sent.Add(("$Method $what $said").Trim())
    if ($w.Refuses -and $what -like "*$($w.Refuses)*") { $answer.Status = 400; $answer.Text = 'the iDRAC of the test refuses this'; return $answer }
    if ($what -eq 'ComputerSystem.Reset' -and "$($Body.ResetType)" -eq 'On') { $global:HVIdrac.Power = 'On' }
    if ($what -eq 'ComputerSystem.Reset' -and "$($Body.ResetType)" -ne 'On' -and $w.ShutsDown) { $global:HVIdrac.Power = 'Off' }
    if ($what -eq 'VirtualMedia.InsertMedia') { $w.Media = @{ Inserted = $true; Image = "$($Body.Image)" } }
    if ($what -eq 'VirtualMedia.EjectMedia') { $w.Media = @{ Inserted = $false; Image = '' } }
    return $answer
}

# What the iDRAC answers to one request of the install: the virtual drive and the ports are its own pages, a
# change goes to the function above, and everything else is answered by the stand-in of steps 27.1 and 27.2.
function global:Get-HVInstallAnswer {
    param($Session, [string]$Method, [string]$Path, $Body)
    $w = $global:HVInstall
    $read = "$Method" -in '', 'GET'
    $own = $null
    if ($read -and $Path -like '*/VirtualMedia/CD') { $own = @{ Inserted = $w.Media.Inserted; Image = $w.Media.Image } }
    if ($read -and $Path -like '*/EthernetInterfaces?*') { $own = @{ Members = @($w.Ports) } }
    if ($own -and $Session.Token) {
        $global:HVIdrac.Asked.Add("GET $Path")
        return @{ Status = 200; Json = ($own | ConvertTo-Json -Depth 8 | ConvertFrom-Json); Location = ''; Token = ''; Text = '' }
    }
    $signIn = "$Path" -like '*/SessionService/Sessions*'
    if ($read -or $signIn -or -not $Session.Token) { return (Get-HVIdracAnswer -Session $Session -Method $Method -Path $Path -Body $Body) }
    $global:HVIdrac.Asked.Add("$Method $Path")
    return (Set-HVInstallChange -Method $Method -Path $Path -Body $Body)
}

# One minute of the watch passes: the server has read more of the image, and in the minute that the test names the
# new system calls.
function global:Step-HVInstallMinute {
    $w = $global:HVInstall
    $w.Minute++
    if ($w.ReadsFrom -gt 0 -and $w.Minute -ge $w.ReadsFrom) {
        $w.Server.Requests = [long](40 * $w.Minute)
        $w.Server.Served = [long](1GB * $w.Minute)
        $w.Server.Reached = [long]([math]::Min(7516192768, 2GB * $w.Minute))
    }
    if ($w.SignAt -gt 0 -and $w.Minute -eq $w.SignAt) { $w.Server.Signs = @("10.10.50.11 ?host=$($w.SignHost)&ip=10.10.50.11") }
}

# The builder of the image: it keeps the texts that were staged, writes a small file in place of the image, and
# says that seven gigabytes were written.
function global:New-HVInstallImage {
    param([string]$Iso, [string]$Stage, [string]$Out, [string]$Label)
    $w = $global:HVInstall
    if ($w.BuildFails) { throw 'the image has no start file for an unattended install (X:\efi\microsoft\boot\efisys_noprompt.bin)' }
    $w.Built++
    $w.Label = $Label
    $w.Source = $Iso
    $scripts = 'oem\$OEM$\$$\Setup\Scripts'
    foreach ($file in 'top\autounattend.xml', 'top\azl\pick.cmd', "$scripts\SetupComplete.cmd", "$scripts\azl-first.ps1") {
        $w.Stage[(Split-Path -Leaf $file)] = [System.IO.File]::ReadAllText((& $global:RealJoinPath -Path $Stage -ChildPath $file))
    }
    [System.IO.File]::WriteAllText($Out, 'the image of the test')
    return [long]7516192768
}

# The mocks: the iDRAC takes changes, the image is not built, no port is opened, nothing waits, and the password
# is typed by the test.
function global:Install-HVInstallMocks {
    Mock Invoke-IdracRequest { Get-HVInstallAnswer -Session $Session -Method $Method -Path $Path -Body $Body }
    Mock Get-InstallImageFiles { @('C:\Images\azl-example.iso') }
    Mock Get-InstallOwnAddresses { @($global:HVInstall.Own) }
    Mock Test-InstallAnswers { [bool]$global:HVInstall.Answers }
    Mock Start-Sleep { if ([int]$Seconds -eq 60) { Step-HVInstallMinute } }
    Mock Read-GuestSecret {
        $w = $global:HVInstall
        $text = "$(@($w.Typed)[$w.TypedAt])"
        $w.TypedAt++
        if (-not $text) { return $null }
        ConvertTo-SecureString -String $text -AsPlainText -Force
    }
    Install-HVInstallFileMocks
}

# The mocks of what the install writes and opens on this server: its folder, the server for the image, the image.
function global:Install-HVInstallFileMocks {
    Mock Get-ChapterTwoInstallFolder {
        $top = & $global:RealJoinPath -Path (Get-HVFolder) -ChildPath 'HyperV-Node.install'
        $folder = & $global:RealJoinPath -Path $top -ChildPath $Tag
        $null = [System.IO.Directory]::CreateDirectory($folder)
        $folder
    }
    Mock Open-ChapterTwoMediaServer {
        $w = $global:HVInstall
        $w.Opened++
        $w.Allowed = @($Allowed)
        $w.File = $File
        $base = "http://${Address}:47311/word-of-the-run"
        @{ Server = $w.Server; Port = 47311; Rule = 'rule of the test'; Url = "$base/media.iso"; Alive = "$base/alive" }
    }
    Mock Close-ChapterTwoMediaServer { $global:HVInstall.Closed++ }
    Mock Build-ChapterTwoInstallImage { New-HVInstallImage -Iso $Iso -Stage $Stage -Out $Out -Label $Label }
}
