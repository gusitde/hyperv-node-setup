# The stand-in for tasks 15.3 and 15.4 of chapter 2, on top of Extra.Form.ps1: Azure with the device record of the
# registered server, the record of the cluster, its deployment settings and the runs of a validation and a
# deployment, and the new system with its ports. No test reaches a real cloud or a real server. Fictional names
# only. ASCII only.

# The world after tasks 15.1 and 15.2: the vault, its two secrets and the roles are there, AZN-01 is registered and
# connected; Azure keeps no device record of it yet and has installed no extension on it (the registration installs
# none); no record of the cluster and no settings yet. Azure passes a validation and a deployment at the second look.
# The server has two equal ports with a link, one of which holds its address, a third port with a link and one
# without.
function global:Set-HVFormRun {
    $a = $global:HVForm.Azure
    $a.Vault.State = 'ours'
    $server = @('Azure Stack HCI Device Management Role', 'Key Vault Secrets User', 'Azure Stack HCI Connected InfraVMs')
    $a.Roles['aaaaaaaa-0000-0000-0000-000000000001'] = $server
    $a.Roles["$($a.Service)"] = @('Azure Connected Machine Resource Manager')
    $a.Named = @('AZL-NEW-LocalAdminCredential', 'AZL-NEW-AzureStackLCMUserCredential')
    $a.Devices = @(); $a.DeviceBody = ''; $a.DeviceTakes = $true
    $a.Installing = $false; $a.ExtensionLag = 1; $a.ExtensionFails = ''; $a.ExtensionReadFails = 0
    $a.Cluster = $false
    $a.Settings = @{ There = $false; Mode = ''; State = ''; Body = $null; Parts = @(); Left = @() }
    $net = @{ name = 'Check the network'; status = 'Success' }
    $pass = @(@{ State = 'InProgress'; Parts = @($net, @{ name = 'Check the directory'; status = 'InProgress' }) },
        @{ State = 'Succeeded'; Parts = @($net, @{ name = 'Check the directory'; status = 'Success' }) })
    $a.Script = @{ Validate = $pass; Deploy = @(Get-HVFormDeployScript) }
    $a.Nulls = $false; $a.OperationReadFails = 0; $a.Unnamed = $false
    $a.Why = ''
    $a.Refuse = ''
    $a.Requests = [System.Collections.Generic.List[string]]::new()
    Set-HVFormFormed
    $global:HVForm.Used = @()
    $global:HVForm.Ports = @(@{ Name = 'NIC1'; Kind = 'Example 25Gb Adapter'; Up = $true; Speed = 25000000000; Addresses = @('10.10.50.11') },
        @{ Name = 'NIC2'; Kind = 'Example 25Gb Adapter #2'; Up = $true; Speed = 25000000000; Addresses = @() },
        @{ Name = 'SLOT 1 Port 1'; Kind = 'Example Gigabit Adapter'; Up = $true; Speed = 1000000000; Addresses = @('169.254.10.20') },
        @{ Name = 'SLOT 1 Port 2'; Kind = 'Example Gigabit Adapter #2'; Up = $false; Speed = 0; Addresses = @() })
}

# What Azure reports of a deployment that passes, look by look: one part, with parts of its own. One of those is
# done, one runs and then succeeds, one has not started.
function global:Get-HVFormDeployScript {
    $looks = @()
    foreach ($state in 'InProgress', 'Success') {
        $inner = @(@{ name = 'Check the requirements'; status = 'Success' }, @{ name = 'Create the cluster'; status = $state })
        $inner += @{ name = 'Finalize'; status = 'NotStarted' }
        $says = @{ InProgress = 'InProgress'; Success = 'Succeeded' }[$state]
        $looks += @{ State = $says; Parts = @(@{ name = 'Deploy the system'; status = $state; steps = $inner }) }
    }
    return $looks
}

# What a formed cluster shows: Azure's record of it as connected, its place for VMs and its bridge, and on the
# server one node that is up, a healthy pool, the volume of the system and one for the workloads, no witness (a cluster
# of one server has none), and one switch.
function global:Set-HVFormFormed {
    $a = $global:HVForm.Azure
    $a.Record = @{ status = 'ConnectedRecently'; connectivityStatus = 'Connected' }
    $a.Location = 'Succeeded'
    $a.Bridges = @(@{ name = 'azl-new-arcbridge'; status = 'Running' })
    $shared = { param($name, $free) @{ Name = "Cluster Virtual Disk ($name)"; State = 'Online'; Path = "C:\ClusterStorage\$name"
            Size = 2000000000000; Free = $free } }
    $global:HVForm.Cluster = @{ Cluster = 'AZL-NEW'; Nodes = @(@{ Name = 'AZN-01'; State = 'Up' }); Pools = @(@{ Name = 'Pool 1'; Health = 'Healthy' })
        Disks = @(@{ Name = 'Infrastructure_1'; Health = 'Healthy' }, @{ Name = 'UserStorage_1'; Health = 'Healthy' })
        Volumes = @((& $shared 'Infrastructure_1' 150000000000), (& $shared 'UserStorage_1' 1900000000000))
        Witness = @(); Switches = @(@{ Name = 'ConvergedSwitch(compute_management)'; Kind = 'External' }) }
}

# Azure holds settings already: in that mode and state, with the plan that the wizard would send. A deployment that has
# succeeded has given the local administrator of the servers its other name.
function global:Set-HVFormSettings {
    param([string]$Mode, [string]$State)
    $plan = Get-FormDeployPlan
    $plan.Ports = @{ Management = @('NIC1', 'NIC2'); Storage = @() }
    $plan.VaultUri = 'https://azl-new-kv.vault.azure.net'
    $machine = '/subscriptions/11111111-1111-1111-1111-111111111111/resourceGroups/rg/providers/Microsoft.HybridCompute/machines/AZN-01'
    $body = New-FormSettingsBody -Place (Get-FormPlace) -Plan $plan -Machines @($machine) -Mode $Mode
    $s = $global:HVForm.Azure.Settings
    $s.There = $true; $s.Mode = $Mode; $s.State = $State; $s.Body = $body; $s.Left = @()
    $global:HVForm.Azure.Cluster = $true
    if ($Mode -eq 'Deploy' -and $State -eq 'Succeeded') { $global:HVForm.LocalName = 'ASBuiltInAdmin' }
}

# What Azure answers to a read of the settings: each read after a request moves to the next look of the script.
function global:Get-HVFormSettingsJson {
    $s = $global:HVForm.Azure.Settings
    if (@($s.Left).Count -gt 0) {
        $look = @($s.Left)[0]
        $s.Left = @(@($s.Left) | Select-Object -Skip 1)
        $s.State = "$($look.State)"
        $s.Parts = @($look.Parts)
        if ($s.Mode -eq 'Deploy' -and $s.State -eq 'Succeeded') { $global:HVForm.LocalName = 'ASBuiltInAdmin' }
    }
    $sent = ("$($s.Body)" | ConvertFrom-Json).properties
    # what Azure adds on its own to the settings that it holds
    $unit = @($sent.deploymentConfiguration.scaleUnits)[0]
    $unit | Add-Member -NotePropertyName sbePartnerInfo -NotePropertyValue ([pscustomobject]@{ credentialList = @() }) -Force
    $unit.deploymentData | Add-Member -NotePropertyName assemblyInfo -NotePropertyValue ([pscustomobject]@{ packageVersion = '12.0.0.0' }) -Force
    $unit.deploymentData.cluster | Add-Member -NotePropertyName hardwareClass -NotePropertyValue 'Medium' -Force
    if ($global:HVForm.Azure.Nulls) { Set-HVFormNulls -Data $unit.deploymentData }
    $status = [pscustomobject]@{ status = "$($s.State)"; steps = @($s.Parts | ForEach-Object { [pscustomobject]$_ }) }
    $reported = [pscustomobject]@{ validationStatus = $null; deploymentStatus = $null }
    if ($s.Mode -eq 'Deploy') { $reported.deploymentStatus = $status } else { $reported.validationStatus = $status }
    $properties = [pscustomobject]@{ provisioningState = "$($s.State)"; deploymentMode = "$($s.Mode)"; arcNodeResourceIds = @($sent.arcNodeResourceIds)
        deploymentConfiguration = $sent.deploymentConfiguration; reportedProperties = $reported }
    return [pscustomobject]@{ properties = $properties }
}

# The settings as an Azure would answer them that gives a null for a text that was sent empty, and names a value of the
# storage networks that nobody sent.
function global:Set-HVFormNulls {
    param($Data)
    $Data.cluster.witnessPath = $null
    foreach ($one in @($Data.hostNetwork.storageNetworks | Where-Object { $_ })) {
        $one | Add-Member -NotePropertyName storageAdapterIPInfo -NotePropertyValue $null -Force
    }
}

# What Azure answers to a read of an operation: the operation of a request for the settings says what the settings
# say. The first OperationReadFails reads are not answered.
function global:Get-HVFormOperationJson {
    param([string]$Path)
    $a = $global:HVForm.Azure
    if ($a.OperationReadFails -gt 0) { $a.OperationReadFails--; throw 'Azure answered 404 to a read of the operation' }
    $state = "$($a.Settings.State)"
    $answer = [pscustomobject]@{ status = $state; error = $null }
    if ($state -in 'Failed', 'Canceled') { $answer.error = [pscustomobject]@{ message = "$($a.Why)"; details = @() } }
    return $answer
}

# The reads of Azure for tasks 15.3 and 15.4, by their path.
function global:Get-HVFormRunJson {
    param([string]$Path)
    $a = $global:HVForm.Azure
    if ($Path -match '/operationStatuses/') { return (Get-HVFormOperationJson -Path $Path) }
    if ($Path -match '/deploymentSettings/default\?') { return (Get-HVFormSettingsJson) }
    if ($Path -match '/clusters/[^/?]+\?') { return [pscustomobject]@{ properties = [pscustomobject]$a.Record } }
    if ($Path -match '/customLocations/') { return [pscustomobject]@{ properties = [pscustomobject]@{ provisioningState = "$($a.Location)" } } }
    $bridge = { param($b) [pscustomobject]@{ name = "$($b.name)"; properties = [pscustomobject]@{ status = "$($b.status)" } } }
    if ($Path -match '/appliances\?') { return [pscustomobject]@{ value = @($a.Bridges | ForEach-Object { & $bridge $_ }) } }
    if ($Path -notmatch '/machines/[^/?]+/extensions\?') { return (Get-HVFormAzureJson -Path $Path) }
    return (Get-HVFormExtensionsJson)
}

# What Azure lists of the extensions of the server: none until its device record is made; then, for as many reads as
# ExtensionLag says, only the first one while it is made; then all four, installed (ExtensionFails names one that
# failed). The first ExtensionReadFails reads fail, as a read of Azure that is not answered.
function global:Get-HVFormExtensionsJson {
    $a = $global:HVForm.Azure
    if ($a.ExtensionReadFails -gt 0) { $a.ExtensionReadFails--; throw 'Azure answered 503 to a read of extensions' }
    $one = { param($type, $state) [pscustomobject]@{ name = "AzureEdge$type"; properties = [pscustomobject]@{ type = $type; provisioningState = $state } } }
    if (-not $a.Installing) { return [pscustomobject]@{ value = @() } }
    if ($a.ExtensionLag -gt 0) { $a.ExtensionLag--; return [pscustomobject]@{ value = @(& $one 'LcmController' 'Creating') } }
    $types = 'LcmController', 'DeviceManagementExtension', 'TelemetryAndDiagnostics', 'EdgeRemoteSupport'
    $list = @($types | ForEach-Object { & $one $_ $(if ($_ -eq $a.ExtensionFails) { 'Failed' } else { 'Succeeded' }) })
    return [pscustomobject]@{ value = $list }
}

# Whether Azure has something at a path: the device record, a secret by its name, the settings, the record of
# the cluster, or a machine.
function global:Test-HVFormRunThere {
    param([string]$Path)
    $a = $global:HVForm.Azure
    if ($Path -match '/machines/([^/?]+)/providers/Microsoft\.AzureStackHCI/edgeDevices/default\?') { return (@($a.Devices) -contains $Matches[1]) }
    if ($Path -match '/vaults/[^/]+/secrets/([^/?]+)\?') { return (@($a.Named) -contains $Matches[1]) }
    if ($Path -match '/clusters/[^/?]+/deploymentSettings/default\?') { return [bool]$a.Settings.There }
    if ($Path -match '/clusters/[^/?]+\?') { return [bool]$a.Cluster }
    if ($Path -match '/customLocations/([^/?]+)\?') { return ([bool]"$($a.Location)" -and $Matches[1] -eq 'azl-new-cl') }
    return ($Path -match '/machines/([^?/]+)\?' -and $a.Machines.ContainsKey($Matches[1]))
}

# What Azure answers to a request that changes: each is noted; the device record of a server is made, the record
# of the cluster is made, the settings are taken in their mode and the run starts. $a.Refuse names a request that
# Azure refuses (device, cluster, settings); with $a.Unnamed it names no operation. Step 15 asks Azure for no check of the
# server.
function global:Get-HVFormRunAnswer {
    param([string]$Method, [string]$Path, [string]$Payload)
    $a = $global:HVForm.Azure
    if ($Path -match '/validate\?') { throw 'test guard: step 15 asks Azure for no check of the server' }
    $kind = 'cluster'
    if ($Path -match '/machines/([^/?]+)/providers/Microsoft\.AzureStackHCI/edgeDevices/default\?') { $kind = 'device'; $machine = $Matches[1] }
    if ($Path -match '/deploymentSettings/default\?') { $kind = 'settings' }
    $a.Requests.Add("$Method $kind")
    $no = '{"error":{"message":"The request was refused: the resource is in a state that takes no change."}}'
    if ($a.Refuse -eq $kind) { return [pscustomobject]@{ StatusCode = 409; Content = $no; Headers = @() } }
    $made = [pscustomobject]@{ StatusCode = 200; Content = '{}'; Headers = @() }
    if ($kind -eq 'device' -and $a.DeviceTakes) { $a.Devices = @($a.Devices) + @($machine); $a.Installing = $true }
    if ($kind -eq 'device') { $a.DeviceBody = $Payload; return $made }
    if ($kind -eq 'cluster') { $a.Cluster = $true; $a.ClusterBody = $Payload; return [pscustomobject]@{ StatusCode = 201; Content = '{}'; Headers = @() } }
    $mode = "$(($Payload | ConvertFrom-Json).properties.deploymentMode)"
    $s = $a.Settings
    $s.There = $true; $s.Mode = $mode; $s.State = 'Accepted'; $s.Body = $Payload; $s.Parts = @(); $s.Left = @($a.Script[$mode])
    if ($a.Unnamed) { return [pscustomobject]@{ StatusCode = 202; Content = '{}'; Headers = @() } }
    $url = 'https://management.azure.com/providers/Microsoft.AzureStackHCI/locations/westeurope/operationStatuses/run-1?api-version=2026-04-30'
    return [pscustomobject]@{ StatusCode = 202; Content = '{}'; Headers = @([pscustomobject]@{ Key = 'Azure-AsyncOperation'; Value = @($url) }) }
}

# The mocks of tasks 15.3 and 15.4, on top of the ones of Extra.Form.ps1.
function global:Install-HVFormRunMocks {
    Mock Test-ChapterTwoAzureThere { Test-HVFormRunThere -Path $Path }
    Mock Get-ChapterTwoAzureJson { Get-HVFormRunJson -Path $Path }
    Mock Invoke-AzRestMethod { Get-HVFormRunAnswer -Method $Method -Path $Path -Payload $Payload } -ParameterFilter { $Path -match 'AzureStackHCI' }
    Mock Test-FormAddressUsed { @($global:HVForm.Used) -contains $Address }
    Mock Test-ChapterTwoOnNetwork { if ($global:HVForm.Near -is [string]) { throw "$($global:HVForm.Near)" }; $global:HVForm.Near -ne $false }
    Mock Invoke-ChapterTwoOnNewServer {
        Assert-HVFormSignIn -Server $Server
        if ("$Script" -match 'VLANID') { return @{ Ports = @($Arguments[0] | ForEach-Object { @{ Name = $_; Tag = '0'; Up = $true } }); Work = '' } }
        if ("$Script" -match 'Get-NetAdapter') { return @($global:HVForm.Ports) }
        if ("$Script" -match 'Get-ClusterNode') { return $global:HVForm.Cluster }
        @{ Name = 'AZN-01'; Tag = 'ABC1231'; Build = '10.0.26100'; Installed = '2026-12-17 12:00' }
    }
}
