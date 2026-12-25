# Task 17.1 for real: is the old cluster empty, and does nobody need it any more? It asks which cluster is the old one, reads every server of
# it and of the new cluster, joins every list of VMs that there is, and looks for each VM. It changes nothing on any server. What it finds
# stands in twelve lines (Down/CheckLines.ps1) and in $Ctx.Down, where the tasks after it take it from. Before an old server is
# released, task 17.6 has all of it read again, without a question: Get-DownCheckLines.

# The task, from its texts in the data file. Its questions are its own: it asks no yes before them.
function New-ChapterTwoRealStep17x1 {
    param($Data)
    $step = @{ Id = "$($Data.Id)"; Name = "$($Data.Name)"; Marks = @($Data.Marks); What = @($Data.What); Why = @($Data.Why); Risk = @($Data.Risk)
        Command = "$($Data.Command)"; Data = @{ Reads = "$($Data.Reads)" }; Again = $true }
    $step.Ready = { param($c, $s) Get-DownCheckLeftOut }
    $step.Action = { param($c, $s) Start-DownCheck -Ctx $c }
    $step.Check = { param($c, $s) Test-DownCheck -Ctx $c }
    return (New-FlowStep @step)
}

# Why the task is left out this time, or '': the servers are released already, or this session cannot ask. Throws when the list of step 17 is
# there and cannot be read: it could say that they are released.
function Get-DownCheckLeftOut {
    $why = Get-DownReleasedWhy
    if ($why) { return $why }
    return (Get-ClusterStepLeftOut)
}

# What the task keeps for itself in $Ctx.Down (Check): the new cluster and the server through which it was read, what a person said in this run
# of old servers (Said), of VMs (LetGo) and of the image (ImageOf), and the SHA-256 of the image file (Hash). It is all of one pair of clusters.
function Get-DownCheckState {
    param($Run, [string]$Old, [string]$New)
    if (-not $Run.Check -or $Run.Check.Old -ne $Old -or $Run.Check.New -ne $New) {
        $Run.Check = @{ Old = $Old; New = $New; Door = ''; Said = @{}; LetGo = @{}; ImageOf = $null; Hash = $null }
    }
    return $Run.Check
}

# The names of the servers of the new cluster, from what was read of it.
function Get-DownCheckNamesOf {
    param($Facts)
    @($Facts.Base.Nodes | Where-Object { $_ } | ForEach-Object { "$($_.Name)" })
}

# What follows from the reads: the servers of the old cluster (Nodes), every VM that was seen (Seen), what could not be asked (Dark), and the VMs of
# the lists (Vms). It is worked out again after a person has said something.
function Complete-DownCheckLook {
    param($Look, $Check)
    $Look.Nodes = @(Get-DownCheckNodes -Look $Look -Check $Check)
    $Look.Seen = @(Get-DownCheckSeen -Look $Look)
    $Look.Dark = @(Get-DownCheckOldDark -Look $Look) + @(Get-DownCheckNewDark -Look $Look)
    $Look.Vms = @(Get-DownCheckVms -Look $Look -Check $Check)
}

# Both clusters and this server, read for the first time in this run: it asks for the name of a server when none is found by itself. Throws when
# the old cluster cannot be read.
function Read-DownCheckBoth {
    param($Files, [string]$Name, $Choice)
    $door = Read-DownCheckNewDoor -Name $Name -Files $Files
    if ($door) { Write-ChapterTwoWrapped -Status 'INFO' -Text "$Name is read through $door, and each of its servers by itself. Nothing is changed." }
    $new = Read-DownCheckNew -Name $Name -Door $door
    $taken = @(Get-DownCheckNamesOf -Facts $new.Facts)
    $cluster = Get-CatchUpShort "$($Choice.Name)"
    $place = Get-CatchUpPlace -Choice $Choice
    $door = Read-DownCheckOldDoor -Cluster $cluster -Place $place -Files $Files -Taken $taken
    Write-ChapterTwoWrapped -Status 'INFO' -Text "$cluster is read through $door, and each of its servers by itself. Nothing is changed."
    $old = Read-DownCheckOld -Name $cluster -Door $door -Taken $taken
    if ($old.Why) { throw "$cluster could not be read: $($old.Why)" }
    return @{ Files = $Files; New = $new; Old = $old; Here = (Read-DownCheckHere); Place = $place; Nodes = @(); Seen = @(); Dark = @(); Vms = @() }
}

# The same once more, without a question, through the servers that are known from this run: the one that answered last, then any other.
function Read-DownCheckAgain {
    param($Run, $Check)
    $files = Read-DownCheckFiles
    $known = @(Get-DownCheckNamesOf -Facts $Run.New)
    $new = Read-DownCheckNew -Name $Check.New -Door (Find-DownCheckDoor -Cluster $Check.New -Names (@($Check.Door) + $known))
    $taken = @(@(Get-DownCheckNamesOf -Facts $new.Facts) + $known | Select-Object -Unique)
    $names = @($Run.Node) + @($Run.Nodes | ForEach-Object { $_.Fqdn })
    $old = Read-DownCheckOld -Name $Run.Name -Door (Find-DownCheckDoor -Cluster $Run.Name -Names $names -Taken $taken) -Taken $taken
    return @{ Files = $files; New = $new; Old = $old; Here = (Read-DownCheckHere); Place = $Run.Place; Nodes = @(); Seen = @(); Dark = @(); Vms = @() }
}

# The twelve lines, in their order.
function Get-DownCheckAllLines {
    param($Look, $Check)
    Get-DownCheckKindLine -Look $Look
    Get-DownCheckServersLine -Look $Look -Check $Check
    Get-DownCheckEmptyLine -Look $Look
    Get-DownCheckRolesLine -Look $Look
    Get-DownCheckFoundLine -Look $Look -Check $Check
    Get-DownCheckMovesLine -Look $Look
    Get-DownCheckPathsLine -Look $Look
    Get-DownCheckUsersLine -Look $Look
    Get-DownCheckScanLine -Look $Look
    Get-DownCheckSystemLine -Look $Look
    Get-DownCheckTakesLine -Look $Look
    Get-DownCheckImageLine -Look $Look -Check $Check
}

# Brings $Ctx.Down up to date with what was read, and works out the twelve lines. An old cluster that did not answer this time keeps its servers
# there, each as not read.
function Join-DownCheckRun {
    param($Run, $Look, $Check)
    $lines = @(Get-DownCheckAllLines -Look $Look -Check $Check)
    if ($Look.New.Facts) { $Check.Door = $Look.New.Door }
    if ($Look.Old.Why) { Close-DownCheckNodes -Run $Run }
    else { $Run.Name = $Look.Old.Name; $Run.Node = $Look.Old.Door; $Run.Nodes = @($Look.Nodes) }
    $Run.Place = "$($Look.Place)"
    $Run.Kind = (Get-DownCheckKind -Old $Look.Old).Kind
    $Run.New = $Look.New.Facts
    $Run.Vms = @($Look.Vms)
    $Run.Given = @{}
    foreach ($vm in @($Look.Vms | Where-Object { $_.Where -eq 'given up' })) { $Run.Given[$vm.Name] = $Check.LetGo[$vm.Key].At }
    $Run.Lines = $lines
}

# Takes back what $Ctx.Down says of the servers of the old cluster: none of them was read this time.
function Close-DownCheckNodes {
    param($Run)
    foreach ($node in @($Run.Nodes | Where-Object { $_ })) { $node.Read = $false; $node.VMs = -1; $node.Explained = ''; $node.InNew = $false }
}

# The work of the task: the files, the question which cluster is the old one, both clusters and this server, the questions that only a person can
# answer, the lines, and what is better mended now.
function Start-DownCheck {
    param($Ctx)
    $run = Get-DownRun -Ctx $Ctx
    $run.Name = ''; $run.Lines = @()
    $files = Read-DownCheckFiles
    $name = Get-DownCheckNewName -Files $files
    $choice = Read-DownCheckOldChoice -Files $files -New $name
    $look = Read-DownCheckBoth -Files $files -Name $name -Choice $choice
    $check = Get-DownCheckState -Run $run -Old $look.Old.Name -New $look.New.Name
    Read-DownCheckSaid -Look $look -Check $check
    Complete-DownCheckLook -Look $look -Check $check
    Write-DownCheckServers -Look $look
    Write-DownCheckVms -Look $look
    Read-DownCheckLetGo -Look $look -Check $check
    Read-DownCheckImage -Look $look -Check $check
    Join-DownCheckRun -Run $run -Look $look -Check $check
    Write-DownCheckLines -Lines $run.Lines
    Write-DownCheckTwice -Look $look
    Write-DownCheckVolumes -Look $look
}

# Everything of task 17.1 once more, as it is now: it asks nothing and throws nothing. Brings $Ctx.Down up to date and returns the lines T-1 to T-12.
# What cannot be read is NOT CHECKED, and what a person said in this run still holds.
function Get-DownCheckLines {
    param($Ctx)
    $run = Get-DownRun -Ctx $Ctx
    if (-not "$($run.Name)" -or -not $run.Check) { return @(Get-DownCheckUnread -Why 'task 17.1 did not name the old cluster in this run') }
    try {
        $look = Read-DownCheckAgain -Run $run -Check $run.Check
        Complete-DownCheckLook -Look $look -Check $run.Check
        Join-DownCheckRun -Run $run -Look $look -Check $run.Check
    }
    catch {
        $why = Get-GuardProblem -Problem $_
        Close-DownCheckNodes -Run $run
        $run.Lines = @(Get-DownCheckUnread -Why "it could not be read again: $why")
    }
    return @($run.Lines)
}

# How the task ended. A line of T-1 to T-9 that is not OK ends the step; one of T-10 to T-12 alone leaves gaps, and the step goes on.
function Test-DownCheck {
    param($Ctx)
    $run = Get-DownRun -Ctx $Ctx
    $open = @($run.Lines | Where-Object { $_.Result -ne 'OK' } | ForEach-Object { "$($_.Id)" })
    $said = Get-ChapterTwoLinesText -Lines $run.Lines
    if (@($open | Where-Object { $script:DownCheckGaps -notcontains $_ }).Count -gt 0) {
        return (New-StepCheck -Ok $true -Good "$($run.Name) is not given up yet: $said" -Stops)
    }
    if ($open.Count -gt 0) { return (New-StepCheck -Ok $true -Good "nothing of yours needs $($run.Name) any more; $said" -Gaps) }
    $sum = Get-DownCheckSum -Vms $run.Vms
    $found = "$($sum.New + $sum.Here) of $($sum.All) VMs are found on $($run.New.Name) or on this server"
    if ($sum.Given -gt 0) { $found += ", $($sum.Given) given up by name" }
    return (New-StepCheck -Ok $true -Good "$($run.Name) holds no VM; $found; $said")
}
