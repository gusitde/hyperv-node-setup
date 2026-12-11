# The Windows events of a node, for support: read once, after a step that failed on that node (the
# node of the step: Ctx.Node of phase 5), and only over a way that is already open: the node answered
# over WinRM in this run, with the account of the run (Add-DetailOpenWay, called where such an answer
# comes in). No new sign-in and no question. The read runs as a job on the node (Invoke-Command
# -AsJob) and may take at most EventNodeSeconds; it takes the Critical, Error and Warning events of the
# logs of the run (EventLogs, EventLogsSkip, EventMaxPerRead) since the step began. What it brings is
# written as EVENT lines with the name of the node; what it could not read is said in one FACT line.

# Notes that a node answered over WinRM in this run, with the account of the run. Returns at once
# without an open detail log.
function Add-DetailOpenWay {
    param([string]$Fqdn)
    if (-not (Test-DetailLogOpen) -or -not $Fqdn) { return }
    if ($null -eq $script:DetailLog.Ways) { $script:DetailLog.Ways = @{} }
    $script:DetailLog.Ways[$Fqdn.ToLowerInvariant()] = $true
}

# True when the node answered over WinRM in this run.
function Test-DetailOpenWay {
    param([string]$Fqdn)
    if (-not (Test-DetailLogOpen) -or -not $Fqdn -or $null -eq $script:DetailLog.Ways) { return $false }
    return [bool]$script:DetailLog.Ways[$Fqdn.ToLowerInvariant()]
}

# Runs ON the node (Read-DetailNodeJob sends it as it is: it calls no other function of the wizard).
# The logs: those named, and with $All every enabled log that holds events since $SinceUtc, less
# $Skip. Returns, per log, one object with its State (as Read-DetailEvents says it) and its events as
# rows (TimeUtc, Log, Provider, Id, Level, Machine, Message).
function Read-DetailNodeLogs {
    param([string[]]$Names, [string[]]$Skip, [bool]$All, [DateTime]$SinceUtc, [int]$Max)
    $since = $SinceUtc.ToLocalTime()
    $logs = @($Names | Where-Object { $_ })
    $written = { $_.IsEnabled -and $_.RecordCount -gt 0 -and $_.LastWriteTime -ge $since -and $Skip -notcontains $_.LogName }
    if ($All) { $logs += @(Get-WinEvent -ListLog * -ErrorAction SilentlyContinue | Where-Object $written | ForEach-Object { "$($_.LogName)" }) }
    $columns = @(@{ n = 'TimeUtc'; e = { $_.TimeCreated.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'") } }, @{ n = 'Log'; e = { $log } },
        @{ n = 'Provider'; e = { $_.ProviderName } }, 'Id', @{ n = 'Level'; e = { $_.LevelDisplayName } }, @{ n = 'Machine'; e = { $_.MachineName } },
        @{ n = 'Message'; e = { ("$($_.Message)" -replace '\s*\r?\n\s*', ' ').Trim() } })
    foreach ($log in @($logs | Select-Object -Unique)) {
        $state = 'none in the span'
        try { $got = @(Get-WinEvent -FilterHashtable @{ LogName = $log; StartTime = $since; Level = 1, 2, 3 } -MaxEvents ($Max + 1) -ErrorAction Stop) }
        catch { $got = @(); if ("$($_.FullyQualifiedErrorId)" -notlike 'NoMatchingEventsFound*') { $state = "not read ($($_.Exception.GetType().Name))" } }
        if ($got.Count -gt $Max) { $got = @($got[0..($Max - 1)]); $state = "the newest ${Max}: more were logged" }
        elseif ($got.Count -gt 1) { $state = "$($got.Count) events" }
        elseif ($got.Count -eq 1) { $state = '1 event' }
        [pscustomobject]@{ State = "${log}: $state" }
        $got | Select-Object -Property $columns
    }
}

# The read of the events of one node as a job, with a time limit. Returns @{ Rows; States; Why }: Why
# says when nothing came back (no answer in time, or the job failed).
function Read-DetailNodeJob {
    param([string]$Fqdn, [string]$Name, $Set, [DateTime]$SinceUtc)
    $out = @{ Rows = @(); States = @(); Why = '' }
    $named = @(@($Set.Logs) + @($Set.Left))
    $list = @($named, @($Set.Skip), [bool]$Set.All, $SinceUtc, [int]$Set.Max)
    $job = Invoke-Command -ComputerName $Fqdn -Authentication Kerberos -ScriptBlock ${function:Read-DetailNodeLogs} -ArgumentList $list -AsJob -ErrorAction Stop
    # A job that did not end in time is left to end on its own: stopping it could wait as long as the node.
    if (-not (Wait-Job -Job $job -Timeout $Set.NodeSeconds)) { $out.Why = "not read: $Name did not answer within $($Set.NodeSeconds) s"; return $out }
    try { $got = @(Receive-Job -Job $job -ErrorAction Stop) }
    finally { Remove-Job -Job $job -Force -ErrorAction SilentlyContinue }
    $out.States = @($got | Where-Object { $_.PSObject.Properties['State'] } | ForEach-Object { "$($_.State)" })
    $out.Rows = @($got | Where-Object { -not $_.PSObject.Properties['State'] } | Sort-Object -Property TimeUtc)
    return $out
}

# After a step that failed on a node: the events of the node since the step began, as EVENT lines with
# its name, and one FACT line: what each log came to, or why the node was not read.
function Write-DetailNodeEvents {
    param($Node)
    $name = "$($Node.Name)"
    $fqdn = "$($Node.Fqdn)"
    if (-not $name) { $name = $fqdn }
    $head = "the events of $name since the step began"
    if (-not (Test-DetailOpenWay -Fqdn $fqdn)) { Write-DetailLog -Kind 'FACT' -Text "${head}: not read: no way to $name is open here"; return }
    $since = $script:DetailLog.StepUtc
    if ($null -eq $since) { $since = [DateTime]::UtcNow.AddSeconds(-$script:DetailLog.Watch.Elapsed.TotalSeconds) }
    try { $read = Read-DetailNodeJob -Fqdn $fqdn -Name $name -Set (Get-DetailEventSet) -SinceUtc $since }
    catch { $read = @{ Rows = @(); States = @(); Why = "not read ($($_.Exception.GetType().Name))" } }
    if ($read.Why) { Write-DetailLog -Kind 'FACT' -Text "${head}: $($read.Why)"; return }
    foreach ($row in @($read.Rows)) { Write-DetailEventLine -Row $row -Machine $name }
    Write-DetailLog -Kind 'FACT' -Text "${head}, read over WinRM: $(@($read.Rows).Count) (Critical, Error and Warning): $(@($read.States) -join '; ')"
}
