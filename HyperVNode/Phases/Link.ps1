# Phase 2: link this host with the Azure Local cluster. It changes Active Directory: the computer
# accounts of this host and of every node get constrained delegation, both ways. On this host it
# only refreshes the Kerberos tickets (step 2.5). No cluster node is changed.

# No cluster is named: the phase has nothing to link. Returns its exit code: 2 when the question was
# asked and left empty, 1 when nobody was asked (a settings file names none, or the session cannot ask).
function Close-LinkWithoutCluster {
    param($Cfg)
    if ((Test-AnswersRun $Cfg) -and (Test-CanAsk) -and -not (Test-GivenFixed $Cfg 'ClusterName')) {
        Write-Line 'INFO' 'No cluster is named: there is nothing to link. Phase 2 is not done.'
        return 2
    }
    Write-Line 'FAIL' ('No cluster is named: there is nothing to link. Give ClusterName in the settings file or on the command line, ' +
        'or start the wizard at the console to be asked.')
    return 1
}

# Asks for the cluster where none is named, and reads the link. A name that does not work is asked
# again (three tries), unless it came from the command line or a settings file. The name that
# worked is kept in the saved answers: phase 3 scans that cluster.
# Returns @{ Code; Link }: Link is $null when the phase ends here, with Code as its exit code.
function Read-PhaseLink {
    param($Cfg)
    for ($try = 1; $try -le 3; $try++) {
        $code = Request-WizardCluster -Cfg $Cfg
        if ($code -ne 0) { return @{ Code = $code; Link = $null } }
        if (-not $Cfg.ClusterName) { return @{ Code = (Close-LinkWithoutCluster -Cfg $Cfg); Link = $null } }
        $link = Get-ClusterLink -Cfg $Cfg -Running $true
        if (-not $link.Error) {
            if ((Test-AnswersRun $Cfg) -and $Cfg.Given -notcontains 'ClusterName') { Save-Answer -Cfg $Cfg -Key 'ClusterName' }
            return @{ Code = 0; Link = $link }
        }
        Write-Line 'FAIL' "The link with $($Cfg.ClusterName): $($link.Error)"
        if (-not (Test-CanAsk) -or (Test-GivenFixed $Cfg 'ClusterName')) { break }
        $Cfg.Given = @($Cfg.Given | Where-Object { $_ -ne 'ClusterName' })
    }
    return @{ Code = 1; Link = $null }
}

# The dry run of phase 2: what was found, what the nodes still need, and what would be written.
function Write-LinkPlan {
    param($Cfg, $Link)
    $names = (@($Link.Nodes | ForEach-Object { $_.Name }) -join ', ')
    Write-Line 'OK' "2.1 Find: $($Link.Cluster.Name) ($($Link.Cluster.Fqdn)) answers; $(@($Link.Nodes).Count) node(s) mapped: $names"
    # A need of level FAIL stops a move with that node, not this phase: the link can be made all the same.
    $needs = @(Get-ClusterNeeds -Cfg $Cfg -Link $Link)
    foreach ($need in $needs) { Write-Line $need.Level "2.2 Nodes: $($need.Long)" }
    if ($needs.Count -eq 0) { Write-Line 'OK' '2.2 Nodes: every node is up and ready on its side' }
    if (@($Link.Changes).Count -eq 0) { Write-Line 'OK' '2.3 and 2.4 Accounts: constrained delegation is set both ways (any authentication protocol)' }
    foreach ($change in @($Link.Changes)) {
        $id = Get-LinkStepId -Link $Link -Account $change.Account
        Write-Line 'TODO' "$id Account $($change.Account): $($change.What)"
    }
    if (Test-LinkTicketsDue -Link $Link) {
        Write-Line 'TODO' "2.5 Tickets: this host's Kerberos tickets are refreshed, so the setting in Active Directory is used at once"
    }
    Write-Line 'INFO' '2.6 Verify: every account is read back from Active Directory, and every node is checked'
}

# True when this host's Kerberos tickets are to be refreshed: after a change of this run, and once
# when the link was completed outside this wizard (a domain administrator ran the saved commands):
# phase 2 has then never ended as done on this server.
function Test-LinkTicketsDue {
    param($Link)
    if (@($Link.Changes).Count -gt 0) { return $true }
    $note = (Read-PhaseState)['2']
    return (-not $note -or [int]$note.code -ne 0)
}

# A warning when the signed-in account can never be acted for: it can make the link, but a move
# that it starts from a third computer fails to sign in.
function Write-LinkAccountWarning {
    $block = Get-AccountDelegationBlock
    if (-not $block) { return }
    Write-Line 'WARN' ("The account $(Get-CurrentAccount) $block`: Active Directory never lets a server act for it. It can make this link, " +
        'but a move that it starts from a third computer fails to sign in. Start moves while signed in on the source server, or with another account.')
}

# Notes on the computer accounts of the link that are trusted more widely than a move needs.
function Write-LinkTrustNotes {
    param($Link)
    $accounts = @(@{ Name = $Link.HostName; Uac = $Link.HostUac }) + @($Link.Nodes | ForEach-Object { @{ Name = $_.Name; Uac = $_.Uac } })
    foreach ($a in $accounts) {
        $note = Get-LinkTrustNote -Account "$($a.Name)" -Uac ([int64]$a.Uac)
        if ($note) { Write-Line 'WARN' $note }
    }
}

# The step that changes one account: 2.3 for this host, 2.4 for the node (2.4a, 2.4b ... when the
# cluster has several nodes, in the order of its node list).
function Get-LinkStepId {
    param($Link, [string]$Account)
    if ($Account -ieq $Link.HostName) { return '2.3' }
    $names = @($Link.Nodes | ForEach-Object { "$($_.Name)" })
    if ($names.Count -le 1) { return '2.4' }
    $at = [array]::IndexOf(@($names | ForEach-Object { $_.ToUpperInvariant() }), $Account.ToUpperInvariant())
    return ('2.4' + [string][char]([int][char]'a' + [math]::Max(0, $at)))
}

# The steps of phase 2: the two readings (done by now), one step per account, the tickets, the proof.
function Get-LinkSteps {
    param($Link)
    $steps = @(
        (New-FlowStep -Id '2.1' -Name 'Find the cluster' -Needed $false),
        (New-FlowStep -Id '2.2' -Name 'Check the nodes' -Needed $false),
        (New-LinkAccountStep -Link $Link -Id '2.3' -Account $Link.HostName))
    foreach ($n in @($Link.Nodes)) { $steps += New-LinkAccountStep -Link $Link -Id (Get-LinkStepId -Link $Link -Account $n.Name) -Account $n.Name }
    $why = @('Hyper-V on this host then asks for new tickets, so the setting in Active Directory is used at once and not hours later.')
    if (@($Link.Changes).Count -eq 0) { $why += 'The link was completed outside this wizard: this host has not asked for new tickets since.' }
    $tickets = @{ Id = '2.5'; Name = 'Tickets'; Needed = (Test-LinkTicketsDue -Link $Link); Changes = 'server'; OnNo = 'skip'; Why = $why
        What = "throws away the Kerberos tickets of this server's system account. They come back by themselves."
        Command = 'klist.exe -li 0x3e7 purge' }
    $steps += New-FlowStep @tickets -Action { Reset-LinkTickets }
    $proof = @{ Id = '2.6'; Name = 'Verify'; What = 'reads every account back from Active Directory and checks every node again.'
        Why = 'the phase is done when the proof says so, not when the changes were sent.' }
    $steps += New-FlowStep @proof -Action { param($c) Read-LinkProof -Ctx $c } -Check { param($c) Test-LinkProof -Ctx $c }
    return $steps
}

# Runs the steps and closes the phase. Returns the exit code: 0 the link is complete, 1 it is not
# complete yet, 2 stopped by the operator, 3 a step failed.
function Complete-PhaseLink {
    param($Cfg, $Link)
    $ctx = @{ Exit = $null; Cfg = $Cfg; Link = $Link; Done = @(); After = $null }
    $run = Invoke-FlowSteps -Title 'Phase 2 - Link with the cluster' -Steps (Get-LinkSteps -Link $Link) -Ctx $ctx
    if ($run.Exit -ne 0) { return $run.Exit }
    if (@($ctx.After.Changes).Count -gt 0) {
        Write-Line 'WARN' 'Phase 2 is not complete: some accounts are still to change. Choose phase 2 again when you are ready.'
        return 1
    }
    $after = $ctx.After
    $open = @($after.Nodes | Where-Object { (Get-ClusterNodeReadiness -Cfg $Cfg -Node $_ -HostFlag ([bool]$after.HostFlag)).Result -ne 'PASS' })
    if ($open.Count -eq 0) {
        Write-Line 'OK' 'Phase 2 is complete: this host and the cluster can move VMs to each other. No cluster node was changed.'
        return 0
    }
    Write-Line 'OK' 'Phase 2 is complete: constrained delegation is set both ways. No cluster node was changed.'
    Write-Line 'WARN' ("Not every node is ready on its own side: $(@($open | ForEach-Object { $_.Name }) -join ', ') (the lines of step 2.6 say what). " +
        "The cluster's administrator changes that; this wizard never changes a cluster node.")
    return 0
}

# Phase 2. Returns the exit code.
function Invoke-PhaseLink {
    param($Cfg)
    Write-Title 'Phase 2 - Link with the cluster'
    Write-Explain 'Lets this host and the Azure Local cluster move VMs to each other (shared-nothing live migration).',
        'It changes Active Directory: the computer accounts of this host and of every node get constrained delegation.',
        "On this host it only refreshes the Kerberos tickets. No cluster node is changed.",
        'It needs a domain account that may set delegation (Domain Admins may).'
    if (Test-HyperVMissing) { return 1 }
    $read = Read-PhaseLink -Cfg $Cfg
    if (-not $read.Link) { return $read.Code }
    $link = $read.Link
    Write-Section "CLUSTER $($link.Cluster.Name)"
    Show-ClusterLink $link
    Write-Title 'Dry run first: nothing is changed'
    Write-LinkPlan -Cfg $Cfg -Link $link
    Write-LinkAccountWarning
    Write-LinkTrustNotes -Link $link
    if (Test-LinkTicketsDue -Link $link) {
        $stop = Confirm-PhaseSteps -Phase 2
        if ($null -ne $stop) { return $stop }
    }
    return (Complete-PhaseLink -Cfg $Cfg -Link $link)
}
