# What step 15 reads and makes in Active Directory before the cluster is formed: the unit of the new cluster and its
# deployment account. Microsoft's own module makes them (AsHciADArtifactsPreCreationTool, its command
# New-HciAdObjectsPreCreation): the unit, which blocks the policies that it would inherit, the account in it, and the
# rights of the account on the unit. This part holds the reads, and the one call that makes objects in the directory.

# What the parameters file names for the directory: @{ Unit; Account; Place; Domain; Cluster; UnitThere; AccountThere;
# MadeBefore; Mismatch }. Unit is the distinguished name of the unit, Place the place it is made in. MadeBefore: task
# 7.2 chose the OU as made beforehand. Mismatch: why the OU of task 9.2 does not match task 7.2, or ''. '' for a
# value that is not there yet.
function Get-FormDirectoryPlan {
    $file = Read-ChapterTwoParameters
    return @{ Unit = "$($file.cluster.unitPath)"; Account = "$($file.cluster.deploymentAccount)"; Place = "$($file.directory.unitPlace)"
        Domain = "$($file.cluster.domain)"; Cluster = "$($file.cluster.name)"; UnitThere = [bool]$file.cluster.unitExisting
        AccountThere = [bool]$file.cluster.accountExisting; MadeBefore = [bool]$file.directory.unitThere
        Mismatch = (Get-ChapterTwoUnitMismatch -File $file) }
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

# The deployment account as the directory has it: @{ Place; Enabled; Sid }, or $null when it has none of that name.
# Place is its distinguished name.
function Get-FormDirectoryAccount {
    param([string]$Name)
    $user = @(Get-ADUser -Filter "SamAccountName -eq '$Name'" -ErrorAction Stop)[0]
    if (-not $user) { return $null }
    return @{ Place = "$($user.DistinguishedName)"; Enabled = [bool]$user.Enabled; Sid = "$($user.SID)" }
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

# What the directory holds of the plan now: @{ Unit; Blocks; Computers; Account; Enabled; Inside; Elsewhere; Sid;
# Rights; Missing }. Inside: the account lies in the unit. Elsewhere: where it lies when it is not in the unit.
# Computers: the computer accounts in the unit and below it. A read that fails throws: nothing is made on a guess.
function Get-FormDirectoryNow {
    param($Plan)
    $now = @{ Unit = [bool](Test-ChapterTwoDirectoryPath -Path "$($Plan.Unit)"); Blocks = $false; Computers = @(); Account = $false; Enabled = $false
        Inside = $false; Elsewhere = ''; Sid = ''; Rights = 0; Missing = @() }
    if ($now.Unit) { $now.Blocks = [bool](Test-FormUnitBlocks -Unit "$($Plan.Unit)"); $now.Computers = @(Get-ChapterTwoUnitComputers -Unit "$($Plan.Unit)") }
    $user = Get-FormDirectoryAccount -Name "$($Plan.Account)"
    if (-not $user) { return $now }
    $now.Account = $true; $now.Enabled = [bool]$user.Enabled; $now.Sid = "$($user.Sid)"
    $now.Inside = (Test-ChapterTwoPathIn -Path "$($user.Place)" -Unit "$($Plan.Unit)")
    if (-not $now.Inside) { $now.Elsewhere = "$($user.Place)" }
    if (-not ($now.Unit -and $now.Inside)) { return $now }
    $now.Rights = [int](Get-FormUnitRights -Unit "$($Plan.Unit)" -Sid $now.Sid)
    $now.Missing = @(Get-PreparedMissingRights -Unit "$($Plan.Unit)" -Sid $now.Sid)
    return $now
}

# True when everything of the plan is in the directory: the unit that blocks what it would inherit, and in it the
# account, enabled, with the three rights that Microsoft's tool gives it on the unit, read as line P-17 of task 9.3
# reads them (Get-PreparedMissingRights): the entries that the unit inherits count as well.
function Test-FormDirectoryWhole {
    param($Now)
    return ($Now.Unit -and $Now.Blocks -and $Now.Account -and $Now.Enabled -and $Now.Inside -and @($Now.Missing).Count -eq 0)
}

# Why nothing may be made now, as a sentence, or '': an account of that name lies outside the unit; the unit holds
# a computer account while something is still to be made (Microsoft's tool would block the policies from above on it
# and give the deployment account rights on those computers); or what task 9.2 took as there already is not there
# any more (a new one in its place would be made on a guess).
function Get-FormDirectoryStop {
    param($Plan, $Now)
    if ($Plan.Mismatch) { return "$($Plan.Mismatch)" }
    if ($Now.Elsewhere) {
        return "Active Directory has an account $($Plan.Account) already, outside the unit ($($Now.Elsewhere)): move it into the unit, or choose another"
    }
    if ($Now.Account -and -not $Now.Enabled) { return "the account $($Plan.Account) is disabled: enable it in Active Directory, or choose another in step 9" }
    $computers = @($Now.Computers | Where-Object { $_ })
    if ($computers.Count -gt 0 -and -not (Test-FormDirectoryWhole -Now $Now)) {
        $some = @($computers | Select-Object -First 3) -join ', '
        return "the unit $($Plan.Unit) holds $($computers.Count) computer account(s), like $($some): Microsoft's tool would change their policies " +
            'and rights. Choose an OU of its own for the cluster in step 7 and step 9'
    }
    $again = 'was there already when step 9 ran, and is not there now: choose step 9 again'
    if ($Plan.MadeBefore) { $again = 'was there already when steps 7 and 9 ran, and is not there now: choose step 7 and step 9 again' }
    if ($Plan.UnitThere -and -not $Now.Unit) { return "the OU $($Plan.Unit) $again" }
    if ($Plan.AccountThere -and -not $Now.Account) { return "the account $($Plan.Account) $again" }
    return ''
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
