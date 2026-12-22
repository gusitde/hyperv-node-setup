# Who may make what is missing of the unit and the deployment account of the new cluster. Task 15.1 reads it before its
# question, and line P-17 of task 9.3 reads the same for an OU that is there already: both say the same of one unit. A
# domain administrator may always. Anybody else may when an access list gives their account each right that Microsoft's
# tool needs on the unit: its own for a unit that is there, the one of its place for a unit that is still to be made.
# Whoever owns a unit may change its access list, and nothing more by that alone: the right of task 8.6 makes the unit,
# and is not enough for the account in it. Else the commands are written for a domain administrator. Nothing is changed.

# What Microsoft's tool writes on the unit (its code, version 10.2402), as the rights that it needs there: the access list
# of the unit, each time; an account in it, when there is none; the block of the policies from above (gPOptions), when
# they are not blocked. Each is written as the rights of Parameters/PreparedRights.ps1 are, with what it lets the tool do
# (Does). An entry gives or denies one when it holds for the unit itself: in the access list of a unit that is there, one
# for it alone (None), for it and all below it (All), or for it and what lies directly in it (SelfAndChildren); in the one
# of its place, for a unit that is still to be made, one that is handed down to the units below.
function Get-FormUnitNeeds {
    param($Now)
    $reach = @('None', 'All', 'SelfAndChildren')
    if (-not $Now.Unit) { $reach = @('All', 'Descendents', 'SelfAndChildren', 'Children') }
    $one = { param($does, $rights, $object) @{ Does = $does; Rights = $rights; Object = $object; Below = $script:ChapterTwoUnitClass
            On = $script:ChapterTwoUnitClass; Reach = $reach; Deny = $reach } }
    $needs = @(& $one 'change its access list' 'WriteDacl' '')
    if (-not $Now.Account) { $needs += & $one 'make an account in it' 'CreateChild' 'bf967aba-0de6-11d0-a285-00aa003049e2' }
    if (-not $Now.Blocks) { $needs += & $one 'block the policies from above for it' 'WriteProperty' 'f30e3bbf-9ff0-11d1-b603-0000f80367c1' }
    return $needs
}

# What the account that runs the wizard may not do of what Microsoft's tool does on the unit, each in a few words: empty
# when it may do all of it. A domain administrator may always. The entries of the account and of its groups count, in the
# order of the directory, and one that denies takes a right away. Whoever owns the unit, or makes it now, may change its
# access list without an entry, and nothing more; where an entry for OWNER RIGHTS (S-1-3-4) holds for the unit, such
# entries say instead what the owner may (both asked of Windows' own access check, on access lists in memory). Throws when
# the owner or the access list cannot be read. $Now: what the directory holds of the unit (Unit, Account, Blocks).
function Get-FormUnitLacks {
    param([string]$Unit, $Now)
    if (Test-ChapterTwoRunningAdmin) { return @() }
    $sids = @(Get-ChapterTwoRunningSids)
    $needs = @(Get-FormUnitNeeds -Now $Now)
    $from = $Unit
    if (-not $Now.Unit) { $from = Get-ChapterTwoPlaceAbove -Path $Unit }
    $rules = @(Get-PreparedRules -Unit $from)
    $owns = (-not $Now.Unit -or $sids -contains (Get-ChapterTwoOwner -Path $Unit))
    if ($owns) { $sids += 'S-1-3-4' }
    $holds = { param($rule) $needs[0].Reach -contains "$($rule.InheritanceType)" -and
        (Test-PreparedKindCovers -Entry "$($rule.InheritedObjectType)" -Want $script:ChapterTwoUnitClass) }
    $said = @($rules | Where-Object { $_ -and "$($_.IdentityReference.Value)" -eq 'S-1-3-4' -and (& $holds $_) })
    $free = ($owns -and $said.Count -eq 0)
    $met = { param($need) ($free -and $need.Rights -eq 'WriteDacl') -or (Test-ChapterTwoRightGiven -Rules $rules -Sids $sids -Want $need) }
    return @($needs | Where-Object { -not (& $met $_) } | ForEach-Object { $_.Does })
}

# What the account that runs the wizard may not do of what is still to be done, each in a few words: empty when it may
# make what is missing. It is judged by what the directory holds now, on the object that Microsoft's tool writes to: a unit
# that is there, by its own access list; a unit to be made, by the right to make units in its own place (the place above it
# in its path), read as task 7.5 reads it, and by what that place hands down to the new unit. A unit that was there already
# (task 9.2) and is gone is never made anew.
function Get-FormDirectoryLacks {
    param($Plan, $Now)
    $unit = "$($Plan.Unit)"
    $lacks = @(Get-FormUnitLacks -Unit $unit -Now $Now)
    if ($Now.Unit) { return $lacks }
    $place = Get-ChapterTwoPlaceAbove -Path $unit
    $who = @{ Directory = @{ unitPlace = $place }; Name = (Get-ChapterTwoRunningAccount); Sid = (Get-ChapterTwoRunningSid); Do = '' }
    $lines = @(Get-RightsDirectoryLines @who)
    $may = ($lines.Count -gt 0 -and @($lines | Where-Object { $_.Result -ne 'OK' }).Count -eq 0)
    if ($may -and -not $Plan.UnitThere) { return $lacks }
    return @("make the unit $unit") + $lacks
}

# What a domain administrator can do instead, for the end of a sentence: the commands for one are written next to the
# script, and the file is named. A file that cannot be written is said here: what comes before it is never lost for that.
function Get-FormDirectoryInstead {
    param($Plan)
    try { return "a domain administrator runs the commands of $(Save-FormDirectoryCommands -Plan $Plan)" }
    catch { return "a domain administrator runs this step (the file with the commands for one could not be written: $(Get-PlanWhy -Problem $_))" }
}

# Throws when the account that runs the wizard may not make what is missing: it says what the account may not do, and who
# may. Task 8.6 is named only when the right that it gives is all that is missing.
function Assert-FormDirectoryMayMake {
    param($Plan, $Now)
    $lacks = @(Get-FormDirectoryLacks -Plan $Plan -Now $Now)
    if ($lacks.Count -eq 0) { return }
    $not = $lacks -join ', nor '
    $unit = "the unit $($Plan.Unit)"
    $instead = "$(Get-FormDirectoryInstead -Plan $Plan). Nothing is made"
    if ($Now.Unit) {
        $who = 'a domain administrator, or an account that the access list of the unit gives these rights, runs this step'
        throw "$unit is there and not whole yet, and your account may not $($not): $who; or $instead"
    }
    if ($lacks[0] -ne "make $unit") { throw "your account may make $unit, but not $($not): $instead" }
    if ($lacks.Count -eq 1) { throw "your account may not $($not): task 8.6 gives the right to make units there. Or $instead" }
    throw "your account may not $($not): $instead"
}

# After Microsoft's tool failed, before its own words are thrown: when the account that runs the wizard is no domain
# administrator, the commands for one are written next to the script. What the tool refused is not always told as a
# missing right, so the line says "if".
function Write-FormDirectoryHelp {
    param($Plan)
    if (Test-ChapterTwoRunningAdmin) { return }
    $said = "Microsoft's tool failed. If your account may not make this, $(Get-FormDirectoryInstead -Plan $Plan): the tool keeps what is there."
    Write-ChapterTwoWrapped -Status 'WARN' -Text $said
}
