# What must be there before the plan is sent to Azure, read by task 15.3 after its question: every server is
# registered in the resource group and connected, it holds its roles, the vault holds the secrets, the account of the
# witness is there when the cluster has one, and the six addresses for the cluster's services are free. Each of these
# makes Azure's own validation fail late, or the deployment hang, when it is missing: so it is read here, and said in
# the words of the task that mends it. Everything here reads; nothing is changed. Azure's extensions are waited for
# only after the server is added (its device record): the registration installs none, Azure installs the four once the
# server is added, and its validation refuses a plan until they are in.

# The four extensions that Azure Local needs on a server before it takes a plan, by their type, as Azure's
# validation names them.
$script:FormExtensionTypes = @('LcmController', 'DeviceManagementExtension', 'TelemetryAndDiagnostics', 'EdgeRemoteSupport')

# True when an address answers: to a ping, or to the question of the network who holds it (a system that does not
# answer a ping still answers that one, when it stands in the network of this server). It is the look of task 9.3.
function Test-FormAddressUsed {
    param([string]$Address)
    return [bool](Get-ChapterTwoAddressAnswer -Address $Address)
}

# Throws when one of the addresses for the cluster's services is in use: Azure gives them to the cluster's own
# services, and a deployment hangs on an address that somebody else holds. That nobody answers means free only when this
# server stands in their network itself: from another one a machine that answers no ping does not show (as in task 9.3). A
# look that failed says no more than one from another network.
function Assert-FormAddressesFree {
    param($Plan)
    $used = @()
    $near = $true
    foreach ($address in @(Get-FormServiceAddresses -Plan $Plan)) {
        try { if (Test-FormAddressUsed -Address $address) { $used += $address } } catch { $near = $false }
    }
    if ($used.Count -eq 0) {
        $quiet = "The addresses $($Plan.First) to $($Plan.Last) answer nobody"
        try { $near = $near -and (Test-ChapterTwoOnNetwork -Address "$($Plan.First)") } catch { $near = $false }
        if ($near) { Write-Line 'OK' "$($quiet): they are free."; return }
        $far = 'but a machine there that answers no ping does not show from this server'
        Write-ChapterTwoWrapped -Status 'WARN' -Text "$quiet, $($far): ask the people who keep these addresses whether they are free."
        return
    }
    $said = "in use: $($used -join ', '). The addresses for the cluster's services ($($Plan.First) to $($Plan.Last)) must be free"
    throw "$($said): task 9.2 names others. Nothing was sent to Azure"
}

# Throws when the vault does not hold one of the secrets of the deployment. Only that it is there is read: its
# content was read back by task 15.2.
function Assert-FormSecretsThere {
    param($Place)
    foreach ($name in @((Get-FormSecretNames -Place $Place).Values)) {
        $path = "$($Place.Scope)/providers/Microsoft.KeyVault/vaults/$($Place.Vault)/secrets/$($name)?api-version=2023-07-01"
        if (Test-ChapterTwoAzureThere -Path $path) { continue }
        throw "the vault $($Place.Vault) does not hold the secret $($name): task 15.2 writes it. Nothing was sent to Azure"
    }
}

# The extensions of one server as Azure lists them.
function Get-FormExtensionsListed {
    param($Place, [string]$Name)
    $path = "$($Place.Scope)/providers/Microsoft.HybridCompute/machines/$Name/extensions?api-version=2024-07-10"
    return @((Get-ChapterTwoAzureJson -Path $path).value | Where-Object { $_ })
}

# The state of each of the four extensions on one server, as Azure lists them: an ordered table of type and state;
# a type that Azure does not list yet reads 'not there yet'.
function Get-FormExtensionStates {
    param($Place, [string]$Name)
    $listed = @(Get-FormExtensionsListed -Place $Place -Name $Name)
    $states = [ordered]@{}
    foreach ($type in $script:FormExtensionTypes) {
        $one = @($listed | Where-Object { "$($_.properties.type)" -eq $type })[0]
        $states[$type] = 'not there yet'
        if ($one) { $states[$type] = "$($one.properties.provisioningState)" }
    }
    return $states
}

# One look at the four extensions of every server of the plan: writes one line per server with its time and their
# states, and returns what is still open, as texts of the form "<type> <state> on <server>".
function Read-FormExtensionLook {
    param($Place)
    $open = @()
    foreach ($server in @($Place.Servers)) {
        $states = Get-FormExtensionStates -Place $Place -Name "$($server.name)"
        $said = @($states.Keys | ForEach-Object { "$_ $($states[$_])" }) -join ', '
        Write-ChapterTwoWrapped -Status 'INFO' -Text "$(Get-ChapterTwoClock) extensions on $($server.name): $said"
        $open += @($states.Keys | Where-Object { $states[$_] -ne 'Succeeded' } | ForEach-Object { "$_ $($states[$_]) on $($server.name)" })
    }
    return $open
}

# Waits until Azure has installed the four extensions on every server of the plan, after the servers were added. It
# looks at once and then every FormWatch.Seconds, for FormWatch.Extensions minutes in all; a read that fails is
# said with its time and the task looks again, up to FormWatch.Misses in a row. An extension that failed is said
# with its server on a line of its own. Throws with a fixed short reason, which fits one line of the console: an
# extension did not install, Azure could not be read, or the extensions are not in after the minutes of the wait.
# Azure's validation refuses a plan until they are.
function Wait-FormExtensions {
    param($Place)
    $looks = 1 + [math]::Max(1, [int]([int]$script:FormWatch.Extensions * 60 / [int]$script:FormWatch.Seconds))
    $misses = 0
    for ($look = 1; $look -le $looks; $look++) {
        if ($look -gt 1) { Start-Sleep -Seconds ([int]$script:FormWatch.Seconds) }
        try { $open = @(Read-FormExtensionLook -Place $Place); $misses = 0 }
        catch {
            $misses++
            if ($misses -ge [int]$script:FormWatch.Misses) { throw "Azure could not be read $misses times in a row: choose this step again" }
            $why = (("$($_.Exception.Message)" -split "`r?`n")[0]).Trim()
            Write-ChapterTwoWrapped -Status 'WARN' -Text "$(Get-ChapterTwoClock) Azure could not be read ($why). The task looks again."
            continue
        }
        $where = $(if (@($Place.Servers).Count -gt 1) { 'on every server' } else { 'on the server' })
        if ($open.Count -eq 0) { Write-Line 'OK' "Azure's four extensions are installed $where."; return }
        $failed = @($open | Where-Object { $_ -match ' (Failed|Canceled) on ' })
        foreach ($one in $failed) { Write-ChapterTwoWrapped -Status 'WARN' -Text "$($one): Azure shows why at the machine, under Extensions" }
        if ($failed.Count -gt 0) { throw 'an extension did not install (see above): choose this step again' }
    }
    throw "the extensions are not in after $($script:FormWatch.Extensions) minutes: choose this step again"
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
    $witness = $now.Witness
    if ($witness -and -not $witness.There) { throw "the storage account $($Place.Witness) is not there: task 15.2 makes it. Nothing was sent to Azure" }
    $shut = "the storage account $($Place.Witness) cannot be the witness: $($witness.Doubt). Nothing was sent to Azure"
    if ($witness -and $witness.Doubt) { throw $shut }
    Assert-FormSecretsThere -Place $Place
    $said = "The server is registered and holds its roles; the vault $($Place.Vault) holds the two secrets."
    if ($witness) { $said = "Every server is registered and holds its roles; the vault $($Place.Vault) holds the three secrets; the witness is there." }
    Write-ChapterTwoWrapped -Status 'OK' -Text $said
    Assert-FormAddressesFree -Plan $Plan
    return @{ Machines = @($now.Machines | ForEach-Object { "$($_.Id)" }); VaultUri = "$($now.Vault.Uri)" }
}
