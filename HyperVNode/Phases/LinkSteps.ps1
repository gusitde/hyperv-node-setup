# Phase 2, the steps that change Active Directory: one per computer account. Each is explained
# (what is written, why, the command behind it), asked on its own, written, and read back.

# Names joined by commas into lines of about 110 characters at most: the first line starts with
# the lead, the following lines are indented as far.
function Join-NameLines {
    param([string]$Lead, [string[]]$Names)
    $lines = @()
    $line = $Lead
    $held = 0
    foreach ($name in $Names) {
        if ($held -gt 0 -and ($line.Length + $name.Length) -gt 108) {
            $lines += $line.TrimEnd(' ')
            $line = ' ' * $Lead.Length
            $held = 0
        }
        $line += "$name, "
        $held++
    }
    return @($lines) + @($line.TrimEnd(' ', ','))
}

# The names a change adds, as lines for the explanation: every one of them, by service. The yes of
# the step covers each name, so none is left out of what the step shows.
function Get-LinkNameLines {
    param($Change)
    $names = @($Change.Add | ForEach-Object { "$_" })
    if ($names.Count -eq 0) { return @() }
    $lines = @('The names, each written as service/computer:')
    foreach ($service in @($names | ForEach-Object { ($_ -split '/', 2)[0] } | Select-Object -Unique)) {
        $of = @($names | Where-Object { ($_ -split '/', 2)[0] -eq $service } | ForEach-Object { ($_ -split '/', 2)[1] })
        $lines += @(Join-NameLines -Lead "  $service`: " -Names $of)
    }
    return $lines
}

# What one change does, in words. The change of this host's account names the nodes whose names it
# adds (its To): not a node that is left out, and not a node whose names are there already.
# $Writer: the account that writes ('' = the signed-in account).
function Get-LinkWhat {
    param($Link, $Change, [string]$Writer = '')
    if (-not $Writer) { $Writer = Get-CurrentAccount }
    $to = "$($Link.HostName)"
    if ($Change.Account -ieq $Link.HostName) { $to = "$($Change.To)" }
    $what = @()
    if (@($Change.Add).Count -gt 0) {
        $what += "adds $(@($Change.Add).Count) name(s) to the list ""may delegate to"" of the computer account $($Change.Account):"
        $what += "the file service (cifs) and the migration service of $to, by short and by full name."
    }
    if ($Change.Flag) { $what += "Sets ""use any authentication protocol"" on $($Change.Account)." }
    if ($Change.Widens) { $what += 'That account is trusted for other services today as "Kerberos only": the setting then holds for those too.' }
    $what += 'Nothing is removed; nothing else on the account changes.'
    $where = 'Active Directory'
    if ($Link.Server) { $where = "the domain controller $($Link.Server)" }
    $what += "Written on $where, as $Writer, through ADSI (no extra module is needed)."
    return @($what) + @(Get-LinkNameLines -Change $Change)
}

# Why one change is needed, in words, and what it allows in effect. The list names two services, but
# the file service of a computer is its administration: acting on it as an administrator is full
# control of that computer. The text says so, because the yes of the step rests on it.
function Get-LinkWhy {
    param($Link, $Change)
    if ($Change.Account -ieq $Link.HostName) {
        return @("a move is started by an administrator, but $($Change.Account) then talks to the node in that administrator's name.",
            'Active Directory allows that only towards the services on this list. A live migration needs exactly this.',
            "What it allows in effect: whoever controls $($Change.Account) (its system account) can then act on those nodes as any domain",
            'user that is not marked sensitive, an administrator too, and also one who is not signed in. On the file service that is',
            'full control of each of those nodes. Accounts marked sensitive, or in the group Protected Users, are not reached.')
    }
    return @("the same in the other direction: in a move from the cluster to this host, $($Change.Account) talks to this host",
        "in the administrator's name.",
        "What it allows in effect: whoever controls $($Change.Account) (its system account) can then act on this host as any domain",
        'user that is not marked sensitive, an administrator too: on the file service that is full control of this host.')
}

# The computer accounts of a link that are domain controllers, read from their account flags: this
# host's own account, the cluster's own account, and those of the nodes. A domain controller carries
# the flag 0x2000, a read-only domain controller the flag 0x4000000 in its place: both count.
function Get-LinkDomainControllers {
    param($Link)
    $accounts = @(@{ Name = $Link.HostName; Uac = $Link.HostUac }, @{ Name = $Link.Cluster.Name; Uac = $Link.ClusterUac })
    $accounts += @($Link.Nodes | ForEach-Object { @{ Name = $_.Name; Uac = $_.Uac } })
    return @($accounts | Where-Object { ([int64]$_.Uac -band 0x4002000) -ne 0 } | ForEach-Object { "$($_.Name)" })
}

# The computer accounts of a link that Active Directory protects (adminCount 1: the account is in
# a group like Domain Admins, or was): this host's own account, the cluster's own account, and those
# of the nodes.
function Get-LinkProtectedAccounts {
    param($Link)
    $accounts = @(@{ Name = $Link.HostName; Admin = $Link.HostAdminCount }, @{ Name = $Link.Cluster.Name; Admin = $Link.ClusterAdminCount })
    $accounts += @($Link.Nodes | ForEach-Object { @{ Name = $_.Name; Admin = $_.AdminCount } })
    return @($accounts | Where-Object { [int]$_.Admin -eq 1 } | ForEach-Object { "$($_.Name)" })
}

# A note on a computer account that is trusted more widely than a move needs, read from its
# account flags: an account trusted for delegation to any service. '' for an ordinary account.
# (A domain controller never gets here: the link is refused for it before, see Stop-LinkAtDomainController.)
function Get-LinkTrustNote {
    param([string]$Account, [int64]$Uac)
    if (($Uac -band 0x80000) -ne 0) {
        return "$Account is trusted for delegation to ANY service already (unconstrained). The wizard leaves that as it is; a move does not need it: review it."
    }
    return ''
}

# The sentence for a write that the wizard itself refused (the last gate before the write, not
# Active Directory): what was refused, and what to do. No commands are saved for such a change: what
# the wizard does not write, a domain administrator is not handed to write either.
function Get-LinkGateText {
    param($Change)
    return "The wizard did not write to the computer account $(Get-RefusedNameText "$($Change.Account)"): what it was to write there is not " +
        "the file service or the migration service of a computer. That is the wizard's own check, not a refusal of Active Directory. " +
        'Nothing was written to this account, and no commands were saved for it: do not make this change by hand. ' +
        'Choose phase 2 again; when it stays so, keep the log and have the cluster looked at.'
}

# Writes one change, as the account that step 2.2a left (Ctx.Writer; none = the signed-in account).
# A refusal by Active Directory saves the open changes as commands for a domain administrator and
# ends the step with the reason; when the step is then tried again, another account can be named
# first. A refusal by the wizard's own last gate ends the step with a sentence of its own, and saves
# no commands.
function Set-LinkAccount {
    param($Ctx, $Change)
    $link = $Ctx.Link
    if ($Ctx.Refused) { Request-LinkWriterAgain -Ctx $Ctx }
    $write = @{ Name = $Change.Account; Domain = $link.Domain; Server = $link.Server; Spns = $Change.Add; Flag = $Change.Flag }
    if ($Ctx.Writer) { $write.Credential = $Ctx.Writer }
    $wrote = $null
    try { $wrote = @(Add-DirectoryDelegation @write)[-1] }
    catch {
        if (Test-WriteGateRefusal $_) { throw (Get-LinkGateText -Change $Change) }
        $Ctx.Refused = $true
        throw (Get-LinkRefusalText -Ctx $Ctx -Change $Change -Problem $_)
    }
    $Ctx.Done += $Change.Account
    # Without an account of what was written, the plan is recorded: it is what the write was asked to do.
    if ($wrote -isnot [System.Collections.IDictionary]) { $wrote = @{ Added = @($Change.Add); FlagSet = [bool]$Change.Flag } }
    Add-LinkRecord -Link $link -Change $Change -Wrote $wrote -By (Get-LinkWriterName -Ctx $Ctx)
    Write-Line 'OK' "written to $($Change.Account)"
}

# Reads one account back from the domain controller it was written to.
function Test-LinkAccount {
    param($Ctx, $Change)
    $link = $Ctx.Link
    $ad = Get-DirectoryComputer -Name $Change.Account -Domain $link.Domain -Server $link.Server
    $need = @($Change.Add).Count
    $missing = @(Get-MissingSpns -Have $ad.Targets -Need $Change.Add).Count
    $flag = (([int64]$ad.Uac -band $script:UacAnyProtocol) -ne 0)
    $where = 'Active Directory'
    if ($link.Server) { $where = $link.Server }
    $state = 'NOT set'
    if ($flag) { $state = 'set' }
    $text = "$($Change.Account) read back from $where`: $($need - $missing) of $need name(s) present, ""any authentication protocol"" $state"
    return (New-StepCheck -Ok ($ad.Found -and $missing -eq 0 -and $flag) -Good $text -Bad $text)
}

# The sentence for a change that Active Directory refused: its own reason, who may make the
# change, and where the commands for a domain administrator are saved.
function Get-LinkRefusalText {
    param($Ctx, $Change, $Problem)
    $error1 = $Problem.Exception
    while ($error1.InnerException) { $error1 = $error1.InnerException }
    $why = ("$($error1.Message)" -split "`r?`n")[0]
    $open = @($Ctx.Link.Changes | Where-Object { $Ctx.Done -notcontains $_.Account })
    $file = Save-DelegationCommands -Link $Ctx.Link -Changes $open
    $text = "Active Directory refused the change of the computer account $($Change.Account) ($why). " +
        "The account $(Get-LinkWriterName -Ctx $Ctx) may not set delegation: Domain Admins may."
    if ($why -match 'referral') { $text += ' A referral means that the domain controller that answered holds no writable copy of the account.' }
    if ($file) {
        $text += " The commands for a domain administrator are saved in $file; after they ran, choose phase 2 again: " +
            "it then refreshes this host's Kerberos tickets and checks every node."
    }
    return $text
}

# Keeps a record of what this write really changed ($Wrote: the names it added, and whether it
# switched the setting on), so that it can be taken back exactly (the guide's undo).
function Add-LinkRecord {
    param($Link, $Change, $Wrote, [string]$By = '')
    if (-not $By) { $By = Get-CurrentAccount }
    $path = Get-OutputPath -Name 'HyperV-Node.delegation-record.json'
    $entry = [ordered]@{ account = $Change.Account; added = @($Wrote.Added); flagSet = [bool]$Wrote.FlagSet
        at = (Get-TimeStamp); by = $By; server = "$($Link.Server)" }
    try {
        $all = @()
        # The inner parentheses unroll the list: Windows PowerShell 5.1's ConvertFrom-Json hands a JSON array on as one object.
        if (Test-Path -LiteralPath $path -PathType Leaf) { $all = @((Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json)) }
        ConvertTo-Json -InputObject @(@($all) + @($entry)) -Depth 4 | Set-Content -LiteralPath $path -Encoding UTF8 -ErrorAction Stop
    }
    catch { Write-Line 'WARN' "The record of this change could not be saved in $path." }
}

# The step of an account that gets nothing written in this run although it still lacks something:
# it is shown with the reason, it is not asked and not done, and the results table shows it as not
# done. Its Ready gives the reason (Data), so the action is never reached; should it be reached all
# the same, it fails and writes nothing.
function New-LinkWaitStep {
    param([string]$Id, [string]$Account, [string[]]$What, [string]$Reason)
    $step = @{ Id = $Id; Name = "Account $Account"; OnNo = 'skip'; Data = $Reason; What = $What
        Why = 'the cluster says which computers are its nodes. Each of them must say so itself before the wizard writes anything for it:',
        'one wrong answer of the cluster must not give another computer the two-way delegation.' }
    $step.Ready = { param($c, $s) "$($s.Data)" }
    $step.Action = { throw 'nothing is written to this account in this run' }
    return (New-FlowStep @step)
}

# The step of a node that is left out: it could not be asked, so nothing is written for it. Its
# reason ends with what to do before phase 2 is chosen again (Get-LinkAgainText).
function New-LinkLeftOutStep {
    param($Link, [string]$Id, $Node)
    $why = Get-LinkLeftOutText -Link $Link -Node $Node
    $what = "nothing in this run: $($Node.Name) could not be asked whether it is a node of $($Link.Cluster.Name)", "($($Node.Unasked))."
    return (New-LinkWaitStep -Id $Id -Account $Node.Name -What $what -Reason "$why; $(Get-LinkAgainText -Nodes @($Node))")
}

# The step of this host's own account when nothing is written to it in this run although it still
# lacks the names of nodes that are left out, or its setting ($Nodes: see Get-LinkHostWaits). The
# account is then not as the link needs it, so its step does not show as DONE.
function New-LinkHostWaitsStep {
    param($Link, [string]$Id, [string[]]$Nodes)
    $names = $Nodes -join ', '
    $rows = @(Get-LinkLeftOut -Link $Link | Where-Object { $Nodes -contains "$($_.Name)" })
    $what = "nothing in this run: the wizard writes to $($Link.HostName) only for a node that has said itself that it is a node of",
        "$($Link.Cluster.Name). Could not be asked: $names."
    $reason = "nothing is written to it for a node that could not be asked ($names); $(Get-LinkAgainText -Nodes $rows)"
    return (New-LinkWaitStep -Id $Id -Account $Link.HostName -What $what -Reason $reason)
}

# The step for one account. Without a change for it the step is not needed (it shows as DONE). A
# node that is left out gets the step that says so in its place, and so does this host's account
# while it waits for such a node.
function New-LinkAccountStep {
    param($Link, [string]$Id, [string]$Account)
    $left = @(Get-LinkLeftOut -Link $Link | Where-Object { $_.Name -ieq $Account }) | Select-Object -First 1
    if ($left) { return (New-LinkLeftOutStep -Link $Link -Id $Id -Node $left) }
    $waits = @(Get-LinkHostWaits -Link $Link)
    if ($Account -ieq $Link.HostName -and $waits.Count -gt 0) { return (New-LinkHostWaitsStep -Link $Link -Id $Id -Nodes $waits) }
    $change = @($Link.Changes | Where-Object { $_.Account -ieq $Account }) | Select-Object -First 1
    $step = @{ Id = $Id; Name = "Account $Account"; Needed = [bool]$change; Changes = 'directory'; OnNo = 'skip'; Data = $change }
    if ($change) {
        $step.What = Get-LinkWhat -Link $Link -Change $change
        $step.Why = Get-LinkWhy -Link $Link -Change $change
        $step.Command = (@(Get-DelegationCommandLines -Change $change) -join '; ') -replace "= '.*' \}", '= <the names> }'
        $step.Ask = "Make this change on $Account in Active Directory?"
        # The write adds what is missing and can be repeated as it is; the text names the account that writes.
        $step.Again = $true
        $step.Ready = { param($c, $s) $s.What = @(Get-LinkWhat -Link $c.Link -Change $s.Data -Writer (Get-LinkWriterName -Ctx $c)); '' }
    }
    $step.Action = { param($c, $s) Set-LinkAccount -Ctx $c -Change $s.Data }
    $step.Check = { param($c, $s) Test-LinkAccount -Ctx $c -Change $s.Data }
    return (New-FlowStep @step)
}
