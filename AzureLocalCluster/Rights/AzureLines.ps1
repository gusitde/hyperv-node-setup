# The lines of task 7.4: does the account in Azure of the person who does the work hold the roles of a deployment?
# One line per role. A role is held when it is given to the account, to a group the account is in, or above the
# resource group; or when the roles that are given cover every right of it (an owner of the group holds most of
# them without their names). It only reads.

# Where a role was given, in words, for the line.
function Get-RightsWhereText {
    param($Held, [string]$Subscription)
    $where = 'on the resource group'
    if ("$($Held.At)" -notmatch '/resourceGroups/') { $where = 'on the subscription' }
    if ("$($Held.At)" -notmatch "/subscriptions/$Subscription") { $where = 'above the subscription' }
    if ($Held.Group) { $where += ', through a group' }
    return $where
}

# The line of one role. $Held: the roles that hold for the account at $Scope. $Azure: the answers of task 7.2.
function Get-RightsLine {
    param($Need, [object[]]$Held, $Azure, [string]$Scope)
    $given = @($Held | Where-Object { "$($_.Name)" -eq "$($Need.Name)" })[0]
    $line = @{ Id = $Need.Id; Text = $Need.Name }
    if ($given) { return (New-ChapterTwoLine @line -Result 'OK' -Found "given $(Get-RightsWhereText -Held $given -Subscription $Azure.subscriptionId)") }
    $role = Get-ChapterTwoRole -Subscription "$($Azure.subscriptionId)" -Scope $Scope -Name "$($Need.Name)"
    if (-not $role) { return (New-ChapterTwoLine @line -Result 'NOT CHECKED' -Found 'Azure has no role of this name' -Do 'Send the log.') }
    $gaps = @(Get-ChapterTwoRoleGaps -Role $role -Held $Held)
    $names = @($Held | ForEach-Object { "$($_.Name)" } | Sort-Object -Unique) -join ', '
    if ($gaps.Count -eq 0) { return (New-ChapterTwoLine @line -Result 'OK' -Found "not given by name; its rights are covered by: $names") }
    $do = "Step 8 gives it on the resource group. It lets the account $($Need.Lets): needed by $($Need.Need)."
    $found = 'not given'
    if ($names) { $found = "not given, and not covered by $names (first right that is missing: $($gaps[0]))" }
    return (New-ChapterTwoLine @line -Result 'MISSING' -Found $found -Do $do)
}

# Every line as NOT CHECKED, for one reason: nothing could be read, so no role is called held and none missing.
function Get-RightsUnreadLines {
    param([string]$Why)
    $do = 'Read it again; if it stays so, send the log.'
    return @($script:ChapterTwoRoles | ForEach-Object { New-ChapterTwoLine -Id $_.Id -Text $_.Name -Result 'NOT CHECKED' -Found $Why -Do $do })
}

# Every line of task 7.4. $ObjectId: the id in the tenant of the account whose rights are read. $There: the resource
# group is there. With no group yet the roles are read at the subscription: what holds there will hold for the group.
function Get-RightsAzureLines {
    param($Azure, [string]$ObjectId, [bool]$There)
    $scope = "/subscriptions/$($Azure.subscriptionId)"
    if ($There) { $scope += "/resourceGroups/$($Azure.resourceGroup)" }
    try { $held = @(Get-ChapterTwoHeldRoles -Scope $scope -ObjectId $ObjectId) }
    catch {
        $problem = $_
        return @($script:ChapterTwoRoles | ForEach-Object { New-ChapterTwoLineUnread -Id $_.Id -Text $_.Name -Problem $problem })
    }
    $lines = @()
    foreach ($need in @($script:ChapterTwoRoles)) {
        try { $lines += Get-RightsLine -Need $need -Held $held -Azure $Azure -Scope $scope }
        catch { $lines += New-ChapterTwoLineUnread -Id $need.Id -Text $need.Name -Problem $_ }
    }
    return $lines
}
