# Phase 2, the steps that change Active Directory: one per computer account. Each is explained
# (what is written, why, the command behind it), asked on its own, written, and read back.

# The names a change adds, as lines for the explanation (at most twelve are listed).
function Get-LinkNameLines {
    param($Change)
    $names = @($Change.Add)
    if ($names.Count -eq 0) { return @() }
    $lines = @('The names:') + @($names | Select-Object -First 12 | ForEach-Object { "  $_" })
    if ($names.Count -gt 12) { $lines += "  and $($names.Count - 12) more of the same two services (all are in the log)" }
    return $lines
}

# What one change does, in words.
function Get-LinkWhat {
    param($Link, $Change)
    $to = "$($Link.HostName)"
    if ($Change.Account -ieq $Link.HostName) { $to = (@($Link.Nodes | ForEach-Object { $_.Name }) -join ', ') }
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
    $what += "Written on $where, as $(Get-CurrentAccount), through ADSI (no extra module is needed)."
    return @($what) + @(Get-LinkNameLines -Change $Change)
}

# Why one change is needed, in words.
function Get-LinkWhy {
    param($Link, $Change)
    if ($Change.Account -ieq $Link.HostName) {
        return @("a move is started by an administrator, but $($Change.Account) then talks to the node in that administrator's name.",
            'Active Directory allows that only towards the services on this list.',
            "What it allows: the system account of $($Change.Account) may then act for any domain user that is not marked sensitive, also one",
            'who is not signed in, towards these two services on those nodes, and towards nothing else. A live migration needs exactly this.')
    }
    return @("the same in the other direction: in a move from the cluster to this host, $($Change.Account) talks to this host",
        "in the administrator's name.",
        "What it allows: the system account of $($Change.Account) may then act for any domain user that is not marked sensitive towards",
        'these two services on this host, and towards nothing else.')
}

# A note on a computer account that is trusted more widely than a move needs, read from its
# account flags: a domain controller, or an account trusted for delegation to any service. ''
# for an ordinary account.
function Get-LinkTrustNote {
    param([string]$Account, [int64]$Uac)
    if (($Uac -band 0x2000) -ne 0) {
        return "$Account is a domain controller: its account is trusted for any delegation by design. A Hyper-V host on a domain controller is not recommended."
    }
    if (($Uac -band 0x80000) -ne 0) {
        return "$Account is trusted for delegation to ANY service already (unconstrained). The wizard leaves that as it is; a move does not need it: review it."
    }
    return ''
}

# Writes one change. A refusal by Active Directory saves the open changes as commands for a domain
# administrator and ends the step with the reason.
function Set-LinkAccount {
    param($Ctx, $Change)
    $link = $Ctx.Link
    $write = @{ Name = $Change.Account; Domain = $link.Domain; Server = $link.Server; Spns = $Change.Add; Flag = $Change.Flag }
    $wrote = $null
    try { $wrote = @(Add-DirectoryDelegation @write)[-1] }
    catch { throw (Get-LinkRefusalText -Ctx $Ctx -Change $Change -Problem $_) }
    $Ctx.Done += $Change.Account
    # Without an account of what was written, the plan is recorded: it is what the write was asked to do.
    if ($wrote -isnot [System.Collections.IDictionary]) { $wrote = @{ Added = @($Change.Add); FlagSet = [bool]$Change.Flag } }
    Add-LinkRecord -Link $link -Change $Change -Wrote $wrote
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
        "The account $(Get-CurrentAccount) may not set delegation: Domain Admins may."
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
    param($Link, $Change, $Wrote)
    $path = Get-OutputPath -Name 'HyperV-Node.delegation-record.json'
    $entry = [ordered]@{ account = $Change.Account; added = @($Wrote.Added); flagSet = [bool]$Wrote.FlagSet
        at = (Get-Date).ToString('yyyy-MM-dd HH:mm'); by = (Get-CurrentAccount); server = "$($Link.Server)" }
    try {
        $all = @()
        # The inner parentheses unroll the list: Windows PowerShell 5.1's ConvertFrom-Json hands a JSON array on as one object.
        if (Test-Path -LiteralPath $path -PathType Leaf) { $all = @((Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json)) }
        ConvertTo-Json -InputObject @(@($all) + @($entry)) -Depth 4 | Set-Content -LiteralPath $path -Encoding UTF8 -ErrorAction Stop
    }
    catch { Write-Line 'WARN' "The record of this change could not be saved in $path." }
}

# The step for one account. Without a change for it the step is not needed (it shows as DONE).
function New-LinkAccountStep {
    param($Link, [string]$Id, [string]$Account)
    $change = @($Link.Changes | Where-Object { $_.Account -ieq $Account }) | Select-Object -First 1
    $step = @{ Id = $Id; Name = "Account $Account"; Needed = [bool]$change; Changes = 'directory'; OnNo = 'skip'; Data = $change }
    if ($change) {
        $step.What = Get-LinkWhat -Link $Link -Change $change
        $step.Why = Get-LinkWhy -Link $Link -Change $change
        $step.Command = (@(Get-DelegationCommandLines -Change $change) -join '; ') -replace "= '.*' \}", '= <the names> }'
        $step.Ask = "Make this change on $Account in Active Directory?"
    }
    $step.Action = { param($c, $s) Set-LinkAccount -Ctx $c -Change $s.Data }
    $step.Check = { param($c, $s) Test-LinkAccount -Ctx $c -Change $s.Data }
    return (New-FlowStep @step)
}
