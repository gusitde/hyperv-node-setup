# Who may make what is missing of the unit and the deployment account of the new cluster. Task 15.1 reads it before its
# question, and line P-17 of task 9.3 reads the same for an OU that is there already: both say the same of one unit. A
# domain administrator may always. A unit that is there may also be completed by whoever holds the rights on it that
# Microsoft's tool needs, its owner first of all: the person who made it with the right of task 8.6 completes it in a
# second run. For anybody else the commands are written for a domain administrator. Nothing is changed here.

# What Microsoft's tool writes on a unit that is there (its code, version 10.2402), as the rights that it needs on the
# unit itself, each written as the rights of Parameters/PreparedRights.ps1 are: the access list of the unit, each time; an
# account in it, when there is none; the block of the policies from above (gPOptions), when they are not blocked. An
# entry of the access list gives or denies one when it holds for the unit itself: for it alone (None), for it and all
# below it (All), or for it and what lies directly in it (SelfAndChildren).
function Get-FormUnitNeeds {
    param($Now)
    $self = @('None', 'All', 'SelfAndChildren')
    $one = { param($rights, $object) @{ Rights = $rights; Object = $object; Below = $script:ChapterTwoUnitClass; On = $script:ChapterTwoUnitClass
            Reach = $self; Deny = $self } }
    $needs = @(& $one 'WriteDacl' '')
    if (-not $Now.Account) { $needs += & $one 'CreateChild' 'bf967aba-0de6-11d0-a285-00aa003049e2' }
    if (-not $Now.Blocks) { $needs += & $one 'WriteProperty' 'f30e3bbf-9ff0-11d1-b603-0000f80367c1' }
    return $needs
}

# True when the account that runs the wizard may complete a unit that is there: a domain administrator; the owner of
# the unit; or an account to which the access list of the unit gives every right that is needed there now. Its own
# entries and those of its groups count, and an entry that denies takes a right away. Throws when the owner or the
# access list cannot be read. $Now: what the directory holds of the unit (Account, Blocks).
function Test-FormUnitMayComplete {
    param([string]$Unit, $Now)
    if (Test-ChapterTwoRunningAdmin) { return $true }
    $sids = @(Get-ChapterTwoRunningSids)
    if ($sids -contains (Get-ChapterTwoOwner -Path $Unit)) { return $true }
    $rules = @(Get-PreparedRules -Unit $Unit)
    $lacks = @(Get-FormUnitNeeds -Now $Now | Where-Object { -not (Test-ChapterTwoRightGiven -Rules $rules -Sids $sids -Want $_) })
    return ($lacks.Count -eq 0)
}

# True when the account that runs the wizard may make what is missing, judged by what the directory holds now and on the
# object that Microsoft's tool writes to: a unit that is there, on the unit itself; a unit to be made, by the right to
# make units in its own place (the place above it in its path), read as task 7.5 reads it. A unit that was there
# already (task 9.2) and is gone is never made anew.
function Test-FormDirectoryMayMake {
    param($Plan, $Now)
    if ($Now.Unit) { return (Test-FormUnitMayComplete -Unit "$($Plan.Unit)" -Now $Now) }
    if ($Plan.UnitThere) { return $false }
    $place = Get-ChapterTwoPlaceAbove -Path "$($Plan.Unit)"
    $who = @{ Directory = @{ unitPlace = $place }; Name = (Get-ChapterTwoRunningAccount); Sid = (Get-ChapterTwoRunningSid); Do = '' }
    $lines = @(Get-RightsDirectoryLines @who)
    return ($lines.Count -gt 0 -and @($lines | Where-Object { $_.Result -ne 'OK' }).Count -eq 0)
}

# Throws, with the commands for a domain administrator written next to the script, when the account that runs the
# wizard may not make what is missing.
function Assert-FormDirectoryMayMake {
    param($Plan, $Now)
    if (Test-FormDirectoryMayMake -Plan $Plan -Now $Now) { return }
    $file = Save-FormDirectoryCommands -Plan $Plan
    $rights = 'your account holds no rights on it to complete it: its owner or a domain administrator runs this step'
    $other = "a domain administrator runs the commands of $file. Nothing is made"
    if ($Now.Unit) { throw "the unit $($Plan.Unit) is there and not whole yet, and $rights, or $other" }
    throw "your account may not make units in $($Plan.Place): task 8.6 gives that right. Or $other"
}

# After Microsoft's tool failed, before its own words are thrown: when the account that runs the wizard is no domain
# administrator, the commands for one are written next to the script. What the tool refused is not always told as a
# missing right, so the line says "if".
function Write-FormDirectoryHelp {
    param($Plan)
    if (Test-ChapterTwoRunningAdmin) { return }
    $file = Save-FormDirectoryCommands -Plan $Plan
    $said = "Microsoft's tool failed. If your account may not make this, a domain administrator runs the commands of $($file): the tool keeps what is there."
    Write-ChapterTwoWrapped -Status 'WARN' -Text $said
}
