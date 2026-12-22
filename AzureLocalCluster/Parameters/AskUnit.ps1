# Task 9.2, the OU and the deployment account of the new cluster: the OU made beforehand that task 7.2 chose; else
# chosen from what is there already in the place of task 7.2 (an OU made for this cluster beforehand, and an account
# in it; never an OU that holds computers), or new: typed, and made in step 15. The
# lists are read from the directory; one that cannot be read leaves the typed name, and a WARN line says so. Task 9.3
# reads an OU and an account that are there already against everything that Microsoft's tool prepares (Prepared.ps1).

# What the group of Active Directory of task 9.2 says: the OU that was made beforehand (task 7.2), or the place of a
# new OU, with the OUs that are there already in it.
function Get-ParametersUnitText {
    param($Directory)
    $place = "$($Directory.unitPlace)"
    if ($Directory.unitThere) {
        return @('The cluster takes the OU that was made for it beforehand (task 7.2):', "OU=$($Directory.unit),$place",
            'Azure Local puts the computer accounts of its servers and its deployment account into it.',
            'The accounts in it are listed: one made for this cluster beforehand can be chosen, or a new one',
            'is typed. Task 9.3 reads the OU and the account as Microsoft prepares them.')
    }
    return @('The cluster gets an OU (organizational unit) of its own, in the place that task 7.2 chose:', $place,
        'Azure Local puts the computer accounts of its servers and its deployment account into it.',
        'The OUs that are there already in that place are listed: one made for this cluster beforehand',
        'can be chosen, with an account in it; task 9.3 then reads both as Microsoft prepares them.',
        'Or a new OU is typed: the name of the cluster is proposed. Step 15 makes a new OU and account.')
}

# Why the OU that task 9.2 wrote does not match the answer of task 7.2, or '' (also while task 9.2 wrote none). An OU
# made beforehand (task 7.2) must be the OU that task 9.2 took as there already; and in every case the OU of task 9.2
# lies directly in the place of task 7.2. Task 7.2 answered again after task 9.2 can change either: task 9.2 is then
# answered again, and nothing is read or made on the older answer. Names are compared without regard to case.
function Get-ChapterTwoUnitMismatch {
    param($File)
    $d = $File.directory
    $path = "$($File.cluster.unitPath)"
    if (-not $path -or -not $d) { return '' }
    $again = 'task 7.2 was answered after task 9.2: choose task 9.2 again'
    if ($d.unitThere) {
        $want = "OU=$($d.unit),$($d.unitPlace)"
        if ($File.cluster.unitExisting -and $path -eq $want) { return '' }
        return "task 7.2 took the OU $want as made beforehand, and task 9.2 the OU $($path): $again"
    }
    $above = ($path -split '(?<!\\),', 2)[1]
    if ("$above" -eq "$($d.unitPlace)") { return '' }
    return "the OU $path of task 9.2 does not lie in the place $($d.unitPlace) of task 7.2: $again"
}

# Where an OU that cannot be used is chosen again: task 7.2 names one that was made beforehand, task 9.2 every other.
function Get-ChapterTwoUnitAgain {
    param([bool]$MadeBefore)
    if ($MadeBefore) { return 'Choose the OU again in task 7.2, then task 9.2' }
    return 'Choose the OU again in task 9.2'
}

# A line about a read of the directory that failed: the name is then typed.
function Write-ParametersUnread {
    param([string]$What, $Problem)
    Write-Line 'WARN' "$What could not be read ($((("$($Problem.Exception.Message)" -split "`r?`n")[0]).Trim())): the name is typed."
}

# The names of the OUs directly in the place of task 7.2 that can be the OU of the new cluster; none when the
# directory cannot be read. An OU that task 7.2 would refuse (Get-WhoUnitThereDoubt: computers or OUs in it, or a name
# that the rule of a unit refuses), or that cannot be read, is not offered and is named in an INFO line: Microsoft's
# tool blocks the policies from above on the OU of a cluster and gives the deployment account rights on its computers.
function Get-ParametersUnitsThere {
    param([string]$Place)
    try { $paths = @(Get-ChapterTwoUnitsBelow -Place $Place) }
    catch { Write-ParametersUnread -What "The OUs in $Place" -Problem $_; return @() }
    $free = @(); $busy = @()
    foreach ($path in $paths) {
        $name = Get-ChapterTwoUnitName -Path $path
        try { $why = Get-WhoUnitThereDoubt -Path $path } catch { $why = 'not read' }
        if (-not $why) { $free += $name } else { $busy += $name }
    }
    $not = "Not offered, as they hold computers or OUs, have a name that cannot be used, or could not be read: $($busy -join ', ')."
    if ($busy.Count -gt 0) { Write-ChapterTwoWrapped -Status 'INFO' -Text $not }
    return $free
}

# The accounts directly in an OU that is there already whose names Azure Local takes (Get-FormAccountDoubt); an
# account that it would refuse is named in an INFO line and left out. None when the directory cannot be read.
function Get-ParametersUsersThere {
    param([string]$Unit)
    try { $all = @(Get-ChapterTwoUnitUsers -Unit $Unit) }
    catch { Write-ParametersUnread -What "The accounts in $Unit" -Problem $_; return @() }
    $refused = @($all | Where-Object { Get-FormAccountDoubt -Name $_ })
    if ($refused.Count -gt 0) { Write-Line 'INFO' "Not offered, as Azure Local refuses their names: $($refused -join ', ')." }
    return @($all | Where-Object { $refused -notcontains $_ })
}

# One of the names that are there, or a new one: a list with the names first and the new one last. Enter takes the
# earlier answer, else the new one. Returns the name chosen, or '' for a new one.
function Read-ParametersThere {
    param([string]$Question, [string[]]$Names, [string]$Earlier, [string]$New)
    $options = @($Names | ForEach-Object { "$_ (there already)" }) + @($New)
    $default = $Names.Count
    $at = [array]::IndexOf(@($Names), $Earlier)
    if ($at -ge 0) { $default = $at }
    $pick = Read-Choice -Question $Question -Options $options -Default $default
    if ($pick -lt 0) { throw "no answer came for: $Question" }
    if ($pick -lt $Names.Count) { return $Names[$pick] }
    return ''
}

# The OU of the new cluster: the OU made for it beforehand that task 7.2 chose, without a question; else one that is
# there already in the place of task 7.2, or a new one, typed.
function Read-ParametersUnit {
    param($Bag, [string]$Place, [string]$Name)
    $Bag.Now['cluster.unitThere'] = 'no'
    $made = $Bag.File.directory
    if ($made.unitThere -and "$($made.unit)") {
        $Bag.Now['cluster.unit'] = "$($made.unit)"; $Bag.Now['cluster.unitThere'] = 'yes'
        $said = "Taken: the OU $($made.unit), made beforehand (task 7.2). Task 9.3 reads it as Microsoft's tool prepares one."
        Write-ChapterTwoWrapped -Status 'OK' -Text $said
        return
    }
    $there = @(Get-ParametersUnitsThere -Place $Place)
    $chosen = ''
    if ($there.Count -gt 0) {
        $ask = @{ Question = 'The OU of the new cluster'; Names = $there; Earlier = (Get-ParametersProposal -Bag $Bag -Key 'cluster.unit')
            New = 'A new OU: its name is typed, and step 15 makes it' }
        $chosen = Read-ParametersThere @ask
    }
    if ($chosen) {
        $Bag.Now['cluster.unit'] = $chosen; $Bag.Now['cluster.unitThere'] = 'yes'
        Write-Line 'OK' "Taken: the OU $chosen, there already. Task 9.3 reads it as Microsoft's tool prepares one."
        return
    }
    Read-ParametersOne -Bag $Bag -Key 'cluster.unit' -Text 'The name of the new OU for the cluster, like AZL-CLU01' -Rule 'unit' -Fallback $Name
}

# The deployment account: for an OU that is there already, one of the accounts in it or a new one; for a new OU, a
# new one. A new one is typed.
function Read-ParametersAccount {
    param($Bag, [string]$Unit, [string]$Name)
    $Bag.Now['cluster.accountThere'] = 'no'
    $there = @()
    if ("$($Bag.Now['cluster.unitThere'])" -eq 'yes') { $there = @(Get-ParametersUsersThere -Unit $Unit) }
    $chosen = ''
    if ($there.Count -gt 0) {
        $ask = @{ Question = 'The deployment account'; Names = $there; Earlier = (Get-ParametersProposal -Bag $Bag -Key 'cluster.deployAccount')
            New = 'A new account: its name is typed, and step 15 makes it in the OU' }
        $chosen = Read-ParametersThere @ask
    }
    if ($chosen) {
        $Bag.Now['cluster.deployAccount'] = $chosen; $Bag.Now['cluster.accountThere'] = 'yes'
        Write-Line 'OK' "Taken: the account $chosen, there already in the OU. Step 15 asks its password once."
        return
    }
    $deploy = Get-ParametersNameProposal -Cluster $Name -Kind 'deployAccount'
    $text = 'The name of the deployment account, like azl-deploy'
    Read-ParametersOne -Bag $Bag -Key 'cluster.deployAccount' -Text $text -Rule 'deployAccount' -Fallback $deploy
}
