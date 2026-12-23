# The account for Microsoft's commands of the VM placement (tasks 11.4 and 11.6): asked at the console, with its password
# hidden and held in memory for this one task. Why it is needed is said in Drain/Placement.ps1.

# The account that is typed, or the one that runs the wizard when Enter is pressed. Returns the credential, $null when no
# password was typed or nobody can answer, or a sentence about what was wrong.
function Read-PlacementAccountOnce {
    $own = Get-CurrentAccount
    $name = "$(Read-Answer "  Account (DOMAIN\name; Enter = $own)")".Trim()
    if (-not $name) { $name = $own }
    # a name without its domain would be sought on the node itself, and not in the directory
    if ($name -notmatch '[\\@]' -or -not (Test-LinkWriterName -Name $name)) { return 'that is not the name of an account (DOMAIN\name or name@domain)' }
    $secret = Read-GuestSecret -Prompt "  Password of $name (it is not shown; Enter alone = go on without)"
    if ($null -eq $secret -or $secret.Length -eq 0) { return $null }
    return (New-Object System.Management.Automation.PSCredential($name, $secret))
}

# Asks for the account and signs in to Active Directory with it before it is used. Two tries at most: a wrong password
# counts towards the lockout of that account. Returns the credential, or $null.
function Read-PlacementAccount {
    param([string]$Via, [string]$Node)
    if (-not (Test-CanAsk)) { return $null }
    Write-Host ''
    Write-Explain "Microsoft's command for the VM placement runs on $Via and goes on from there to $Node. Windows allows that only",
        'with a full sign-in: type the password of an account that is an administrator of both. It is not shown, and the wizard does not save it.',
        "The command runs under it as a task of Windows on $Via. Windows holds the password for that task until the command has ended:",
        "then the task is taken away. When this window is closed before, the task takes itself away, within $($script:PlacementMinutes + 5) minutes."
    $domain = "$((Get-ClusterLinkHostDomain).Domain)"
    for ($try = 1; $try -le 2; $try++) {
        $typed = Read-PlacementAccountOnce
        if ($null -eq $typed) { return $null }
        $fault = "$typed"
        if ($typed -is [System.Management.Automation.PSCredential]) { $fault = Test-DirectorySignIn -Root $domain -Credential $typed }
        if (-not $fault) { return $typed }
        Write-Line 'WARN' "The sign-in did not work: $fault."
    }
    return $null
}

# Takes the node out, and judges a command that ended with an error by the placement itself: Microsoft's command takes the
# node out first and cleans up on it afterwards. A node that is out is out; what may be left on it is said in a line, and
# the way back brings it to its end. A node that is still in fails the task with the reason.
function Invoke-DrainPlacementOut {
    param($Drain, $Account)
    $node = "$($Drain.Node)"
    try { return @(Invoke-ChapterTwoPlacementOut -Via "$($Drain.Via)" -Node $node -Account $Account) }
    catch { $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim() }
    try { $now = Get-ChapterTwoDrainPlacement -Node "$($Drain.Via)" } catch { throw "$why (and the VM placement could not be read after it)" }
    if (-not $now.Known -or @($now.Nodes).Count -eq 0 -or @($now.Nodes) -contains $node) { throw $why }
    $said = "Microsoft's command took $node out and then ended with an error ($why). Some of its services may still be on ${node}: " +
        'that does no harm there, and the way back (task 11.6) clears them first.'
    Write-ChapterTwoWrapped -Status 'WARN' -Text $said
    return @($now.Nodes)
}

# Puts the node back in, and takes it as done only when the placement holds the node after it: until then its return stays
# open in the record.
function Invoke-DrainPlacementIn {
    param($Drain, $Account)
    $node = "$($Drain.Node)"
    Write-Line 'INFO' "$node goes back into the VM placement of Azure Local (New-MocPhysicalNode)."
    Write-Line 'INFO' "Microsoft's command runs on $($Drain.Via) now: this takes some minutes."
    $now = @(Invoke-ChapterTwoPlacementIn -Via "$($Drain.Via)" -Node $node -Account $Account)
    if ($now -notcontains $node) { throw "$node is not in the VM placement of Azure Local after Microsoft's command (it holds $($now -join ', '))" }
    return $now
}
