# The stand-in for the install of a server through its iDRAC (tasks 14.3 to 14.5 of chapter 2): the pages of the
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
        Server = @{ Served = [long]65536; Reached = [long]65535; Requests = [long]2; Refused = [long]0; LastRefused = ''; Signs = @(); Probed = [long]0 }
        Reaches = $true; ProbeRefusal = ''; ProbeTaken = $false
        Opened = 0; Closed = 0; Allowed = @(); Built = 0; BuildFails = $false; Stage = @{}; Label = ''; Source = ''; File = ''
        Minute = 0; ReadsFrom = 1; SignAt = 3; SignHost = 'AZN-01'; Answers = $true; Screens = 0; BootDisk = 5; RulesClosed = @()
        ForcedOff = $true; Inside = [System.Collections.Generic.List[string]]::new(); InsideShutsDown = $true; InsideSays = ''; InsideBreaks = $false }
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
    if ($what -eq 'VirtualMedia.InsertMedia' -and "$($Body.Image)" -like '*/probe.iso') { return (Get-HVInstallProbe -Image "$($Body.Image)") }
    if ($what -eq 'ComputerSystem.Reset' -and "$($Body.ResetType)" -eq 'On') { $global:HVIdrac.Power = 'On' }
    if ($what -eq 'ComputerSystem.Reset' -and "$($Body.ResetType)" -eq 'GracefulShutdown' -and $w.ShutsDown) { $global:HVIdrac.Power = 'Off' }
    if ($what -eq 'ComputerSystem.Reset' -and "$($Body.ResetType)" -eq 'ForceOff' -and $w.ForcedOff) { $global:HVIdrac.Power = 'Off' }
    if ($what -eq 'VirtualMedia.InsertMedia') { $w.Media = @{ Inserted = $true; Image = "$($Body.Image)" } }
    if ($what -eq 'VirtualMedia.EjectMedia') { $w.Media = @{ Inserted = $false; Image = '' } }
    return $answer
}

# The iDRAC is offered the probe of the run (a file that is not there): it reaches the server of the image (Probed)
# and refuses the file as a real iDRAC does (RAC0720); it refuses the offer at once without asking the server
# (ProbeRefusal, as for virtual media without its licence); it takes the offer without asking the server
# (ProbeTaken: the drive then holds the probe); or it does not reach the server and gives no answer in time.
function global:Get-HVInstallProbe {
    param([string]$Image)
    $w = $global:HVInstall
    $answer = @{ Status = 204; Json = $null; Location = ''; Token = ''; Text = '' }
    if ($w.ProbeTaken) { $w.Media = @{ Inserted = $true; Image = $Image }; return $answer }
    if ($w.Reaches -and -not $w.ProbeRefusal) { $w.Server.Probed++ }
    $answer.Status = 0
    $answer.Text = 'Timeout: The operation has timed out'
    if (-not $w.Reaches -and -not $w.ProbeRefusal) { return $answer }
    $info = [pscustomobject]@{ MessageId = 'IDRAC.2.9.RAC0720'; Message = 'Unable to locate the ISO or IMG image file in the network share.' }
    if ($w.ProbeRefusal) { $info = [pscustomobject]@{ MessageId = 'IDRAC.2.9.LIC501'; Message = "$($w.ProbeRefusal)" } }
    $answer.Status = 400
    $answer.Text = ''
    $answer.Json = [pscustomobject]@{ error = [pscustomobject]@{ '@Message.ExtendedInfo' = @($info) } }
    return $answer
}

# What the iDRAC answers to one request of the install: the virtual drive and the ports are its own pages, a
# change goes to the function above, and everything else is answered by the stand-in of tasks 14.1 and 14.2.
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
# new system calls. What the iDRAC read when it was given the image, before the start, is in Served from the
# beginning and stays there.
function global:Step-HVInstallMinute {
    $w = $global:HVInstall
    $w.Minute++
    if ($w.ReadsFrom -gt 0 -and $w.Minute -ge $w.ReadsFrom) {
        $w.Server.Requests = [long](40 * $w.Minute)
        $w.Server.Served = [long](65536 + 1GB * $w.Minute)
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
    foreach ($file in 'top\autounattend.xml', 'pe\azl-pick.cmd', 'pe\winpeshl.ini', "$scripts\SetupComplete.cmd", "$scripts\azl-first.ps1") {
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
    Mock Get-InstallImageFacts { [ordered]@{ file = (Split-Path -Leaf $Path); bytes = [long]7516192768; sha256 = 'AB' * 32 } }
    Mock Get-InstallOwnAddresses { @($global:HVInstall.Own) }
    Mock Get-ChapterTwoServerBootDisk { [int]$global:HVInstall.BootDisk }
    Mock Test-InstallAnswers { [bool]$global:HVInstall.Answers }
    # The server refuses with InsideSays (it is not shut down then), and a session that breaks (InsideBreaks) breaks
    # after Windows was told: the power decides.
    Mock Stop-ChapterTwoServerInside {
        $w = $global:HVInstall
        $w.Inside.Add("$Server|$Tag")
        if ($w.InsideShutsDown -and -not $w.InsideSays) { $global:HVIdrac.Power = 'Off' }
        if ($w.InsideBreaks) { throw 'The WinRM client cannot complete the operation within the time specified.' }
        return "$($w.InsideSays)"
    }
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
        @{ Server = $w.Server; Port = 47311; Rule = 'rule of the test'; Url = "$base/media.iso"; Alive = "$base/alive"; Probe = "$base/probe.iso" }
    }
    Mock Close-ChapterTwoMediaServer { $global:HVInstall.Closed++ }
    Mock Close-ChapterTwoMediaRule { $global:HVInstall.RulesClosed += [int]$Port }
    Mock Get-WindowsImage { @() }
    Mock Build-ChapterTwoInstallImage { New-HVInstallImage -Iso $Iso -Stage $Stage -Out $Out -Label $Label }
}

# The script of task 14.3 that shuts Windows down from inside, as a copy whose call of shutdown.exe is replaced by a
# stand-in: it counts the call in HVShutCalled and ends with the exit code in HVShutExit. The real script would shut
# down the computer of the test, so the copy is run only when it calls nothing but its two reads (Get-CimInstance,
# Where-Object) and the one method it uses (Trim), names no type but [string] (a type can turn text into a script
# block that runs), and uses no variable but its own (a path such as function: or alias: can put a command in the
# place of a read); a copy that uses anything else throws: nothing is run.
function global:ConvertTo-HVShutStub {
    param([string]$Text)
    $call = "& shutdown.exe /s /f /t 10 /d p:4:1 /c 'HyperV-Node-Setup, task 14.3: the server is installed anew' 2>&1"
    if (-not $Text.Contains($call)) { throw 'test guard: the call of shutdown.exe was not found: nothing is run' }
    $copy = $Text.Replace($call, '$global:HVShutCalled++; $global:LASTEXITCODE = $global:HVShutExit; ''the stand-in''')
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($copy, [ref]$null, [ref]$null)
    $commands = @($ast.FindAll({ param($a) $a.GetType().Name -eq 'CommandAst' }, $true) | ForEach-Object { "command $($_.GetCommandName())" })
    $member = { param($a) $a.GetType().Name -like '*InvokeMemberExpressionAst' }
    $methods = @($ast.FindAll($member, $true) | ForEach-Object { "method $($_.Static) $($_.Member)" })
    $typed = { param($a) $a.GetType().Name -in 'TypeConstraintAst', 'AttributeAst', 'TypeExpressionAst' }
    $types = @($ast.FindAll($typed, $true) | ForEach-Object { "type $($_.TypeName.FullName)" })
    $vars = @($ast.FindAll({ param($a) $a.GetType().Name -eq 'VariableExpressionAst' }, $true) | ForEach-Object { "variable $($_.VariablePath.UserPath)" })
    $allowed = @('command Get-CimInstance', 'command Where-Object', 'method False Trim', 'type string')
    $own = '_', 'Tag', 'seen', 'vms', 'guid', 'list', 'said', 'LASTEXITCODE', 'global:LASTEXITCODE', 'global:HVShutCalled', 'global:HVShutExit'
    $allowed += @($own | ForEach-Object { "variable $_" })
    $odd = @(($commands + $methods + $types + $vars) | Where-Object { $_ -notin $allowed })
    if ($odd.Count -gt 0) { throw "test guard: the copy calls more than its reads ($($odd -join '; ')): nothing is run" }
    return [scriptblock]::Create($copy)
}

# The read of one disk, for a test that runs the script of the boot mirror: it answers from the sample file of the
# disk that the script selected, as the tool of the installer would, and says that there is no such disk otherwise.
$global:HVPickDetail = @('@echo off', 'setlocal', 'set N=',
    'for /f "usebackq tokens=3" %%n in ("%TEMP%\azl-d.txt") do if not defined N set N=%%n',
    'if exist "%TEMP%\sample-%N%.txt" (type "%TEMP%\sample-%N%.txt") else (echo The disk you specified is not valid.)', '') -join "`r`n"

# The script of the boot mirror with the commands of the installer replaced, so that a test can run it under the
# real cmd.exe: the read of a disk answers from a sample, the clean only shows its script, Windows Setup is a line
# of text, and the wait at the end ends the script. A command that is left unreplaced throws: nothing is run.
function global:ConvertTo-HVPickStub {
    param([string]$Text, [switch]$CleanFails)
    $clean = 'type %TEMP%\azl-p.txt'
    if ($CleanFails) { $clean = 'type %TEMP%\azl-p.txt & type "%TEMP%\no-such-file" 2>nul' }
    $pairs = @(@("`r`nwpeinit`r`n", "`r`nrem the start of the installer`r`n"), @('diskpart /s %TEMP%\azl-d.txt', 'call "%TEMP%\detail.cmd"'),
        @('diskpart /s %TEMP%\azl-p.txt', $clean), @('%SYSTEMDRIVE%\setup.exe', 'echo SETUP-STARTED'), @('> nul ping -n 30 127.0.0.1', 'exit /b 0'))
    foreach ($pair in $pairs) {
        if (-not $Text.Contains($pair[0])) { throw "test guard: the stand-in for '$($pair[0])' did not apply: nothing is run" }
        $Text = $Text.Replace($pair[0], $pair[1])
    }
    if ($Text -match '(?i)diskpart|setup\.exe|wpeinit|ping ') { throw 'test guard: a command of the installer is left in the script: nothing is run' }
    return $Text
}

# Runs the script of the boot mirror for disk $Disk under the real cmd.exe, in a folder of its own, with nothing
# on its search path. $Samples: what the read of a disk shows, by the number of the disk. Returns what it printed.
function global:Invoke-HVPickScript {
    param([int]$Disk, [hashtable]$Samples, [switch]$CleanFails)
    $dir = & $global:RealJoinPath -Path (Get-HVFolder) -ChildPath ('pick-' + [guid]::NewGuid().ToString('N'))
    $null = [System.IO.Directory]::CreateDirectory("$dir\nothing")
    $ascii = [System.Text.Encoding]::ASCII
    foreach ($n in @($Samples.Keys)) { [System.IO.File]::WriteAllText("$dir\sample-$n.txt", ("$($Samples[$n])" -replace "`r?`n", "`r`n"), $ascii) }
    [System.IO.File]::WriteAllText("$dir\detail.cmd", $global:HVPickDetail, $ascii)
    [System.IO.File]::WriteAllText("$dir\pick.cmd", (ConvertTo-HVPickStub -Text (Get-InstallPickText -Disk $Disk) -CleanFails:$CleanFails), $ascii)
    $start = New-Object System.Diagnostics.ProcessStartInfo
    $start.FileName = "$env:SystemRoot\System32\cmd.exe"
    $start.Arguments = "/d /c `"$dir\pick.cmd`""
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    $start.CreateNoWindow = $true
    $start.EnvironmentVariables.Clear()
    $world = @{ SystemRoot = $env:SystemRoot; ComSpec = $start.FileName; TEMP = $dir; TMP = $dir; PATH = "$dir\nothing"; PATHEXT = '.COM;.EXE;.BAT;.CMD' }
    foreach ($name in @($world.Keys)) { $start.EnvironmentVariables[$name] = "$($world[$name])" }
    $run = [System.Diagnostics.Process]::Start($start)
    $read = $run.StandardOutput.ReadToEndAsync()
    if (-not $run.WaitForExit(30000)) { $run.Kill(); throw 'test guard: the script of the boot mirror did not end' }
    return "$($read.Result)"
}
