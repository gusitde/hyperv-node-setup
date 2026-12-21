# Task 9.2, the OU and the deployment account of the new cluster: chosen from what is there already in the place of
# task 7.2 (an OU made for this cluster beforehand, and an account in it), or new: typed, and made in step 15. The
# lists are read from the directory; one that cannot be read leaves the typed name, and a WARN line says so. Task 9.3
# reads an OU and an account that are there already against everything that Microsoft's tool prepares (Prepared.ps1).

# A line about a read of the directory that failed: the name is then typed.
function Write-ParametersUnread {
    param([string]$What, $Problem)
    Write-Line 'WARN' "$What could not be read ($((("$($Problem.Exception.Message)" -split "`r?`n")[0]).Trim())): the name is typed."
}

# The names of the OUs directly in the place of task 7.2; none when the directory cannot be read.
function Get-ParametersUnitsThere {
    param([string]$Place)
    try { return @(Get-ChapterTwoUnitsBelow -Place $Place | ForEach-Object { ("$_" -split '(?<!\\),')[0] -replace '\AOU=', '' }) }
    catch { Write-ParametersUnread -What "The OUs in $Place" -Problem $_; return @() }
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

# The OU of the new cluster: one that is there already in the place of task 7.2, or a new one, typed.
function Read-ParametersUnit {
    param($Bag, [string]$Place, [string]$Name)
    $Bag.Now['cluster.unitThere'] = 'no'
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
