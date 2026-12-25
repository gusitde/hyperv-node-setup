# Step 2: link this host with the Azure Local cluster. It changes Active Directory: the computer
# accounts of this host and of every node get constrained delegation, both ways. On this host it
# only refreshes the Kerberos tickets (task 2.5). No cluster node is changed.

# No cluster is named: the step has nothing to link. Returns its exit code: 2 when the question was
# asked and left empty, 1 when nobody was asked (a settings file names none, or the session cannot ask).
function Close-LinkWithoutCluster {
    param($Cfg)
    if ((Test-AnswersRun $Cfg) -and (Test-CanAsk) -and -not (Test-GivenFixed $Cfg 'ClusterName')) {
        Write-Line 'INFO' 'No cluster is named: there is nothing to link. Step 2 is not done.'
        return 2
    }
    Write-Line 'FAIL' ('No cluster is named: there is nothing to link. Give ClusterName in the settings file or on the command line, ' +
        'or start the wizard at the console to be asked.')
    return 1
}

# Asks for the cluster where none is named, and reads the link. A name that does not work is asked
# again (three tries), unless it came from the command line or a settings file. The name that
# worked is kept in the saved answers: step 3 scans that cluster. A link that stops at the
# cluster's own account (its Stop: no host or node was read) is handed on: the stops of
# Invoke-PhaseLink say so. A link that the identity check refused sets aside the commands file of
# an earlier run.
# Returns @{ Code; Link }: Link is $null when the step ends here, with Code as its exit code.
function Read-PhaseLink {
    param($Cfg)
    for ($try = 1; $try -le 3; $try++) {
        $code = Request-WizardCluster -Cfg $Cfg
        if ($code -ne 0) { return @{ Code = $code; Link = $null } }
        if (-not $Cfg.ClusterName) { return @{ Code = (Close-LinkWithoutCluster -Cfg $Cfg); Link = $null } }
        $link = Get-ClusterLink -Cfg $Cfg -Running $true -ForWrite $true
        if (-not $link.Error) {
            if ((Test-AnswersRun $Cfg) -and $Cfg.Given -notcontains 'ClusterName') { Save-Answer -Cfg $Cfg -Key 'ClusterName' }
            return @{ Code = 0; Link = $link }
        }
        Write-Line 'FAIL' "The link with $($Cfg.ClusterName): $($link.Error)"
        if ($link.Refused) { Move-DelegationCommandsAside }
        if (-not (Test-CanAsk) -or (Test-GivenFixed $Cfg 'ClusterName')) { break }
        $Cfg.Given = @($Cfg.Given | Where-Object { $_ -ne 'ClusterName' })
    }
    return @{ Code = 1; Link = $null }
}

# The account lines of the dry run, in the order of the tasks: a change is a TODO line, and a node
# that is left out is a WARN line that says why it could not be asked and until when nothing is
# written for it (Get-LinkUntilText). Every change is shown, also one whose account is neither this
# host nor a node (there is none; it would come last), and each account once.
function Write-LinkPlanAccounts {
    param($Link)
    $left = @(Get-LinkLeftOut -Link $Link)
    if (@($Link.Changes).Count -eq 0 -and $left.Count -eq 0) {
        Write-Line 'OK' '2.3 and 2.4 Accounts: constrained delegation is set both ways (any authentication protocol)'
    }
    $accounts = @("$($Link.HostName)") + @($Link.Nodes | ForEach-Object { "$($_.Name)" })
    $accounts += @($Link.Changes | ForEach-Object { "$($_.Account)" } | Where-Object { $accounts -notcontains $_ })
    foreach ($account in @($accounts | Select-Object -Unique)) {
        $id = Get-LinkStepId -Link $Link -Account $account
        foreach ($change in @($Link.Changes | Where-Object { $_.Account -ieq $account })) {
            Write-Line 'TODO' "$id Account $($change.Account): $($change.What)"
        }
        $node = @($left | Where-Object { $_.Name -ieq $account }) | Select-Object -First 1
        if (-not $node) { continue }
        Write-Line 'WARN' ("$id Account $account`: $(Get-LinkLeftOutText -Link $Link -Node $node). Nothing is written for it until " +
            "$(Get-LinkUntilText -Node $node): no change of its account, and none of its names on $($Link.HostName).")
    }
}

# The dry run of step 2: what was found, what the nodes still need, and what would be written.
function Write-LinkPlan {
    param($Cfg, $Link)
    $names = (@($Link.Nodes | ForEach-Object { $_.Name }) -join ', ')
    Write-Line 'OK' "2.1 Find: $($Link.Cluster.Name) ($($Link.Cluster.Fqdn)) answers; $(@($Link.Nodes).Count) node(s) mapped: $names"
    # A need of level FAIL stops a move with that node, not this step: the link can be made all the same.
    $needs = @(Get-ClusterNeeds -Cfg $Cfg -Link $Link)
    foreach ($need in $needs) { Write-Line $need.Level "2.2 Nodes: $($need.Long)" }
    if ($needs.Count -eq 0) { Write-Line 'OK' '2.2 Nodes: every node is up and ready on its side' }
    Write-LinkPlanAccounts -Link $Link
    if (Test-LinkTicketsDue -Link $Link) {
        Write-Line 'TODO' "2.5 Tickets: this host's Kerberos tickets are refreshed, so the setting in Active Directory is used at once"
    }
    Write-Line 'INFO' '2.6 Verify: every account is read back from Active Directory, and every node is checked'
}

# True when this host's Kerberos tickets are to be refreshed: after a change of this run, and once
# when the link was completed outside this wizard (a domain administrator ran the saved commands):
# step 2 has then never ended as done on this server, or only as not needed. Not while a node is left out and
# nothing is changed: the link is then not complete, and the run that writes the rest refreshes the tickets.
function Test-LinkTicketsDue {
    param($Link)
    if (@($Link.Changes).Count -gt 0) { return $true }
    if (@(Get-LinkLeftOut -Link $Link).Count -gt 0) { return $false }
    $note = (Read-PhaseState)['2']
    return (-not $note -or [int]$note.code -ne 0 -or [bool]"$($note.notNeeded)")
}

# Asks whether the tasks of step 2 are gone through. Returns $null to go on, else the exit code of the step. When this
# server and every node run two editions of Windows, no VM needs the link: a no then settles the step (exit code 0),
# and the first page marks it as not needed for this cluster. A line before the question says so.
function Confirm-LinkSteps {
    param($Link)
    $free = (Test-ClusterLinkTwoEditions -Link $Link)
    $name = "$($Link.Cluster.Name)"
    if ($free -and (Test-CanAsk)) {
        Write-Line 'INFO' "None of this is needed for ${name}: VMs move by copy. Answer no, and the first page marks step 2 as not needed."
    }
    $stop = Confirm-PhaseSteps -Phase 2
    if (-not $free -or $stop -ne 2) { return $stop }
    Set-PhaseNotNeeded -Cluster $name
    Write-Line 'OK' "Step 2 is not needed for ${name}: VMs move by copy between this server and its nodes."
    return 0
}

# A warning when the signed-in account can never be acted for: it can make the link, but a move
# that it starts from a third computer fails to sign in.
function Write-LinkAccountWarning {
    $block = Get-AccountDelegationBlock
    if (-not $block) { return }
    Write-Line 'WARN' ("The account $(Get-CurrentAccount) $block`: Active Directory never lets a server act for it. It can make this link, " +
        'but a move that it starts from a third computer fails to sign in. Start moves while signed in on the source server, or with another account.')
}

# The advice under a stop at a domain controller or a protected account ($Found: the accounts that
# the stop names; $Is: what they are). A node among them was named by the cluster: then $NodeAdvice.
# Otherwise the advice names the account of this host, the cluster's own account, or both: a domain
# administrator looks at them, the cluster's node list did not name them.
function Get-LinkStopAdvice {
    param($Link, [string[]]$Found, [string]$Is, [string]$NodeAdvice)
    $cluster = "$($Link.Cluster.Name)"
    if (@($Found | Where-Object { $_ -ine $Link.HostName -and $_ -ine $cluster }).Count -gt 0) { return $NodeAdvice }
    $advice = @()
    if (@($Found | Where-Object { $_ -ieq $Link.HostName }).Count -gt 0) { $advice += "Have a domain administrator look at why the account of this host $Is." }
    if (@($Found | Where-Object { $_ -ieq $cluster }).Count -gt 0) {
        $advice += "Have a domain administrator look at why the account of the cluster $cluster $Is."
    }
    return ($advice -join ' ')
}

# Says so and returns $true when a computer account of the link is a domain controller: the link is
# then not made at all. After the link, whoever controls one side can act as any user on the other;
# with a domain controller on one side that would reach the whole domain. The cluster itself says
# which computers are its nodes, so a wrong answer there must never get this far. The advice names
# the cluster's node list only when a node is among them (Get-LinkStopAdvice).
function Stop-LinkAtDomainController {
    param($Link)
    $found = @(Get-LinkDomainControllers -Link $Link)
    if ($found.Count -eq 0) { return $false }
    Write-Line 'FAIL' ("The link with $($Link.Cluster.Name) is not made: $($found -join ', ') is a domain controller. The wizard never sets " +
        'delegation to or from a domain controller: after the link, whoever controls one side can act as any user on the other, and on a ' +
        'domain controller that reaches the whole domain. Nothing was written.')
    $node = 'If that computer is not a node of this cluster, the cluster named a computer that does not belong to it: ' +
        'have the cluster looked at before anything else.'
    Write-Line 'INFO' (Get-LinkStopAdvice -Link $Link -Found $found -Is 'is marked as a domain controller' -NodeAdvice $node)
    return $true
}

# Says so and returns $true when a computer account of the link is one that Active Directory
# protects (adminCount 1): the link is then not made at all, for the reason that holds for a domain
# controller. Such an account is in a group like Domain Admins, or was: whoever controls the other
# side of the link could act on that computer as any user. The advice names the cluster's node list
# only when a node is among them (Get-LinkStopAdvice).
function Stop-LinkAtProtectedAccount {
    param($Link)
    $found = @(Get-LinkProtectedAccounts -Link $Link)
    if ($found.Count -eq 0) { return $false }
    $is = 'is a protected account'
    if ($found.Count -gt 1) { $is = 'are protected accounts' }
    Write-Line 'FAIL' ("The link with $($Link.Cluster.Name) is not made: $($found -join ', ') $is of the domain. Active Directory marks such an " +
        'account with adminCount 1, as it does for the members of groups like Domain Admins. The wizard sets no delegation to or from such an ' +
        'account. Nothing was written.')
    $node = 'If that computer is not a node of this cluster, the cluster named a computer that does not belong to it: ' +
        'have the cluster looked at before anything else. If it is one, have a domain administrator look at why its account is protected.'
    Write-Line 'INFO' (Get-LinkStopAdvice -Link $Link -Found $found -Is 'is protected' -NodeAdvice $node)
    return $true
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

# The task that changes one account: 2.3 for this host, 2.4 for the node (2.4a, 2.4b ... when the
# cluster has several nodes, in the order of its node list).
function Get-LinkStepId {
    param($Link, [string]$Account)
    if ($Account -ieq $Link.HostName) { return '2.3' }
    $names = @($Link.Nodes | ForEach-Object { "$($_.Name)" })
    if ($names.Count -le 1) { return '2.4' }
    $at = [array]::IndexOf(@($names | ForEach-Object { $_.ToUpperInvariant() }), $Account.ToUpperInvariant())
    return ('2.4' + [string][char]([int][char]'a' + [math]::Max(0, $at)))
}

# The tasks of step 2: the two readings (done by now), one task per account, the tickets, the proof.
function Get-LinkSteps {
    param($Link)
    $steps = @(
        (New-FlowStep -Id '2.1' -Name 'Find the cluster' -Needed $false),
        (New-FlowStep -Id '2.2' -Name 'Check the nodes' -Needed $false),
        (New-LinkWriterStep -Link $Link),
        (New-LinkAccountStep -Link $Link -Id '2.3' -Account $Link.HostName))
    foreach ($n in @($Link.Nodes)) { $steps += New-LinkAccountStep -Link $Link -Id (Get-LinkStepId -Link $Link -Account $n.Name) -Account $n.Name }
    $why = @('Hyper-V on this host then asks for new tickets, so the setting in Active Directory is used at once and not hours later.')
    if (@($Link.Changes).Count -eq 0) { $why += 'The link was completed outside this wizard: this host has not asked for new tickets since.' }
    $tickets = @{ Id = '2.5'; Name = 'Tickets'; Needed = (Test-LinkTicketsDue -Link $Link); Changes = 'server'; OnNo = 'skip'; Why = $why; Again = $true
        What = "throws away the Kerberos tickets of this server's system account. They come back by themselves."
        Command = 'klist.exe -li 0x3e7 purge' }
    $steps += New-FlowStep @tickets -Action { Reset-LinkTickets }
    $proof = @{ Id = '2.6'; Name = 'Verify'; What = 'reads every account back from Active Directory and checks every node again.'
        Why = 'the step is done when the proof says so, not when the changes were sent.' }
    $steps += New-FlowStep @proof -Action { param($c) Read-LinkProof -Ctx $c } -Check { param($c) Test-LinkProof -Ctx $c }
    return $steps
}

# Says what the link still lacks after the tasks, and returns $true when there is such a thing:
# accounts that are still to change (a task was declined), and nodes that are left out because they
# could not be asked, with what to do before step 2 is chosen again (Get-LinkAgainText). $Link is
# the link as task 2.6 read it again.
function Write-LinkNotComplete {
    param($Link)
    $open = (@($Link.Changes).Count -gt 0)
    if ($open) { Write-Line 'WARN' 'Step 2 is not complete: some accounts are still to change. Choose step 2 again when you are ready.' }
    $left = @(Get-LinkLeftOut -Link $Link)
    if ($left.Count -eq 0) { return $open }
    Write-Line 'WARN' ("Step 2 is not complete for $(@($left | ForEach-Object { $_.Name }) -join ', '): a node that could not be asked whether " +
        "it belongs to $($Link.Cluster.Name) gets nothing written. $(ConvertTo-SentenceText (Get-LinkAgainText -Nodes $left))")
    return $true
}

# Runs the tasks and closes the step. Returns the exit code: 0 the link is complete, 1 it is not
# complete yet (an account is still to change, or a node was left out), 2 stopped by the operator,
# 3 a task failed.
function Complete-PhaseLink {
    param($Cfg, $Link)
    $ctx = @{ Exit = $null; Cfg = $Cfg; Link = $Link; Done = @(); After = $null; Writer = $null; Refused = $false; ByFile = '' }
    $run = Invoke-FlowSteps -Title 'Step 2 - Link with the cluster' -Steps (Get-LinkSteps -Link $Link) -Ctx $ctx
    if ($run.Exit -ne 0) { return $run.Exit }
    if (Write-LinkNotComplete -Link $ctx.After) { return 1 }
    $after = $ctx.After
    $open = @($after.Nodes | Where-Object { (Get-ClusterNodeReadiness -Cfg $Cfg -Node $_ -HostFlag ([bool]$after.HostFlag)).Result -ne 'PASS' })
    if ($open.Count -eq 0) {
        Write-Line 'OK' 'Step 2 is complete: this host and the cluster can move VMs to each other. No cluster node was changed.'
        return 0
    }
    Write-Line 'OK' 'Step 2 is complete: constrained delegation is set both ways. No cluster node was changed.'
    Write-Line 'WARN' ("Not every node is ready on its own side: $(@($open | ForEach-Object { $_.Name }) -join ', ') (the lines of task 2.6 say what). " +
        "The cluster's administrator changes that; this wizard never changes a cluster node.")
    return 0
}

# Step 2. Returns the exit code. When this server and every node run two editions of Windows, an
# INFO line says that VMs move between them by copy and that step 2 is not needed for that; the
# step can still be run (Move/Pair.ps1), and a no at its question settles it (Confirm-LinkSteps).
function Invoke-PhaseLink {
    param($Cfg)
    Write-Title 'Step 2 - Link with the cluster'
    Write-Explain 'Lets this host and the Azure Local cluster move VMs to each other (shared-nothing live migration).',
        'It changes Active Directory: the computer accounts of this host and of every node get constrained delegation.',
        "On this host it only refreshes the Kerberos tickets. No cluster node is changed.",
        'After it, this host and the nodes trust each other fully: whoever controls one of them can act on the others as any user.',
        'It needs a domain account that may set delegation (Domain Admins may).'
    if (Stop-AtOpenFolder -What 'Step 2') { return 1 }
    if (Test-HyperVMissing) { return 1 }
    $read = Read-PhaseLink -Cfg $Cfg
    if (-not $read.Link) { return $read.Code }
    $link = $read.Link
    if (-not $link.Stop) { Write-Section "CLUSTER $($link.Cluster.Name)"; Show-ClusterLink $link }
    if (Test-ClusterLinkTwoEditions -Link $link) { Write-Line 'INFO' $script:LinkEditionsLine }
    if (Stop-LinkAtDomainController -Link $link) { return 1 }
    if (Stop-LinkAtProtectedAccount -Link $link) { return 1 }
    Move-DelegationCommandsAside
    Write-Title 'Dry run first: nothing is changed'
    Write-LinkPlan -Cfg $Cfg -Link $link
    Write-LinkAccountWarning
    Write-LinkTrustNotes -Link $link
    if (Test-LinkTicketsDue -Link $link) {
        $stop = Confirm-LinkSteps -Link $link
        if ($null -ne $stop) { return $stop }
    }
    return (Complete-PhaseLink -Cfg $Cfg -Link $link)
}
