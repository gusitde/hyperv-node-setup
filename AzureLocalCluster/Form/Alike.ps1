# One version of each of Azure's four extensions on every server. When a server is added, Azure installs the newest
# version of that day: servers that were added on different days can hold different ones, and Azure's validation then
# refuses the plan within seconds (seen on real servers, 22 December 2026: "Found multiple versions [2.0.56.0, 2.0.58.0]
# of Arc Extension [TelemetryAndDiagnostics]. Please install same version across nodes"). Azure has a request that raises
# the extensions of a server, the one behind its own automatic upgrade. Task 15.3 sends it for a server that is behind,
# up to the version that another server of the plan has, and waits until all show the same. Nothing is removed, and no
# server goes back to an older version. The task is Form/ValidateStep.ps1; the wait for the installation comes first
# (Form/Ready.ps1).

# A version as a number that can be compared. A text that is none counts as the oldest.
function ConvertTo-FormVersion {
    param([string]$Text)
    $number = $null
    if ([version]::TryParse($Text, [ref]$number)) { return $number }
    return [version]'0.0'
}

# The versions that Azure Local's own record of a server shows, by the type of the extension. Azure's validation reads
# this record, and it follows the extensions some minutes later. A record that shows none gives an empty table.
function Get-FormVersionsShown {
    param($Place, [string]$Name)
    $shown = @{}
    $record = Get-ChapterTwoAzureJson -Path "$(Get-FormDeviceId -Place $Place -Name $Name)?api-version=$script:FormApi"
    foreach ($one in @($record.properties.reportedProperties.extensionProfile.extensions | Where-Object { $_ })) {
        $shown["$($one.extensionName)"] = "$($one.typeHandlerVersion)"
    }
    return $shown
}

# One extension of a server as a row: @{ Server; Type; Key; Version; State; Shown }. Key: the name that Azure's request
# takes (publisher and type). Version: the one that is installed. Shown: the one in Azure Local's record, or ''.
function New-FormExtensionRow {
    param([string]$Name, $One, [hashtable]$Shown)
    $type = "$($One.properties.type)"
    $version = "$($One.properties.instanceView.typeHandlerVersion)"
    if (-not $version) { $version = "$($One.properties.typeHandlerVersion)" }
    return @{ Server = $Name; Type = $type; Key = "$($One.properties.publisher).$type"; Version = $version
        State = "$($One.properties.provisioningState)"; Shown = "$($Shown[$type])" }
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

# The rows that are not there yet, each with Want, the newest version that a server has, and Behind: true when the
# server itself has an older one. A row that is not behind waits for Azure: the extension is still at work, or Azure
# Local's record of the server shows the older version.
function Get-FormExtensionsUneven {
    param([object[]]$Rows)
    $newest = @{}
    foreach ($row in $Rows) {
        $known = "$($newest[$row.Type])"
        if (-not $known -or (ConvertTo-FormVersion -Text $row.Version) -gt (ConvertTo-FormVersion -Text $known)) { $newest[$row.Type] = $row.Version }
    }
    foreach ($row in $Rows) {
        $row.Want = "$($newest[$row.Type])"
        $row.Behind = ($row.Version -ne $row.Want)
        if ($row.Behind -or $row.State -ne 'Succeeded' -or ($row.Shown -and $row.Shown -ne $row.Want)) { $row }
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

# Throws when Azure ended the request for a server badly, after its own words were shown.
function Assert-FormRaised {
    param([hashtable]$Sent)
    foreach ($name in @($Sent.Keys | Where-Object { $Sent[$_] })) {
        try { $said = Get-ChapterTwoAzureJson -Path $Sent[$name] } catch { continue }
        if ("$($said.status)" -notin 'Failed', 'Canceled') { continue }
        Write-ChapterTwoWrapped -Status 'WARN' -Text "Azure's answer for $($name): $(Get-FormOperationWhy -Operation $said)"
        throw "Azure did not raise the extensions of $name (its words are above): choose this step again"
    }
}

# One look at the versions: asks Azure once for each server that is behind, and says what is still open. Returns how
# many rows are open.
function Read-FormVersionLook {
    param($Place, [hashtable]$Sent)
    $open = @(Get-FormExtensionsUneven -Rows @(Get-FormExtensionRows -Place $Place))
    foreach ($name in @($open | Where-Object { $_.Behind } | ForEach-Object { $_.Server } | Select-Object -Unique)) {
        if ($Sent.ContainsKey($name)) { continue }
        $Sent[$name] = Send-FormRaise -Place $Place -Name $name -Rows @($open | Where-Object { $_.Server -eq $name -and $_.Behind })
    }
    foreach ($row in $open) {
        $late = $(if ($row.Behind -or $row.State -ne 'Succeeded') { '' } else { "; Azure Local's record of the server still shows $($row.Shown)" })
        $said = "$($row.Server): $($row.Type) $($row.Version) ($($row.State)), $($row.Want) is wanted$late"
        Write-ChapterTwoWrapped -Status 'INFO' -Text "$(Get-ChapterTwoClock) $said"
    }
    return $open.Count
}

# Brings the four extensions to one version on every server, and waits until Azure shows it: a look at once, then every
# FormWatch.Seconds, for FormWatch.Extensions minutes in all. A read that fails is said and the task looks again, up to
# FormWatch.Misses in a row. One server alone has nothing to compare.
function Sync-FormExtensions {
    param($Place)
    if (@($Place.Servers).Count -lt 2) { return }
    $sent = @{}
    $misses = 0
    $looks = 1 + [math]::Max(1, [int]([int]$script:FormWatch.Extensions * 60 / [int]$script:FormWatch.Seconds))
    for ($look = 1; $look -le $looks; $look++) {
        if ($look -gt 1) { Start-Sleep -Seconds ([int]$script:FormWatch.Seconds) }
        Assert-FormRaised -Sent $sent
        try { $open = Read-FormVersionLook -Place $Place -Sent $sent; $misses = 0 }
        catch {
            $misses++
            if ($misses -ge [int]$script:FormWatch.Misses) { throw }
            $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
            Write-ChapterTwoWrapped -Status 'WARN' -Text "$(Get-ChapterTwoClock) Azure could not be read or asked ($why). The task looks again."
            continue
        }
        if ($open -eq 0) { Write-Line 'OK' 'Every server has the same version of each extension.'; return }
    }
    throw "the servers have different versions of an extension after $($script:FormWatch.Extensions) minutes still: choose this step again"
}
