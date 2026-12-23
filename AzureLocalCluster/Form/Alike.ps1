# One version of each of Azure's four extensions on every server. When a server is added, Azure installs the newest
# version of that day: servers that were added on different days can hold different ones, and Azure's validation then
# refuses the plan within seconds (seen on real servers, 22 December 2026: "Found multiple versions [2.0.56.0, 2.0.58.0]
# of Arc Extension [TelemetryAndDiagnostics]. Please install same version across nodes"). Azure has a request that raises
# the extensions of a server, the one behind its own automatic upgrade. Task 15.3 sends it for a server that is behind,
# up to the version that another server of the plan has, and waits until all show the same. Nothing is removed, and no
# server goes back to an older version. Azure's validation reads the versions in Azure Local's own record of a server,
# and that record does not follow by itself (see Send-FormRecordAgain): the task writes it again. The task is
# Form/ValidateStep.ps1; the wait for the installation comes first (Form/Ready.ps1).

# The words of Azure for an extension or a record of a server that it works on at this moment.
$script:FormWorks = 'Accepted', 'Creating', 'Updating', 'Deleting', 'Moving', 'InProgress', 'Provisioning', 'DisableInProgress'

# A version as a number of four parts that can be compared: 30.2611.0 is the same version as 30.2611.0.0. A text that is
# none counts as the oldest.
function ConvertTo-FormVersion {
    param([string]$Text)
    $number = $null
    if (-not [version]::TryParse($Text, [ref]$number)) { return [version]'0.0.0.0' }
    return [version]"$($number.Major).$($number.Minor).$([math]::Max(0, $number.Build)).$([math]::Max(0, $number.Revision))"
}

# True when two texts name the same version.
function Test-FormVersionSame {
    param([string]$One, [string]$Other)
    return ((ConvertTo-FormVersion -Text $One) -eq (ConvertTo-FormVersion -Text $Other))
}

# What Azure Local's own record of a server shows: @{ Versions; Works }. Versions: the version of each extension, by its
# type; a record that shows none gives an empty table. Works: true while Azure writes the record.
function Get-FormVersionsShown {
    param($Place, [string]$Name)
    $record = Get-ChapterTwoAzureJson -Path "$(Get-FormDeviceId -Place $Place -Name $Name)?api-version=$script:FormApi"
    $shown = @{ Versions = @{}; Works = ("$($record.properties.provisioningState)" -in $script:FormWorks) }
    foreach ($one in @($record.properties.reportedProperties.extensionProfile.extensions | Where-Object { $_ })) {
        $shown.Versions["$($one.extensionName)"] = "$($one.typeHandlerVersion)"
    }
    return $shown
}

# One extension of a server as a row: @{ Server; Type; Key; Version; State; Shown; Works }. Key: the name that Azure's
# request takes (publisher and type). Version: the one that is installed. Shown: the one in Azure Local's record, or ''.
# Works: Azure writes that record at this moment.
function New-FormExtensionRow {
    param([string]$Name, $One, [hashtable]$Shown)
    $type = "$($One.properties.type)"
    $version = "$($One.properties.instanceView.typeHandlerVersion)"
    if (-not $version) { $version = "$($One.properties.typeHandlerVersion)" }
    return @{ Server = $Name; Type = $type; Key = "$($One.properties.publisher).$type"; Version = $version
        State = "$($One.properties.provisioningState)"; Shown = "$($Shown.Versions[$type])"; Works = [bool]$Shown.Works }
}

# The four extensions of every server of the plan, as rows.
function Get-FormExtensionRows {
    param($Place)
    foreach ($server in @($Place.Servers)) {
        $name = "$($server.name)"
        $shown = Get-FormVersionsShown -Place $Place -Name $name
        $listed = @(Get-FormExtensionsListed -Place $Place -Name $name | Where-Object { $script:FormExtensionTypes -contains "$($_.properties.type)" })
        foreach ($one in $listed) { New-FormExtensionRow -Name $name -One $one -Shown $shown }
    }
}

# The rows that are not there yet, each with Want, the newest version that a server has; Behind, true when the server
# itself has an older one; and Late, true when Azure Local's record of the server does not show it: the record has
# another version, or Azure writes it at this moment. $Listed keeps, for the run, which extension a record has shown
# ("server|type"): a record that is written again may show none for a while and is waited for, while an extension that a
# record never names is not.
function Get-FormExtensionsUneven {
    param([object[]]$Rows, [hashtable]$Listed = @{})
    $newest = @{}
    foreach ($row in $Rows) {
        $known = "$($newest[$row.Type])"
        if (-not $known -or (ConvertTo-FormVersion -Text $row.Version) -gt (ConvertTo-FormVersion -Text $known)) { $newest[$row.Type] = $row.Version }
    }
    foreach ($row in $Rows) {
        $row.Want = "$($newest[$row.Type])"
        $row.Behind = -not (Test-FormVersionSame -One $row.Version -Other $row.Want)
        if ($row.Shown) { $Listed["$($row.Server)|$($row.Type)"] = $true }
        $shows = $Listed.ContainsKey("$($row.Server)|$($row.Type)")
        $row.Late = ($row.Works -or ($shows -and -not (Test-FormVersionSame -One $row.Shown -Other $row.Want)))
        if ($row.Behind -or $row.State -ne 'Succeeded' -or $row.Late) { $row }
    }
}

# Asks Azure to raise the extensions of one server that are behind. Returns the operation that Azure names, or ''. It is
# one of the places of step 15 that change Azure.
function Send-FormRaise {
    param($Place, [string]$Name, [object[]]$Rows)
    $targets = [ordered]@{}
    foreach ($row in $Rows) {
        $targets[$row.Key] = @{ targetVersion = $row.Want }
        Write-ChapterTwoWrapped -Status 'INFO' -Text "$Name has $($row.Type) $($row.Version), another server has $($row.Want): Azure raises it now"
    }
    $path = "$($Place.Scope)/providers/Microsoft.HybridCompute/machines/$Name/upgradeExtensions?api-version=2024-07-10"
    $body = @{ extensionTargets = $targets } | ConvertTo-Json -Depth 4 -Compress
    return (Send-FormRequest -Method 'POST' -Path $path -Body $body -What "the request to raise the extensions of $Name")
}

# Writes Azure Local's record of one server again, with the network data that it holds. Azure takes the versions of the
# extensions into the record when the record is written, and the server itself writes it only when its own hardware or
# network has changed (its log says so every ten minutes, read on a real server on 22 December 2026: "There is no
# difference between current edge device payload and existing edge device payload, so not trying to push to cloud").
# Microsoft's template writes the record in front of each validation too, and "create EdgeDevice resource again" is what
# Azure's validation itself says of an old one. Returns the operation that Azure names, or ''. It is one of the places
# of step 15 that change Azure.
function Send-FormRecordAgain {
    param($Place, [string]$Name)
    $path = "$(Get-FormDeviceId -Place $Place -Name $Name)?api-version=$script:FormApi"
    $held = (Get-ChapterTwoAzureJson -Path $path).properties.deviceConfiguration
    $body = [ordered]@{ kind = 'HCI'; properties = @{} }
    if ($held) { $body.properties = @{ deviceConfiguration = $held } }
    Write-ChapterTwoWrapped -Status 'INFO' -Text "Azure Local's record of $Name is older than its extensions: it is written again, with what it holds"
    return (Send-FormRequest -Method 'PUT' -Path $path -Body ($body | ConvertTo-Json -Depth 12 -Compress) -What "the record of $Name")
}

# Throws when Azure ended a request for a server badly, after its own words were shown. $What: what was asked, as
# "raise the extensions of".
function Assert-FormTaken {
    param([hashtable]$Sent, [string]$What)
    foreach ($name in @($Sent.Keys | Where-Object { $Sent[$_] })) {
        try { $said = Get-ChapterTwoAzureJson -Path $Sent[$name] } catch { continue }
        if ("$($said.status)" -notin 'Failed', 'Canceled') { continue }
        Write-ChapterTwoWrapped -Status 'WARN' -Text "Azure's answer for $($name): $(Get-FormOperationWhy -Operation $said)"
        throw "Azure did not $What $name (its words are above): choose this step again"
    }
}

# What the line of an open row says of Azure Local's record: nothing while the extension itself is not there yet.
function Get-FormLateText {
    param($Row)
    if ($Row.Behind -or $Row.State -ne 'Succeeded') { return '' }
    if ($Row.Works) { return "; Azure writes its record of the server" }
    if (-not $Row.Shown) { return "; Azure Local's record of the server shows no version yet" }
    return "; Azure Local's record of the server still shows $($Row.Shown)"
}

# Asks Azure for what one server needs, from its open rows. Extensions that are behind are raised, once for each version
# that is wanted, and not while Azure works on one of them. When the extensions are right and at rest and the record is
# old, the record is written again, once after each raise. $Run keeps what was asked (Sync-FormExtensions).
function Send-FormVersionWork {
    param($Place, [string]$Name, [object[]]$Rows, [hashtable]$Run)
    $ask = @($Rows | Where-Object { $_.Behind -and "$($Run.Wanted["$Name|$($_.Type)"])" -ne $_.Want })
    $works = @($Rows | Where-Object { $_.State -in $script:FormWorks })
    if ($ask.Count -gt 0 -and $works.Count -eq 0) {
        $Run.Raised[$Name] = Send-FormRaise -Place $Place -Name $Name -Rows $ask
        foreach ($row in $ask) { $Run.Wanted["$Name|$($row.Type)"] = $row.Want }
        $Run.Written.Remove($Name)
    }
    $busy = @($Rows | Where-Object { $_.Behind -or $_.Works -or $_.State -ne 'Succeeded' })
    if ($busy.Count -eq 0 -and -not $Run.Written.ContainsKey($Name)) { $Run.Written[$Name] = Send-FormRecordAgain -Place $Place -Name $Name }
}

# One look at the versions: asks for what is needed (Send-FormVersionWork), says what is still open, and returns those
# rows. Nothing is asked when Azure has taken another plan since the task read the settings: $Run.Taken then says so.
function Read-FormVersionLook {
    param($Place, [hashtable]$Run)
    $open = @(Get-FormExtensionsUneven -Rows @(Get-FormExtensionRows -Place $Place) -Listed $Run.Listed)
    if ($open.Count -gt 0) { $Run.Taken = Get-FormMeanwhile -Place $Place -Was $Run.Was }
    if ($Run.Taken) { return $open }
    foreach ($name in @($open | ForEach-Object { $_.Server } | Select-Object -Unique)) {
        Send-FormVersionWork -Place $Place -Name $name -Rows @($open | Where-Object { $_.Server -eq $name }) -Run $Run
    }
    foreach ($row in $open) {
        $said = "$($row.Server): $($row.Type) $($row.Version) ($($row.State)), $($row.Want) is wanted$(Get-FormLateText -Row $row)"
        Write-ChapterTwoWrapped -Status 'INFO' -Text "$(Get-ChapterTwoClock) $said"
    }
    return $open
}

# The reason that ends the task when the minutes are over: which of the two is not there.
function Get-FormUnevenWhy {
    param([object[]]$Open)
    $still = @($Open | Where-Object { $_.Behind -or $_.State -ne 'Succeeded' }).Count
    $what = "Azure Local's record of a server does not show its extensions"
    if ($still -gt 0) { $what = 'the servers have different versions of an extension' }
    return "$what after $($script:FormWatch.Extensions) minutes still: choose this step again"
}

# Brings the four extensions to one version on every server, and waits until Azure and its record of each server show it:
# a look at once, then every FormWatch.Seconds, for FormWatch.Extensions minutes in all. A read that fails is said and the
# task looks again, up to FormWatch.Misses in a row. A request that Azure ended badly is said before anything goes on, also
# when the versions are right. One server alone has nothing to compare. $Was: the settings as the task read them. $run
# keeps what this run has asked: the operations by their server (Raised, Written), the versions asked for (Wanted), and what
# each record has shown (Listed).
function Sync-FormExtensions {
    param($Place, $Was)
    if (@($Place.Servers).Count -lt 2) { return }
    $run = @{ Raised = @{}; Written = @{}; Wanted = @{}; Listed = @{}; Was = $Was; Taken = '' }
    $open = @()
    $misses = 0
    $looks = 1 + [math]::Max(1, [int]([int]$script:FormWatch.Extensions * 60 / [int]$script:FormWatch.Seconds))
    for ($look = 1; $look -le $looks; $look++) {
        if ($look -gt 1) { Start-Sleep -Seconds ([int]$script:FormWatch.Seconds) }
        try { $open = @(Read-FormVersionLook -Place $Place -Run $run); $misses = 0 }
        catch {
            $misses++
            if ($misses -ge [int]$script:FormWatch.Misses) { throw }
            $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
            Write-ChapterTwoWrapped -Status 'WARN' -Text "$(Get-ChapterTwoClock) Azure could not be read or asked ($why). The task looks again."
            continue
        }
        if ($run.Taken) { throw $run.Taken }
        Assert-FormTaken -Sent $run.Raised -What 'raise the extensions of'
        Assert-FormTaken -Sent $run.Written -What 'write the record of'
        if ($open.Count -eq 0) { Write-Line 'OK' 'No server has an older version of an extension than another server.'; return }
    }
    throw (Get-FormUnevenWhy -Open $open)
}
