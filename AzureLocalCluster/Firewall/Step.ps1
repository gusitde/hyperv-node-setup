# Task 13.4 for real: the way to Azure. It is the firewall test of the server that task 13.1 named, run on that
# server through the remote session, before anything is installed: Microsoft's own checker, every address of the two
# official lists on its port, the names of Azure Arc, the time source, the proxy, and the ports to the other
# servers of the start. It changes nothing and asks nothing: it only tries to connect. A line that is not OK does
# not stop the step: the row of this task then reads GAPS. This version tests the direct way and the way through a
# plain proxy; a deployment through an Arc gateway needs fewer addresses, and is not told apart here.

# The task, from its texts in the data file.
function New-ChapterTwoRealStep13x4 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-HardwareStepLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-FirewallStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FirewallStep -Step $s }
    return (New-FlowStep @step)
}

# The names of today of the other servers that start the cluster with this one, as far as step 13 knows them. $Server: this
# one, as task 13.1 read it; its number is the one that it has in the file now. Wanted: how many others there are; a cluster
# that starts with one server has none.
function Get-FirewallOthers {
    param($File, $Server)
    $start = [int]$File.cluster.serversAtStart
    $mine = [int](Get-IdracServerNumber -Ctx @{ Idrac = $Server } -File $File)
    if ($mine -gt $start) { return @{ Wanted = 0; Names = @() } }
    $names = @(1..$start | Where-Object { $_ -ne $mine } | ForEach-Object { "$($File.prepare.namesToday."$_")" } | Where-Object { $_ })
    return @{ Wanted = ($start - 1); Names = $names }
}

# Every line of the task for one server. The proxy is read first: with a proxy the lists are not tried directly.
function Get-FirewallLines {
    param($File, $Server)
    $name = "$($Server.Name)"
    $lists = Get-ChapterTwoEndpoints
    $script:FirewallLast = @()
    try { $proxy = Get-ChapterTwoProxyState -Server $name }
    catch { $proxy = $null; $unread = New-ChapterTwoLineUnread -Id 'W-6' -Text $script:FirewallTexts['W-6'] -Problem $_ }
    Get-FirewallCheckerLine -Server $name -Region "$($lists.Region.Checker)" -Proxy "$($proxy.Proxy)"
    Get-FirewallListLine -Id 'W-2' -Server $name -List $lists.Region -Rows @($lists.RegionRows) -Proxy "$($proxy.Proxy)"
    Get-FirewallListLine -Id 'W-3' -Server $name -List $lists.Maker -Rows @($lists.MakerRows) -Proxy "$($proxy.Proxy)"
    Get-FirewallArcLine -Server $name -Rows @($lists.RegionRows)
    Get-FirewallTimeLine -Server $name
    if ($proxy) { Get-FirewallProxyLine -Proxy $proxy } else { $unread }
    $others = Get-FirewallOthers -File $File -Server $Server
    if ($others.Wanted -gt 0) { Get-FirewallNodesLine -Server $name -Others @($others.Names) }
}

# The work of the task: the lines, shown, with the lists and their dates named first.
function Invoke-FirewallStep {
    param($Ctx, $Step)
    $lists = Get-ChapterTwoEndpoints
    Write-Line 'INFO' "The way from $($Ctx.Server.Name) to Azure is tried: ports 80 and 443, the names, the time, the proxy."
    Write-Line 'INFO' "Microsoft's list for $($lists.Region.Text): $(@($lists.RegionRows).Count) rows, updated $($lists.Region.Updated)."
    Write-Line 'INFO' "The list of $($lists.Maker.Name): $(@($lists.MakerRows).Count) rows, updated $($lists.Maker.Updated)."
    Write-Line 'INFO' 'Both lists are copies in this kit: compare their dates with the lists themselves.'
    $file = Read-ChapterTwoParameters
    $Step.Data.Lines = @(Get-FirewallLines -File $file -Server $Ctx.Server)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    Write-Line 'INFO' 'TCP 30301 between the nodes is not tried: nothing listens there before the install.'
    $note = "Tried from $($Ctx.Server.Name) itself. Microsoft's list for $($lists.Region.Text): $(@($lists.RegionRows).Count) rows, updated "
    $note += "$($lists.Region.Updated). The list of $($lists.Maker.Name): $(@($lists.MakerRows).Count) rows, updated $($lists.Maker.Updated). Both are copies "
    $note += 'in the kit of the wizard: compare their dates with the lists themselves. TCP 30301 between the nodes is not tried before the install. '
    Add-ServerReportPart -Ctx $Ctx -Key 'firewall' -Title 'The way to Azure' -Lines $Step.Data.Lines -Note $note
    $rules = 'For the people of the firewall: what it must let through for this cluster, with the addresses of the plan as the source.'
    Add-ServerReportPart -Ctx $Ctx -Key 'rules' -Title 'What the firewall must allow' -Rows (Get-FirewallRuleRows -File $file -Lists $lists) -Note $rules
    Add-ServerReportPart -Ctx $Ctx -Key 'addresses' -Title 'Every address, with its port and its answer' -Rows (Get-FirewallRows) -Note (Get-FirewallRowsText)
}

# Reads the task back: every line is OK, or the task has gaps and says which lines.
function Test-FirewallStep {
    param($Step)
    $lines = @($Step.Data.Lines)
    if ($lines.Count -eq 0) { return (New-StepCheck -Ok $false -Bad 'no line was read') }
    $open = @($lines | Where-Object { $_.Result -ne 'OK' }).Count
    return (New-StepCheck -Ok $true -Good (Get-ChapterTwoLinesText -Lines $lines) -Gaps:($open -gt 0))
}
