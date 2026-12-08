# Phase 2, the end: the Kerberos tickets, and the proof. Everything is read again from Active
# Directory and from the nodes, and shown account by account and node by node.

# Throws away the Kerberos tickets of the system account of this computer, so that the Hyper-V
# service asks for new ones under the new delegation setting. They come back by themselves.
function Invoke-TicketPurge {
    try {
        # By its full path: the program of Windows, not one of the same name found elsewhere on the path.
        $klist = Join-Path (Join-Path "$env:SystemRoot" 'System32') 'klist.exe'
        $null = & $klist -li 0x3e7 purge 2>&1
        return ($LASTEXITCODE -eq 0)
    }
    catch { return $false }
}

# Step 2.5: this host's Kerberos tickets are thrown away, so that the new setting is used at once.
function Reset-LinkTickets {
    if (-not (Invoke-TicketPurge)) { throw 'klist.exe -li 0x3e7 purge did not work: run it yourself, or restart this host, before the first move' }
    Write-Line 'OK' "this host's Kerberos tickets are refreshed"
}

# One account of the link as its line in the proof: how many of its names are there, and the setting.
function ConvertTo-LinkAccountLine {
    param([string]$Account, [int]$Need, [int]$Missing, [bool]$Flag)
    $protocol = 'NO'
    if ($Flag) { $protocol = 'yes' }
    return [pscustomobject]@{ Account = $Account; 'May delegate to' = "$($Need - $Missing) of $Need name(s)"; 'Any protocol' = $protocol }
}

# The accounts of a link that was just read, one line each: this host first, then every node.
function Get-LinkAccountLines {
    param($Link)
    $hostNeed = 0; $hostMissing = 0
    foreach ($n in @($Link.Nodes)) {
        $hostNeed += @(Get-MoveSpns -Short $n.Name -Fqdn $n.Fqdn).Count
        $hostMissing += @($n.ToNodeMissing).Count
    }
    $lines = @(ConvertTo-LinkAccountLine -Account $Link.HostName -Need $hostNeed -Missing $hostMissing -Flag ([bool]$Link.HostFlag))
    $nodeNeed = @(Get-MoveSpns -Short $Link.HostName -Fqdn $Link.HostFqdn).Count
    foreach ($n in @($Link.Nodes)) {
        $lines += ConvertTo-LinkAccountLine -Account $n.Name -Need $nodeNeed -Missing @($n.FromNodeMissing).Count -Flag ([bool]$n.NodeFlag)
    }
    return $lines
}

# Says whether another domain controller has the change already. Active Directory copies a change
# to its other domain controllers within minutes; until then a move can fail with a sign-in error.
function Write-LinkReplication {
    param($Link)
    $other = Get-OtherDomainController -Not $Link.Server
    if (-not $Link.Server -or -not $other) { return }
    $there = Get-DirectoryComputer -Name $Link.HostName -Domain $Link.Domain -Server $other
    $here = Get-DirectoryComputer -Name $Link.HostName -Domain $Link.Domain -Server $Link.Server
    if ($there.Found -and @($there.Targets).Count -ge @($here.Targets).Count) {
        Write-Line 'OK' "The domain controller $other has the change too."
        return
    }
    Write-Line 'INFO' ("The domain controller $other has not got the change yet: Active Directory copies it within minutes. " +
        'Until then a move can fail with a sign-in error; if it still does afterwards, refresh the tickets of this host again (klist.exe -li 0x3e7 purge).')
}

# What a failed second reading says first when this run wrote before it. The error of a link can
# say that nothing is written: at step 2.6 that holds from there on only, so the accounts that this
# run wrote are named before it.
function Get-LinkWrittenNote {
    param($Ctx)
    if (@($Ctx.Done).Count -eq 0) { return '' }
    return " (what this run wrote before stays written: $(@($Ctx.Done) -join ', '))"
}

# Step 2.6: reads the link again and shows the proof.
function Read-LinkProof {
    param($Ctx)
    $Ctx.After = Get-ClusterLink -Cfg $Ctx.Cfg -Running $true
    if ($Ctx.After.Error) { throw "the link could not be read again$(Get-LinkWrittenNote -Ctx $Ctx): $($Ctx.After.Error)" }
    Write-Table (Get-LinkAccountLines -Link $Ctx.After)
    foreach ($n in @($Ctx.After.Nodes)) {
        $verdict = Get-ClusterNodeReadiness -Cfg $Ctx.Cfg -Node $n -HostFlag ([bool]$Ctx.After.HostFlag)
        Write-Line $verdict.Result "Node $($n.Name): $($verdict.Detail)"
    }
    if ($Ctx.Done.Count -gt 0) { Write-LinkReplication -Link $Ctx.After }
}

# The check of 2.6 says what the proof found. It cannot fail the step, on purpose: an account that
# is still to change (a step was declined, or Active Directory refused) and a node that was left
# out are the phase's result "not complete" (exit code 1), which Complete-PhaseLink gives; a failed
# step would hide it. With nodes left out the sentence says for how many nodes the delegation is
# set, and names the others.
function Test-LinkProof {
    param($Ctx)
    $open = @($Ctx.After.Changes | ForEach-Object { $_.Account })
    $left = @(Get-LinkLeftOut -Link $Ctx.After | ForEach-Object { "$($_.Name)" })
    $nodes = @($Ctx.After.Nodes).Count
    $done = "constrained delegation is set both ways for all $nodes node(s)"
    if ($left.Count -gt 0) { $done = "constrained delegation is set both ways for $($nodes - $left.Count) of $nodes node(s)" }
    if ($open.Count -gt 0) { $done = "the link is NOT complete yet: still to change: $($open -join ', ')" }
    if ($left.Count -gt 0) { $done += "; left out: $($left -join ', ') (a node that could not be asked gets nothing written)" }
    return (New-StepCheck -Ok $true -Good $done)
}
