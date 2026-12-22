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
    $a.Raise = @{ Of = ''; Body = ''; Want = @{}; Looks = 1; Follows = 1; Fails = ''; Old = @{} }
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

# Azure Local's record of a server: the versions as its extensions have them, and for as many reads as Raise.Follows
# says after a raise, still the old ones.
function global:Get-HVFormTwoRecord {
    param([string]$Name)
    $a = $global:HVForm.Azure
    $r = $a.Raise
    $shown = @{} + $a.Versions[$Name]
    if ($r.Of -eq $Name -and $r.Looks -le 0 -and $r.Follows -gt 0) { $r.Follows--; foreach ($type in @($r.Old.Keys)) { $shown[$type] = $r.Old[$type] } }
    $all = @($shown.Keys | ForEach-Object { [pscustomobject]@{ extensionName = $_; typeHandlerVersion = $shown[$_] } })
    $reported = [pscustomobject]@{ extensionProfile = [pscustomobject]@{ extensions = $all } }
    return [pscustomobject]@{ properties = [pscustomobject]@{ reportedProperties = $reported } }
}

# What Azure answers to the request that raises the extensions of a server: it is noted with its body, and taken.
function global:Get-HVFormRaiseAnswer {
    param([string]$Method, [string]$Path, [string]$Payload)
    $a = $global:HVForm.Azure
    $null = $Path -match '/machines/([^/?]+)/upgradeExtensions\?'
    $a.Requests.Add("$Method raise $($Matches[1])")
    $a.Raise.Of = $Matches[1]
    $a.Raise.Body = $Payload
    $a.Raise.Old = @{} + $a.Versions[$a.Raise.Of]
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
    if ($Path -notmatch '/operationStatus/raise-1\?') { return (Get-HVFormRunJson -Path $Path) }
    $fails = "$($global:HVForm.Azure.Raise.Fails)"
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
    Mock Invoke-AzRestMethod { Get-HVFormStorageAnswer -Method $Method -Path $Path -Payload $Payload } -ParameterFilter { $Path -match 'Microsoft\.Storage' }
    Mock Invoke-ChapterTwoOnNewServer { Get-HVFormTwoServer -Server $Server -Script "$Script" }
}
