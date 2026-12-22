# What step 15 reads and makes in Active Directory before the cluster is formed: the unit of the new cluster and its
# deployment account. Microsoft's own module makes them (AsHciADArtifactsPreCreationTool, its command
# New-HciAdObjectsPreCreation): the unit, which blocks the policies that it would inherit, the account in it, and the
# rights of the account on the unit. This part holds the reads, and the one call that makes objects in the directory.

# Throws when the OU of task 9.2 does not match the answer of task 7.2. It is the first thing that each task asks
# which works on that OU (15.1 makes it, 15.3 and 15.4 send it to Azure), before any reason to leave the task out: a
# task that is left out checks nothing for the ones after it.
function Assert-FormUnitAnswers {
    $doubt = Get-ChapterTwoUnitMismatch -File (Read-ChapterTwoParameters)
    if ($doubt) { throw "$doubt. Nothing is made or sent" }
}

# What the parameters file names for the directory: @{ Unit; Account; Place; Domain; Cluster; UnitThere; AccountThere;
# MadeBefore }. Unit is the distinguished name of the unit, Place the place it is made in. MadeBefore: task 7.2 chose
# the OU as made beforehand. '' for a value that is not there yet.
function Get-FormDirectoryPlan {
    $file = Read-ChapterTwoParameters
    return @{ Unit = "$($file.cluster.unitPath)"; Account = "$($file.cluster.deploymentAccount)"; Place = "$($file.directory.unitPlace)"
        Domain = "$($file.cluster.domain)"; Cluster = "$($file.cluster.name)"; UnitThere = [bool]$file.cluster.unitExisting
        AccountThere = [bool]$file.cluster.accountExisting; MadeBefore = [bool]$file.directory.unitThere }
}

# True when a distinguished name lies directly or deeper in a unit: it ends with ",<unit>", compared as text without
# regard to case. No sign of the name is read as a wildcard.
function Test-ChapterTwoPathIn {
    param([string]$Path, [string]$Unit)
    return ([bool]$Unit -and "$Path".EndsWith(",$Unit", [System.StringComparison]::OrdinalIgnoreCase))
}

# Why the name of a deployment account cannot be used, or '': Microsoft's rules for it, and the two names that
# Azure Local refuses.
function Get-FormAccountDoubt {
    param([string]$Name)
    $rule = 'the name has 1 to 20 letters, digits, hyphens or underscores, and starts with a letter or an underscore'
    if ($Name -notmatch '\A[A-Za-z_][A-Za-z0-9_-]{0,19}\z') { return $rule }
    if ($Name -ieq 'admin') { return 'Azure Local refuses the name admin' }
    if ($Name -ieq 'Administrator') { return 'the deployment account cannot have the name of the local administrator' }
    return ''
}

# Throws when a name of the plan cannot be used: the one of the deployment account, or the path or the name of the
# unit. It is asked before the directory is read: a search for such a name can fail, or find something else.
function Assert-FormDirectoryNames {
    param($Plan)
    $doubt = Get-FormAccountDoubt -Name "$($Plan.Account)"
    if ($doubt) { throw "the deployment account $($Plan.Account) cannot be used ($doubt): task 9.2 names another" }
    $doubt = Get-ChapterTwoUnitPathDoubt -Path "$($Plan.Unit)"
    if ($doubt) { throw "the unit $($Plan.Unit) cannot be used ($doubt). $(Get-ChapterTwoUnitAgain -MadeBefore $Plan.MadeBefore). Nothing is made" }
}

# The deployment account as the directory has it: @{ Place; Enabled; Sid }, or $null when it has none of that name.
# Place is its distinguished name. None is an answer only when the domain does not know the name: else this throws
# (Directory/Seen.ps1), so that the name of an account that does not show is never taken as free.
function Get-FormDirectoryAccount {
    param([string]$Name)
    $user = @(Get-ADUser -Filter "SamAccountName -eq '$Name'" -ErrorAction Stop)[0]
    if ($user) { return @{ Place = "$($user.DistinguishedName)"; Enabled = [bool]$user.Enabled; Sid = "$($user.SID)" } }
    Assert-ChapterTwoNameUnknown -Name $Name
    return $null
}

# True when the unit blocks the policies that it would inherit from above.
function Test-FormUnitBlocks {
    param([string]$Unit)
    $read = Get-ADOrganizationalUnit -Identity $Unit -Properties gPOptions -ErrorAction Stop
    return (([int]$read.gPOptions -band 1) -eq 1)
}

# How many entries of the unit's own access list allow something to one account. The entries that hold for the
# objects below alone count too: Microsoft's tool gives the deployment account its rights on the computer accounts
# that will lie in the unit. An entry that the unit only inherits is not counted.
function Get-FormUnitRights {
    param([string]$Unit, [string]$Sid)
    $entry = Get-ChapterTwoDirectoryObject -Path $Unit
    $rules = $entry.psbase.ObjectSecurity.GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier])
    return @($rules | Where-Object { "$($_.IdentityReference.Value)" -eq $Sid -and "$($_.AccessControlType)" -eq 'Allow' }).Count
}

# What the directory holds of the plan now: @{ Unit; Blocks; Others; Units; Computers; Namesakes; Account; Enabled;
# Inside; Elsewhere; Sid; Rights; Missing; Denied }. Others: how many other user accounts lie in a unit that does not
# block the policies from above yet. Units: the OUs directly in the unit. Computers: the computer accounts in the unit
# and below it. Namesakes: the other OUs of its name in the place where it lies, or will lie. Inside: the account lies
# in the unit. Elsewhere: where it lies when it is not in the unit. Missing: the rights that the account does not hold
# on the unit. Denied: what the unit itself denies it. A read that fails throws: nothing is made on a guess.
function Get-FormDirectoryNow {
    param($Plan)
    $unit = "$($Plan.Unit)"
    $now = @{ Unit = [bool](Test-ChapterTwoDirectoryPath -Path $unit); Blocks = $false; Units = @(); Computers = @(); Account = $false; Enabled = $false
        Inside = $false; Elsewhere = ''; Sid = ''; Rights = 0; Missing = @(); Denied = @(); Namesakes = @(Get-ChapterTwoUnitNamesakes -Path $unit)
        Others = 0 }
    if ($now.Unit) {
        $now.Blocks = [bool](Test-FormUnitBlocks -Unit $unit)
        $now.Units = @(Get-ChapterTwoUnitsBelow -Place $unit)
        $now.Computers = @(Get-ChapterTwoUnitComputers -Unit $unit)
        if (-not $now.Blocks) { $now.Others = [int](Get-ChapterTwoOthersCount -Unit $unit -Account "$($Plan.Account)") }
    }
    $user = Get-FormDirectoryAccount -Name "$($Plan.Account)"
    if ($user) {
        $now.Account = $true; $now.Enabled = [bool]$user.Enabled; $now.Sid = "$($user.Sid)"
        $now.Inside = (Test-ChapterTwoPathIn -Path "$($user.Place)" -Unit $unit)
        if (-not $now.Inside) { $now.Elsewhere = "$($user.Place)" }
    }
    if (-not $now.Unit) { return $now }
    $of = @{ Unit = $unit; Sid = ''; Account = '' }
    if ($now.Inside) {
        $of.Sid = $now.Sid; $of.Account = "$($user.Place)"
        $now.Rights = [int](Get-FormUnitRights -Unit $unit -Sid $now.Sid)
        $now.Missing = @(Get-PreparedMissingRights @of)
    }
    $now.Denied = @(Get-PreparedDenials @of)
    return $now
}

# True when everything of the plan is in the directory: the unit that blocks what it would inherit, and in it the
# account, enabled, with the three rights that Microsoft's tool gives it on the unit, read as line P-17 of task 9.3
# reads them (Get-PreparedMissingRights): the entries that the unit inherits count as well.
function Test-FormDirectoryWhole {
    param($Now)
    return ($Now.Unit -and $Now.Blocks -and $Now.Account -and $Now.Enabled -and $Now.Inside -and @($Now.Missing).Count -eq 0)
}

# Why Microsoft's tool may not run on the unit, as a sentence, or '': it holds OUs or computer accounts (the tool
# would block the policies from above for them too, and give the deployment account rights on those computers), or
# another OU of its name lies deeper in the same place (the tool could write to that one). A unit that is whole is left
# alone, for nothing is made on it: a cluster that was formed has its servers in its unit.
function Get-FormUnitUnfit {
    param($Plan, $Now)
    if (Test-FormDirectoryWhole -Now $Now) { return '' }
    $why = Get-ChapterTwoBelowDoubt -Units $Now.Units
    if (-not $why) { $why = Get-ChapterTwoNamesakeDoubt -Namesakes $Now.Namesakes }
    $busy = Get-ChapterTwoComputersDoubt -Computers $Now.Computers
    if (-not $why -and $busy) { $why = "$($busy): Microsoft's tool would change their policies and rights" }
    if (-not $why) { return '' }
    return "the unit $($Plan.Unit) cannot be used: $why. $(Get-ChapterTwoUnitAgain -MadeBefore ([bool]$Plan.MadeBefore))"
}

# Why nothing may be made now, as a sentence, or '': an account of that name lies outside the unit, or is disabled;
# what task 9.2 took as there already is not there any more (a new one in its place would be made on a guess); the unit
# itself denies the account a right that it needs, which Microsoft's tool cannot mend; or the tool may not run on the
# unit (Get-FormUnitUnfit).
function Get-FormDirectoryStop {
    param($Plan, $Now)
    if ($Now.Elsewhere) {
        return "Active Directory has an account $($Plan.Account) already, outside the unit ($($Now.Elsewhere)): move it into the unit, or choose another"
    }
    if ($Now.Account -and -not $Now.Enabled) { return "the account $($Plan.Account) is disabled: enable it in Active Directory, or choose another in step 9" }
    $again = 'was there already when step 9 ran, and is not there now: choose step 9 again'
    if ($Plan.MadeBefore) { $again = 'was there already when steps 7 and 9 ran, and is not there now: choose step 7 and step 9 again' }
    if ($Plan.UnitThere -and -not $Now.Unit) { return "the OU $($Plan.Unit) $again" }
    if ($Plan.AccountThere -and -not $Now.Account) { return "the account $($Plan.Account) $again" }
    $denied = Get-PreparedDeniedDoubt -Denied $Now.Denied
    if ($denied) { return "the unit $($Plan.Unit) cannot be used as it is: $denied. $(Get-PreparedDeniedRemedy) Then choose this step again" }
    return (Get-FormUnitUnfit -Plan $Plan -Now $Now)
}

# What the directory holds of the plan now (Get-FormDirectoryNow). Throws when nothing may be made on it.
function Get-FormDirectoryChecked {
    param($Plan)
    $now = Get-FormDirectoryNow -Plan $Plan
    $stop = Get-FormDirectoryStop -Plan $Plan -Now $now
    if ($stop) { throw "$stop. Nothing is made" }
    return $now
}

# True when the directory takes the password for the account: one read of the account itself, signed in as the
# account. A password that the directory refuses is false; any other failure of the read throws.
function Test-FormAccountSecret {
    param($Plan, [System.Security.SecureString]$Secret)
    $who = New-Object System.Management.Automation.PSCredential -ArgumentList "$($Plan.Account)@$($Plan.Domain)", $Secret
    try { $null = Get-ADUser -Identity "$($Plan.Account)" -Server "$($Plan.Domain)" -Credential $who -ErrorAction Stop }
    catch {
        if ("$($_.Exception.Message)" -match 'rejected the client credentials|user name or password|Logon failure') { return $false }
        throw
    }
    return $true
}

# The one place of chapter 2 that makes objects in Active Directory. Microsoft's own command makes the unit, the
# deployment account in it, and the rights of the account on the unit. Each line that the command writes is shown
# as it comes, and given back. Throws when it fails.
function New-FormDirectoryObjects {
    param([string]$Unit, [System.Management.Automation.PSCredential]$Credential)
    New-HciAdObjectsPreCreation -AzureStackLCMUserCredential $Credential -AsHciOUName $Unit -ErrorAction Stop *>&1 |
        ForEach-Object { "$_".Trim() } | Where-Object { $_ } | ForEach-Object { Write-ChapterTwoWrapped -Status 'INFO' -Text "Microsoft: $_"; $_ }
}

# The commands for a domain administrator, written next to the script when the account that runs the wizard may
# not make the unit itself. Returns the path of the file.
function Save-FormDirectoryCommands {
    param($Plan)
    $path = Get-OutputPath -Name 'HyperV-Node.newcluster-directory-commands.txt'
    $ask = "(Get-Credential -UserName '$($Plan.Account)' -Message 'The password of the deployment account')"
    $lines = @("# For a domain administrator: the unit and the deployment account of the new cluster $($Plan.Cluster).",
        '# Run in Windows PowerShell as Administrator, on a computer of the domain. The password is typed, never written here:',
        '# 14 characters or more, with capital letters, small letters, digits and other signs. Give it to the person who',
        '# forms the cluster: step 15 of the wizard asks for it.',
        'Install-Module AsHciADArtifactsPreCreationTool -Repository PSGallery -Force',
        "New-HciAdObjectsPreCreation -AzureStackLCMUserCredential $ask -AsHciOUName '$($Plan.Unit)'")
    [System.IO.File]::WriteAllLines($path, [string[]]$lines)
    return $path
}
