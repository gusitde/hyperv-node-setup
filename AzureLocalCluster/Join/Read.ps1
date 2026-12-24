# What task 18.2 reads to compare the server that joins with a node of the cluster. One script runs on both: on the node with the
# account that runs the wizard, on the new server as its local administrator (NewSystem/Remote.ps1), for that server is in no
# domain yet. What else is needed is read by functions that are there already. Everything here reads. A part that cannot be read
# leaves the others standing, and is kept with its reason: its lines then read NOT CHECKED, never OK.

# The read, on a node and on the new server: its Windows and when it was installed, its ports, its DNS and time servers, its data
# drives, its size, and whether the other one ($To) takes a connection from here on the ports 445 (files) and 5985 (remote
# management). An address that Windows gave itself (169.254) is none. The disk that the server started from is no data drive, nor
# is a drive on a bus that no data drive is on. The time servers are the ones that are in use: the list of a computer that takes
# its time from its domain says nothing, its source does. TimeAt: their addresses, for one side can name a server by its name and
# the other one by its address. Version: the first three parts of the version of Azure Local, from the file that Microsoft's image
# puts on the server and Microsoft's update of the system writes again; '' when the file is not there.
$script:JoinRead = {
    param([string]$To)
    $open = { param($port)
        $client = New-Object System.Net.Sockets.TcpClient
        try { $client.BeginConnect($To, $port, $null, $null).AsyncWaitHandle.WaitOne(3000) -and $client.Connected }
        catch { $false }
        finally { $client.Close() } }
    $held = @{}
    foreach ($ip in @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop | Where-Object { "$($_.IPAddress)" -notlike '169.254.*' })) {
        $held["$($ip.InterfaceAlias)"] = @($held["$($ip.InterfaceAlias)"] | Where-Object { $_ }) + @("$($ip.IPAddress)")
    }
    $out = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric)
    $port = { param($a) @{ Name = "$($a.Name)"; Kind = "$($a.InterfaceDescription)"; Up = ("$($a.Status)" -eq 'Up'); Speed = [long]$a.Speed
            Vlan = [int]$a.VlanID; Addresses = @($held["$($a.Name)"] | Where-Object { $_ })
            Route = (@($out | ForEach-Object { $_.InterfaceIndex }) -contains $a.InterfaceIndex) } }
    $dns = @()
    if ($out.Count -gt 0) { $dns = @(Get-DnsClientServerAddress -InterfaceIndex $out[0].InterfaceIndex -AddressFamily IPv4 -ErrorAction Stop) }
    $time = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\Parameters' -ErrorAction Stop
    $clocks = @()
    if ("$($time.Type)" -in 'NTP', 'AllSync') { $clocks = @("$($time.NtpServer)" -split '\s+' | ForEach-Object { ($_ -split ',')[0] }) }
    $source = ("$(& w32tm.exe /query /source 2>&1 | Out-String)".Trim() -split ',')[0].Trim()
    if ($source -match '\A[A-Za-z0-9][A-Za-z0-9.-]*\z') { $clocks += $source }
    $clocks = @($clocks | Where-Object { $_ } | Select-Object -Unique)
    $at = @($clocks | ForEach-Object { try { [System.Net.Dns]::GetHostAddresses("$_") | ForEach-Object { "$_" } } catch { $null = $_ } })
    $start = @(Get-Disk -ErrorAction Stop | Where-Object { $_.IsBoot -or $_.IsSystem } | ForEach-Object { "$($_.Number)" })
    $drives = @(Get-PhysicalDisk -ErrorAction Stop | Where-Object { "$($_.BusType)" -in 'SAS', 'SATA', 'NVMe', 'SCM', 'RAID' -and
            $start -notcontains "$($_.DeviceId)" -and "$($_.FriendlyName)" -notmatch '\A(NVMe )?DELL ?BOSS|Virtual' })
    $drive = { param($d) @{ Kind = "$($d.MediaType) $([int]($d.Size / 1GB)) GB"; Health = "$($d.HealthStatus)"; CanPool = [bool]$d.CanPool } }
    $windows = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
    $version = ''
    $recipe = "$env:SystemDrive\ImageComposition\VSRInfo.json"
    try { $version = "$((Get-Content -LiteralPath $recipe -Raw -ErrorAction Stop | ConvertFrom-Json).SolutionVersion)" } catch { $version = '' }
    $system = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $chips = @(Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop | ForEach-Object { $_.NumberOfCores })
    @{ Build = "$($windows.CurrentBuild).$($windows.UBR)"; Installed = $system.InstallDate.ToUniversalTime().ToString('yyyy-MM-dd HH:mm')
        Version = $version; Ports = @(Get-NetAdapter -Physical -ErrorAction Stop | Sort-Object Name | ForEach-Object { & $port $_ })
        Dns = @($dns | ForEach-Object { $_.ServerAddresses }); Time = $clocks; TimeAt = @($at | Select-Object -Unique)
        Drives = @($drives | ForEach-Object { & $drive $_ })
        MemoryGB = [int]((Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop).TotalPhysicalMemory / 1GB)
        Cores = [int]($chips | Measure-Object -Sum).Sum; Files = (& $open 445); Remote = (& $open 5985) }
}

# The servers of the parameters file that are no node of the cluster yet, in their order. A node whose service tag the cluster does not
# say is known by its name.
function Get-JoinServers {
    param($Cluster)
    $nodes = @($Cluster.Base.Nodes)
    $tags = @($nodes | ForEach-Object { "$($_.Serial)" } | Where-Object { $_ })
    $names = @($nodes | Where-Object { -not "$($_.Serial)" } | ForEach-Object { "$($_.Name)" })
    $servers = @((Read-ChapterTwoParameters).servers | Where-Object { $_ } | Sort-Object { [int]$_.order })
    return @($servers | Where-Object { $tags -notcontains "$($_.serviceTag)" -and $names -notcontains "$($_.name)" })
}

# True when a note of step 14 is of the system that runs: the time of the note ($At) against the time at which the system says that it
# was installed. Windows can say that time wrong by the hours of its time zone, so a day is left on both sides. -Since: the note is
# of something that comes after the install, however long after it.
function Test-JoinNote {
    param([string]$At, [string]$Installed, [switch]$Since)
    $noted = ConvertTo-InstallTime -Note $At
    $made = ConvertTo-InstallTime -Note $Installed
    if (-not $noted -or -not $made) { return $false }
    $hours = ($noted - $made).TotalHours
    return ($hours -ge -24 -and ($Since -or $hours -le 24))
}

# The image that a server was installed from, as step 14 noted it, or $null when nobody knows it. $Installed: when its system was
# installed, as the system says. A note of another day is not of this system: somebody has installed the server since.
function Get-JoinImage {
    param([string]$Index, [string]$Installed = '')
    $note = Get-InstallImageNote -Index $Index
    if (-not $note -or -not $Installed -or (Test-JoinNote -At "$($note.at)" -Installed $Installed)) { return $note }
    return $null
}

# The notes of step 14 that say of which version both sides are: @{ Chosen; Server; Node; Of }. Chosen: the version that a person chose
# when the server was registered (task 14.9), '' when it is not noted. Server and Node: the images. Node is that of the first node, by
# its place in the parameters, whose image is known; Of names it. The node that was read says when its system was installed.
function Get-JoinNotes {
    param($Join)
    $index = "$($Join.Plan.order)"
    $made = "$($Join.Seen.Installed)"
    $notes = @{ Chosen = ''; Server = (Get-JoinImage -Index $index -Installed $made); Node = $null; Of = 'a node of the cluster' }
    $chosen = Get-InstallVersionNote -Index $index
    if ($chosen -and (Test-JoinNote -At "$($chosen.at)" -Installed $made -Since)) { $notes.Chosen = "$($chosen.version)" }
    foreach ($node in @($Join.Cluster.Base.Nodes)) {
        $server = @((Read-ChapterTwoParameters).servers | Where-Object { $_ -and "$($_.serviceTag)" -and "$($_.serviceTag)" -eq "$($node.Serial)" })[0]
        $when = ''
        if ("$($node.Name)" -eq $Join.On) { $when = "$($Join.Node.Installed)" }
        $notes.Node = Get-JoinImage -Index "$($server.order)" -Installed $when
        if ($notes.Node) { $notes.Of = "$($node.Name)"; break }
    }
    return $notes
}

# Whether an old cluster still has the server, as @{ Why; Sure }. Why is '' when it is no old node, or one that step 14 has cleared.
# Sure: false when nobody can say it, for the old cluster or a service tag could not be read (Guard/Old.ps1).
function Get-JoinOld {
    param($Join)
    $tag = "$($Join.Plan.serviceTag)"
    $release = Get-GuardRelease -Tag $tag
    if ($release.State -eq 'cleared') { return @{ Why = ''; Sure = $true } }
    if ($release) { return @{ Why = "it is the old node $($release.Name): step 17 has released it, and step 14 has not cleared it yet"; Sure = $true } }
    $ask = @{ Tag = $tag; Who = "$($Join.Plan.name) (service tag $tag)"; Formed = "task 18.1 read $($Join.Cluster.Name)"; Doubt = $false }
    foreach ($old in @(Get-GuardOldClusters -Formed)) {
        $why = Get-GuardNodeStop -Ask $ask -Old $old
        if ($why) { return @{ Why = $why; Sure = (-not $ask.Doubt) } }
    }
    return @{ Why = ''; Sure = $true }
}

# The machine of the server in Azure, or $null when Azure does not list it. This window is signed in to Azure for it when it is not.
function Get-JoinMachine {
    param($Join)
    $null = Open-FormAzure -Place $Join.Place
    return (Get-FormMachine -Place $Join.Place -Name "$($Join.Plan.name)")
}

# The addresses that the plan keeps for the services of the cluster: @{ First; Last; All }.
function Get-JoinServices {
    $plan = Get-FormDeployPlan
    if (-not $plan.First -or -not $plan.Last) { throw 'the parameters file names no addresses for the services of the cluster' }
    return @{ First = $plan.First; Last = $plan.Last; All = @(Get-FormServiceAddresses -Plan $plan) }
}

# Everything that task 18.2 compares: @{ Cluster; Plan; Place; On; Who; Seen; Marks; Node; Notes; Old; Machine; Account; Services;
# Problems }. On: the name of the node that is read. Seen and Marks are of the new server: without them there is nothing to
# compare, and the task fails. Account: the directory knows a computer of its name.
function Get-JoinFacts {
    param($Ctx, $Plan)
    $cluster = $Ctx.Cluster
    $join = @{ Cluster = $cluster; Plan = $Plan; Place = (Get-FormPlace); On = ("$($cluster.Node)" -split '\.')[0]; Problems = @{} }
    $join.Who = Open-FormServer -Ctx $Ctx -Server $Plan
    $join.Seen = Invoke-ChapterTwoOnNewServer -Server $join.Who -Script $script:JoinRead -Arguments @("$($join.On).$($cluster.Base.Domain)")
    $join.Marks = Invoke-ChapterTwoOnNewServer -Server $join.Who -Script $script:NewDrivesRead
    $parts = [ordered]@{ Node = { Invoke-ChapterTwoOnServer -Server "$($cluster.Node)" -Script $script:JoinRead -Arguments @("$($Plan.address)") }
        Notes = { Get-JoinNotes -Join $join }; Old = { Get-JoinOld -Join $join }; Machine = { Get-JoinMachine -Join $join }
        Account = { Test-ChapterTwoComputerThere -Name "$($Plan.name)" }; Services = { Get-JoinServices } }
    foreach ($part in @($parts.Keys)) {
        try { $join[$part] = & $parts[$part] }
        catch { $join[$part] = $null; $join.Problems[$part] = Get-GuardProblem -Problem $_ }
    }
    return $join
}
