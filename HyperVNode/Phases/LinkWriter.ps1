# Phase 2: the account that writes to Active Directory. By default it is the signed-in account. Step
# 2.2a reads what that account may write on each computer account that is to change, before anything
# is written. When it may not, another account can be named at the console: its password is asked
# without being shown, held in memory for this run of the phase only, and used for the writes only.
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

# Step 2.2a. Reads what the signed-in account may write. When it may not, asks for another account
# and reads the same for that one. Ends with an account that may write, or throws with the reason
# (the commands for a domain administrator are saved then). A try that starts again starts with the
# signed-in account again.
function Confirm-LinkWriter {
    param($Ctx)
    $Ctx.Writer = $null
    $gaps = Get-LinkWriteGaps -Ctx $Ctx
    if (@($gaps.Refused).Count -gt 0) {
        $own = Get-CurrentAccount
        Write-Line 'WARN' "Active Directory does not let the account $own change the delegation settings of $($gaps.Refused -join ', ')."
        $Ctx.Writer = Read-LinkWriter -Link $Ctx.Link
        if (-not $Ctx.Writer) { throw (Get-LinkNoWriterText -Ctx $Ctx -Who $own -Refused $gaps.Refused) }
        $gaps = Get-LinkWriteGaps -Ctx $Ctx
    }
    if (@($gaps.Refused).Count -gt 0) {
        $other = Get-LinkWriterName -Ctx $Ctx
        $Ctx.Writer = $null
        throw (Get-LinkNoWriterText -Ctx $Ctx -Who $other -Refused $gaps.Refused)
    }
    Write-LinkWriterNotes -Ctx $Ctx -Gaps $gaps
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
        What = @("reads from Active Directory what the account $(Get-CurrentAccount) may write on each computer account that is to change.",
            'When it may not, another account can be named here for the changes: its password is asked, not shown and not saved.')
        Why = @('the changes of the next steps need an account that may set delegation (Domain Admins may). The one who runs the wizard',
            'is often not that person: this step finds that out before anything is written.') }
    $step.Action = { param($c) Confirm-LinkWriter -Ctx $c }
    $step.Check = { param($c) New-StepCheck -Ok $true -Good "the changes are written as $(Get-LinkWriterName -Ctx $c)" -Bad '' }
    return (New-FlowStep @step)
}
