# Task 7.7 for real: the other requirements of the work, on this server, that are no right. It reads and changes
# nothing: that the tools of the work are there (task 7.1 installs them); that this server reaches every node of the
# old cluster on the port of remote management (5985), the iDRAC of every server of the plan on its port (443 unless
# the plan names another), and the addresses of Microsoft's list for the region that can be tried by address and
# port (behind a proxy none: task 13.4 reads the way through it); that its clock agrees with the first time server
# of the plan that answers; and that the install image of the plan is there, is named as Microsoft's deployment
# media and is big enough for one. What is not known yet (the old cluster before task 7.6, the plan before step 9)
# leaves its line NOT CHECKED with the task that names it, never OK and never MISSING, and the task reads on.

$script:OtherTexts = [ordered]@{ 'OR-1' = 'The tools of the work are on this server'
    'OR-2' = 'This server reaches every node of the old cluster'
    'OR-3' = 'This server reaches the iDRAC of every server of the plan'
    'OR-4' = 'This server reaches the addresses of Azure'
    'OR-5' = 'The clock of this server agrees with the time servers'
    'OR-6' = 'The install image is there, named as Microsoft''s deployment media' }

# The most that the clock of this server may differ from a time server, in seconds: Kerberos refuses five minutes.
$script:OtherClockSeconds = 60

# The task, from its texts in the data file. It asks nothing.
function New-ChapterTwoRealStep7x7 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Action = { param($c, $s) Invoke-OtherStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FirewallStep -Step $s }
    return (New-FlowStep @step)
}

# One line with its result.
function Get-OtherLine {
    param([string]$Id, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $script:OtherTexts[$Id] -Result $Result -Found $Found -Do $Do)
}

# A line that cannot be judged yet, because a step before names what it reads.
function Get-OtherNotYetLine {
    param([string]$Id, [string]$Found, [string]$Do)
    return (Get-OtherLine -Id $Id -Result 'NOT CHECKED' -Found $Found -Do $Do)
}

# OR-1: the tools of the work, as task 7.1 reads them.
function Get-OtherToolsLine {
    try { $state = @(Get-ChapterTwoToolState) }
    catch { return (New-ChapterTwoLineUnread -Id 'OR-1' -Text $script:OtherTexts['OR-1'] -Problem $_) }
    $missing = @($state | Where-Object { $_.State -eq 'missing' } | ForEach-Object { "$($_.Tool.Name)" })
    $unread = @($state | Where-Object { $_.State -notin 'there', 'missing' } | ForEach-Object { "$($_.Tool.Name)" })
    $do = 'Task 7.1 installs them, after its own question.'
    if ($missing.Count -gt 0) { return (Get-OtherLine -Id 'OR-1' -Result 'MISSING' -Found "not there: $($missing -join ', ')" -Do $do) }
    $quiet = "Windows did not say: $($unread -join ', ')"
    if ($unread.Count -gt 0) { return (Get-OtherLine -Id 'OR-1' -Result 'NOT CHECKED' -Found $quiet -Do 'Read it again.') }
    return (Get-OtherLine -Id 'OR-1' -Result 'OK' -Found "$($state.Count) of $($state.Count) tools are there")
}

# A line on targets that must answer on their port from this server: OK when all do, MISSING with the ones that do
# not. $Targets: @{ Name; Port; Label }. $Counted: the words after "n of n" (nodes answer on port 5985, ...).
function Get-OtherReachLine {
    param([string]$Id, [object[]]$Targets, [string]$Counted, [string]$Do, [string]$Tail = '')
    try { $said = Get-ChapterTwoReachable -Server '' -Targets @($Targets | ForEach-Object { @{ Name = $_.Name; Port = $_.Port } }) }
    catch { return (New-ChapterTwoLineUnread -Id $Id -Text $script:OtherTexts[$Id] -Problem $_) }
    $closed = @($Targets | Where-Object { "$($said["$($_.Name):$($_.Port)"])" -ne 'ok' } |
            ForEach-Object { "$($_.Label) ($($said["$($_.Name):$($_.Port)"]))" })
    $all = @($Targets).Count
    if ($closed.Count -eq 0) { return (Get-OtherLine -Id $Id -Result 'OK' -Found "$all of $all $Counted$Tail") }
    return (Get-OtherLine -Id $Id -Result 'MISSING' -Found "$($closed.Count) of $all do not answer: $($closed -join '; ')$Tail" -Do $Do)
}

# OR-2: every node of the old cluster that task 7.6 named, read through the node it named, on port 5985. A node that
# answers as another cluster leaves the line NOT CHECKED: the nodes of the named cluster were not read.
function Get-OtherNodesLine {
    param($File)
    $name = "$($File.oldCluster.name)"
    if (-not $name) { return (Get-OtherNotYetLine -Id 'OR-2' -Found 'the old cluster is not named yet' -Do 'Task 7.6 asks which cluster is the old one.') }
    try { $cluster = Get-ChapterTwoDrainCluster -Node "$($File.oldCluster.node)" }
    catch { return (New-ChapterTwoLineUnread -Id 'OR-2' -Text $script:OtherTexts['OR-2'] -Problem $_) }
    $other = "$($File.oldCluster.node) is a node of the cluster $($cluster.Name) now, not of $name"
    $again = 'Task 7.6 names the old cluster again.'
    if ("$($cluster.Name)" -ne ($name -split '\.')[0]) { return (Get-OtherLine -Id 'OR-2' -Result 'NOT CHECKED' -Found $other -Do $again) }
    $targets = @($cluster.Nodes | ForEach-Object { @{ Name = "$($_.Name)"; Port = 5985; Label = "$($_.Name), $("$($_.State)".ToLower())" } })
    $do = "Open port 5985 from this server to them, and start a node that is down."
    return (Get-OtherReachLine -Id 'OR-2' -Targets $targets -Counted "node(s) of $name answer on port 5985" -Do $do)
}

# OR-3: the iDRAC of every server of the plan, on port 443.
function Get-OtherIdracLine {
    param($File)
    $servers = @($File.servers | Where-Object { "$($_.idrac)" })
    if ($servers.Count -eq 0) { return (Get-OtherNotYetLine -Id 'OR-3' -Found 'the plan names no server yet' -Do 'Step 9 names the servers and their iDRACs.') }
    $bad = @($servers | Where-Object { -not (ConvertTo-IdracPlace -Text "$($_.idrac)") } | ForEach-Object { "$($_.name) ('$($_.idrac)')" })
    $odd = "the plan names no address of an iDRAC that can be used for $($bad -join ', ')"
    if ($bad.Count -gt 0) { return (Get-OtherLine -Id 'OR-3' -Result 'NOT CHECKED' -Found $odd -Do 'Task 9.2 asks it again.') }
    $targets = @($servers | ForEach-Object {
            $place = ConvertTo-IdracPlace -Text "$($_.idrac)"
            @{ Name = $place.Address; Port = $place.Port; Label = "the iDRAC of $($_.name) at $($place.Address):$($place.Port)" } })
    $do = 'Let this server reach them on their port: every task of step 14 works through the iDRAC.'
    return (Get-OtherReachLine -Id 'OR-3' -Targets $targets -Counted 'iDRAC(s) answer on their port' -Do $do)
}

# OR-4: the addresses of Microsoft's list for the region that can be tried by name, from this server.
function Get-OtherAzureLine {
    try { $proxy = Get-ChapterTwoProxyState -Server '' }
    catch { return (New-ChapterTwoLineUnread -Id 'OR-4' -Text $script:OtherTexts['OR-4'] -Problem $_) }
    $how = "the proxy $($proxy.Proxy)"
    if ("$($proxy.Script)") { $how = "a proxy that a script chooses ($($proxy.Script))" }
    $through = "this server goes out through $($how): the list is tried on a direct way only"
    $viaProxy = [bool]("$($proxy.Proxy)" -or "$($proxy.Script)")
    if ($viaProxy) { return (Get-OtherLine -Id 'OR-4' -Result 'NOT CHECKED' -Found $through -Do 'Task 13.4 reads the way through the proxy.') }
    $lists = Get-ChapterTwoEndpoints
    $all = @($lists.RegionRows | ForEach-Object { ConvertTo-FirewallTarget -Row $_ })
    $targets = @($all | Where-Object { $_.Kind -eq 'tcp' } | ForEach-Object { @{ Name = $_.Name; Port = $_.Port; Label = "$($_.Name):$($_.Port)" } })
    $counted = "addresses of Microsoft's list for $($lists.Region.Text) answer on their port (the list of $($lists.Region.Updated))"
    $tail = ''
    if ($all.Count -gt $targets.Count) { $tail = "; $($all.Count - $targets.Count) row(s) of it are not tried by address and port: task 13.4 names them" }
    return (Get-OtherReachLine -Id 'OR-4' -Targets $targets -Counted $counted -Do 'Allow them in the firewall for this server.' -Tail $tail)
}

# OR-6 when Windows does not find the image: it says so also for a folder that this account cannot read and for a
# share that is not there. MISSING only when the folder of the image is read and does not hold it; else NOT CHECKED.
function Get-OtherImageGone {
    param([string]$Path)
    try { $null = Get-ChildItem -LiteralPath (Split-Path -Parent $Path) -ErrorAction Stop }
    catch {
        $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
        $found = "$Path was not found, and its folder cannot be read by this account: $why"
        return (Get-OtherLine -Id 'OR-6' -Result 'NOT CHECKED' -Found $found -Do 'Name a place in step 9 that this account can read.')
    }
    return (Get-OtherLine -Id 'OR-6' -Result 'MISSING' -Found "$Path is not there" -Do 'Put the image there, or name another in step 9.')
}

# OR-5: the clock of this server against the first time server of the plan that answers.
function Get-OtherClockLine {
    param($File)
    $named = @($File.network.timeServers | Where-Object { $_ } | ForEach-Object { "$_" })
    if ($named.Count -eq 0) { return (Get-OtherNotYetLine -Id 'OR-5' -Found 'the plan names no time server yet' -Do 'Step 9 names the time servers.') }
    foreach ($server in $named) {
        $offset = Get-ChapterTwoClockOffset -Server $server
        if ($null -eq $offset) { continue }
        $off = "the clock of this server is $([math]::Round([math]::Abs($offset), 1)) s off $server"
        if ([math]::Abs($offset) -le $script:OtherClockSeconds) { return (Get-OtherLine -Id 'OR-5' -Result 'OK' -Found $off) }
        $do = "Set the time source of this server: w32tm /config /manualpeerlist:$server /syncfromflags:manual /update, then w32tm /resync /force."
        return (Get-OtherLine -Id 'OR-5' -Result 'MISSING' -Found $off -Do $do)
    }
    return (Get-OtherLine -Id 'OR-5' -Result 'NOT CHECKED' -Found "no time server answered: $($named -join ', ')" -Do 'Read it again; task 9.3 reads them too.')
}

# OR-6: the install image of the plan: there, of the size of a system image, and named as Microsoft names its
# deployment media (AzureLocal..., with the build of the lifecycle manager, LCM). An image under another name may
# be right: the wizard cannot tell its version then, and the line is NOT CHECKED, never MISSING.
function Get-OtherImageLine {
    param($File)
    $path = "$($File.cluster.installImage)"
    if (-not $path) { return (Get-OtherNotYetLine -Id 'OR-6' -Found 'the plan names no install image yet' -Do 'Step 9 names the install image.') }
    try { $item = Get-Item -LiteralPath $path -ErrorAction Stop }
    catch [System.Management.Automation.ItemNotFoundException] { return (Get-OtherImageGone -Path $path) }
    catch { return (New-ChapterTwoLineUnread -Id 'OR-6' -Text $script:OtherTexts['OR-6'] -Problem $_) }
    $size = "$([math]::Round([double]$item.Length / 1GB, 1)) GB"
    $small = "$path holds $($size): too little for a system image"
    if ([double]$item.Length -lt 4GB) { return (Get-OtherLine -Id 'OR-6' -Result 'MISSING' -Found $small -Do 'Download the image again.') }
    if ("$($item.Name)" -notmatch '\AAzureLocal.*\.LCM\..*\.iso\z') {
        $odd = "$path ($size) is not named as Microsoft names its deployment media (AzureLocal...LCM...iso): its version is not known"
        return (Get-OtherLine -Id 'OR-6' -Result 'NOT CHECKED' -Found $odd -Do 'Use the image under the name of its download.')
    }
    return (Get-OtherLine -Id 'OR-6' -Result 'OK' -Found "$($item.Name), $($size): named and sized as Microsoft's deployment media")
}

# Every line of the task.
function Get-OtherLines {
    param($File)
    Get-OtherToolsLine
    Get-OtherNodesLine -File $File
    Get-OtherIdracLine -File $File
    Get-OtherAzureLine
    Get-OtherClockLine -File $File
    Get-OtherImageLine -File $File
}

# The work of the task: the lines, shown, and kept for the page of task 7.8.
function Invoke-OtherStep {
    param($Ctx, $Step)
    Write-Line 'INFO' 'What this server needs for the work is read: its tools, the old cluster, the iDRACs, Azure, its clock, the image.'
    $Step.Data.Lines = @(Get-OtherLines -File (Read-ChapterTwoParameters))
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    Add-ResultPart -Ctx $Ctx -Key 'other' -Lines $Step.Data.Lines -Note 'Read from this server. Nothing was changed.'
}
