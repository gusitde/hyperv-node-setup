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

# What a new system answers, by the address at which it is asked: its ports, or who it is.
function global:Get-HVFormTwoServer {
    param($Server, [string]$Script)
    $global:HVForm.Users += "$($Server.Credential.UserName)@$($Server.Address)"
    if ($Server.Credential.GetNetworkCredential().Password -cne "$($global:HVForm.Local)") { throw 'Access is denied.' }
    if ($Script -match 'Get-NetAdapter') { return @($global:HVForm.PortsOf["$($Server.Address)"]) }
    $n = "$($Server.Address)".Substring("$($Server.Address)".Length - 1)
    @{ Name = "AZN-0$n"; Tag = "ABC123$n"; Build = '10.0.26100'; Installed = '2026-12-17 12:00' }
}

# The mocks for two servers, on top of the ones of Extra.FormRun.ps1.
function global:Install-HVFormTwoMocks {
    Mock Get-ChapterTwoAzureNameState { if ($Kind -eq 'storage') { "$($global:HVForm.Azure.Storage.State)" } else { "$($global:HVForm.Azure.Vault.State)" } }
    Mock Get-ChapterTwoStorageFacts { @{ Keys = [bool]$global:HVForm.Azure.Storage.Keys; Closed = "$($global:HVForm.Azure.Storage.Closed)" } }
    Mock Get-ChapterTwoAzureJson { if ($Path -match '/storageAccounts/') { Get-HVFormStorageJson } else { Get-HVFormRunJson -Path $Path } }
    Mock Invoke-AzRestMethod { Get-HVFormStorageAnswer -Method $Method -Path $Path -Payload $Payload } -ParameterFilter { $Path -match 'Microsoft\.Storage' }
    Mock Invoke-ChapterTwoOnNewServer { Get-HVFormTwoServer -Server $Server -Script "$Script" }
}
