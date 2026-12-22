# An OU and a deployment account that are there already, made for the new cluster beforehand, read the way that
# Microsoft's own tool prepares them (module AsHciADArtifactsPreCreationTool, command New-HciAdObjectsPreCreation; its
# code read on a real server, version 10.2402): the OU; the account in it, enabled, its password never expiring; three
# rights of the account on the OU; and the policies from above blocked on the OU. An OU of its own holds no computer
# yet, and no OU (Microsoft wants an OU for each system). Task 9.3 reads all of it here, as lines P-15 to P-17; the
# three rights are read in PreparedRights.ps1. Nothing is changed.

# The computer accounts in an OU and below it, by their names. None is an answer only when the account that runs the
# wizard may list the OU: else this throws (Directory/Seen.ps1).
function Get-ChapterTwoUnitComputers {
    param([string]$Unit)
    $computers = @(Get-ADComputer -Filter * -SearchBase $Unit -SearchScope Subtree -ErrorAction Stop)
    if ($computers.Count -eq 0) { Assert-ChapterTwoMayList -Place $Unit }
    return @($computers | ForEach-Object { "$($_.Name)" } | Sort-Object)
}

# The user accounts directly in an OU, by their sign-in names (SamAccountName). None is an answer as for the computers.
function Get-ChapterTwoUnitUsers {
    param([string]$Unit)
    $users = @(Get-ADUser -Filter * -SearchBase $Unit -SearchScope OneLevel -ErrorAction Stop)
    if ($users.Count -eq 0) { Assert-ChapterTwoMayList -Place $Unit }
    return @($users | ForEach-Object { "$($_.SamAccountName)" } | Sort-Object)
}

# How many other user accounts lie in an OU that does not block the policies from above yet: Microsoft's tool blocks them on the
# OU, and then they stop for these accounts too. That is said (P-15, the head of task 15.1); it refuses no OU.
function Get-ChapterTwoOthersCount {
    param([string]$Unit, [string]$Account)
    return @(Get-ChapterTwoUnitUsers -Unit $Unit | Where-Object { $_ -ne $Account }).Count
}

# True when the password of an account never expires.
function Test-ChapterTwoNeverExpires {
    param([string]$Name)
    return [bool](@(Get-ADUser -Filter "SamAccountName -eq '$Name'" -Properties PasswordNeverExpires -ErrorAction Stop)[0].PasswordNeverExpires)
}

# The rights of the account on an OU that is there, into $Now: Missing, the ones that it does not hold (for an account in
# the OU); Denied, what the OU itself denies it, or an account that is still to be made. What cannot be read goes into
# Unread: the line of the rights is then not checked, and the lines about the OU and the account are.
function Read-PreparedRights {
    param([string]$Unit, $Now, $User)
    $of = @{ Unit = $Unit; Sid = ''; Account = '' }
    if ($Now.Inside) { $of.Sid = "$($User.Sid)"; $of.Account = "$($User.Place)" }
    try {
        if ($Now.Inside) { $Now.Missing = @(Get-PreparedMissingRights @of) }
        $Now.Denied = @(Get-PreparedDenials @of)
    }
    catch { $Now.Unread = $_ }
}

# What the directory holds of an OU and an account that are there already: @{ Unit; Units; Computers; Namesakes;
# Account; Inside; Elsewhere; Enabled; NeverExpires; Blocks; Others; Missing; Denied; Unread }, read as step 15 reads it
# (Get-FormDirectoryNow).
function Get-PreparedState {
    param([string]$Unit, [string]$Account)
    $now = @{ Unit = [bool](Test-ChapterTwoDirectoryPath -Path $Unit); Units = @(); Computers = @(); Account = $false; Inside = $false; Elsewhere = ''
        Enabled = $false; NeverExpires = $false; Blocks = $false; Missing = @(); Denied = @(); Unread = $null; Namesakes = @(); Others = 0 }
    if ($now.Unit) {
        $now.Namesakes = @(Get-ChapterTwoUnitNamesakes -Path $Unit)
        $now.Units = @(Get-ChapterTwoUnitsBelow -Place $Unit)
        $now.Computers = @(Get-ChapterTwoUnitComputers -Unit $Unit)
        $now.Blocks = [bool](Test-FormUnitBlocks -Unit $Unit)
        if (-not $now.Blocks) { $now.Others = [int](Get-ChapterTwoOthersCount -Unit $Unit -Account $Account) }
    }
    $user = Get-FormDirectoryAccount -Name $Account
    if ($user) {
        $now.Account = $true; $now.Enabled = [bool]$user.Enabled; $now.NeverExpires = [bool](Test-ChapterTwoNeverExpires -Name $Account)
        $now.Inside = (Test-ChapterTwoPathIn -Path "$($user.Place)" -Unit $Unit)
        if (-not $now.Inside) { $now.Elsewhere = "$($user.Place)" }
    }
    if ($now.Unit) { Read-PreparedRights -Unit $Unit -Now $now -User $user }
    return $now
}

# P-15: the OU that is there already: it is there, and holds no computer account and no OU. The same reads refuse an OU
# in task 7.2 and stop step 15. $Again: where another OU is chosen (Get-ChapterTwoUnitAgain).
function Get-CheckPreparedUnitLine {
    param([string]$Unit, $Now, [string]$Again)
    if (-not $Now.Unit) { return (Get-CheckLine -Id 'P-15' -Result 'MISSING' -Found "the OU $Unit is not there" -Do "$Again.") }
    $wrong = @((Get-ChapterTwoBelowDoubt -Units $Now.Units), (Get-ChapterTwoComputersDoubt -Computers $Now.Computers) | Where-Object { $_ })
    $good = "the OU $Unit is there, and holds no computer account and no OU"
    $more = "$good. It holds $($Now.Others) other user account(s): step 15 blocks the policies from above on the OU, for them too"
    if ($Now.Others -gt 0) { $good = $more }
    if ($wrong.Count -eq 0) { return (Get-CheckLine -Id 'P-15' -Result 'OK' -Found $good) }
    $do = "Microsoft wants an OU for each system: move them out, or: $Again."
    return (Get-CheckLine -Id 'P-15' -Result 'MISSING' -Found "the OU $Unit cannot be used: $($wrong -join '; ')" -Do $do)
}

# P-16: the deployment account that is there already: it is in the OU, enabled, and its password never expires.
function Get-CheckPreparedAccountLine {
    param([string]$Unit, [string]$Account, $Now)
    $wrong = @()
    if (-not $Now.Account) { $wrong += "Active Directory has no account $Account" }
    elseif (-not $Now.Inside) { $wrong += "$Account lies in $($Now.Elsewhere), not in the OU: move it into the OU" }
    if ($Now.Account -and -not $Now.Enabled) { $wrong += "$Account is disabled" }
    if ($Now.Account -and -not $Now.NeverExpires) { $wrong += "the password of $Account expires: Microsoft's tool sets it to never expire" }
    $do = 'Set it right in Active Directory, or choose the account again in task 9.2.'
    if ($wrong.Count -gt 0) { return (Get-CheckLine -Id 'P-16' -Result 'MISSING' -Found ($wrong -join '; ') -Do $do) }
    return (Get-CheckLine -Id 'P-16' -Result 'OK' -Found "$Account is in the OU, enabled, and its password never expires")
}

# P-17 when Microsoft's tool still has something to do on the OU and could take another one for it, or $null: another OU
# of that name lies deeper in the same place. Step 15 then makes nothing.
function Get-CheckPreparedNamesakeLine {
    param($Now)
    $same = Get-ChapterTwoNamesakeDoubt -Namesakes $Now.Namesakes
    if (-not $same) { return $null }
    $do = 'Give the other OU another name in Active Directory, or choose another OU for the cluster (task 7.2 or task 9.2).'
    return (Get-CheckLine -Id 'P-17' -Result 'MISSING' -Found "step 15 cannot prepare the OU: $same" -Do $do)
}

# P-17 when the OU itself denies the account a right that it needs, or $null: Microsoft's tool cannot give it, so step 15
# makes nothing until a person has taken the entry out. $Missing: what else is said to be missing.
function Get-CheckPreparedDeniedLine {
    param($Now, [string[]]$Missing = @())
    $why = Get-PreparedDeniedDoubt -Denied $Now.Denied
    if (-not $why) { return $null }
    $found = @(@($Missing) + @($why) | Where-Object { $_ }) -join '; '
    return (Get-CheckLine -Id 'P-17' -Result 'MISSING' -Found $found -Do "$(Get-PreparedDeniedRemedy) Step 15 then adds what is missing.")
}

# P-17: the OU as Microsoft's tool prepares it: the three rights of the account, and the policies from above
# blocked. What is missing, step 15 adds with Microsoft's tool, after its question: the OU and the account stay.
function Get-CheckPreparedRightsLine {
    param([string]$Account, $Now)
    $none = 'the OU or the account in it is not there (P-15, P-16)'
    if (-not ($Now.Unit -and $Now.Inside)) { return (Get-CheckLine -Id 'P-17' -Result 'NOT CHECKED' -Found $none) }
    if ($Now.Unread) { return (New-ChapterTwoLineUnread -Id 'P-17' -Text $script:CheckTexts['P-17'] -Problem $Now.Unread) }
    $missing = @($Now.Missing | ForEach-Object { "$Account may not $_" })
    if (-not $Now.Blocks) { $missing += 'the OU does not block the policies from above' }
    $good = 'the three rights of the account are there, and the OU blocks the policies from above'
    if ($missing.Count -eq 0) { return (Get-CheckLine -Id 'P-17' -Result 'OK' -Found $good) }
    $denied = Get-CheckPreparedDeniedLine -Now $Now -Missing $missing
    if ($denied) { return $denied }
    $same = Get-CheckPreparedNamesakeLine -Now $Now
    if ($same) { return $same }
    $do = 'Step 15 adds it with Microsoft''s tool, after its question, run by a domain administrator or by an account that the access list of ' +
        'the OU gives the rights for it; the OU and the account stay as they are.'
    return (Get-CheckLine -Id 'P-17' -Result 'MISSING' -Found ($missing -join '; ') -Do $do)
}

# P-7 and P-17 for a new deployment account in an OU that is there already: its name must be free in the whole
# directory (an account of that name in the OU is chosen from the list of task 9.2, not typed as new); the rights and
# the block of the policies from above are what step 15 gives it with Microsoft's tool.
function Get-CheckPreparedNewLines {
    param([string]$Unit, [string]$Account, $Now)
    $do = 'Choose another name in task 9.2; an account that lies in the OU is chosen from its list.'
    $where = "$($Now.Elsewhere)"
    if ($Now.Inside) { $where = 'the OU' }
    if ($Now.Account) { Get-CheckLine -Id 'P-7' -Result 'MISSING' -Found "Active Directory has an account $Account already, in $where" -Do $do }
    else { Get-CheckLine -Id 'P-7' -Result 'OK' -Found "Active Directory has no account $Account" }
    Get-CheckPreparedNewRightsLine -Unit $Unit -Account $Account -Now $Now
}

# P-17 for a new account in an OU that is there already: NOT CHECKED while the OU or the name is not right (P-15,
# P-7); MISSING when the account of this window may not complete such an OU, with what it may not do there (step 15 judges
# it by the same read, and writes its commands for a domain administrator then); OK otherwise: step 15 makes the account
# and gives it its rights.
function Get-CheckPreparedNewRightsLine {
    param([string]$Unit, [string]$Account, $Now)
    $busy = @(@($Now.Computers) + @($Now.Units) | Where-Object { $_ }).Count -gt 0
    if (-not $Now.Unit -or $busy -or $Now.Account) {
        return (Get-CheckLine -Id 'P-17' -Result 'NOT CHECKED' -Found 'the OU or the name of the account is not right yet (P-15, P-7)')
    }
    if ($Now.Unread) { return (New-ChapterTwoLineUnread -Id 'P-17' -Text $script:CheckTexts['P-17'] -Problem $Now.Unread) }
    $stops = @((Get-CheckPreparedDeniedLine -Now $Now), (Get-CheckPreparedNamesakeLine -Now $Now) | Where-Object { $_ })
    if ($stops.Count -gt 0) { return $stops[0] }
    try { $lacks = @(Get-FormUnitLacks -Unit $Unit -Now $Now) }
    catch { return (New-ChapterTwoLineUnread -Id 'P-17' -Text $script:CheckTexts['P-17'] -Problem $_) }
    if ($lacks.Count -gt 0) {
        $found = "the account $Account is new, and the OU was there already: the account of this window may not $($lacks -join ', nor ')"
        $do = 'A domain administrator runs step 15, or an account that the access list of the OU gives these rights. For any other account ' +
            'step 15 writes the commands for a domain administrator into a file.'
        return (Get-CheckLine -Id 'P-17' -Result 'MISSING' -Found $found -Do $do)
    }
    $new = "the account $Account is new: step 15 makes it in the OU with Microsoft's tool, which gives it its three rights and blocks the policies from above"
    return (Get-CheckLine -Id 'P-17' -Result 'OK' -Found $new)
}

# Lines P-15 to P-17 for an OU that was there already (task 9.2); with a new account in it, P-15, P-7 and P-17. A read
# that fails makes all of them NOT CHECKED. A path that the deployment does not take is said before anything is read.
function Get-CheckPreparedLines {
    param($File)
    $unit = "$($File.cluster.unitPath)"
    $account = "$($File.cluster.deploymentAccount)"
    $ids = @('P-15', 'P-16', 'P-17')
    if (-not $File.cluster.accountExisting) { $ids = @('P-15', 'P-7', 'P-17') }
    $again = Get-ChapterTwoUnitAgain -MadeBefore ([bool]$File.directory.unitThere)
    $doubt = Get-ChapterTwoUnitPathDoubt -Path $unit
    if ($doubt) {
        Get-CheckLine -Id 'P-15' -Result 'MISSING' -Found "the OU $unit cannot be used: $doubt" -Do "$again."
        return @($ids | Select-Object -Skip 1 | ForEach-Object { Get-CheckLine -Id $_ -Result 'NOT CHECKED' -Found 'the OU cannot be used (P-15)' })
    }
    try { $now = Get-PreparedState -Unit $unit -Account $account }
    catch {
        $problem = $_
        return @($ids | ForEach-Object { New-ChapterTwoLineUnread -Id $_ -Text $script:CheckTexts[$_] -Problem $problem })
    }
    Get-CheckPreparedUnitLine -Unit $unit -Now $now -Again $again
    if (-not $File.cluster.accountExisting) { Get-CheckPreparedNewLines -Unit $unit -Account $account -Now $now; return }
    Get-CheckPreparedAccountLine -Unit $unit -Account $account -Now $now
    Get-CheckPreparedRightsLine -Account $account -Now $now
}
