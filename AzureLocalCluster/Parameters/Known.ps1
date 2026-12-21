# Task 9.1 for real: what is known already. It reads what the new cluster keeps, so that it is not typed: from this
# server the domain, the gateway and the size of its network, its DNS servers and its time zone; from the directory
# of the domain its clocks (the domain controllers, the one that holds the PDC emulator role first); from the parameters
# file where the cluster lives in Azure and the place of its unit (task 7.2), and the answers of an earlier run of
# this step. They become the proposals of the questions of task 9.2. It changes nothing and asks nothing. A value
# that is not there, or that cannot be read, is said: its question then has no proposal. In this version nothing is
# read from the old cluster.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep9x1 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Known = $null; Counts = @(0, 0, 0) }; Again = $true }
    $step.Action = { param($c, $s) Invoke-KnownStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-KnownStep -Step $s }
    return (New-FlowStep @step)
}

# The network that this server stands in: the port that holds the default route, with its address, the size of its
# network, the gateway and the DNS servers. $null when this server has no default route.
function Get-ChapterTwoOwnNetwork {
    $route = @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -AddressFamily IPv4 -ErrorAction SilentlyContinue | Sort-Object RouteMetric)[0]
    if (-not $route -or "$($route.NextHop)" -in '', '0.0.0.0') { return $null }
    $ix = [int]$route.InterfaceIndex
    $ip = @(Get-NetIPAddress -InterfaceIndex $ix -AddressFamily IPv4 -ErrorAction Stop | Where-Object { Test-RealAddress $_ })[0]
    if (-not $ip) { return $null }
    $dns = @((Get-DnsClientServerAddress -InterfaceIndex $ix -AddressFamily IPv4 -ErrorAction Stop).ServerAddresses | Where-Object { $_ })
    return @{ Address = "$($ip.IPAddress)"; Prefix = [int]$ip.PrefixLength; Gateway = "$($route.NextHop)"; Dns = @($dns | ForEach-Object { "$_" }) }
}

# The clocks of the domain, as its directory names them: the domain controller that holds the PDC emulator role
# first (the others take their time from it), then up to two others, by name. A server in a domain takes its time
# from them, and so must a server that is going to join it.
function Get-ChapterTwoDomainClocks {
    $domain = [System.DirectoryServices.ActiveDirectory.Domain]::GetComputerDomain()
    $first = "$($domain.PdcRoleOwner.Name)"
    $others = @($domain.DomainControllers | ForEach-Object { "$($_.Name)" } | Where-Object { $_ -and $_ -ne $first } | Sort-Object)
    return @(@($first) + $others | Where-Object { $_ } | Select-Object -First 3)
}

# Everything that is read from this server: @{ Domain; Network; TimeZone; TimeServers; None; Unread }. None names what this server
# does not have (it is in no domain, it has no default route); Unread names what could not be read, with the reason.
function Get-ChapterTwoKnown {
    $known = @{ Domain = ''; Network = $null; TimeZone = ''; TimeServers = @(); None = @(); Unread = @() }
    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        if ($cs.PartOfDomain) { $known.Domain = "$($cs.Domain)" } else { $known.None += 'the domain: this server is in none' }
    }
    catch { $known.Unread += "the domain ($("$($_.Exception.Message)".Trim()))" }
    try {
        $known.Network = Get-ChapterTwoOwnNetwork
        if (-not $known.Network) { $known.None += 'the network: this server has no default route' }
    }
    catch { $known.Unread += "the network of this server ($("$($_.Exception.Message)".Trim()))" }
    try { $known.TimeZone = "$((Get-TimeZone -ErrorAction Stop).Id)" }
    catch { $known.Unread += "the time zone ($("$($_.Exception.Message)".Trim()))" }
    if (-not $known.Domain) { return $known }
    try { $known.TimeServers = @(Get-ChapterTwoDomainClocks) }
    catch { $known.Unread += "the time servers of the domain ($("$($_.Exception.Message)".Trim()))" }
    return $known
}

# What is known, as the rows that the task shows: the value, and where it was read.
function Get-KnownRows {
    param($Known, $File)
    $rows = @()
    $net = $Known.Network
    $here = 'this server'
    if ($Known.Domain) { $rows += [pscustomobject]@{ Known = 'Domain'; Value = "$($Known.Domain)"; From = $here } }
    if ($net) {
        $rows += [pscustomobject]@{ Known = 'Gateway and size of the network'; Value = "$($net.Gateway), /$($net.Prefix)"; From = $here }
        $rows += [pscustomobject]@{ Known = 'DNS servers'; Value = (@($net.Dns) -join ' and '); From = $here }
    }
    if ($Known.TimeZone) { $rows += [pscustomobject]@{ Known = 'Time zone'; Value = "$($Known.TimeZone)"; From = $here } }
    $clocks = @($Known.TimeServers | Where-Object { $_ })
    if ($clocks.Count -gt 0) { $rows += [pscustomobject]@{ Known = 'Time servers (the clocks of the domain)'; Value = ($clocks -join ', '); From = $here } }
    if (-not "$($File.azure.subscriptionName)") { return $rows }
    $rows += [pscustomobject]@{ Known = 'Subscription'; Value = "$($File.azure.subscriptionName)"; From = 'task 7.2' }
    $rows += [pscustomobject]@{ Known = 'Resource group and region'; Value = "$($File.azure.resourceGroup), $($File.azure.regionText)"; From = 'task 7.2' }
    $unit = [ordered]@{ Known = 'The unit will be made in'; Value = "$($File.directory.unitPlace)"; From = 'task 7.2' }
    if ($File.directory.unitThere) {
        $path = "OU=$($File.directory.unit),$($File.directory.unitPlace)"
        $unit = [ordered]@{ Known = 'The OU of the cluster'; Value = "$path (there already)"; From = 'task 7.2' }
    }
    $rows += [pscustomobject]$unit
    return $rows
}

# The work of the task: the reads, the list of what is known, and what the questions will have no proposal for.
function Invoke-KnownStep {
    param($Ctx, $Step)
    $known = Get-ChapterTwoKnown
    $state = Get-ChapterTwoParametersState
    $Ctx.Known = $known
    $Step.Data.Known = $known
    $rows = @(Get-KnownRows -Known $known -File $state.Sections)
    Write-Table $rows
    $earlier = @((ConvertTo-ParametersFlat -Sections $state.Sections).Keys).Count
    $here = @($rows | Where-Object { $_.From -eq 'this server' }).Count
    $Step.Data.Counts = @($here, ($rows.Count - $here), $earlier)
    if ($state.State -in 'broken', 'other') {
        $why = "$($state.State): $($state.Why)"
        Write-Line 'WARN' "The parameters file $(Get-ChapterTwoParametersPath) cannot be taken ($why): task 9.2 does not write over it."
    }
    $left = "An earlier run of this step left $earlier answers in the parameters file: task 9.2 shows each in [ ]."
    if ($earlier -gt 0) { Write-Line 'INFO' $left }
    foreach ($name in @($known.None)) { Write-Line 'INFO' "Not there: $name. Its question has no proposal." }
    foreach ($name in @($known.Unread)) { Write-Line 'WARN' "Not read: $name. Its question has no proposal." }
}

# Reads the task back: how much is known, in one line (the list above holds the values). A read that failed makes
# the row GAPS, never OK: the questions of task 9.2 are asked all the same, without that proposal.
function Test-KnownStep {
    param($Step)
    $n = @($Step.Data.Counts)
    $good = "known: $($n[0]) value(s) of this server, $($n[1]) of task 7.2, $($n[2]) of an earlier run of this step"
    $failed = @($Step.Data.Known.Unread).Count
    if ($failed -gt 0) { $good += "; $failed read(s) failed" }
    return (New-StepCheck -Ok $true -Good $good -Gaps:($failed -gt 0))
}
