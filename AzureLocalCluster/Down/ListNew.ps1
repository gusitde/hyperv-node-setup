# What belongs to the new cluster. Nothing of it may ever stand on the list of step 17 as a thing to remove: its name, its servers with their
# addresses, its unit, and its things in Azure. The parameters file names them (step 9 or the catch-up wrote it), and the cluster itself says
# more when one of its servers answers. Everything here reads.

# What belongs to the new cluster: @{ Name; Servers; Addresses; First; Last; Unit; Scope; Vaults; Witness; Why }. Servers: the planned ones too,
# for they join later under these names. First and Last: the range of the addresses for its services. Scope: its resource group in Azure.
# Why: the cluster or an address of it could not be read now, or ''. What the parameters name counts in any case.
function Get-DownListNew {
    $file = Read-ChapterTwoParameters
    $place = Get-FormPlace
    $servers = @($file.servers | Where-Object { $_ })
    $new = @{ Name = $place.Cluster; Servers = @($servers | ForEach-Object { "$($_.name)" }); Addresses = @($servers | ForEach-Object { "$($_.address)" })
        First = "$($file.network.servicesFirst)"; Last = "$($file.network.servicesLast)"; Unit = "$($file.cluster.unitPath)"; Scope = $place.Scope
        Vaults = @($place.Vault); Witness = @("$($file.cluster.witness)"); Why = '' }
    try {
        if (-not $new.Name) { throw 'the parameters file does not name it' }
        $door = Find-ChapterTwoClusterNode -Cluster $new.Name -Guesses @($new.Servers | Where-Object { $_ })
        if (-not $door) { throw 'no server of the plan answers as a server of it' }
        $new.Servers += @((Get-ChapterTwoClusterBase -Node $door).Nodes | ForEach-Object { "$($_.Name)" })
        $more = Get-CatchUpMore -Node $door
        $new.Addresses += "$($more.Address)"
        $new.Witness += "$($more.Witness)"
        foreach ($name in @($new.Servers | Where-Object { $_ } | Select-Object -Unique)) {
            $new.Addresses += @(Get-ChapterTwoDnsRecords -Name "$name.$($file.cluster.domain)")
        }
    }
    catch { $new.Why = Get-GuardProblem -Problem $_ }
    foreach ($key in 'Servers', 'Addresses', 'Vaults', 'Witness') { $new[$key] = @($new[$key] | Where-Object { $_ } | Select-Object -Unique) }
    return $new
}

# True when an address belongs to the new cluster: to one of its servers, or to the range for its services.
function Test-DownListNewAddress {
    param($New, [string]$Address)
    if (-not $Address) { return $false }
    if ($New.Addresses -contains $Address) { return $true }
    if (-not $New.First -or -not $New.Last -or $Address -notmatch '\A\d+(\.\d+){3}\z') { return $false }
    $at = ConvertTo-ParametersNumber $Address
    return ($at -ge (ConvertTo-ParametersNumber $New.First) -and $at -le (ConvertTo-ParametersNumber $New.Last))
}

# The exact ids of what the new cluster has in Azure: its record, and the machine of each of its servers, planned ones too.
function Get-DownListNewIds {
    param($New)
    "$($New.Scope)/providers/Microsoft.AzureStackHCI/clusters/$($New.Name)"
    foreach ($name in @($New.Servers)) { "$($New.Scope)/providers/Microsoft.HybridCompute/machines/$name" }
}

# What an entry of the list is to the new cluster: @{ Says; Why }, both '' when it is nothing to it. Says: keep for what is its own, do not
# delete for the resource group that it lives in, left to you for a record that only leads to one of its addresses. Why: a sentence without
# its full stop. $New: Get-DownListNew.
function Get-DownListKeep {
    param($New, $Entry)
    $name = "$($Entry.name)"; $id = "$($Entry.id)"; $kind = "$($Entry.kind)"; $of = "the new cluster $($New.Name)"
    $keep = { param($why) @{ Says = 'keep'; Why = $why } }
    if ($kind -in 'machine', 'account', 'dns', 'cluster' -and $name -eq $New.Name) { return (& $keep "$name is the name of the new cluster") }
    if ($kind -in 'machine', 'account', 'dns' -and $New.Servers -contains $name) { return (& $keep "$name is the name of a server of $of") }
    foreach ($own in @(Get-DownListNewIds -New $New)) { if (Test-DownListBelow -Id $id -Of $own) { return (& $keep "it belongs to $of") } }
    if ($kind -eq 'account' -and (Test-ChapterTwoPathIn -Path $id -Unit $New.Unit)) { return (& $keep "it lies in the unit of $of") }
    if ($kind -eq 'vault' -and $New.Vaults -contains $name) { return (& $keep "$of has its secrets in it") }
    if ($kind -eq 'witness' -and $New.Witness -contains $name) { return (& $keep "$of has its witness in it") }
    if ($kind -eq 'group' -and $id -eq $New.Scope) { return @{ Says = 'do not delete'; Why = "$of lives in it" } }
    if ($kind -eq 'dns' -and (Test-DownListNewAddress -New $New -Address "$($Entry.address)")) {
        return @{ Says = 'left to you'; Why = "its address $($Entry.address) belongs to $of" }
    }
    return @{ Says = ''; Why = '' }
}
