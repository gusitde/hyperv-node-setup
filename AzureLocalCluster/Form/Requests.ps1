# The cluster in Azure: its record, its deployment settings, and Azure's own check of the registered servers. This
# part holds the reads of them and the three requests of step 15 that change Azure after the question of a task:
# the check of the servers is asked, the empty record of the cluster is made, and the deployment settings are sent
# (to validate, or to deploy). Azure answers such a request at once and works on; it names an operation that says
# how the work ends. The tasks are Form/ValidateStep.ps1 and Form/DeployStep.ps1.

# The version of Azure's interface for Azure Local that the requests are written for.
$script:FormApi = '2026-04-30'

# How long the tasks wait, in minutes, and how often they look (Seconds). Misses: how many reads in a row may fail
# before a wait gives up.
$script:FormWatch = @{ Seconds = 60; Machines = 45; Extensions = 40; Validate = 90; Deploy = 300; Misses = 5 }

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

# What Azure holds as the deployment settings of the cluster: @{ There; State; Mode; Validation; Deployment;
# Properties }. Mode: Validate or Deploy, the last request. Validation and Deployment: what Azure reports of its
# parts. Not there: no settings were sent yet (or the record of the cluster is not there).
function Get-FormSettings {
    param($Place)
    $now = @{ There = $false; State = ''; Mode = ''; Validation = $null; Deployment = $null; Properties = $null }
    $path = Get-FormClusterPath -Place $Place -More '/deploymentSettings/default'
    if (-not (Test-ChapterTwoAzureThere -Path $path)) { return $now }
    $properties = (Get-ChapterTwoAzureJson -Path $path).properties
    $now.There = $true
    $now.Properties = $properties
    $now.State = "$($properties.provisioningState)"
    $now.Mode = "$($properties.deploymentMode)"
    $now.Validation = $properties.reportedProperties.validationStatus
    $now.Deployment = $properties.reportedProperties.deploymentStatus
    return $now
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

# Waits until an operation of Azure ends. Throws, with Azure's own words, when it ends in another way than
# Succeeded, or does not end in time. A read that fails is not the end: the task looks again (Azure answers a
# read of some operations with "not yet" until they end, and then with a result that names no state).
function Wait-FormOperation {
    param([string]$Operation, [int]$Minutes, [string]$What)
    $looks = [math]::Max(1, [int]($Minutes * 60 / [int]$script:FormWatch.Seconds))
    for ($look = 1; $look -le $looks; $look++) {
        Start-Sleep -Seconds ([int]$script:FormWatch.Seconds)
        try { $now = Get-ChapterTwoAzureJson -Path $Operation } catch { continue }
        if ("$($now.status)" -in 'Succeeded', '') { return }
        if (Test-FormEndState -State "$($now.status)") { throw "$What ended as $($now.status). Azure says: $(Get-FormOperationWhy -Operation $now)" }
        if ($look % 5 -eq 0) { Write-Line 'INFO' "$What still runs (Azure says $($now.status)). The task looks again every minute." }
    }
    throw "$What did not end in $Minutes minutes"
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

# Asks Azure to check the registered servers, as the portal does before a deployment, and waits for the answer:
# whether their system is one that Azure deploys now, and what Azure Local needs of them. Throws when Azure
# refuses a server. It is one of the requests of step 15 that are sent to Azure; nothing is made by it.
function Wait-FormMachineCheck {
    param($Place)
    $ids = @($Place.Servers | ForEach-Object { Get-FormDeviceId -Place $Place -Name "$($_.name)" })
    $body = [ordered]@{ edgeDeviceIds = @($ids) } | ConvertTo-Json -Compress
    $what = "Azure's check of the server"
    $operation = Send-FormRequest -Method 'POST' -Path "$($ids[0])/validate?api-version=$script:FormApi" -Body $body -What $what
    if (-not $operation) { Write-Line 'INFO' "Azure took the check of the server and named no operation to watch: the validation of the plan follows."; return }
    Write-Line 'INFO' "Azure checks the server first, as its portal does. This takes some minutes."
    Wait-FormOperation -Operation $operation -Minutes ([int]$script:FormWatch.Machines) -What $what
    Write-Line 'OK' "Azure's check of the server passed."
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

# Sends the deployment settings. Returns the path of the operation that Azure names for the request, or ''.
function Send-FormSettings {
    param($Place, [string]$Body, [string]$Mode)
    $what = 'the plan for validation'
    if ($Mode -eq 'Deploy') { $what = 'the plan for deployment' }
    return (Send-FormRequest -Method 'PUT' -Path (Get-FormClusterPath -Place $Place -More '/deploymentSettings/default') -Body $Body -What $what)
}
