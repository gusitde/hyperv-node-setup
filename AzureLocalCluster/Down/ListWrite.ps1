# How task 17.3 writes what it read into the list of step 17: the sections cluster, nodes, vms and list. A run never makes the list shorter: a server
# and a thing that do not show any more stay on it, and what a task noted stays noted. Nothing of the new cluster is left to a task. A list
# of another cluster, one that cannot be read and one with a release are not written over.

# Throws when the list that is there is not that of this old cluster, or when a server of it is released already.
function Assert-DownListMine {
    param([string]$Cluster)
    $list = Read-GuardFile -Kind 'takedown'
    $of = "$($list['cluster'].name)"
    if ($of -and $of -ne $Cluster) {
        $path = Get-GuardFilePath -Kind 'takedown'
        throw "the list of step 17 is that of the cluster $of, and not of ${Cluster}: move the file $path aside, and start the step again"
    }
    $why = Get-DownReleasedWhy
    if ($why) { throw $why }
}

# The section cluster: who the old cluster is, and where its record lies in Azure. $Was: the section of an earlier run: when the record could not
# be read this time, or the cluster names none any more (task 17.5 ended its registration), what it said of the record stays.
function Get-DownListClusterRow {
    param($Old, $World, $Was, [string]$At)
    $id = "$($Old.Record.Id)"
    $place = [ordered]@{ id = $id; group = (Get-DownListIdPart -Id $id -After 'resourceGroups')
        subscription = (Get-DownListIdPart -Id $id -After 'subscriptions'); tenant = "$($Old.Record.Tenant)" }
    $before = "$($Was.registration.id)"
    if ($before -and (-not $id -or ($Old.Record.Why -and $id -eq $before))) { $place = $Was.registration }
    $secrets = @($World.Clusters | Where-Object { $id -and $_.Id -eq $id } | ForEach-Object { $_.Secrets } | Where-Object { $_ })
    if ($secrets.Count -eq 0) { $secrets = @($Was.secrets | Where-Object { $_ }) }
    return [ordered]@{ name = $Old.Name; domain = $Old.Domain; kind = $Old.Kind; readAt = $At; by = (Get-ChapterTwoRunningAccount); node = $Old.Node
        uniqueId = $Old.Id; secrets = $secrets; witness = [ordered]@{ kind = "$($Old.Witness.Kind)"; name = "$($Old.Witness.Name)" }; registration = $place }
}

# The rows of the VMs: where each one was found when the list was written.
function Get-DownListVmRows {
    param([object[]]$Vms)
    foreach ($vm in @($Vms | Where-Object { $_ })) { [ordered]@{ id = "$($vm.Id)"; name = "$($vm.Name)"; where = "$($vm.Where)"; on = "$($vm.On)" } }
}

# The rows of the servers that the old cluster names now, each with the facts by which its things are found again.
function Get-DownListNodeRows {
    param($Old, [object[]]$Entries, [string]$At)
    foreach ($server in @($Old.Servers | Where-Object { $_.State -in 'Up', 'Down', 'Paused' })) {
        $mine = @($Entries | Where-Object { $_.node -eq $server.Name })
        $account = @($mine | Where-Object { $_.kind -eq 'account' -and $_.sid })[0]
        $record = @($mine | Where-Object { $_.kind -eq 'dns' -and $_.address })[0]
        [ordered]@{ name = $server.Name; tag = $server.Tag; state = $server.State; readAt = $At; vms = [int]$server.VMs; place = "$($account.id)"
            sid = "$($account.sid)"; dns = "$($record.address)"; machineId = "$($server.Machine)" }
    }
}

# The rows of a run joined with those of the file. A server that is not named any more stays, and a fact that was not read this time stays as it
# was. A server is the same when its name is, and no other service tag was read for it.
function Join-DownListNodes {
    param([object[]]$Old, [object[]]$New)
    $kept = @($Old | Where-Object { $_ })
    foreach ($row in @($New | Where-Object { $_ })) {
        $was = @($kept | Where-Object { "$($_.name)" -eq $row.name -and (-not $row.tag -or "$($_.tag)" -in '', $row.tag) })[0]
        foreach ($field in 'tag', 'place', 'sid', 'dns', 'machineId') { if ($was -and -not $row[$field]) { $row[$field] = "$($was.$field)" } }
        $kept = @($kept | Where-Object { -not $was -or -not [object]::ReferenceEquals($_, $was) })
        $row
    }
    foreach ($row in $kept) { $row }
}

# The entries of the list with everything that belongs to the new cluster taken from the tasks. $Kind: of a cluster that was deployed from Azure
# nothing is removed by a task, and Microsoft Support comes before the person too. While the new cluster cannot be read, nobody can say
# what of these names and records it uses. What is noted as gone stays as it is.
function Protect-DownListEntries {
    param([object[]]$Entries, $New, [string]$Kind)
    foreach ($one in @($Entries)) {
        if ("$($one.goneAt)") { $one; continue }
        $keep = Get-DownListKeep -New $New -Entry $one
        $shared = $one.kind -in 'machine', 'account', 'dns'
        if ($keep.Says) { $one.says = $keep.Says; $one.why = $keep.Why; $one.task = '' }
        elseif ($New.Why -and $shared -and $one.says -eq 'remove') {
            $one = Get-DownListUnread -Entry $one -Why "whether the new cluster $($New.Name) uses it is not known: it could not be read ($($New.Why))"
        }
        elseif ($Kind -eq 'azure' -and $one.says -in 'remove', 'left to you' -and $one.why -notlike 'Microsoft Support first*') {
            $one.task = ''
            $one.says = 'left to you'
            $first = 'Microsoft Support first: no task of this wizard takes down a cluster that was deployed from Azure'
            $one.why = @($first, $one.why | Where-Object { $_ }) -join '; '
        }
        $one
    }
}

# Writes the four sections in one go, while no other window writes, and reads the list back. $Read: @{ Old; World; New; Entries; Vms; Looked }.
# Returns the entries as the list holds them.
function Save-DownListRead {
    param($Read)
    $old = $Read.Old
    $at = Get-ChapterTwoDrainNow
    Invoke-ChapterTwoAlone -Path (Get-GuardFilePath -Kind 'takedown') {
        Assert-DownListMine -Cluster $old.Name
        $was = Read-GuardFile -Kind 'takedown'
        $now = @($Read.Entries | ForEach-Object { $one = ConvertTo-DownEntry -From $_; $one.readAt = $at; $one })
        $all = @(Join-DownEntries -Old @(Get-DownEntries) -New $now -Looked $Read.Looked)
        $all = @(Protect-DownListEntries -Entries $all -New $Read.New -Kind $old.Kind)
        $rows = @(Join-DownListNodes -Old @($was['nodes']) -New @(Get-DownListNodeRows -Old $old -Entries $now -At $at))
        $sections = [ordered]@{ cluster = (Get-DownListClusterRow -Old $old -World $Read.World -Was $was['cluster'] -At $at); nodes = $rows }
        $vms = @(Get-DownListVmRows -Vms $Read.Vms)
        if ($vms.Count -gt 0 -or -not $was['vms']) { $sections.vms = $vms }
        Save-DownEntries -Entries $all -With $sections
    }
    return @(Get-DownEntries)
}
