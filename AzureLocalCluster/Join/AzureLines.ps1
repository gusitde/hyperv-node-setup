# The three lines of task 16.3: is the new server ready in Azure for the join? They are judged from what Azure says after the work of the
# task (Join/AzureStep.ps1). A read that fails is NOT CHECKED with its reason, never OK.

$script:JoinAzureTexts = [ordered]@{ 'E-1' = 'Its identity holds the three roles of a node on the resource group of the cluster'
    'E-2' = 'The four extensions of Azure Local are installed on it'
    'E-3' = 'Its extensions are of the versions that a node has' }

# One line of the task.
function New-JoinAzureLine {
    param([string]$Id, [string]$Result, [string]$Found, [string]$Do = '')
    return (New-ChapterTwoLine -Id $Id -Text $script:JoinAzureTexts[$Id] -Result $Result -Found $Found -Do $Do)
}

# E-1: the roles. Azure can need a moment until a new role shows: they are read up to four times.
function Get-JoinRolesLine {
    param($Join, $Place)
    foreach ($try in 1..4) {
        $open = @(Get-FormRolesMissing -Place $Place -Principal "$($Join.Machine.Identity)" -For 'server')
        if ($open.Count -eq 0) { break }
        if ($try -lt 4) { Start-Sleep -Seconds 5 }
    }
    $where = "the resource group $($Place.Group)"
    if ($open.Count -eq 0) { return (New-JoinAzureLine -Id 'E-1' -Result 'OK' -Found "the identity of $($Join.Plan.name) holds all three on $where") }
    $do = 'Choose this step again: the task gives what is missing.'
    return (New-JoinAzureLine -Id 'E-1' -Result 'MISSING' -Found "not held on ${where}: $($open -join ', ')" -Do $do)
}

# The four extensions of one machine as Azure lists them now, by their type: the rows of Form/Alike.ps1.
function Get-JoinExtensions {
    param($Place, [string]$Name)
    $rows = @{}
    foreach ($one in @(Get-FormExtensionsListed -Place $Place -Name $Name)) {
        if ($script:FormExtensionTypes -notcontains "$($one.properties.type)") { continue }
        $row = New-FormExtensionRow -Name $Name -One $one -Shown @{ Versions = @{}; Works = $false }
        $rows[$row.Type] = $row
    }
    return $rows
}

# E-2: all four are there and read Succeeded.
function Get-JoinExtensionsLine {
    param($Rows)
    $open = @()
    foreach ($type in $script:FormExtensionTypes) {
        $state = 'is not there'
        if ($Rows[$type]) { $state = "reads $($Rows[$type].State)" }
        if ($state -ne 'reads Succeeded') { $open += "$type $state" }
    }
    $good = "$($script:FormExtensionTypes -join ', ') read Succeeded"
    if ($open.Count -eq 0) { return (New-JoinAzureLine -Id 'E-2' -Result 'OK' -Found $good) }
    $do = 'Azure puts them on the server, this wizard installs none by hand. The machine shows in Azure why one fails (Extensions). ' +
        'Choose this step again when it is mended.'
    return (New-JoinAzureLine -Id 'E-2' -Result 'MISSING' -Found ($open -join '; ') -Do $do)
}

# E-3: the versions are those of the node that was read ($There). While one is missing on either side there is nothing to compare.
function Get-JoinVersionsLine {
    param($Join, $Rows, $There)
    $gone = @($script:FormExtensionTypes | Where-Object { -not $Rows[$_] -or -not $There[$_] })
    $unsaid = "Azure does not list on both, the server and $($Join.On): $($gone -join ', ')"
    if ($gone.Count -gt 0) { return (New-JoinAzureLine -Id 'E-3' -Result 'NOT CHECKED' -Found $unsaid -Do 'It is judged when both have all four.') }
    $other = @($script:FormExtensionTypes | Where-Object { -not (Test-FormVersionSame -One $Rows[$_].Version -Other $There[$_].Version) } |
        ForEach-Object { "$_ is $($Rows[$_].Version), on $($Join.On) $($There[$_].Version)" })
    $good = "$(@($script:FormExtensionTypes | ForEach-Object { "$_ $($Rows[$_].Version)" }) -join ', '), as on $($Join.On)"
    if ($other.Count -eq 0) { return (New-JoinAzureLine -Id 'E-3' -Result 'OK' -Found $good) }
    $do = 'Raise the older one at its machine in Azure (Extensions, Update) and choose this step again. This wizard changes no version here.'
    return (New-JoinAzureLine -Id 'E-3' -Result 'MISSING' -Found ($other -join '; ') -Do $do)
}

# The three lines. A part that Azure does not answer leaves its line NOT CHECKED, and the others stand.
function Get-JoinAzureLines {
    param($Join, $Place)
    $rows = $null
    try { Get-JoinRolesLine -Join $Join -Place $Place } catch { New-ChapterTwoLineUnread -Id 'E-1' -Text $script:JoinAzureTexts['E-1'] -Problem $_ }
    try { $rows = Get-JoinExtensions -Place $Place -Name "$($Join.Plan.name)"; Get-JoinExtensionsLine -Rows $rows }
    catch { New-ChapterTwoLineUnread -Id 'E-2' -Text $script:JoinAzureTexts['E-2'] -Problem $_ }
    try {
        if (-not $rows) { throw "the extensions of $($Join.Plan.name) were not read" }
        Get-JoinVersionsLine -Join $Join -Rows $rows -There (Get-JoinExtensions -Place $Place -Name $Join.On)
    }
    catch { New-ChapterTwoLineUnread -Id 'E-3' -Text $script:JoinAzureTexts['E-3'] -Problem $_ }
}
