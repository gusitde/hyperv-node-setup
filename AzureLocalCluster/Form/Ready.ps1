# What must be there before the plan is sent to Azure, read by task 15.3 after its question: the server is
# registered in the resource group and connected, it holds its roles, the vault holds the two secrets, and the six
# addresses for the cluster's services are free. Each of these makes Azure's own validation fail late, or the
# deployment hang, when it is missing: so it is read here, and said in the words of the task that mends it.
# Everything here reads; nothing is changed. Azure's extensions are not waited for: the registration installs none,
# and Azure installs them once the server is added to a cluster, which the validation begins (Microsoft's template
# waits for none either).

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

# Reads everything that must be there, in the order in which it is made. Returns @{ Machines; VaultUri }: the ids
# of the registered servers, and the address of the vault. Throws at the first thing that is missing, with the
# task that makes it: a server that Azure does not list as registered and connected in the resource group throws
# in Get-FormAzureNow, before anything else is read.
function Assert-FormReady {
    param($Place, $Plan)
    $now = Get-FormAzureNow -Place $Place
    $open = @($now.Machines | ForEach-Object { @($_.Missing).Count } | Measure-Object -Sum).Sum + @($now.Service.Missing).Count
    if ($open -gt 0) { throw "$open role(s) of the deployment are not held on $($Place.Group) yet: task 15.2 gives them. Nothing was sent to Azure" }
    if (-not $now.Vault.There) { throw "the vault $($Place.Vault) is not there: task 15.2 makes it. Nothing was sent to Azure" }
    Assert-FormSecretsThere -Place $Place
    Write-Line 'OK' "The server is registered and holds its roles; the vault $($Place.Vault) holds the two secrets."
    Assert-FormAddressesFree -Plan $Plan
    return @{ Machines = @($now.Machines | ForEach-Object { "$($_.Id)" }); VaultUri = "$($now.Vault.Uri)" }
}
