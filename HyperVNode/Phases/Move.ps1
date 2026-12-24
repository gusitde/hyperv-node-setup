# Step 5: move VMs between the old cluster and this server, in both directions, while they run
# (shared-nothing live migration with their disks) where Hyper-V moves them directly, and shut down
# and by copy where it does not (Move/CopyPlan.ps1); a VM that is off is moved as it is. The page
# reads first and warns; then the operator chooses one flow: prove the path with the test VM, move
# VMs from the cluster to this server, move VMs from this server to the cluster, or finish what an
# earlier run left half done; and, while the record names old disk files that a move by copy kept
# at its source, remove those files. Each VM is checked, explained and asked on its own. The cluster
# commands run on this server; step 5 opens no remote session.

# The WARN line "Microsoft and live moves": always on the page.
function Write-MoveLiveWarning {
    Write-Line 'WARN' ("$($script:MoveLiveWords -join ' ') This wizard moves a running VM with Hyper-V's own commands only after your yes.")
}

# The link and the nodes of the run: the cluster's name, the name its commands are sent to, this
# server's full name, the usable nodes, an INFO line for each node that is not usable, and one INFO
# line when a usable node and this server run two editions of Windows (Move/Pair.ps1).
function Set-MoveRunLink {
    param($Run, $Link)
    $Run.Link = $Link
    $Run.Cluster = "$($Link.Cluster.Name)"
    $Run.HostFqdn = "$($Link.HostFqdn)"
    $nodes = Get-UsableNodes -Cfg $Run.Cfg -Link $Link
    $Run.Nodes = @($nodes.Usable)
    $Run.Others = @($nodes.Others)
    foreach ($other in $Run.Others) { Write-Line 'INFO' "$($other.Name) is not used by step 5: $($other.Why)." }
    if (@($Run.Nodes | Where-Object { $_.TwoEditions }).Count -gt 0) { Write-Line 'INFO' $script:MoveEditionsLinkLine }
    $Run.ClusterAddress = Get-MoveClusterAddress -Link $Link -Nodes $Run.Nodes
}

# True when the management of the cluster answers under $Address (Get-Cluster). False when it does
# not, or when the cluster commands are not on this server. Asked quietly: a cluster that does not
# answer under its own name is expected (a node then takes the commands), not an error of the run.
function Test-MoveClusterAnswers {
    param([string]$Address)
    try { return [bool](Get-Cluster -Name $Address -ErrorAction SilentlyContinue) } catch { return $false }
}

# The name the cluster commands of step 5 are sent to: the cluster's full name when its management
# answers there, else the full name of the first usable node that answers (the cluster commands take
# a node's name as well). Seen on a real Azure Local cluster: under its own network name the cluster
# answered "the name used to access the cluster is not currently available; try a cluster node name".
# The nodes are those of the link, each confirmed under its own account.
function Get-MoveClusterAddress {
    param($Link, [object[]]$Nodes)
    $name = "$($Link.Cluster.Name)"
    if (Test-ComputerFqdn "$($Link.Cluster.Fqdn)") { $name = "$($Link.Cluster.Fqdn)" }
    if (Test-MoveClusterAnswers -Address $name) { return $name }
    foreach ($node in @($Nodes)) {
        $fqdn = "$($node.Fqdn)"
        if (-not (Test-ComputerFqdn $fqdn) -or -not (Test-MoveClusterAnswers -Address $fqdn)) { continue }
        Write-Line 'INFO' "The cluster's management does not answer under $name; its commands go to its node $fqdn."
        return $fqdn
    }
    return $name
}

# Gate 4: a cluster is named. When none is, it is asked for as step 2 and the validation of the
# first day ask (Request-WizardCluster: only when somebody can answer). Returns $null to go on, else
# the exit code: that of the question, or 1 with the FAIL line when still no cluster is named.
function Request-MoveCluster {
    param($Cfg)
    if ("$($Cfg.ClusterName)") { return $null }
    $code = Request-WizardCluster -Cfg $Cfg
    if ($code -ne 0) { return $code }
    if ("$($Cfg.ClusterName)") { return $null }
    Write-Line 'FAIL' ('No cluster is named: step 5 needs the cluster that the VMs move to and from. Give ClusterName in the settings file or ' +
        'on the command line, or answer the question at the console.')
    return 1
}

# The gates of step 5, each a FAIL line: this server is a cluster node, the folder of the wizard is
# open to others, Hyper-V does not run, no cluster is named (it is asked for first when somebody can
# answer, and kept as step 2 keeps it), the link cannot be read, no node is usable. Beside a new cluster
# it is asked which one is meant (Phases/MoveWhich.ps1). Returns $null to go on, else the exit code (1, or
# that of a question about the cluster).
function Test-MovePhaseGates {
    param($Run)
    if (Test-ThisIsClusterNode) { return 1 }
    if (Stop-AtOpenFolder -What 'Step 5') { return 1 }
    if (Test-HyperVMissing) { return 1 }
    $stop = Select-MoveCluster -Run $Run
    if ($null -ne $stop) { return $stop }
    $asked = (-not "$($Run.Cfg.ClusterName)")
    $stop = Request-MoveCluster -Cfg $Run.Cfg
    if ($null -ne $stop) { return $stop }
    $link = Get-ClusterLink -Cfg $Run.Cfg -Running $true
    if ($link.Error) {
        Write-Line 'FAIL' "The link with $($Run.Cfg.ClusterName): $($link.Error)"
        if ("$($link.Error)" -match 'refuses the account') { Write-RightsMoveNeeds }
        return 1
    }
    if ($asked -and (Test-AnswersRun $Run.Cfg) -and $Run.Cfg.Given -notcontains 'ClusterName') { Save-Answer -Cfg $Run.Cfg -Key 'ClusterName' }
    Set-MoveRunLink -Run $Run -Link $link
    if (@($Run.Nodes).Count -gt 0) { return $null }
    Write-Line 'FAIL' "No node of $($Run.Cluster) can be used by step 5 (the INFO lines above say why). Nothing was moved."
    Write-MoveStepTwoWay -Run $Run
    return 1
}

# The WARN line about a record that another computer wrote: it is not used, and what happens to it.
# The first save of this server's record copies it first (Write-MoveRecordFile, Save-MoveOtherRecord:
# the copy is named by Get-MoveKeepPath) and then writes over it; when the copy cannot be made, the
# task that saves fails before it changes anything.
function Get-MoveOtherRecordText {
    param($Record, [string]$Path)
    $who = $Record.Computer
    if (-not $who) { $who = 'another computer' }
    $said = "$Path was written on ${who}: it is not used."
    try { $copy = Get-MoveKeepPath -Path $Path -Computer "$($Record.Computer)" }
    catch {
        return ("$said No copy of it can be made ($(Get-MoveErrorLine $_)), so no move and no change of a cluster role can start while it is " +
            'there: move it away first.')
    }
    return ("$said Before the first move or change of a cluster role, step 5 copies it to $copy and then writes this server's own record in " +
        'its place; when that copy cannot be made, nothing is changed.')
}

# Reads the record of the moves into the run and says what it is. Returns $null to go on, or 1 for a
# record that cannot be read: it is never taken for an empty one and never written over.
function Open-MoveRecord {
    param($Run)
    $record = Read-MoveRecord
    $Run.Record = $record
    $path = $record.Path
    Write-Line 'INFO' "The record of the moves: $path"
    if ($record.State -eq 'none') { Write-Line 'INFO' 'It is made with the first move. Keep it with the script: a new version needs it in its folder.' }
    if ($record.State -eq 'other') { Write-Line 'WARN' (Get-MoveOtherRecordText -Record $record -Path $path) }
    if ($record.State -ne 'broken') { return $null }
    Write-Line 'FAIL' ("The record of the moves $path cannot be read ($($record.Why)). It is never taken for an empty record and never written over: " +
        "put $path.bak in its place, or move the broken file away, then start step 5 again.")
    return 1
}

# Task C.1: the cluster commands on this server.
function New-ClusterToolsStep {
    $step = @{ Id = 'C.1'; Name = 'Cluster commands'; Changes = 'server'; Command = 'Install-WindowsFeature -Name RSAT-Clustering-PowerShell'
        What = @(('installs the Windows feature RSAT-Clustering-PowerShell on this server: the PowerShell commands for a failover cluster. ' +
            'Nothing else comes with it: no cluster service, no restart, and this server does not become a node.'))
        Why = @(("step 5 reads the cluster role of a VM with these commands and, after your yes, takes a VM out of the cluster's care or puts it " +
            'back. They must run here: inside a remote session on a node they are refused.'))
        Ask = 'Install the cluster commands on this server?'; Again = $true }
    $step.Action = { param($c) $c.Restart = Install-ClusterTools }
    $step.Check = { param($c) Test-ClusterToolsStep -Ctx $c }
    return (New-FlowStep @step)
}

# Reads task C.1 back: Windows did not ask for a restart, Get-ClusterGroup is found, and the commands load in this
# PowerShell window (the module is imported and Get-ClusterGroup is found: Prereq/Show.ps1).
function Test-ClusterToolsStep {
    param($Ctx)
    $good = 'the cluster commands are on this server, and they load in this PowerShell window'
    $restart = 'Windows asks for a restart after the feature: restart this server, then choose step 5 again'
    if ($Ctx.Restart) { return (New-StepCheck -Ok $false -Good $good -Bad $restart) }
    if (-not (Test-ClusterTools)) { return (New-StepCheck -Ok $false -Good $good -Bad 'Get-ClusterGroup is still not found on this server') }
    $load = Test-PrereqLoads -Module 'FailoverClusters' -Probe 'Get-ClusterGroup'
    return (New-StepCheck -Ok $load.Ok -Good $good -Bad "$($load.Why), then choose step 5 again")
}

# The INFO line of a session that cannot ask.
function Write-MoveCannotAsk {
    Write-Line 'INFO' 'This session cannot ask: nothing is moved. Start Setup-HyperVNode.ps1 at the console of the server and choose step 5.'
}

# Flow C: installs the cluster commands when this server lacks them (one asked task). Returns $null to
# go on, or the exit code: 2 after a no, 3 when the task failed, 0 in a session that cannot ask.
# After the install the name for the cluster commands is picked again: the gates picked it while no
# cluster command was here, so no name could answer and the cluster's own name was kept. Seen on the
# first run of step 5 against a real Azure Local cluster: every command of that run then failed with
# "the name used to access the cluster is not currently available", until step 5 was chosen again.
function Invoke-ClusterToolsFlow {
    param($Run)
    if (Test-ClusterTools) { return $null }
    Write-Line 'INFO' 'The cluster commands (the Windows feature RSAT-Clustering-PowerShell) are not on this server.'
    if (-not (Test-CanAsk)) { Write-MoveCannotAsk; return 0 }
    $ctx = @{ Exit = $null; Restart = $false }
    $flow = Invoke-FlowSteps -Title 'Cluster commands for this server' -Steps @(New-ClusterToolsStep) -Ctx $ctx
    if ($flow.Exit -ne 0) { return $flow.Exit }
    if ($Run.Link) { $Run.ClusterAddress = Get-MoveClusterAddress -Link $Run.Link -Nodes $Run.Nodes }
    return $null
}

# The page of step 5 after the gates: the warnings of this run and the state, read now.
function Write-MovePhasePage {
    param($Run)
    Write-MoveWarnings -Run $Run
    Read-MoveState -Run $Run
}

# What can be chosen. While something is left half done (a VM without the cluster's care, or one that
# Hyper-V is busy with), only "Finish what was left" for each VM that can be finished and "Back to
# the first page". "Remove the old files that earlier moves kept" is offered while the record names
# kept files. Returns @{ Flow = 'T'|'I'|'O'|'K'|'F'|''; Entry }: '' for back or no usable answer.
function Select-MovePhaseFlow {
    param($Run)
    $choices = @()
    if (@($Run.Left | Where-Object { $_.Lock }).Count -gt 0) {
        foreach ($row in @($Run.Left | Where-Object { $_.Offer })) {
            $choices += @{ Text = "Finish what was left: put $($row.Entry.vm) back under the cluster's care"; Flow = 'F'; Entry = $row.Entry }
        }
    }
    else {
        $choices += @{ Text = 'Prove the path: make a test VM in the cluster and move it to this server'; Flow = 'T'; Entry = $null }
        $choices += @{ Text = 'Move VMs from the cluster to this server'; Flow = 'I'; Entry = $null }
        $choices += @{ Text = 'Move VMs from this server to the cluster'; Flow = 'O'; Entry = $null }
        if (@(Get-MoveKeptEntries -Record $Run.Record).Count -gt 0) { $choices += @{ Text = $script:MoveKeepChoice; Flow = 'K'; Entry = $null } }
    }
    $choices += @{ Text = 'Back to the first page'; Flow = ''; Entry = $null }
    $pick = Read-Choice -Question 'What would you like to do?' -Options @($choices | ForEach-Object { $_.Text })
    if ($pick -lt 0) { return @{ Flow = ''; Entry = $null } }
    return @{ Flow = $choices[$pick].Flow; Entry = $choices[$pick].Entry }
}

# Runs the chosen flow once. Returns its exit code; 2 for "Back to the first page" (nothing was done).
function Invoke-MovePhaseFlow {
    param($Run, $Pick)
    switch ($Pick.Flow) {
        'T' { return (Invoke-MoveProve -Run $Run) }
        'I' { return (Invoke-MoveIn -Run $Run) }
        'O' { return (Invoke-MoveOut -Run $Run) }
        'K' { return (Invoke-MoveKept -Run $Run) }
        'F' { return (Invoke-MoveFinish -Run $Run -Entry $Pick.Entry) }
    }
    return 2
}

# Step 5. Returns the exit code: 0 done, 1 cannot go on or not complete, 2 stopped by the operator,
# 3 a task failed.
function Invoke-PhaseMove {
    param($Cfg)
    Write-Title 'Step 5 - Move VMs'
    Write-Explain 'Moves VMs between the cluster and this server, with their disks: while they run where Windows moves them directly,',
        'shut down and by copy where it does not. Between two editions (Windows Server and Azure Local) every move is by copy,',
        'told by the editions, and Hyper-V is not asked; between servers of one edition Hyper-V itself is asked which.',
        'Each VM is checked, explained and asked on its own.'
    Write-MoveLiveWarning
    $run = New-MoveRun -Cfg $Cfg
    $stop = Test-MovePhaseGates -Run $run
    if ($null -eq $stop) { $stop = Open-MoveRecord -Run $run }
    if ($null -eq $stop) { $stop = Invoke-ClusterToolsFlow -Run $run }
    if ($null -ne $stop) { return [int]$stop }
    Read-MoveRunFacts -Run $run
    Write-MovePhasePage -Run $run
    if (-not (Test-CanAsk)) {
        Write-MoveCannotAsk
        return [int](@($run.Left | Where-Object { $_.Level -eq 'WARN' }).Count -gt 0)
    }
    $pick = Select-MovePhaseFlow -Run $run
    $code = Invoke-MovePhaseFlow -Run $run -Pick $pick
    Set-PhaseRepaired -Count $run.Repaired
    return $code
}
