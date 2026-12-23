# Task 14.8 for real: the new system is read, and judged in lines that are OK, MISSING or NOT CHECKED. A server
# that answers is not yet a server that is right: an install on a data drive answers too. The lines are what
# Microsoft's page asks of a machine before it is registered, and what servers in the field got wrong: the system
# started from the mirror of the boot card; it is the system of the image, installed now; every data drive is
# empty and can be pooled, and no other disk holds a volume; the start script of Microsoft's image has run, so
# the server can be registered; no device of the server is without its driver; the management port carries the
# address of the plan; no network adapter runs on the driver that came with Windows (NewSystem/Drivers.ps1, which
# also shows every device in error and the drivers of the network adapters and of the Intel chipset, and writes
# them as the drivers report next to the script). The task reads the server and changes nothing on it.

# The read, on the new system. A disk that another system lends to this one (iSCSI, Fibre Channel) is no data drive of the
# server, as in task 14.7: what is on it is not judged.
$script:NewVerifyRead = {
    $lent = 'iSCSI', 'Fibre Channel'
    $start = Get-Disk -ErrorAction Stop | Where-Object { $_.IsBoot } | Select-Object -First 1
    $others = @(Get-Disk -ErrorAction Stop | Where-Object { -not $_.IsBoot -and -not $_.IsSystem -and "$($_.PartitionStyle)" -ne 'RAW' })
    $others = @($others | Where-Object { "$($_.BusType)" -notin (@('USB', 'File Backed Virtual', 'Virtual') + $lent) })
    $data = @(Get-PhysicalDisk -ErrorAction Stop | Where-Object { "$($_.FriendlyName)" -notmatch '\A(NVMe )?DELL ?BOSS|Virtual' })
    $data = @($data | Where-Object { "$($_.BusType)" -notin (@('USB') + $lent) })
    $key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment\EdgeArcBootstrapSetup'
    $ready = Get-ItemProperty -LiteralPath $key -ErrorAction SilentlyContinue
    $command = Get-Command -Name Invoke-AzStackHciArcInitialization -ErrorAction SilentlyContinue
    $broken = @(Get-PnpDevice -Status Error -ErrorAction SilentlyContinue | ForEach-Object { "$($_.FriendlyName)" })
    $addresses = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { "$($_.AddressState)" -eq 'Preferred' })
    $system = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
    @{ StartModel = "$($start.FriendlyName)"; StartNumber = "$($start.Number)"; Others = @($others | ForEach-Object { [int]$_.Number })
        Data = $data.Count; CanPool = @($data | Where-Object { $_.CanPool }).Count; Ready = ([int]$ready.InstallCompleted -eq 1)
        Command = "$($command.Source)"; Broken = $broken; Addresses = @($addresses | ForEach-Object { "$($_.IPAddress)" })
        Build = "$($system.CurrentBuildNumber).$($system.UBR)"; Edition = "$($system.ProductName)" }
}

# The task, from its texts in the data file. It asks nothing.
function New-ChapterTwoRealStep14x8 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-NewSystemLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-NewVerifyStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FirewallStep -Step $s }
    return (New-FlowStep @step)
}

# One line: OK with what was found, or MISSING with what was found instead and with what sets it right.
function Get-NewVerifyLine {
    param([string]$Id, [string]$Text, [bool]$Ok, [string]$Found, [string]$Bad = '', [string]$Do = '')
    if ($Ok) { return (New-ChapterTwoLine -Id $Id -Text $Text -Result 'OK' -Found $Found) }
    if (-not $Bad) { $Bad = $Found }
    return (New-ChapterTwoLine -Id $Id -Text $Text -Result 'MISSING' -Found $Bad -Do $Do)
}

# The lines of the disks: V-1 the start disk, V-2 the data drives, V-3 no other volume.
function Get-NewVerifyDiskLines {
    param($Read)
    $clear = 'Task 14.7 clears the data drives.'
    $again = 'The install is no longer noted as done: choose this step again, and it installs the server again.'
    $one = @{ Id = 'V-1'; Text = 'The system started from the mirror of the boot card'; Found = "disk $($Read.StartNumber), $($Read.StartModel)"; Do = $again }
    $one.Ok = "$($Read.StartModel)" -match '\A(NVMe )?DELL ?BOSS'
    $two = @{ Id = 'V-2'; Text = 'Every data drive is empty and can be pooled'; Found = "$($Read.CanPool) of $($Read.Data) drive(s) can be pooled" }
    $two += @{ Do = $clear; Ok = ([int]$Read.Data -gt 0 -and [int]$Read.CanPool -eq [int]$Read.Data) }
    $three = @{ Id = 'V-3'; Text = 'No other disk holds a volume'; Found = 'none'; Bad = "disk $(@($Read.Others) -join ', ')"; Do = $clear }
    $three.Ok = @($Read.Others).Count -eq 0
    return @($one, $two, $three | ForEach-Object { Get-NewVerifyLine @_ })
}

# The lines of the system: V-4 it is ready to be registered, V-5 every device has its driver, V-6 the address.
function Get-NewVerifySystemLines {
    param($Read, [string]$Address)
    $four = @{ Id = 'V-4'; Text = 'The start script of the image has run: the server can be registered'; Found = "build $($Read.Build)" }
    $four += @{ Ok = ($Read.Ready -and [bool]"$($Read.Command)"); Bad = 'it has not run, or not to its end' }
    $four.Do = 'Restart the server once and choose this step again; C:\Windows\Temp\azl-first.log on it says more.'
    $five = @{ Id = 'V-5'; Text = 'Every device of the server has its driver'; Found = 'none is in error'; Ok = (@($Read.Broken).Count -eq 0) }
    $five += @{ Bad = "$(@($Read.Broken).Count) in error: $(Get-FirewallFew -Items @($Read.Broken) -Show 3)" }
    $five.Do = Get-NewDriversDo
    $six = @{ Id = 'V-6'; Text = 'The management port carries the address of the plan'; Found = $Address; Ok = (@($Read.Addresses) -contains $Address) }
    $six += @{ Bad = "its addresses: $(@($Read.Addresses) -join ', ')"; Do = 'Task 9.2 names the address; step 14 sets it at the install.' }
    return @($four, $five, $six | ForEach-Object { Get-NewVerifyLine @_ })
}

# The work of the task: the new system is opened and proven, read once, and judged line by line.
function Invoke-NewVerifyStep {
    param($Ctx, $Step)
    $server = Open-ChapterTwoNewServer -Ctx $Ctx
    Write-Line 'INFO' "The new system of $($server.Name) is read (service tag $($server.Tag), installed $($server.Installed) UTC)."
    $read = Invoke-ChapterTwoOnNewServer -Server $server -Script $script:NewVerifyRead
    $drivers = Get-NewDriversLine -Server $server
    $Step.Data.Lines = @(Get-NewVerifyDiskLines -Read $read) + @(Get-NewVerifySystemLines -Read $read -Address "$($server.Address)") + @($drivers.Line)
    # a system that started from another disk than the mirror is installed again: the tasks that install the server
    # are left out while the wizard notes it as installed and it answers, so that note is dropped here
    $wrong = @($Step.Data.Lines | Where-Object { "$($_.Id)" -eq 'V-1' -and "$($_.Result)" -ne 'OK' })
    if ($wrong.Count -gt 0) { Invoke-ChapterTwoAlone { Reset-InstallServerDone -Index (Get-IdracServerNumber -Ctx $Ctx) } }
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    if (@($drivers.Rows).Count -gt 0) { Write-Table @($drivers.Rows) }
    $missing = @($Step.Data.Lines | Where-Object { "$($_.Id)" -in 'V-5', 'V-7' -and "$($_.Result)" -eq 'MISSING' })
    if ($missing.Count -gt 0) { Write-Line 'INFO' "The drivers for this server: $($script:NewDriversPage.Text), $($script:NewDriversPage.Address)" }
    $about = @($Step.Data.Lines | Where-Object { "$($_.Id)" -in 'V-5', 'V-7' })
    Show-ReportPages -Paths @(Write-NewDriversPage -Server $server -Lines $about -Rows @($drivers.Rows))
}
