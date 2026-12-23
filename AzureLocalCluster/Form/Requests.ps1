# The cluster in Azure: the device records of its servers, its record and its deployment settings. This part holds
# the reads of them and the three requests of step 15 that change Azure after the question of a task, in the order
# of Microsoft's create-cluster template: the device record of each registered server is made (the server is added:
# Azure then installs its four extensions on it, and the task waits for them, as the template's order waits for the
# device record), the empty record of the cluster is made, and the deployment settings are sent (to validate, or to
# deploy). Azure answers such a request at once and works on; it names an operation
# that says how the work ends. The tasks are Form/ValidateStep.ps1 and Form/DeployStep.ps1.

# The version of Azure's interface for Azure Local that the requests are written for.
$script:FormApi = '2026-04-30'

# How long the tasks wait, in minutes, and how often they look (Seconds). Misses: how many reads in a row may fail
# before a wait gives up. Links: how many seconds a port has to get its link back after its VLAN was taken away.
$script:FormWatch = @{ Seconds = 60; Extensions = 30; Validate = 90; Deploy = 300; Misses = 5; Links = 60 }

# The path of the cluster in Azure, or of something below it ($More), with the version of the interface.
function Get-FormClusterPath {
    param($Place, [string]$More = '')
    return "$($Place.Scope)/providers/Microsoft.AzureStackHCI/clusters/$($Place.Cluster)$($More)?api-version=$script:FormApi"
}

# The id of the record that Azure Local keeps of a registered server (its device), without a version.
function Get-FormDeviceId {
    param($Place, [string]$Name)
    return "$($Place.Scope)/providers/Microsoft.HybridCompute/machines/$Name/providers/Microsoft.AzureStackHCI/edgeDevices/default"
}

# True for a state in which Azure has stopped working on a request.
function Test-FormEndState {
    param([string]$State)
    return ($State -in 'Succeeded', 'Failed', 'Canceled', 'Error', 'PartiallySucceeded')
}

# What tells one run of Azure from another, as a text: the mode, the state, when each part began, and the plan itself. The
# first part alone does not tell it: a plan that is sent again goes on at the part that failed, and the parts before it keep
# their times (seen on 22 December 2026). While nothing runs, all of this stays as it is.
function Get-FormRunMark {
    param($Now)
    $parts = @($Now.Validation.steps) + @($Now.Deployment.steps)
    $began = @($parts | Where-Object { $_ } | ForEach-Object { "$($_.startTimeUtc)" })
    $plan = ConvertTo-Json -InputObject $Now.Properties.deploymentConfiguration -Depth 20 -Compress
    return "$($Now.Mode) $($Now.State) $($began -join ' ') $plan"
}

# What Azure holds as the deployment settings of the cluster: @{ There; State; Mode; Validation; Deployment;
# Properties; Mark }. Mode: Validate or Deploy, the last request. Validation and Deployment: what Azure reports of its
# parts. Mark: Get-FormRunMark, taken at once, because the plan for the deployment is made out of these properties. Not
# there: no settings were sent yet (or the record of the cluster is not there).
function Get-FormSettings {
    param($Place)
    $now = @{ There = $false; State = ''; Mode = ''; Validation = $null; Deployment = $null; Properties = $null; Mark = '' }
    $path = Get-FormClusterPath -Place $Place -More '/deploymentSettings/default'
    if (-not (Test-ChapterTwoAzureThere -Path $path)) { return $now }
    $properties = (Get-ChapterTwoAzureJson -Path $path).properties
    $now.There = $true
    $now.Properties = $properties
    $now.State = "$($properties.provisioningState)"
    $now.Mode = "$($properties.deploymentMode)"
    $now.Validation = $properties.reportedProperties.validationStatus
    $now.Deployment = $properties.reportedProperties.deploymentStatus
    $now.Mark = Get-FormRunMark -Now $now
    return $now
}

# The words for settings that are not the ones any more that the task read or showed: what Azure holds of the cluster by now.
function Get-FormOtherText {
    param($Place, $Now)
    $said = "Azure has taken another plan of $($Place.Cluster) meanwhile (it says $($Now.State) in $($Now.Mode) mode)"
    if (-not $Now.There) { $said = "the plan of $($Place.Cluster) was removed from Azure meanwhile" }
    return "$($said): this window sends and changes nothing more. Choose this step again, it goes on from there"
}

# Why nothing may be sent or changed any more, or '': Azure has taken another plan of this cluster since the task read the
# settings ($Was). A task reads them first and then waits, for an extension up to half an hour, or for an answer as long
# as nobody gives one, and another window can send a plan meanwhile. So Azure is asked again right before a plan is sent,
# before a port of a server is changed and before an extension is raised: no plan goes over one that Azure works on.
function Get-FormMeanwhile {
    param($Place, $Was)
    $now = Get-FormSettings -Place $Place
    if ($now.Mark -ceq $Was.Mark) { return '' }
    return (Get-FormOtherText -Place $Place -Now $now)
}

# Throws when Azure has taken another plan since the task read the settings.
function Assert-FormUnchanged {
    param($Place, $Was)
    $why = Get-FormMeanwhile -Place $Place -Was $Was
    if ($why) { throw $why }
}

# One value of the head of an answer of Azure, or ''.
function Get-FormAnswerHeader {
    param($Answer, [string]$Name)
    foreach ($pair in @($Answer.Headers)) {
        if ("$($pair.Key)" -ieq $Name) { return "$(@($pair.Value)[0])" }
    }
    return ''
}

# Sends one request that changes Azure. Returns the path of the operation that Azure names for it, or '' when it
# names none. Throws, with Azure's own words, when Azure does not take the request.
function Send-FormRequest {
    param([string]$Method, [string]$Path, [string]$Body, [string]$What)
    $answer = Invoke-AzRestMethod -Method $Method -Path $Path -Payload $Body -ErrorAction Stop
    if ([int]$answer.StatusCode -notin 200, 201, 202) {
        throw "Azure did not take $What (it answered $($answer.StatusCode)): $(Get-FormAzureWhy -Answer $answer)"
    }
    $watch = Get-FormAnswerHeader -Answer $answer -Name 'Azure-AsyncOperation'
    if (-not $watch) { $watch = Get-FormAnswerHeader -Answer $answer -Name 'Location' }
    if (-not $watch) { return '' }
    try { return "$(([uri]$watch).PathAndQuery)" } catch { return '' }
}

# What Azure says of an operation that failed: its message and the messages below it, as one text.
function Get-FormOperationWhy {
    param($Operation)
    $said = @("$($Operation.error.message)") + @($Operation.error.details | ForEach-Object { "$($_.message)" })
    $said = @($said | Where-Object { "$_".Trim() } | ForEach-Object { ("$_" -replace '\s+', ' ').Trim() } | Select-Object -Unique)
    if ($said.Count -eq 0) { return 'no reason was given' }
    $text = $said -join ' | '
    return $text.Substring(0, [math]::Min(900, $text.Length))
}

# Adds each server of the plan to Azure Local, as Microsoft's template does before the record of the cluster: its
# device record (edgeDevices/default, of the kind HCI, with nothing set) is made when it is not there. The
# registration alone installs no extension of Azure Local; Azure installs them once a server is added so. Each
# record is noted in the record of what was made, and read back.
function Initialize-FormDevices {
    param($Place, [string]$By)
    foreach ($server in @($Place.Servers)) {
        $name = "$($server.name)"
        $path = "$(Get-FormDeviceId -Place $Place -Name $name)?api-version=$script:FormApi"
        if (Test-ChapterTwoAzureThere -Path $path) { Write-Line 'INFO' "is there already: the device record of $name in Azure"; continue }
        $body = [ordered]@{ kind = 'HCI'; properties = @{} } | ConvertTo-Json -Compress
        $null = Send-FormRequest -Method 'PUT' -Path $path -Body $body -What "the device record of $name"
        Add-ChapterTwoGiven -What 'device' -Name 'default' -Where "machine $name" -By $By
        $there = $false
        foreach ($try in 1..12) {
            if (Test-ChapterTwoAzureThere -Path $path) { $there = $true; break }
            Start-Sleep -Seconds 5
        }
        if (-not $there) { Write-ChapterTwoWrapped -Status 'WARN' -Text "no device record of $name a minute after Azure took it" }
        if (-not $there) { throw 'no device record a minute later: choose this step again' }
        Write-ChapterTwoWrapped -Status 'OK' -Text "made: the device record of $($name): the server is added; Azure installs its extensions now"
    }
}

# Makes the record of the cluster in Azure when it is not there: empty, with an identity of its own. The
# deployment settings belong to it, and the deployment fills it. It is noted in the record of what was made.
function Initialize-FormCluster {
    param($Place, [string]$By)
    $path = Get-FormClusterPath -Place $Place
    if (Test-ChapterTwoAzureThere -Path $path) { Write-Line 'INFO' "is there already: the record of the cluster $($Place.Cluster) in Azure"; return }
    $body = [ordered]@{ location = "$($Place.Region)"; identity = @{ type = 'SystemAssigned' }; properties = @{} } | ConvertTo-Json -Compress
    $null = Send-FormRequest -Method 'PUT' -Path $path -Body $body -What "the record of the cluster $($Place.Cluster)"
    Add-ChapterTwoGiven -What 'cluster' -Name "$($Place.Cluster)" -Where "resource group $($Place.Group)" -By $By
    foreach ($try in 1..12) {
        if (Test-ChapterTwoAzureThere -Path $path) { break }
        Start-Sleep -Seconds 5
    }
    Write-Line 'OK' "made: the record of the cluster $($Place.Cluster) in Azure (empty until the deployment)"
}

# Sends the deployment settings, after a last look that Azure has taken no other plan since they were read ($Was). Returns
# the path of the operation that Azure names for the request, or ''.
function Send-FormSettings {
    param($Place, $Was, [string]$Body, [string]$Mode)
    Assert-FormUnchanged -Place $Place -Was $Was
    $what = 'the plan for validation'
    if ($Mode -eq 'Deploy') { $what = 'the plan for deployment' }
    return (Send-FormRequest -Method 'PUT' -Path (Get-FormClusterPath -Place $Place -More '/deploymentSettings/default') -Body $Body -What $what)
}
