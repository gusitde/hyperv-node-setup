# What Azure keeps of an old cluster that was deployed from Azure (23H2 and later; task 17.3): a record for each VM that was made there, and the
# resource bridge and the custom location, through which Azure works on the cluster. Nobody has shown yet what goes with such a record when it
# is deleted after its VM has moved. So the list names them with their ids for Microsoft Support, and nothing here says to delete one.
# Everything here reads.

# The kind of a resource on the list, by its type in Azure, or '' for a resource that is none of the three.
function Get-DownListSystemKind {
    param($Resource)
    $type = "$($Resource.type)"
    if ($type -eq 'Microsoft.ResourceConnector/appliances') { return 'bridge' }
    if ($type -eq 'Microsoft.ExtendedLocation/customLocations') { return 'location' }
    if ($type -eq 'Microsoft.HybridCompute/machines' -and "$($Resource.kind)" -eq 'HCI') { return 'vm' }
    return ''
}

# The name of a VM of this run that is on the new cluster and that the record can stand for, or ''. An Azure Local system adds a dash and more
# to the name of the record when it names the VM.
function Get-DownListVmOnNew {
    param([string]$Name, [object[]]$Vms)
    $on = @($Vms | Where-Object { $_ -and "$($_.Where)" -eq 'new' } | ForEach-Object { "$($_.Name)" })
    return "$(@($on | Where-Object { $_ -eq $Name -or $_.StartsWith("$Name-", [System.StringComparison]::OrdinalIgnoreCase) })[0])"
}

# The exact id of the custom location on which a VM lies: the record of its instance names it. '' when Azure does not say it.
function Get-DownListVmPlace {
    param([string]$Id)
    $path = Get-DownListPath -Kind 'instance' -Id $Id -More '/providers/Microsoft.AzureStackHCI/virtualMachineInstances/default'
    try { return "$((Get-ChapterTwoAzureJson -Path $path).extendedLocation.name)" }
    catch { return '' }
}

# An entry for one of the three. Nothing of them is ever left to a task: at best the record stays.
function Get-DownListSystemEntry {
    param([string]$Kind, $Resource, [object[]]$Vms)
    $id = "$($Resource.id)"
    $entry = @{ key = "${Kind}:$id"; kind = $Kind; name = "$($Resource.name)"; id = $id; says = 'do not delete'
        where = (Get-DownListIdPart -Id $id -After 'resourceGroups') }
    if ($Kind -ne 'vm') { return $entry }
    $moved = Get-DownListVmOnNew -Name $entry.name -Vms $Vms
    if ($moved) { $entry.says = 'keep'; $entry.why = "the VM $moved was found on the new cluster" }
    return $entry
}

# The records of the VMs of the old cluster, in every resource group: a VM can have its record where its application lies. $All: every resource of
# the subscription; $Near: those in the groups of the old cluster; $Places: its custom locations. A record in another group of which Azure does
# not say on which custom location its VM lies can be one of them: the last entry names those.
function Get-DownListVmEntries {
    param([string]$Subscription, [object[]]$All, [object[]]$Near, [string[]]$Places, [object[]]$Vms)
    $records = @($All | Where-Object { (Get-DownListSystemKind -Resource $_) -eq 'vm' })
    if ($records.Count -eq 0) { return }
    Write-ChapterTwoWrapped -Status 'INFO' -Text "asks Azure of $($records.Count) record(s) of VMs on which cluster each lies"
    $open = @()
    foreach ($one in $records) {
        $at = Get-DownListVmPlace -Id "$($one.id)"
        if ($at -and $Places -notcontains $at) { continue }
        if ($at -or @($Near | Where-Object { $_.id -eq $one.id }).Count -gt 0) { Get-DownListSystemEntry -Kind 'vm' -Resource $one -Vms $Vms; continue }
        $open += "$($one.name) (resource group $(Get-DownListIdPart -Id $one.id -After 'resourceGroups'))"
    }
    if ($open.Count -eq 0) { return }
    $entry = @{ key = "vm:?$Subscription/other groups"; kind = 'vm'; name = 'in other resource groups' }
    Get-DownListUnread -Entry $entry -Why "Azure does not say on which cluster these lie: $(Get-FirewallFew -Items $open -Show 20)"
}

# The entries for the bridge and the custom location in the resource groups of the old cluster, and for the records of its VMs in all groups of its
# subscription. $Vms: $Ctx.Down.Vms. The others of a custom location are the resources that lie on it (networks, storage paths, images), so
# that the list names them too. What could not be read is an entry of its own.
function Get-DownListSystemEntries {
    param([string[]]$Groups, [object[]]$Vms, $World)
    foreach ($sub in @($Groups | ForEach-Object { Get-DownListIdPart -Id $_ -After 'subscriptions' } | Where-Object { $_ } | Sort-Object -Unique)) {
        $why = "$(@($World.Subscriptions | Where-Object { $_.Id -eq $sub })[0].Why)"
        try {
            $all = @(Get-DownListAll -Path (Get-DownListPath -Kind 'group' -Id "/subscriptions/$sub" -More '/resources'))
            $near = @($all | Where-Object { $id = "$($_.id)"; @($Groups | Where-Object { Test-DownListBelow -Id $id -Of $_ }).Count -gt 0 })
            foreach ($one in $near) { Get-DownListPlaceEntry -Resource $one -All $all }
            $places = @($near | Where-Object { (Get-DownListSystemKind -Resource $_) -eq 'location' } | ForEach-Object { "$($_.id)" })
            Get-DownListVmEntries -Subscription $sub -All $all -Near $near -Places $places -Vms $Vms
        }
        catch { $why = Get-GuardProblem -Problem $_ }
        if (-not $why) { continue }
        $entry = @{ key = "vm:?$sub"; kind = 'vm'; name = "in the subscription $sub" }
        Get-DownListUnread -Entry $entry -Why "the records of VMs, the bridge and the custom location were not read as a whole ($why)"
    }
}

# The entry of a bridge or a custom location, or nothing for another resource. $All: every resource of the subscription.
function Get-DownListPlaceEntry {
    param($Resource, [object[]]$All)
    $kind = Get-DownListSystemKind -Resource $Resource
    if ($kind -notin 'bridge', 'location') { return }
    $entry = Get-DownListSystemEntry -Kind $kind -Resource $Resource
    if ($kind -eq 'location') {
        $on = @($All | Where-Object { "$($_.extendedLocation.name)" -eq $entry.id -and -not (Get-DownListSystemKind -Resource $_) })
        $entry.others = @($on | ForEach-Object { "$($_.id) lies on it" })
    }
    return $entry
}
