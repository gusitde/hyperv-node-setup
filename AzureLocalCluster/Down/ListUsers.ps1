# Who else uses a thing on the list of step 17, read at the moment when somebody asks. The person who deletes a vault, a storage account or a
# resource group goes by it, so it never says that nobody else does: it says who was found, in how many subscriptions was looked, and
# what could not be read. What is inside such a thing is read in Down/ListContent.ps1. Everything here reads.

# The function that reads the users of each kind. A record of the cluster, a role that was given to it and the watch over one of its servers
# belong to the old cluster alone: for them nothing is read.
$script:DownUsersReaders = @{ vault = 'Get-DownUsersOfVault'; witness = 'Get-DownUsersOfWitness'; group = 'Get-DownUsersOfGroup'
    app = 'Get-DownUsersOfApp'; machine = 'Get-DownUsersOfMachine'; lock = 'Get-DownUsersOfLock' }

# The kinds for which every cluster in every subscription is read.
$script:DownUsersWide = @('vault', 'witness', 'group', 'app', 'machine')

# How many users and reasons are named; of more of them the number is said.
$script:DownUsersShow = 20

# What the list says of the old cluster itself: @{ Name; Id; UniqueId; Secrets; Ids; Shared }. Id: its record in Azure. UniqueId: the id that a
# cluster gives itself, which its witness carries. Secrets: the names of the secrets that its settings name. Ids: its machines and its record
# in Azure; a machine that is not proven to be its own is none. Shared: the entries of its vault and its witness. $Cluster and $Entries: of a
# run that has not written the list yet; without them the file is read.
function Get-DownListOwn {
    param($Cluster, [object[]]$Entries)
    if (-not $Cluster) {
        $Cluster = (Read-GuardFile -Kind 'takedown')['cluster']
        $Entries = @(Get-DownEntries)
    }
    $all = @($Entries | Where-Object { $_ -and "$($_.id)" -and "$($_.says)" -ne 'keep' -and "$($_.key)" -notmatch '\?' })
    return @{ Name = "$($Cluster.name)"; Id = "$($Cluster.registration.id)"; UniqueId = ("$($Cluster.uniqueId)" -replace '[{}]', '')
        Secrets = @($Cluster.secrets | Where-Object { $_ } | ForEach-Object { "$_" })
        Ids = @($all | Where-Object { $_.kind -in 'machine', 'cluster' -and "$($_.says)" -in 'remove', 'left to you' } | ForEach-Object { "$($_.id)" })
        Shared = @($all | Where-Object { $_.kind -in 'vault', 'witness' }) }
}

# The other clusters that sign in to Azure with the same application.
function Get-DownUsersOfApp {
    param($Entry, $World, $Own)
    foreach ($one in @($World.Clusters | Where-Object { $_.Id -ne $Own.Id })) {
        try { $ids = @((Get-DownListParts -Id $one.Id).Apps) }
        catch { @{ Unread = "with which application the cluster $($one.Name) signs in could not be read ($(Get-GuardProblem -Problem $_))" }; continue }
        if ($ids -contains $Entry.id) { @{ User = "the cluster $($one.Name) (resource group $($one.Group)) signs in to Azure with it" } }
    }
}

# The other clusters whose settings name this machine as one of their servers.
function Get-DownUsersOfMachine {
    param($Entry, $World, $Own)
    foreach ($one in @($World.Clusters | Where-Object { $_.Id -ne $Own.Id -and $_.Machines -contains $Entry.id })) {
        @{ User = "the cluster $($one.Name) (resource group $($one.Group)) has it as one of its servers" }
    }
}

# What a lock protects beyond the old cluster's own things: a lock on a resource group or a subscription holds for everything in it.
function Get-DownUsersOfLock {
    param($Entry, $World, $Own)
    $null = $World
    $of = "$($Entry.id)" -replace '(?i)/providers/Microsoft\.Authorization/locks/[^/]+\z', ''
    if (@(@($Own.Ids) + @($Own.Shared | ForEach-Object { "$($_.id)" }) | Where-Object { Test-DownListBelow -Id $of -Of $_ }).Count -gt 0) { return }
    @{ User = "it protects everything in $(($of -split '/')[-1])" }
}

# At most as many texts as are shown, and the number of the others.
function Get-DownUsersFew {
    param([object[]]$Texts)
    $all = @($Texts | Where-Object { $_ } | Select-Object -Unique)
    $all | Select-Object -First $script:DownUsersShow
    if ($all.Count -gt $script:DownUsersShow) { "and $($all.Count - $script:DownUsersShow) more" }
}

# Who else uses a thing, read now: @{ Looked; Others; Why }. Looked: in how many subscriptions every cluster was read, 0 for a thing that only
# belongs to the old cluster. Others: the users, each a sentence without its full stop. Why: what could not be read, or '': when it is not
# '', an empty list of users proves nothing. It does not throw. A task that asks for many entries hands on what it has read already: $World
# (Get-DownListWorld), $Own (Get-DownListOwn) and $New (Get-DownListNew).
function Get-DownUsers {
    param($Entry, $World, $Own, $New)
    $one = ConvertTo-DownEntry -From $Entry
    if ($one.kind -in 'vm', 'bridge', 'location') {
        return @{ Looked = 0; Others = @(); Why = 'nobody knows here what goes with it when it is deleted: Microsoft Support says it' }
    }
    $found = @(); $looked = 0
    try {
        if (-not $Own) { $Own = Get-DownListOwn }
        if (-not $New) { $New = Get-DownListNew }
        if ($New.Why) { $found += @{ Unread = "the new cluster $($New.Name) could not be read ($($New.Why))" } }
        $found += @{ User = (Get-DownListKeep -New $New -Entry $one).Why }
        if ($script:DownUsersWide -contains $one.kind) {
            if (-not $World) { $World = Get-DownListWorld }
            $looked = [int]$World.Looked
            $found += @($World.Unread | ForEach-Object { @{ Unread = $_ } })
        }
        $reader = "$($script:DownUsersReaders[$one.kind])"
        if ($reader -eq 'Get-DownUsersOfGroup') { $found += @(Get-DownUsersOfGroup -Entry $one -World $World -Own $Own -New $New) }
        elseif ($reader) { $found += @(& $reader -Entry $one -World $World -Own $Own) }
    }
    catch { $found += @{ Unread = (Get-GuardProblem -Problem $_) } }
    $why = @(Get-DownUsersFew -Texts @($found | ForEach-Object { $_.Unread })) -join '; '
    return @{ Looked = $looked; Others = @(Get-DownUsersFew -Texts @($found | ForEach-Object { $_.User })); Why = $why }
}
