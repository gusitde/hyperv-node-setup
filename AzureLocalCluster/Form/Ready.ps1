# What must be there before the plan is sent to Azure, read by task 15.3 after its question: the server is
# registered and holds its roles, the vault holds the two secrets, Azure has installed its extensions on the server
# and keeps its device record, and the six addresses for the cluster's services are free. Each of these makes
# Azure's own validation fail late, or the deployment hang, when it is missing: so it is read here, in minutes,
# and said in the words of the task that mends it. Everything here reads; nothing is changed.

# The extensions that Azure installs on a registered server of Azure Local, and that a deployment needs.
$script:FormExtensions = @('AzureEdgeDeviceManagement', 'AzureEdgeLifecycleManager', 'AzureEdgeTelemetryAndDiagnostics')

# True when an address answers: to a ping, or to the question of the network who holds it (a system that does not
# answer a ping still answers that one, when it stands in the network of this server).
function Test-FormAddressUsed {
    param([string]$Address)
    if (Test-Connection -ComputerName $Address -Count 1 -Quiet -ErrorAction SilentlyContinue) { return $true }
    $near = @(Get-NetNeighbor -IPAddress $Address -ErrorAction SilentlyContinue | Where-Object { "$($_.State)" -in 'Reachable', 'Permanent' })
    return ($near.Count -gt 0)
}

# Throws when one of the addresses for the cluster's services is in use: Azure gives them to the cluster's own
# services, and a deployment hangs on an address that somebody else holds.
function Assert-FormAddressesFree {
    param($Plan)
    $used = @(Get-FormServiceAddresses -Plan $Plan | Where-Object { Test-FormAddressUsed -Address $_ })
    if ($used.Count -eq 0) { Write-Line 'OK' "The addresses $($Plan.First) to $($Plan.Last) answer nobody: they are free."; return }
    $said = "in use: $($used -join ', '). The addresses for the cluster's services ($($Plan.First) to $($Plan.Last)) must be free"
    throw "$($said): task 9.2 names others. Nothing was sent to Azure"
}

# The extensions of one server as Azure lists them: @{ Name; State; Said }.
function Get-FormExtensions {
    param($Place, [string]$Name)
    $path = "$($Place.Scope)/providers/Microsoft.HybridCompute/machines/$Name/extensions?api-version=2024-07-10"
    return @((Get-ChapterTwoAzureJson -Path $path).value | Where-Object { $_ } | ForEach-Object {
            @{ Name = "$($_.name)"; State = "$($_.properties.provisioningState)"; Said = "$($_.properties.instanceView.status.message)" } })
}

# What is still open of the extensions of one server, as texts: one that a deployment needs and Azure does not
# list yet, and every listed one that is not installed. Empty when all are installed.
function Get-FormExtensionsOpen {
    param($Place, [string]$Name)
    $listed = @(Get-FormExtensions -Place $Place -Name $Name)
    $open = @($script:FormExtensions | Where-Object { @($listed | ForEach-Object { $_.Name }) -notcontains $_ } | ForEach-Object { "$($_): not there yet" })
    return $open + @($listed | Where-Object { $_.State -ne 'Succeeded' } | ForEach-Object { "$($_.Name): $($_.State)" })
}

# Waits until Azure has installed its extensions on every server of the plan: it starts that at the registration
# and needs some minutes. Throws when one failed, or when they are not installed in time.
function Wait-FormExtensions {
    param($Place)
    $looks = [math]::Max(1, [int]([int]$script:FormWatch.Extensions * 60 / [int]$script:FormWatch.Seconds))
    $open = @()
    for ($look = 1; $look -le $looks; $look++) {
        $open = @($Place.Servers | ForEach-Object { Get-FormExtensionsOpen -Place $Place -Name "$($_.name)" })
        if ($open.Count -eq 0) { Write-Line 'OK' "Azure's extensions are installed on the server."; return }
        $failed = @($open | Where-Object { $_ -match ': (Failed|Canceled)$' })
        $mend = 'Azure shows the reason at the machine, under Extensions; when it is mended there, choose this step again'
        if ($failed.Count -gt 0) { throw "an extension of Azure Local did not install on the server ($($failed -join '; ')). $mend. Nothing was sent to Azure" }
        if ($look % 5 -eq 1) { Write-Line 'INFO' "Azure still installs its extensions on the server ($($open -join '; ')). The task waits." }
        Start-Sleep -Seconds ([int]$script:FormWatch.Seconds)
    }
    throw "Azure's extensions are not installed on the server after $($script:FormWatch.Extensions) minutes ($($open -join '; ')). Nothing was sent to Azure"
}

# Throws when the vault does not hold one of the two secrets of the deployment. Only that it is there is read:
# its content was read back by task 15.2.
function Assert-FormSecretsThere {
    param($Place)
    $names = Get-FormSecretNames -Place $Place
    foreach ($name in @($names.Local, $names.Deploy)) {
        $path = "$($Place.Scope)/providers/Microsoft.KeyVault/vaults/$($Place.Vault)/secrets/$($name)?api-version=2023-07-01"
        if (Test-ChapterTwoAzureThere -Path $path) { continue }
        throw "the vault $($Place.Vault) does not hold the secret $($name): task 15.2 writes it. Nothing was sent to Azure"
    }
}

# Throws when Azure Local keeps no device record of a server: its extensions make it after the registration.
function Assert-FormDevicesThere {
    param($Place)
    foreach ($server in @($Place.Servers)) {
        $path = "$(Get-FormDeviceId -Place $Place -Name "$($server.name)")?api-version=$script:FormApi"
        if (Test-ChapterTwoAzureThere -Path $path) { continue }
        throw "Azure Local keeps no device record of $($server.name) yet: its extensions make it some minutes after the registration. Nothing was sent to Azure"
    }
}

# Reads everything that must be there, in the order in which it is made. Returns @{ Machines; VaultUri }: the ids
# of the registered servers, and the address of the vault. Throws at the first thing that is missing, with the
# task that makes it.
function Assert-FormReady {
    param($Place, $Plan)
    $now = Get-FormAzureNow -Place $Place
    $open = @($now.Machines | ForEach-Object { @($_.Missing).Count } | Measure-Object -Sum).Sum + @($now.Service.Missing).Count
    if ($open -gt 0) { throw "$open role(s) of the deployment are not held on $($Place.Group) yet: task 15.2 gives them. Nothing was sent to Azure" }
    if (-not $now.Vault.There) { throw "the vault $($Place.Vault) is not there: task 15.2 makes it. Nothing was sent to Azure" }
    Assert-FormSecretsThere -Place $Place
    Write-Line 'OK' "The server is registered and holds its roles; the vault $($Place.Vault) holds the two secrets."
    Wait-FormExtensions -Place $Place
    Assert-FormDevicesThere -Place $Place
    Assert-FormAddressesFree -Plan $Plan
    return @{ Machines = @($now.Machines | ForEach-Object { "$($_.Id)" }); VaultUri = "$($now.Vault.Uri)" }
}
