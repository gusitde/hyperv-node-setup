# The lines of task 13.4, the way to Azure: the firewall test of a server that becomes a node. A line reads OK,
# MISSING or NOT CHECKED (Requirements/Lines.ps1); a read that fails is NOT CHECKED with the reason, never OK. The
# test follows Microsoft's page on the firewall requirements of Azure Local: ports 80 and 443 to the addresses of
# the list for the region and of the maker's list, no inspection of the encrypted traffic, public addresses for the
# names of Azure Arc, a time source that answers, a proxy of a kind that Azure Local takes, and the ports between
# the servers of the start. The reads are in Probe.ps1 and Server/Checker.ps1.

$script:FirewallTexts = [ordered]@{ 'W-1' = 'Microsoft''s checker reaches Azure, and nothing on the way opens the encrypted traffic'
    'W-2' = 'Every address of Microsoft''s list for the region answers on its port'
    'W-3' = 'Every address of the list of the maker of the server answers on its port'
    'W-4' = 'The names of Azure Arc resolve to public addresses'
    'W-5' = 'The time source of the server answers'
    'W-6' = 'The proxy of the server is of a kind that Azure Local takes'
    'W-7' = 'The other servers of the start answer on the ports that nodes use' }

# What every row of the two lists answered in the last run of the task, one row each, for the firewall report: the
# people of the firewall need each address with its port, not the count. Emptied when the task reads again.
$script:FirewallLast = @()
$script:FirewallNeeded = @{ both = 'deployment and after'; deployment = 'deployment only'; after = 'after only' }

# The answer of one row, in words. $Why: why its list was not tried ('' when it was). $Said: by "name:port", what
# the server said. A row that cannot be tried is never written as one that answers.
function Get-FirewallRowAnswer {
    param($Target, $Said, [string]$Why)
    if ($Target.Kind -eq 'name') { return 'not tried: a star or a placeholder stands in it; the firewall must allow it' }
    if ($Target.Kind -eq 'time') { return 'not tried here: the time service (UDP); read line W-5' }
    if ($Why) { return "not tried: $Why" }
    $state = "$($Said["$($Target.Name):$($Target.Port)"])"
    if ($state -eq 'ok') { return 'answers' }
    if (-not $state) { $state = 'no answer was read' }
    return "DOES NOT ANSWER ($state)"
}

# Keeps the rows of one list for the report: the line they belong to, the row of the list, what it is for, when it
# is needed, the address as the list writes it, the port, and the answer.
function Add-FirewallListRows {
    param([string]$Id, [object[]]$Rows, $Said = @{}, [string]$Why = '')
    foreach ($row in @($Rows | Where-Object { $_ })) {
        $answer = Get-FirewallRowAnswer -Target (ConvertTo-FirewallTarget -Row $row) -Said $Said -Why $Why
        $needed = "$($script:FirewallNeeded["$($row.For)"])"
        $script:FirewallLast += [pscustomobject]@{ Line = $Id; Row = [int]$row.Id; Part = "$($row.Part)"; Needed = $needed
            Address = "$($row.Address)"; Port = [int]$row.Port; Answer = $answer }
    }
}

# The rows that the last run of the task kept, for the report.
function Get-FirewallRows {
    return @($script:FirewallLast)
}

# What the kept rows add up to, as a sentence of the report. '' when no row was kept.
function Get-FirewallRowsText {
    $rows = @($script:FirewallLast)
    if ($rows.Count -eq 0) { return '' }
    $closed = @($rows | Where-Object { "$($_.Answer)" -like 'DOES NOT ANSWER*' }).Count
    $open = @($rows | Where-Object { "$($_.Answer)" -eq 'answers' }).Count
    return "The table below holds every row of both lists: $open answer, $closed do not answer, $($rows.Count - $open - $closed) could not be tried."
}

# One line with its result.
function Get-FirewallLine {
    param([string]$Id, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $script:FirewallTexts[$Id] -Result $Result -Found $Found -Do $Do)
}

# The first few of a list in words, with how many more there are.
function Get-FirewallFew {
    param([string[]]$Items, [int]$Show = 4)
    $text = @($Items | Select-Object -First $Show) -join '; '
    if ($Items.Count -gt $Show) { $text += "; and $($Items.Count - $Show) more" }
    return $text
}

# The proxy of a server as Microsoft's checker takes it: one address with http:// in front. From a setting with one
# proxy per protocol (http=a:80;https=b:443) the proxy for https is taken, as the way to Azure is https; without
# one, the proxy for http. '' when the setting names no proxy that the checker can be given.
function ConvertTo-FirewallProxyAddress {
    param([string]$Proxy)
    $parts = @("$Proxy" -split ';' | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
    $one = @($parts | Where-Object { $_ -match '\Ahttps=' }) + @($parts | Where-Object { $_ -match '\Ahttp=' })
    $one += @($parts | Where-Object { $_ -notmatch '=' })
    $address = "$(@($one)[0])" -replace '\Ahttps?=', ''
    if (-not $address) { return '' }
    if ($address -match '\Ahttps?://') { return $address }
    return "http://$address"
}

# W-1: Microsoft's own checker for the connections, run against the server and asked for the region. It looks for
# a device that opens the encrypted traffic first, then tries the addresses of every service, through the proxy
# when the server has one. Every check that did not pass is shown; a critical finding is MISSING.
function Get-FirewallCheckerLine {
    param([string]$Server, [string]$Region, [string]$Proxy = '')
    $none = @{ Result = 'NOT CHECKED'; Found = 'Microsoft''s checker is not on this server'; Do = 'Task 7.1 installs it.' }
    if (-not (Get-Command -Name Invoke-AzStackHciConnectivityValidation -ErrorAction SilentlyContinue)) { return (Get-FirewallLine -Id 'W-1' @none) }
    $ask = @{ Servers = @($Server); Kind = 'connectivity'; Region = $Region; Proxy = (ConvertTo-FirewallProxyAddress -Proxy $Proxy) }
    $noWay = @{ Result = 'NOT CHECKED'; Found = "the proxy setting $Proxy names no proxy that Microsoft's checker can be given" }
    if ($Proxy -and -not $ask.Proxy) { return (Get-FirewallLine -Id 'W-1' @noWay -Do 'Run the checker by hand with its parameter -Proxy.') }
    try { $rows = @(ConvertTo-CheckerRows -Results (Invoke-ChapterTwoChecker @ask)) }
    catch { return (New-ChapterTwoLineUnread -Id 'W-1' -Text $script:FirewallTexts['W-1'] -Problem $_) }
    if ($rows.Count -eq 0) { return (Get-FirewallLine -Id 'W-1' -Result 'NOT CHECKED' -Found 'Microsoft''s checker gave no result' -Do 'Run it again.') }
    Write-CheckerOpen -Rows $rows
    $asked = "Microsoft's checker for $Region"
    if ($ask.Proxy) { $asked += ", through the proxy $($ask.Proxy)" }
    $counts = "$($asked): $(Get-CheckerCountsText -Rows $rows)"
    $bad = @($rows | Where-Object { -not $_.Ok -and $_.Severity -eq 'critical' } | ForEach-Object { "$($_.Title) ($($_.Detail))" -replace ' \(\)\z', '' })
    if ($bad.Count -eq 0) { return (Get-FirewallLine -Id 'W-1' -Result 'OK' -Found $counts) }
    $do = 'Open the way in the firewall, and turn the inspection of encrypted traffic off for these addresses.'
    return (Get-FirewallLine -Id 'W-1' -Result 'MISSING' -Found "$counts; $(Get-FirewallFew -Items $bad -Show 3)" -Do $do)
}

# W-2 and W-3: one official list. Every row that names an address is tried from the server on its port. A row with
# a star or a placeholder cannot be tried by name: it is counted and said. Through a proxy the list is not tried:
# a direct attempt would fail by design, and Microsoft's checker (W-1) is the test that goes through the proxy.
function Get-FirewallListLine {
    param([string]$Id, [string]$Server, $List, [object[]]$Rows, [string]$Proxy)
    $viaProxy = "the server goes out through the proxy $($Proxy): the list is tried on a direct way only; Microsoft's checker (W-1) goes through the proxy"
    if ($Proxy) {
        Add-FirewallListRows -Id $Id -Rows $Rows -Why 'the server goes out through a proxy; read line W-1'
        return (Get-FirewallLine -Id $Id -Result 'NOT CHECKED' -Found $viaProxy -Do 'Read line W-1 for the way through the proxy.')
    }
    $targets = @($Rows | ForEach-Object { ConvertTo-FirewallTarget -Row $_ })
    $tcp = @($targets | Where-Object { $_.Kind -eq 'tcp' })
    try { $said = Get-ChapterTwoReachable -Server $Server -Targets $tcp }
    catch {
        Add-FirewallListRows -Id $Id -Rows $Rows -Why 'the server could not be read'
        return (New-ChapterTwoLineUnread -Id $Id -Text $script:FirewallTexts[$Id] -Problem $_)
    }
    Add-FirewallListRows -Id $Id -Rows $Rows -Said $said
    $closed = @()
    foreach ($one in $tcp) {
        $state = "$($said["$($one.Name):$($one.Port)"])"
        if ($state -ne 'ok') { $closed += "$($one.Name):$($one.Port) ($state)" }
    }
    $tail = "the list of $($List.Updated)"
    $byName = @($targets | Where-Object { $_.Kind -eq 'name' }).Count
    if ($byName -gt 0) { $tail += "; $byName row(s) with a star or a placeholder cannot be tried by name: the firewall must allow them" }
    if ($closed.Count -eq 0) { return (Get-FirewallLine -Id $Id -Result 'OK' -Found "$($tcp.Count) of $($tcp.Count) addresses answer on their port ($tail)") }
    $found = "$($closed.Count) of $($tcp.Count) addresses do not answer: $(Get-FirewallFew -Items $closed) ($tail)"
    return (Get-FirewallLine -Id $Id -Result 'MISSING' -Found $found -Do 'Allow them in the firewall: the list names each address with its port.')
}

# W-4: the names of Azure Arc in the list must resolve, on the server, to public addresses: a private address for
# one of them is not supported.
function Get-FirewallArcLine {
    param([string]$Server, [object[]]$Rows)
    $arc = '\.his\.arc\.azure\.com\z|\.guestconfiguration\.azure\.com\z|\.dp\.kubernetesconfiguration\.azure\.com\z'
    $names = @($Rows | ForEach-Object { "$($_.Address)" } | Where-Object { $_ -match $arc -and $_ -notmatch '\*' })
    try { $said = Get-ChapterTwoResolved -Server $Server -Names $names }
    catch { return (New-ChapterTwoLineUnread -Id 'W-4' -Text $script:FirewallTexts['W-4'] -Problem $_) }
    $bad = @()
    foreach ($name in $names) {
        $private = @(@($said[$name]) | Where-Object { $_ -and -not (Test-ChapterTwoPublicAddress -Address $_) })
        if (@($said[$name]).Count -eq 0) { $bad += "$name does not resolve" }
        if ($private.Count -gt 0) { $bad += "$name resolves to a private address ($($private[0]))" }
    }
    if ($bad.Count -eq 0) { return (Get-FirewallLine -Id 'W-4' -Result 'OK' -Found "$($names.Count) names of Azure Arc resolve to public addresses") }
    $do = 'The DNS servers of the plan must give the public addresses of these names.'
    return (Get-FirewallLine -Id 'W-4' -Result 'MISSING' -Found (Get-FirewallFew -Items $bad) -Do $do)
}

# W-5: the time source of the server answers a time query (UDP 123 on the way to it is open).
function Get-FirewallTimeLine {
    param([string]$Server)
    try { $time = Get-ChapterTwoTimeState -Server $Server }
    catch { return (New-ChapterTwoLineUnread -Id 'W-5' -Text $script:FirewallTexts['W-5'] -Problem $_) }
    if ($time.Answers) { return (Get-FirewallLine -Id 'W-5' -Result 'OK' -Found "the time source $($time.Source) answers") }
    $do = 'Give the server a time server that it reaches: UDP 123 must be open on the way to it.'
    return (Get-FirewallLine -Id 'W-5' -Result 'MISSING' -Found "the time source is '$($time.Source)', and it does not answer a time query" -Do $do)
}

# W-6: the proxy. None is good. Azure Local takes a proxy only when it asks no sign-in, is not chosen by a script,
# and does not have a name that ends in .local. A sign-in that stood in the setting is never shown (Probe.ps1).
function Get-FirewallProxyLine {
    param($Proxy)
    $script = @{ Result = 'MISSING'; Found = "a script chooses the proxy ($($Proxy.Script))"; Do = 'Azure Local takes no such script: name the proxy itself.' }
    if ($Proxy.Script) { return (Get-FirewallLine -Id 'W-6' @script) }
    if (-not $Proxy.Proxy) { return (Get-FirewallLine -Id 'W-6' -Result 'OK' -Found 'no proxy is set: the server goes to Azure directly') }
    $signIn = @{ Result = 'MISSING'; Found = "the proxy $($Proxy.Proxy) is set with a sign-in in its setting" }
    if ($Proxy.SignIn) { return (Get-FirewallLine -Id 'W-6' @signIn -Do 'Azure Local takes no proxy that asks a sign-in.') }
    $local = "the proxy $($Proxy.Proxy) has a name that ends in .local"
    $isLocal = ("$($Proxy.Proxy)" -match '\.local(:\d+)?(;|\z)')
    if ($isLocal) { return (Get-FirewallLine -Id 'W-6' -Result 'MISSING' -Found $local -Do 'Azure Local takes no proxy of that name.') }
    $told = "the proxy $($Proxy.Proxy) is set. It must ask no sign-in, and its bypass list must hold the servers, the cluster and the six addresses"
    return (Get-FirewallLine -Id 'W-6' -Result 'OK' -Found $told)
}

# W-7: from this server to the other servers of the start: SMB (445) and remote management (5985), which nodes use
# with each other in both directions. $Others: their names of today; none known yet is NOT CHECKED.
function Get-FirewallNodesLine {
    param([string]$Server, [string[]]$Others)
    $later = @{ Result = 'NOT CHECKED'; Found = 'the name of today of another server of the start is not known yet' }
    if ($Others.Count -eq 0) { return (Get-FirewallLine -Id 'W-7' @later -Do 'Choose this step for that server too; then this line is read.') }
    $targets = @($Others | ForEach-Object { @{ Name = $_; Port = 445 }; @{ Name = $_; Port = 5985 } })
    try { $said = Get-ChapterTwoReachable -Server $Server -Targets $targets }
    catch { return (New-ChapterTwoLineUnread -Id 'W-7' -Text $script:FirewallTexts['W-7'] -Problem $_) }
    $closed = @($targets | Where-Object { "$($said["$($_.Name):$($_.Port)"])" -ne 'ok' } | ForEach-Object { "$($_.Name):$($_.Port)" })
    if ($closed.Count -eq 0) { return (Get-FirewallLine -Id 'W-7' -Result 'OK' -Found "$($Others -join ', ') answer(s) on 445 and 5985 from $Server") }
    return (Get-FirewallLine -Id 'W-7' -Result 'MISSING' -Found "from $Server no answer on $($closed -join ', ')" -Do 'Open these ports between the servers.')
}
