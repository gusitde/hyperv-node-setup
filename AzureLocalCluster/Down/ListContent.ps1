# What is inside a thing that the old cluster leaves in Azure and that others can share: the secrets and keys of a vault, the containers and
# objects of a storage account, every resource of a resource group. Whoever deletes the thing deletes all of it. Of a secret only its name is
# read. Each function gives back what the old cluster does not explain, as @{ User = a sentence }, and what could not be read, as
# @{ Unread = a sentence }. Nothing for a thing that holds only what is the old cluster's own. The sentences carry no full stop.

# The names that the deployment of an Azure Local system gives its secrets, when the settings of the old cluster do not name them.
$script:DownListSecrets = 'LocalAdminCredential|AzureStackLCMUserCredential|DefaultARBApplication|WitnessStorageKey'

# True when the old cluster explains a secret: the settings of its deployment name it, or, without such settings, the secret has one of the
# names of a deployment, alone or behind the name of this cluster.
function Test-DownUsersSecret {
    param([string]$Name, $Own)
    if (@($Own.Secrets).Count -gt 0) { return ($Own.Secrets -contains $Name) }
    return ($Name -match "\A($([regex]::Escape("$($Own.Name)"))-)?($script:DownListSecrets)\z")
}

# The vault: the clusters whose settings name it, the secrets that the old cluster does not explain, and every key (a deployment makes none).
function Get-DownUsersOfVault {
    param($Entry, $World, $Own)
    foreach ($one in @($World.Clusters | Where-Object { $_.Id -ne $Own.Id -and $_.Vaults -contains $Entry.name })) {
        @{ User = "the cluster $($one.Name) (resource group $($one.Group)) has its secrets in it" }
    }
    foreach ($kind in 'secret', 'key') {
        $path = Get-DownListPath -Kind 'vault' -Id $Entry.id -More "/$($kind)s"
        try { $names = @(Get-DownListAll -Path $path | ForEach-Object { ("$($_.name)" -split '/')[-1] }) }
        catch { @{ Unread = "the names of its $($kind)s could not be read ($(Get-GuardProblem -Problem $_))" }; continue }
        foreach ($name in $names) {
            if ($kind -eq 'secret' -and (Test-DownUsersSecret -Name $name -Own $Own)) { continue }
            @{ User = "it holds the $kind $name, which $($Own.Name) does not explain" }
        }
    }
}

# The names of the objects in the container of a cloud witness: one for each cluster that uses the account, named by the id of that cluster.
# They are read with the sign-in of this window, never with the key of the account. Throws when the tool of Microsoft for it is not on
# this server, or when the account may not read data there.
function Get-DownUsersWitnessObjects {
    param([string]$Account)
    if (-not (Get-Command -Name Get-AzStorageBlob -ErrorAction SilentlyContinue)) { throw 'the tool Az.Storage is not on this server: task 7.1 brings it' }
    $context = New-AzStorageContext -StorageAccountName $Account -UseConnectedAccount -ErrorAction Stop
    return @(Get-AzStorageBlob -Container 'msft-cloud-witness' -Context $context -ErrorAction Stop | ForEach-Object { "$($_.Name)" })
}

# The clusters that have their witness in the storage account, by those objects. The object of the old cluster carries its id: without that id
# nobody can say which one it is.
function Get-DownUsersByObject {
    param($Entry, $Own)
    $what = 'the objects in its container msft-cloud-witness, one for each cluster that has its witness there,'
    try {
        $names = @(Get-DownUsersWitnessObjects -Account "$($Entry.name)")
        if ($names.Count -gt 0 -and -not $Own.UniqueId) { throw "which one is that of $($Own.Name) is not known" }
    }
    catch { return @{ Unread = "$what could not be read ($(Get-GuardProblem -Problem $_))" } }
    foreach ($name in @($names | Where-Object { ("$_" -replace '[{}]', '') -ne $Own.UniqueId })) {
        @{ User = "its container msft-cloud-witness holds the witness of another cluster, whose id is $name" }
    }
}

# The storage account of the witness: the clusters whose settings name it, the clusters that have an object in it, and every other
# container, file share, queue and table.
function Get-DownUsersOfWitness {
    param($Entry, $World, $Own)
    if ("$($Entry.id)" -notmatch '\A/subscriptions/') { return (Get-DownUsersOfShare -Entry $Entry -Own $Own) }
    foreach ($one in @($World.Clusters | Where-Object { $_.Id -ne $Own.Id -and $_.Witness -contains $Entry.name })) {
        @{ User = "the cluster $($one.Name) (resource group $($one.Group)) names it as its witness" }
    }
    $parts = [ordered]@{ 'container' = 'blobServices/default/containers'; 'file share' = 'fileServices/default/shares'
        'queue' = 'queueServices/default/queues'; 'table' = 'tableServices/default/tables' }
    foreach ($kind in @($parts.Keys)) {
        $path = Get-DownListPath -Kind 'witness' -Id $Entry.id -More "/$($parts[$kind])"
        try { $names = @(Get-DownListAll -Path $path | ForEach-Object { "$($_.name)" }) }
        catch { @{ Unread = "its $($kind)s could not be read ($(Get-GuardProblem -Problem $_))" }; continue }
        foreach ($name in @($names | Where-Object { $_ -ne 'msft-cloud-witness' })) { @{ User = "it holds the $kind $name" } }
    }
    Get-DownUsersByObject -Entry $Entry -Own $Own
}

# A witness on a file share: the folder with the id of the old cluster is its own alone. An entry that names only the share stands for a
# folder that nobody could tell from the others there.
function Get-DownUsersOfShare {
    param($Entry, $Own)
    if ($Own.UniqueId -and ((("$($Entry.id)" -split '\\')[-1]) -replace '[{}]', '') -eq $Own.UniqueId) { return }
    return @{ Unread = "which folder on this share is that of $($Own.Name) is not known" }
}

# The resource group: every resource in it that is not the old cluster's own. A vault or a storage account of the old cluster in it is looked
# into as well: whoever deletes the group deletes these too.
function Get-DownUsersOfGroup {
    param($Entry, $World, $Own, $New)
    try { $all = @(Get-DownListAll -Path (Get-DownListPath -Kind 'group' -Id $Entry.id -More '/resources')) }
    catch { return @{ Unread = "what lies in it could not be read ($(Get-GuardProblem -Problem $_))" } }
    foreach ($one in $all) {
        $id = "$($one.id)"
        if (@($Own.Ids | Where-Object { Test-DownListBelow -Id $id -Of $_ }).Count -gt 0) { continue }
        $shared = @($Own.Shared | Where-Object { "$($_.id)" -eq $id })[0]
        if (-not $shared) { @{ User = "it holds $($one.name) ($($one.type))" }; continue }
        $inside = Get-DownUsers -Entry $shared -World $World -Own $Own -New $New
        if (@($inside.Others).Count -gt 0) { @{ User = "it holds $($one.name) ($($one.type)), which others use" } }
        if ($inside.Why) { @{ Unread = "who else uses $($one.name) in it was not read as a whole" } }
    }
}
