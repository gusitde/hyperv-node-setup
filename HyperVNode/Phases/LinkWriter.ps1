# Phase 2: the account that writes to Active Directory. Step 2.2a validates the signed-in account
# before anything is written: what it may write on each computer account that is to change, and the
# rights on the nodes that the moves need. There are three ways to make the changes:
#   1. the signed-in account, only when it was validated: then nothing is asked;
#   2. another account, named at the console: its password is asked without being shown, held in
#      memory for this run of the phase only, and used for the writes only;
#   3. the commands file: the changes are saved as commands, a domain administrator runs them
#      elsewhere, and the wizard then reads back from Active Directory that they were made.
# Every read, the tickets and the proof stay with the signed-in account.

# The name of the account that writes: the one named at the console, or the signed-in account.
function Get-LinkWriterName {
    param($Ctx)
    if ($Ctx -and $Ctx.Writer) { return "$($Ctx.Writer.UserName)" }
    return (Get-CurrentAccount)
}

# True when a typed account name has the form of one: DOMAIN\name, name@domain, or a name alone.
function Test-LinkWriterName {
    param([string]$Name)
    return ($Name -match '\A[\w.\-]{1,64}\\[\w.\- ]{1,64}\z' -or $Name -match '\A[\w.\-]{1,64}(@[\w.\-]{1,255})?\z')
}

# One try at the console: the name of another account and its password. Returns the credential,
# $null when no name was typed (or nobody can answer), or a sentence about what was wrong.
function Read-LinkWriterOnce {
    $name = "$(Read-Answer '  Account for the changes (DOMAIN\name; Enter = none)')".Trim()
    if (-not $name) { return $null }
    if (-not (Test-LinkWriterName -Name $name)) { return 'that is not the name of an account (DOMAIN\name or name@domain)' }
    $secret = Read-GuestSecret -Prompt '  Password (it is not shown)'
    if ($null -eq $secret) { return $null }
    if ($secret.Length -eq 0) { return 'no password was typed' }
    return (New-Object System.Management.Automation.PSCredential($name, $secret))
}

# Asks for another account at the console and signs in to Active Directory with it before anything
# is written. Two tries at most: a wrong password counts towards the lockout of that account.
# Returns the credential, or $null (no name was typed, nobody can answer, or both tries failed).
function Read-LinkWriter {
    param($Link)
    if (-not (Test-CanAsk)) { return $null }
    Write-Host ''
    Write-Explain 'Another account can make these changes: a domain administrator types its name and its password here.',
        'The password is not shown and not saved. It is used for the changes of this phase only: the wizard stays signed in as it is.',
        'A wrong password counts towards the lockout of that account, so the wizard asks twice at most.'
    $root = "$($Link.Domain)"
    if ($Link.Server) { $root = "$($Link.Server)" }
    for ($try = 1; $try -le 2; $try++) {
        $typed = Read-LinkWriterOnce
        if ($null -eq $typed) { return $null }
        $fault = "$typed"
        if ($typed -is [System.Management.Automation.PSCredential]) { $fault = Test-DirectorySignIn -Root $root -Credential $typed }
        if (-not $fault) { Write-Line 'OK' "signed in to Active Directory as $(Get-RefusedNameText "$($typed.UserName)")"; return $typed }
        Write-Line 'WARN' "The sign-in did not work: $fault. Nothing was written."
    }
    return $null
}

# What the account that writes may not write. Returns @{ Refused; Unread }: the computer accounts that
# are to change and that Active Directory does not let it change, and those for which that could not
# be read (the write itself then shows it).
function Get-LinkWriteGaps {
    param($Ctx)
    $link = $Ctx.Link
    $gaps = @{ Refused = @(); Unread = @() }
    foreach ($change in @($link.Changes)) {
        $may = Get-DirectoryWriteRights -Name $change.Account -Domain $link.Domain -Server $link.Server -Credential $Ctx.Writer
        if (-not $may.Known) { $gaps.Unread += "$($change.Account)"; continue }
        $lacks = ((@($change.Add).Count -gt 0 -and -not $may.Targets) -or ($change.Flag -and -not $may.Flags))
        if ($lacks) { $gaps.Refused += "$($change.Account)" }
    }
    return $gaps
}

# What is said about an account that passed: what could not be read, and whether it is an
# administrator of the domain. An account that is not one may still hold the right to set
# delegation by a policy: the wizard cannot read that, and says so; the write shows it.
function Write-LinkWriterNotes {
    param($Ctx, $Gaps)
    $name = Get-LinkWriterName -Ctx $Ctx
    if (@($Gaps.Unread).Count -gt 0) {
        Write-Line 'WARN' ("What $name may write on $($Gaps.Unread -join ', ') could not be read from Active Directory: " +
            'the write itself will show it.')
    }
    $link = $Ctx.Link
    $admin = Get-DirectoryDelegationAdmin -Account $name -Domain $link.Domain -Server $link.Server -Credential $Ctx.Writer
    if ($admin -eq 'yes') { return }
    $is = 'is not a member of'
    if ($admin -eq 'unknown') { $is = 'could not be read as a member of' }
    Write-Line 'WARN' ("$name $is the domain's Administrators, Domain Admins or Enterprise Admins. Setting delegation also needs the " +
        'right "Enable computer and user accounts to be trusted for delegation", which a policy on the domain controllers gives, by ' +
        'default to those groups only. The wizard cannot read that policy: the write itself will show it.')
}

# The sentence of step 2.2a when no account is there that may write: who may not, what was saved,
# and how to go on. The open changes are saved as commands for a domain administrator, as after a
# refusal of Active Directory.
function Get-LinkNoWriterText {
    param($Ctx, [string]$Who, [string[]]$Refused)
    $file = Save-DelegationCommands -Link $Ctx.Link -Changes @($Ctx.Link.Changes)
    $text = "Active Directory does not let the account $Who change the delegation settings of $($Refused -join ', '): nothing was written. " +
        'Domain Admins may make this change.'
    if ($file) {
        $text += " The commands for a domain administrator are saved in $file; after they ran, choose phase 2 again: " +
            "it then refreshes this host's Kerberos tickets and checks every node."
    }
    return $text
}

# The rights of the signed-in account on the nodes that the moves of phase 5 need, validated at the
# link: the link is made for those moves. A right that is not there does not stop the link: it is said.
# (Whether a server may act for the account is said by the phase's own warning, Write-LinkAccountWarning.)
function Write-LinkMoveRights {
    param($Ctx)
    $link = $Ctx.Link
    $rows = @((Get-RightsSessionRow -Link $link), (Get-RightsNodeAdminRow -Link $link), (Get-RightsHyperVRow -Link $link -Running $true))
    $open = @($rows | Where-Object { $_.Result -ne 'PASS' })
    foreach ($row in $open) {
        Write-Line 'WARN' "For the moves: $($row.Right): $($row.Result). $(ConvertTo-SentenceText "$($row.Found)") $($row.Do)"
    }
    if ($open.Count -eq 0) { Write-Line 'OK' "validated: the account $(Get-CurrentAccount) has the rights on the nodes that the moves need" }
}

# The changes that are still open, each as "ACCOUNT (n of m names, any protocol not set)", read from
# the domain controller that the wizard reads and writes.
function Get-LinkOpenChanges {
    param($Ctx)
    $link = $Ctx.Link
    $open = @()
    foreach ($change in @($link.Changes)) {
        $ad = Get-DirectoryComputer -Name $change.Account -Domain $link.Domain -Server $link.Server
        $need = @($change.Add).Count
        $missing = @(Get-MissingSpns -Have $ad.Targets -Need $change.Add).Count
        $flag = (([int64]$ad.Uac -band $script:UacAnyProtocol) -ne 0)
        if ($ad.Found -and $missing -eq 0 -and ($flag -or -not $change.Flag)) { continue }
        $said = "$($change.Account) ($($need - $missing) of $need name(s)"
        if ($change.Flag -and -not $flag) { $said += ', "any authentication protocol" not set' }
        $open += "$said)"
    }
    return $open
}

# The way of the commands file: saves the changes as commands, waits until a domain administrator
# ran them elsewhere, and reads back from Active Directory that every change is there. Returns
# $true when all of them were read back, $false when the operator stops here to come back later.
function Wait-LinkCommandsRun {
    param($Ctx)
    $file = Save-DelegationCommands -Link $Ctx.Link -Changes @($Ctx.Link.Changes)
    if (-not $file) { throw 'the commands could not be saved next to the script: nothing was written' }
    Write-Line 'INFO' "The commands are saved in $file."
    Write-Explain 'A domain administrator runs them in PowerShell with the ActiveDirectory module (a domain controller has it): hand the',
        'file over, or copy its lines. This wizard writes nothing on this way. When the commands ran, it reads every account back.'
    $where = 'Active Directory'
    if ($Ctx.Link.Server) { $where = "$($Ctx.Link.Server)" }
    for ($try = 1; $try -le 30; $try++) {
        $answer = "$(Read-Answer '  > Enter = the commands ran: read the accounts again; s = stop here and come back later')".Trim()
        if ($answer -ieq 's' -or -not (Test-CanAsk)) { return $false }
        $open = @(Get-LinkOpenChanges -Ctx $Ctx)
        if ($open.Count -eq 0) { Write-Line 'OK' "read back from $where`: every change of the commands is there"; return $true }
        Write-Line 'WARN' "Not there yet, read from $where`: $($open -join '; '). A change needs some time to reach every domain controller."
    }
    return $false
}

# Asks which way the changes are made when the signed-in account may not make them. Returns 'other'
# (sign in here as another account), 'file' (the commands file) or 'stop'.
function Read-LinkWriterWay {
    if (-not (Test-CanAsk)) { return 'stop' }
    $options = @('Sign in here as another account: a domain administrator types its name and its password',
        'Save the commands: a domain administrator runs them elsewhere, then this wizard reads back that they were made',
        'Stop here: nothing is written')
    $pick = Read-Choice -Question 'How shall the changes in Active Directory be made?' -Options $options
    return @('other', 'file', 'stop', 'stop')[[math]::Min(3, [math]::Max(0, $(if ($pick -lt 0) { 3 } else { $pick })))]
}

# Step 2.2a. Validates the signed-in account: what it may write, and the rights the moves need. When
# it may write, the changes are made as that account and nothing is asked. When it may not, the
# operator chooses: another account (signed in and validated the same way), the commands file (then
# Ctx.ByFile says 'done' or 'waiting' and the account steps write nothing), or stop. Without a way it
# throws with the reason; the commands for a domain administrator are saved then. A try that starts
# again starts with the signed-in account again.
function Confirm-LinkWriter {
    param($Ctx)
    $Ctx.Writer = $null
    $Ctx.ByFile = ''
    Write-LinkMoveRights -Ctx $Ctx
    $gaps = Get-LinkWriteGaps -Ctx $Ctx
    if (@($gaps.Refused).Count -eq 0) { Write-LinkWriterNotes -Ctx $Ctx -Gaps $gaps; return }
    $own = Get-CurrentAccount
    Write-Line 'WARN' "Active Directory does not let the account $own change the delegation settings of $($gaps.Refused -join ', ')."
    $way = Read-LinkWriterWay
    if ($way -eq 'file') {
        $Ctx.ByFile = 'waiting'
        if (Wait-LinkCommandsRun -Ctx $Ctx) { $Ctx.ByFile = 'done' }
        return
    }
    if ($way -eq 'other') { $Ctx.Writer = Read-LinkWriter -Link $Ctx.Link }
    if (-not $Ctx.Writer) { throw (Get-LinkNoWriterText -Ctx $Ctx -Who $own -Refused $gaps.Refused) }
    $gaps = Get-LinkWriteGaps -Ctx $Ctx
    if (@($gaps.Refused).Count -gt 0) {
        $other = Get-LinkWriterName -Ctx $Ctx
        $Ctx.Writer = $null
        throw (Get-LinkNoWriterText -Ctx $Ctx -Who $other -Refused $gaps.Refused)
    }
    Write-LinkWriterNotes -Ctx $Ctx -Gaps $gaps
}

# What step 2.2a left, as the sentence of its check.
function Get-LinkWriterCheckText {
    param($Ctx)
    if ($Ctx.ByFile -eq 'done') { return 'a domain administrator made the changes with the saved commands: read back from Active Directory' }
    if ($Ctx.ByFile -eq 'waiting') { return 'the commands are saved for a domain administrator: nothing is written until they ran' }
    return "the changes are written as $(Get-LinkWriterName -Ctx $Ctx)"
}

# Before an account step comes up: its text names the account that writes. Returns why the step
# writes nothing on the way of the commands file ('' on the other ways: the step is then asked).
function Set-LinkStepWriter {
    param($Ctx, $Step)
    $Step.What = @(Get-LinkWhat -Link $Ctx.Link -Change $Step.Data -Writer (Get-LinkWriterName -Ctx $Ctx))
    return (Get-LinkByFileReason -Ctx $Ctx)
}

# Why an account step writes nothing on the way of the commands file ('' on the other ways).
function Get-LinkByFileReason {
    param($Ctx)
    if ($Ctx.ByFile -eq 'done') { return 'a domain administrator made this change with the saved commands, and it was read back' }
    if ($Ctx.ByFile -eq 'waiting') { return 'it waits for the saved commands of a domain administrator: choose phase 2 again when they ran' }
    return ''
}

# Before an account step is tried again after a refusal of Active Directory: another account can be
# named. Without a name the step is tried again as before.
function Request-LinkWriterAgain {
    param($Ctx)
    $Ctx.Refused = $false
    $other = Read-LinkWriter -Link $Ctx.Link
    if ($other) { $Ctx.Writer = $other }
}

# The step that validates the account that writes. Needed when something is to be written.
function New-LinkWriterStep {
    param($Link)
    $step = @{ Id = '2.2a'; Name = 'Validate the account'; Needed = (@($Link.Changes).Count -gt 0)
        Command = 'read allowedAttributesEffective of each computer account, and tokenGroups of the account (ADSI)'
        What = @("validates the account $(Get-CurrentAccount): what it may write in Active Directory on each computer account that is to change,",
            'and its rights on the nodes that the moves need. When it may write, the changes are made as this account.',
            'When it may not, you choose: sign in here as another account (its password is asked, not shown and not saved),',
            'or save the commands for a domain administrator, who runs them elsewhere; the wizard then reads back that they were made.')
        Why = @('the changes of the next steps need an account that may set delegation (Domain Admins may). The one who runs the wizard',
            'is often not that person: this step finds that out before anything is written.') }
    $step.Action = { param($c) Confirm-LinkWriter -Ctx $c }
    $step.Check = { param($c) New-StepCheck -Ok $true -Good (Get-LinkWriterCheckText -Ctx $c) -Bad '' }
    return (New-FlowStep @step)
}
