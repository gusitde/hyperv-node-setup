# The stand-in for step 15 of chapter 2 when two servers start the cluster, on top of Extra.Form.ps1 and
# Extra.FormRun.ps1: the plan with two servers and storage through switches, Azure with both servers and the storage
# account of the witness, and the ports of both new systems. No test reaches a real cloud or a real server.
# Fictional names only. ASCII only.

# The world: the parameters start with AZN-01 and AZN-02, on VLANs that are not the ones Azure proposes. Both are
# registered and connected in Azure, and the storage account is not there. -Bare: task 15.2 has not run (no vault, no
# role); else its work is done. Each server has two slow ports, the second of which holds its address, and two fast
# ones, as our own servers have them.
function global:Set-HVFormTwo {
    param([switch]$Bare)
    Set-HVPlanFile -Servers 2
    $file = Read-ChapterTwoParameters
    $file.cluster.serversAtStart = 2
    $file.network | Add-Member -NotePropertyName storageThroughSwitches -NotePropertyValue $true -Force
    $file.network | Add-Member -NotePropertyName storageVlans -NotePropertyValue @(813, 814) -Force
    Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $file.cluster; network = $file.network })
    $a = $global:HVForm.Azure
    $a.Machines['AZN-02'] = @{ Status = 'Connected'; Identity = 'aaaaaaaa-0000-0000-0000-000000000002' }
    $a.Roles['aaaaaaaa-0000-0000-0000-000000000002'] = @($a.Roles['aaaaaaaa-0000-0000-0000-000000000001'])
    $a.Named = @($a.Named) + @('AZL-NEW-WitnessStorageKey')
    $a.Storage = @{ State = 'ours'; Keys = $true; Closed = ''; Body = ''; Late = 2; Key = 'S3cret-Storage-Key-of-the-witness=='; Answers = 200; Asked = 0 }
    if ($Bare) { $a.Vault.State = 'free'; $a.Roles.Clear(); $a.Named = @(); $a.Storage.State = 'free' }
    $a.Versions = @{ 'AZN-01' = @{}; 'AZN-02' = @{} }
    $a.Raise = @{ Of = ''; Body = ''; Want = @{}; Looks = 1; Fails = '' }
    $a.Late = @{}
    $a.Again = @{ Body = ''; Steps = @('Updating none'); Stays = $false; Fails = '' }
    $global:HVForm.PortsOf = @{}
    foreach ($n in 1, 2) { $global:HVForm.PortsOf["10.10.50.1$n"] = @(Get-HVFormTwoPorts -Address "10.10.50.1$n") }
}

# The ports of one of the two servers.
function global:Get-HVFormTwoPorts {
    param([string]$Address)
    return @(@{ Name = 'NIC1'; Kind = 'Example 25Gb Adapter'; Up = $true; Speed = 25000000000; Addresses = @('169.254.7.1') },
        @{ Name = 'NIC2'; Kind = 'Example 25Gb Adapter #2'; Up = $true; Speed = 25000000000; Addresses = @('169.254.7.2') },
        @{ Name = 'SLOT 1 Port 1'; Kind = 'Example 10Gb Adapter #2'; Up = $true; Speed = 10000000000; Addresses = @() },
        @{ Name = 'SLOT 1 Port 2'; Kind = 'Example 10Gb Adapter'; Up = $true; Speed = 10000000000; Addresses = @($Address) })
}

# What Azure answers to a request about the storage account: it is made, or it gives its keys.
function global:Get-HVFormStorageAnswer {
    param([string]$Method, [string]$Path, [string]$Payload)
    $s = $global:HVForm.Azure.Storage
    if ($Path -match '/listKeys\?') {
        $s.Asked++
        $keys = @{ keys = @(@{ keyName = 'key1'; value = "$($s.Key)" }, @{ keyName = 'key2'; value = 'the-other-key==' }) } | ConvertTo-Json -Depth 4
        if ($s.Answers -ne 200) { $keys = '{"error":{"message":"The client may not list the keys."}}' }
        return [pscustomobject]@{ StatusCode = $s.Answers; Content = $keys; Headers = @() }
    }
    $global:HVForm.Azure.Requests.Add("$Method storage")
    $s.Body = $Payload
    $s.State = 'ours'
    return [pscustomobject]@{ StatusCode = 202; Content = ''; Headers = @() }
}

# What Azure answers to a read of the storage account: nothing for the first looks, then that it is ready.
function global:Get-HVFormStorageJson {
    $s = $global:HVForm.Azure.Storage
    if ($s.Late -gt 0) { $s.Late--; throw 'Azure answered 404 to a question about the account' }
    return [pscustomobject]@{ properties = [pscustomobject]@{ provisioningState = 'Succeeded' } }
}

# The extensions of a server with their versions (1.0.0.0 where the test names none). After Azure was asked to raise
# some, the old version shows for as many reads as Raise.Looks says, and then the new one.
function global:Get-HVFormTwoExtensions {
    param([string]$Name)
    $a = $global:HVForm.Azure
    $r = $a.Raise
    $list = Get-HVFormExtensionsJson
    $works = ($r.Of -eq $Name -and $r.Looks -gt 0)
    if ($works) { $r.Looks-- }
    elseif ($r.Of -eq $Name -and -not $r.Fails) { foreach ($type in @($r.Want.Keys)) { $a.Versions[$Name][$type] = $r.Want[$type] } }
    foreach ($one in @($list.value)) {
        $version = "$($a.Versions[$Name][$one.properties.type])"
        if (-not $version) { $version = '1.0.0.0' }
        $one.properties | Add-Member -NotePropertyName publisher -NotePropertyValue 'Example.Publisher'
        $one.properties | Add-Member -NotePropertyName typeHandlerVersion -NotePropertyValue $version
        if ($works -and $r.Want.ContainsKey($one.properties.type)) { $one.properties.provisioningState = 'Updating' }
    }
    return $list
}

# Azure Local's record of a server: its network ports, and the versions of its four extensions as they are. A record
# that is late ($a.Late, by the server: Shown holds the old versions) shows the old ones until it is written again. After
# that each read takes one of Again.Steps, the state of the record and "none" when it shows no version at that moment;
# then it shows the new ones, or still the old ones (Again.Stays).
function global:Get-HVFormTwoRecord {
    param([string]$Name)
    $a = $global:HVForm.Azure
    $state = 'Succeeded'
    $shown = @{ LcmController = '1.0.0.0'; DeviceManagementExtension = '1.0.0.0'; TelemetryAndDiagnostics = '1.0.0.0'; EdgeRemoteSupport = '1.0.0.0' }
    foreach ($type in @($a.Versions[$Name].Keys)) { $shown[$type] = $a.Versions[$Name][$type] }
    $late = $a.Late[$Name]
    if ($late -and ($a.Again.Stays -or -not $late.Written)) { foreach ($type in @($late.Shown.Keys)) { $shown[$type] = $late.Shown[$type] } }
    $steps = @($a.Again.Steps)
    if ($late -and $late.Written -and $steps.Count -gt 0) {
        $state, $none = $steps[0] -split ' '
        if ($none) { $shown = @{} }
        $a.Again.Steps = @($steps | Select-Object -Skip 1)
    }
    $all = @($shown.Keys | ForEach-Object { [pscustomobject]@{ extensionName = $_; typeHandlerVersion = $shown[$_] } })
    $ports = @([pscustomobject]@{ adapterName = 'SLOT 1 Port 2'; ip4Address = "of $Name"; dnsServers = @('10.10.50.2') })
    return [pscustomobject]@{ kind = 'HCI'; properties = [pscustomobject]@{ provisioningState = $state
            deviceConfiguration = [pscustomobject]@{ nicDetails = $ports }
            reportedProperties = [pscustomobject]@{ extensionProfile = [pscustomobject]@{ extensions = $all } } } }
}

# What Azure answers when the record of a server that is there is written again: it is noted with its body, and taken.
# While an extension of the server is still being raised, the record takes in the old version and stays late.
function global:Get-HVFormAgainAnswer {
    param([string]$Method, [string]$Path, [string]$Payload)
    $a = $global:HVForm.Azure
    $null = $Path -match '/machines/([^/?]+)/'
    $name = $Matches[1]
    $a.Requests.Add("$Method device again $name")
    $a.Again.Body = $Payload
    if ($a.Late[$name] -and -not ($a.Raise.Of -eq $name -and $a.Raise.Looks -gt 0)) { $a.Late[$name].Written = $true }
    $url = 'https://management.azure.com/providers/Microsoft.AzureStackHCI/locations/westeurope/operationStatuses/again-1?api-version=2026-04-30'
    return [pscustomobject]@{ StatusCode = 202; Content = ''; Headers = @([pscustomobject]@{ Key = 'Azure-AsyncOperation'; Value = @($url) }) }
}

# What Azure answers to the request that raises the extensions of a server: it is noted with its body, and taken. Its
# record keeps the old versions: Azure takes the new ones in only when the record is written.
function global:Get-HVFormRaiseAnswer {
    param([string]$Method, [string]$Path, [string]$Payload)
    $a = $global:HVForm.Azure
    $null = $Path -match '/machines/([^/?]+)/upgradeExtensions\?'
    $a.Requests.Add("$Method raise $($Matches[1])")
    $a.Raise.Of = $Matches[1]
    $a.Raise.Body = $Payload
    $a.Late[$a.Raise.Of] = @{ Shown = @{} + $a.Versions[$a.Raise.Of]; Written = $false }
    $targets = ($Payload | ConvertFrom-Json).extensionTargets
    foreach ($one in $targets.PSObject.Properties) { $a.Raise.Want[($one.Name -split '\.')[-1]] = $one.Value.targetVersion }
    $url = 'https://management.azure.com/providers/Microsoft.HybridCompute/locations/westeurope/operationStatus/raise-1?api-version=2024-07-10'
    return [pscustomobject]@{ StatusCode = 202; Content = ''; Headers = @([pscustomobject]@{ Key = 'Azure-AsyncOperation'; Value = @($url) }) }
}

# The reads of Azure for two servers, by their path; the others are the ones of Extra.FormRun.ps1.
function global:Get-HVFormTwoJson {
    param([string]$Path)
    if ($Path -match '/storageAccounts/') { return (Get-HVFormStorageJson) }
    if ($Path -match '/machines/([^/?]+)/extensions\?') { return (Get-HVFormTwoExtensions -Name $Matches[1]) }
    if ($Path -match '/machines/([^/?]+)/providers/Microsoft\.AzureStackHCI/edgeDevices/default\?') { return (Get-HVFormTwoRecord -Name $Matches[1]) }
    if ($Path -notmatch '/(operationStatus/raise-1|operationStatuses/again-1)\?') { return (Get-HVFormRunJson -Path $Path) }
    $fails = "$($global:HVForm.Azure.Raise.Fails)"
    if ($Path -match '/again-1\?') { $fails = "$($global:HVForm.Azure.Again.Fails)" }
    if (-not $fails) { return [pscustomobject]@{ status = 'Succeeded' } }
    return [pscustomobject]@{ status = 'Failed'; error = [pscustomobject]@{ message = $fails; details = @() } }
}

# What a new system answers, by the address at which it is asked: its ports, or who it is.
function global:Get-HVFormTwoServer {
    param($Server, [string]$Script)
    Assert-HVFormSignIn -Server $Server
    if ($Script -match 'Get-NetAdapter') { return @($global:HVForm.PortsOf["$($Server.Address)"]) }
    $n = "$($Server.Address)".Substring("$($Server.Address)".Length - 1)
    @{ Name = "AZN-0$n"; Tag = "ABC123$n"; Build = '10.0.26100'; Installed = '2026-12-17 12:00' }
}

# The mocks for two servers, on top of the ones of Extra.FormRun.ps1.
function global:Install-HVFormTwoMocks {
    Mock Get-ChapterTwoAzureNameState { if ($Kind -eq 'storage') { "$($global:HVForm.Azure.Storage.State)" } else { "$($global:HVForm.Azure.Vault.State)" } }
    Mock Get-ChapterTwoStorageFacts { @{ Keys = [bool]$global:HVForm.Azure.Storage.Keys; Closed = "$($global:HVForm.Azure.Storage.Closed)" } }
    Mock Get-ChapterTwoAzureJson { Get-HVFormTwoJson -Path $Path }
    Mock Invoke-AzRestMethod { Get-HVFormRaiseAnswer -Method $Method -Path $Path -Payload $Payload } -ParameterFilter { $Path -match '/upgradeExtensions' }
    Mock Invoke-AzRestMethod { Get-HVFormAgainAnswer -Method $Method -Path $Path -Payload $Payload } -ParameterFilter {
        $Path -match '/machines/([^/?]+)/providers/Microsoft\.AzureStackHCI/edgeDevices/default\?' -and @($global:HVForm.Azure.Devices) -contains $Matches[1]
    }
    Mock Invoke-AzRestMethod { Get-HVFormStorageAnswer -Method $Method -Path $Path -Payload $Payload } -ParameterFilter { $Path -match 'Microsoft\.Storage' }
    Mock Invoke-ChapterTwoOnNewServer { Get-HVFormTwoServer -Server $Server -Script "$Script" }
}
