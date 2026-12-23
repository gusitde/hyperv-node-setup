# Task 16.7 for real: the storage after a join. It waits until the storage is at rest, then judges every volume: is it healthy,
# and do its copies lie on different servers. Microsoft's system adjusts the volumes that the deployment made; a volume that
# was made later stays as it was, reads as healthy, and is lost with the one server that holds its copies. Such a volume is
# named with its VMs and the room that a new one needs. The task changes nothing: it can be chosen at any time, also without a
# join, and what it judged is kept for the join of the next server (Ctx.JoinStorage).
#
# At rest: two looks in a row without a storage job and with every volume healthy, some minutes apart, the first of them not
# before a quarter of an hour after the join: the work on the volumes begins some time after the server is in.

$script:JoinRestSeconds = 300
$script:JoinRestAfterMinutes = 15
$script:JoinRestHours = 12
$script:JoinRestMisses = 6

$script:JoinStorageTexts = [ordered]@{ 'Q-1' = 'The storage is at rest: two looks without a storage job, some minutes apart'
    'Q-2' = 'Every volume is healthy'
    'Q-3' = 'Every volume keeps its data when one server is lost'
    'Q-4' = 'With three servers or more, every volume keeps its data when two of them are lost' }

# The task, from its texts in the data file.
function New-ChapterTwoRealStep16x7 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; What = @($Data.What); Why = @($Data.Why); Command = "$($Data.Command)"
        Data = @{ Reads = "$($Data.Reads)"; Lines = @() }; Again = $true }
    $step.Ready = { param($c, $s) Get-JoinStorageLeftOut -Ctx $c }
    $step.Action = { param($c, $s) Invoke-JoinStorageStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-FirewallStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or ''.
function Get-JoinStorageLeftOut {
    param($Ctx)
    if (-not $Ctx.Cluster) { return 'task 16.1 has read no cluster in this run: the storage is that one''s' }
    return ''
}

# How many minutes are left until the first look may count: a join that was begun in this run, or noted by an earlier one.
function Get-JoinRestLeft {
    param($Ctx)
    $since = "$($Ctx.JoinedAt)"
    if (-not $since) { return 0 }
    $at = [DateTime]::Parse($since, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
    return [math]::Max(0, $script:JoinRestAfterMinutes - ([DateTime]::UtcNow - $at).TotalMinutes)
}

# Whether one look shows a storage at rest. A cluster without a volume shows nothing: that is no rest.
function Test-JoinStorageQuiet {
    param($Look)
    $sick = @($Look.Volumes | Where-Object { "$($_.Health)" -ne 'Healthy' }).Count
    return ([int]$Look.Jobs -eq 0 -and @($Look.Volumes).Count -gt 0 -and $sick -eq 0)
}

# What a look shows, for the line of a wait.
function Get-JoinLookText {
    param($Look)
    $sick = @($Look.Volumes | Where-Object { "$($_.Health)" -ne 'Healthy' } | ForEach-Object { "$($_.Name) $("$($_.Health)".ToLowerInvariant())" })
    $text = "$([int]$Look.Jobs) storage job(s) run"
    if ($sick.Count -gt 0) { $text += "; $($sick -join ', ')" }
    return $text
}

# One look at the storage. A look that fails is counted; several in a row end the wait with the reason.
function Read-JoinLook {
    param([string]$Node, $Wait)
    try { $look = Get-JoinStorage -Node $Node; $Wait.Misses = 0; return $look }
    catch {
        $Wait.Misses++
        $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
        if ($Wait.Misses -ge $script:JoinRestMisses) { throw "the storage could not be read $($Wait.Misses) times in a row: $why" }
        Write-Line 'WARN' "The storage could not be read ($why). It is read again."
        return $null
    }
}

# Waits until the storage is at rest. Returns @{ Look; Rest }: the last look, and whether it was at rest. A storage that needs
# days is not waited for without an end: the step is chosen again then.
function Wait-JoinStorage {
    param($Ctx, [string]$Node)
    $wait = @{ Misses = 0; Quiet = 0; Look = $null; Said = '' }
    $left = Get-JoinRestLeft -Ctx $Ctx
    if ($left -gt 0) { Write-Line 'INFO' "The server joined less than $script:JoinRestAfterMinutes minutes ago: the storage is judged after that." }
    $tries = [int][math]::Ceiling($script:JoinRestHours * 3600 / $script:JoinRestSeconds)
    for ($try = 1; $try -le $tries; $try++) {
        $look = Read-JoinLook -Node $Node -Wait $wait
        if ($look) { Set-JoinRest -Ctx $Ctx -Wait $wait -Look $look }
        if ($wait.Quiet -ge 2) { return @{ Look = $wait.Look; Rest = $true } }
        if ($try -lt $tries) { Start-Sleep -Seconds $script:JoinRestSeconds }
    }
    return @{ Look = $wait.Look; Rest = $false }
}

# Counts one look, and says it when it shows something else than the one before.
function Set-JoinRest {
    param($Ctx, $Wait, $Look)
    $Wait.Look = $Look
    if ((Test-JoinStorageQuiet -Look $Look) -and (Get-JoinRestLeft -Ctx $Ctx) -le 0) { $Wait.Quiet++ } else { $Wait.Quiet = 0 }
    $say = "$(Get-JoinLookText -Look $Look)."
    if ($Wait.Quiet -eq 1) { $say += " A second look follows in $([int]($script:JoinRestSeconds / 60)) minutes." }
    if ($say -ne $Wait.Said) { Write-ChapterTwoWrapped -Status 'INFO' -Text $say }
    $Wait.Said = $say
}

# The work of the task: the wait, the VMs on each volume, the table and the lines.
function Invoke-JoinStorageStep {
    param($Ctx, $Step)
    $node = "$($Ctx.Cluster.Node)"
    $Ctx.JoinStorage = $null
    Write-Line 'INFO' "The storage of $($Ctx.Cluster.Name) is read through $node. Nothing is changed. The window may be closed at any time."
    $wait = Wait-JoinStorage -Ctx $Ctx -Node $node
    if (-not $wait.Look) { throw 'the storage was not read' }
    $vms = Read-JoinVolumeVms -Nodes @($wait.Look.Nodes)
    $seen = @{ Look = $wait.Look; Rest = $wait.Rest; Vms = $vms; Volumes = @(Get-JoinVolumes -Look $wait.Look -Vms $vms) }
    if ($seen.Volumes.Count -gt 0) { Write-Table @(Get-JoinVolumeRows -Seen $seen) }
    $Step.Data.Lines = @(Get-JoinVolumeLines -Seen $seen)
    Write-ChapterTwoLines -Lines $Step.Data.Lines
    $Ctx.JoinStorage = $seen
}
