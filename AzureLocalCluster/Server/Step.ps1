# Task 13.1 for real: the server. It asks which server of the parameters file is prepared and under which name that
# server is reached today, reads it through a remote session with the account that runs the wizard, and proves by
# the service tag that the session reached the server that was meant. Then the guard is asked (Guard/Guard.ps1): a node of
# the new cluster, and an old node that nobody has freed, end the step here. A server that still has VMs is never
# prepared, and a node of a cluster that runs only when this wizard paused and emptied it (step 11: the record of
# the pause names it, and the cluster says that it is paused) or released it (step 17). It changes no
# server: it writes the name of today into the parameters file, in a section of its own, so that it is asked once.

# The task, from its texts in the data file. Its questions are its own: it asks no yes before them.
function New-ChapterTwoRealStep13x1 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)"; Server = $null; Stop = '' }; Again = $true }
    $step.Ready = { param($c, $s) Get-ServerStepLeftOut }
    $step.Action = { param($c, $s) Invoke-ServerStep -Ctx $c -Step $s }
    $step.Check = { param($c, $s) Test-ServerStep -Step $s }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': this session cannot ask, or task 9.2 has not named the servers yet.
function Get-ServerStepLeftOut {
    if (-not (Test-CanAsk)) { return 'this session cannot ask: the questions of this task are asked at the console of the server' }
    if (@((Read-ChapterTwoParameters).servers | Where-Object { $_ }).Count -gt 0) { return '' }
    return 'task 9.2 has not named the servers of the new cluster yet: one of them is what this step prepares'
}

# Stops when the parameters do not have the name or the address of a server: nothing can be prepared without them. The
# catch-up leaves them open when a server of the cluster has taken the planned ones.
function Assert-ServerPlan {
    param($Plan)
    $open = @('name', 'address' | Where-Object { -not "$($Plan.$_)" })
    if ($open.Count -eq 0) { return }
    throw "the parameters have no $($open -join ' and no ') for the server with the service tag $($Plan.serviceTag): task 9.2 asks it"
}

# Which server of the parameters is meant: with one server it is told ($One: the words before it), with more it is
# chosen from the list. Returns its place in the list, from 1.
function Read-ServerChoice {
    param([object[]]$Servers, [string]$Question = 'Which server of the parameters is prepared now?', [string]$One = 'The parameters name one server')
    if ($Servers.Count -eq 1) {
        Write-Line 'INFO' "${One}: $($Servers[0].name), service tag $($Servers[0].serviceTag)."
        Assert-ServerPlan -Plan $Servers[0]
        return 1
    }
    $options = @($Servers | ForEach-Object { "$($_.name), service tag $($_.serviceTag), iDRAC $($_.idrac)" })
    $pick = Read-Choice -Question $Question -Options $options
    if ($pick -lt 0) { throw 'no server was chosen' }
    Assert-ServerPlan -Plan $Servers[$pick]
    return ($pick + 1)
}

# The name under which the server is reached today: the name of its Windows now, which is often not the name it
# gets in the new cluster. Enter keeps the name of an earlier run, or takes the new name.
function Read-ServerNameToday {
    param($Plan, [string]$Saved)
    $proposal = "$($Plan.name)"
    if ($Saved) { $proposal = $Saved }
    Write-Explain @("In the new cluster this server is called $($Plan.name). Today its Windows may still have another name:",
        'it is reached by that one.')
    for ($try = 1; $try -le 3; $try++) {
        $typed = "$(Read-Answer "  The name of this server today, like AZL-NODE01 [$proposal]")".Trim()
        if (-not $typed) { $typed = $proposal }
        if ($typed -match '\A[A-Za-z0-9]([A-Za-z0-9-]{0,62})(\.[A-Za-z0-9-]{1,63})*\z' -and $typed -notmatch '\A[\d.]+\z') { return $typed }
        Write-Line 'WARN' "'$typed' cannot be used: a computer name like AZL-N1 or azl-n1.corp.example, not an address."
    }
    throw 'the name of the server today was not named in a form that can be used'
}

# The record of a pause that names this server: step 11 paused it as a node of a cluster, or found it paused there, and
# has not resumed it. $null when there is none, and when that cluster was closed as taken down.
function Get-ServerPauseRecord {
    param($Facts)
    $open = @((Read-ChapterTwoDrainRecords).Values | Where-Object { Test-DrainRecordOpen -Record $_ })
    return @($open | Where-Object { "$($_.Node)" -eq "$($Facts.Name)" })[0]
}

# Why a server whose cluster service does not run is never prepared, or '': it carries the database of a cluster, and
# step 11 has not paused it. Such a server is a node that nobody can ask: its cluster may still need it.
function Get-ServerSilentStop {
    param([string]$Name, $Facts)
    if (-not $Facts.Database -or (Get-ServerPauseRecord -Facts $Facts)) { return '' }
    $do = 'Start the service (Start-Service ClusSvc), then step 11 pauses it. If that cluster is gone for good, run Clear-ClusterNode on it'
    return "$Name is a node of a cluster, and its cluster service does not run: nobody can say whether it is still needed there. $do"
}

# Why the server is never prepared as it is, or '': it still has VMs, the guard refuses it ($Guard: what it said of this
# server), or it is a node of a cluster that runs and is neither the node that this wizard paused and emptied nor one
# that step 17 released. Microsoft takes no node out of an Azure Local system, so the paused node stays a member of its
# cluster, and is prepared as it is.
function Get-ServerStop {
    param([string]$Name, $Facts, $Guard)
    $first = 'Step 11 pauses and empties it first'
    if ([int]$Facts.VMs -gt 0) { return "$Name still has $($Facts.VMs) VM(s): a server with VMs is never prepared. They are moved or removed first" }
    if ($Guard.Stop) { return "$($Guard.Stop)" }
    if ($Guard.Released) { return '' }
    if ("$($Facts.Cluster)" -ne 'Running') { return (Get-ServerSilentStop -Name $Name -Facts $Facts) }
    $record = Get-ServerPauseRecord -Facts $Facts
    if (-not $record) { return "$Name is a node of a cluster that runs, and this wizard has not paused it: it is never prepared. $first" }
    $state = "$("$($Facts.Node)".ToLower())"
    if ("$($Facts.Node)" -ne 'Paused') { return "$Name is a node of $($record.Cluster) and is $state there, not paused: it is never prepared. $first" }
    return ''
}

# The work of the task: the server of the plan, its name of today, what the session reads there, and the proof by
# the service tag. A session that reached another server throws: nothing of this step may go on then.
function Invoke-ServerStep {
    param($Ctx, $Step)
    Assert-ChapterTwoParametersWritable
    $file = Read-ChapterTwoParameters
    $servers = @($file.servers | Where-Object { $_ })
    $index = Read-ServerChoice -Servers $servers
    $plan = $servers[$index - 1]
    $name = Read-ServerNameToday -Plan $plan -Saved "$($file.prepare.namesToday."$index")"
    try { $facts = Get-ChapterTwoServerFacts -Server $name }
    catch {
        $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
        throw "$name could not be read through a remote session ($why). It must answer by that name, and your account must be an administrator of it"
    }
    $meant = "the parameters name the service tag $($plan.serviceTag) for $($plan.name)"
    $other = "the session to $name reached a server with the service tag $($facts.Tag); $($meant): nothing is prepared"
    if ("$($facts.Tag)" -ne "$($plan.serviceTag)") { throw $other }
    # the plan can have changed in another window while the questions stood open: the name goes to the server with this tag
    $plan = Save-ChapterTwoNameToday -Tag "$($facts.Tag)".Trim() -Node $name
    $guard = Get-ServerGuard -Tag "$($facts.Tag)" -Name $name -Facts $facts
    $Step.Data.Server = @{ Index = [int]$plan.order; Plan = $plan; Name = $name; Facts = $facts; Released = $guard.Released }
    $Step.Data.Stop = Get-ServerStop -Name $name -Facts $facts -Guard $guard
    $Ctx.Server = $Step.Data.Server
    $Ctx.Report = @{}
    Write-Table (Get-ServerRows -Server $Step.Data.Server)
}

# What was read, as the rows that the task shows.
function Get-ServerRows {
    param($Server)
    $f = $Server.Facts
    $cluster = @{ Running = 'the cluster service runs'; none = 'no cluster service' }["$($f.Cluster)"]
    if (-not $cluster) { $cluster = "the cluster service is there and does not run ($($f.Cluster))" }
    $record = Get-ServerPauseRecord -Facts $f
    $paused = "a node of $($record.Cluster), $("$($f.Node)".ToLower()); $(Get-DrainPausedBy -Record $record)"
    if ("$($f.Cluster)" -eq 'Running' -and $record) { $cluster = $paused }
    return @([pscustomobject]@{ Read = 'Server'; Value = "$($f.Name) today; $($Server.Plan.name) in the new cluster (server $($Server.Index))" },
        [pscustomobject]@{ Read = 'Model and service tag'; Value = "$($f.Maker) $($f.Model), $($f.Tag)" },
        [pscustomobject]@{ Read = 'Windows'; Value = "$($f.Windows) ($($f.Build)), in the domain $($f.Domain)" },
        [pscustomobject]@{ Read = 'Cluster'; Value = $cluster },
        [pscustomobject]@{ Read = 'VMs'; Value = "$($f.VMs)" })
}

# Reads the task back: the server that was meant was reached, and it may be prepared. A server with VMs, and a node
# of a running cluster that this wizard has not paused, stop the step here.
function Test-ServerStep {
    param($Step)
    $server = $Step.Data.Server
    if (-not $server) { return (New-StepCheck -Ok $false -Bad 'no server was read') }
    if ($Step.Data.Stop) { return (New-StepCheck -Ok $true -Good "$($Step.Data.Stop)" -Stops) }
    $f = $server.Facts
    $where = 'in no running cluster'
    if ("$($f.Cluster)" -eq 'Running') {
        $record = Get-ServerPauseRecord -Facts $f
        $by = 'this wizard paused'
        if ($record.Found) { $by = 'step 11 found paused' }
        $where = "the node that $by in $($record.Cluster)"
    }
    if ($server.Released) { $where = 'released by step 17' }
    $good = "$($server.Name) (tag $($f.Tag)) is server $($server.Index) of the parameters; $where, no VM"
    return (New-StepCheck -Ok $true -Good $good)
}
